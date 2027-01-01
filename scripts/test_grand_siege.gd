extends SceneTree
## =============================================================================
## test_grand_siege.gd — Le grand siège, un pilote le tient, un autre le perd
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_grand_siege.gd
## Sur le banc (scripts/grand_siege/banc.gd), nuit toujours pareille. Les pilotes se déplacent à
## la vitesse du héros par les vrais chemins et travaillent par les vrais clics, mais chaque ennemi
## tombe après un temps fixe et eux ne meurent pas (grand_siege/pilote.gd) : le déroulement, pas la
## difficulté. Celle-ci : test_grand_siege_combat.gd. Code 1 si échec.
## « -- court » : le lieu, les chemins, une échelle, les défenseurs. « -- pilote », « -- maladroit » :
## seulement cette nuit-là. « -- carte » : la vraie carte, ouverte comme depuis le menu.
## « -- mort » : tomber, puis perdre la porte.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Nuit := preload("res://scripts/grand_siege/nuit.gd")
const Charge := preload("res://scripts/grand_siege/charge.gd")
const Coffre := preload("res://scripts/grand_siege/coffre_de_l_aube.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const Butin := preload("res://scripts/butin.gd")
const Pilote := preload("res://scripts/grand_siege/pilote.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Monde := preload("res://scripts/monde/monde.gd")
## Ce qu'un ennemi tient de secondes face à ce pilote : celui qui sait jouer, celui qui hésite.
const HABILE := 3.2
const HESITANT := 9.0
## Combien des nôtres tombent change beaucoup d'une nuit à l'autre (de 0 à 6) : le retour à l'aube se regarde sur trois nuits.
const NUITS := [7, 11, 23]

var _echecs := 0
var _banc: Node3D
var _nuit: Node3D
var _heros: CharacterBody3D
var _lignes: Array[String] = []
var _pilote: RefCounted
var _fin := []


func _initialize() -> void:
	_tout.call_deferred()


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	var seul := OS.get_cmdline_user_args()
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	Nuit.sans_perte = true  # une porte enfoncée ne recharge pas la carte au milieu d'un essai
	if seul != PackedStringArray(["carte"]):
		await _ouvrir(NUITS[0])
	if seul.is_empty() or "court" in seul:
		_tester_le_lieu()
		await _tester_les_chemins()
		await _tester_une_echelle()
		await _tester_les_defenseurs()
		await _tester_la_chute_du_heros()
	if seul.is_empty() or "charge" in seul:
		await _tester_la_charge()
	if seul.is_empty() or "charge" in seul or "coffre" in seul:
		await _tester_le_coffre()
	if seul.is_empty():
		await _tester_le_belier()
		await _tester_le_repli()
	if seul.is_empty() or "pilote" in seul:
		await _tester_le_pilote()
	if seul.is_empty() or "maladroit" in seul:
		await _tester_le_maladroit()
	if seul.is_empty() or "carte" in seul:
		await _tester_la_vraie_carte()
		await _tester_les_autres_cartes()
	if seul.is_empty() or "mort" in seul:
		await _tester_la_vraie_mort()
	print("GRAND SIÈGE : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _ouvrir(graine: int) -> void:
	if _banc != null:
		_banc.queue_free()
		await process_frame
	_banc = Banc.new()
	_banc.avec_image = false
	_banc.nuit_prete.connect(func(nuit: Node3D) -> void:
		nuit.reglages["graine"] = graine)
	root.add_child(_banc)
	_nuit = _banc.nuit
	_heros = _banc.heros
	_pilote = Pilote.new(_nuit, _heros)
	_fin.clear()
	_nuit.finie.connect(func(tenu: bool) -> void: _fin.append(tenu))
	_heros.set_physics_process(false)  # le pilote le déplace lui-même
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	_nuit.recommencer()
	_fin.clear()


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _trace(morceau: String) -> int:
	return _lignes.filter(func(l: String) -> bool: return "[siege]" in l and morceau in l).size()


# --- Le lieu ---------------------------------------------------------------------------

func _tester_le_lieu() -> void:
	print("-- Le lieu --")
	_verifier(absf(_nuit.hauteur(0, 20)) < 0.2 and absf(_nuit.hauteur(10, 60) - 7.0) < 0.2, "la cour basse est à 0 m, la cour haute à 7 m")
	_verifier(_nuit.hauteur(-20, -6) < -3.5, "le fossé est creusé au pied du mur (%.1f m)" % _nuit.hauteur(-20, -6))
	_verifier(_nuit.armee.soldats >= 3000, "%d soldats au loin" % _nuit.armee.soldats)
	var dessins := 0
	for vue in _nuit.armee.get_children():
		dessins += 1
	_verifier(dessins <= 8, "toute l'armée en %d dessins" % dessins)
	_verifier(_nuit.etat_porte.part_montree() == 1.0 and "Essai" in _nuit.etat_porte.phrase(), "l'écran montre la porte entière, et dit que cette nuit ne risque rien")
	_verifier(_nuit.traces.visibles == 0, "avant l'assaut, rien par terre")
	_verifier(_nuit.traces.find_children("*", "CollisionShape3D", true, false).is_empty(), "les traces ne gênent personne")


# D'un point à l'autre, à pied : la longueur du chemin, ou -1.
func _longueur(a: Vector3, b: Vector3) -> float:
	var chemin: PackedVector3Array = Navigation.pour(_nuit).chemin(a, b)
	if chemin.is_empty() or chemin[-1].distance_to(b) > 1.6:
		return -1.0
	var somme := 0.0
	for i in range(1, chemin.size()):
		somme += chemin[i].distance_to(chemin[i - 1])
	return somme


func _tester_les_chemins() -> void:
	print("-- Les chemins --")
	var cour := Vector3(0, 0, 24)
	for poste: Node3D in _nuit.postes:
		var ici: Vector3 = poste.global_position + Vector3(0, 0, -0.4)
		var m := _longueur(cour, ici)
		_verifier(m > 0.0 and m < 90.0, "de la cour à %s : %.0f m" % [poste.fiche["nom"], m])
	var bouts := _longueur(_nuit.postes[0].global_position, _nuit.postes[2].global_position)
	_verifier(bouts > 60.0 and bouts < 90.0, "d'un bout du mur à l'autre, par le haut : %.0f m" % bouts)
	_verifier(_longueur(cour, Vector3(8, 7, 62)) > 0.0, "de la cour basse à la cour haute, par la herse levée")
	_verifier(_longueur(cour, Vector3(12, 0, -1.5)) > 0.0, "jusque derrière la grande porte")
	_verifier(_longueur(Vector3(12, 0, -8.5), cour) < 0.0, "de dehors, on n'entre pas")
	await _images(1)


# --- Les pièces du combat --------------------------------------------------------------

func _tester_une_echelle() -> void:
	print("-- Une échelle --")
	var poste: Node3D = _nuit.postes[1]
	_poser(poste.global_position + Vector3(0, 0.05, 12.0) + Vector3(0, -9, 0))
	_nuit._passer(_nuit.Acte.ECHELLES)
	_nuit.heure = 91.0
	_nuit._attente_echelle = 1000.0
	poste.dresser(4)
	await _images(60 * 5)
	_verifier(poste.echelle == poste.Echelle.FILE, "des feux viennent d'abord, l'échelle n'est pas là")
	await _images(60 * 6)
	_verifier(poste.echelle == poste.Echelle.POSEE, "puis elle est posée")
	await _images(60 * 2)
	_poser(poste.global_position + Vector3(0, 0.05, -0.3))
	await _images(3)
	var zone: Node = poste.get_child(poste.get_child_count() - 1).get_node("ZoneACliquer")
	_verifier(zone.a_portee() and poste.grimpent() == 1, "un ennemi dessus, personne en haut : « %s »" % zone.invite())
	_verifier(zone.clic_droit(), "le clic droit commence")
	await _images(30)
	_verifier(poste.echelle == poste.Echelle.POSEE, "il faut le temps de pousser")
	await _images(60)
	_verifier(poste.echelle == poste.Echelle.TOMBE and _trace("échelle renversée") == 1, "elle bascule, avec celui qui montait")
	await _images(60 * 4)
	_verifier(_nuit.vivants().is_empty(), "il ne reste personne")
	await _images(60 * 10)
	poste.dresser(1)
	await _images(roundi(60 * 17.5))
	_verifier(_nuit.vivants().size() == 1 and not poste.renversable(), "un ennemi en haut : elle ne se renverse plus")
	_poser(Vector3(0, 0.05, 40))
	var debut: float = _nuit.heure
	while not poste.est_pris and _nuit.heure < debut + 60.0:
		await _images(10)
	_verifier(poste.est_pris, "poste abandonné : son feu s'éteint après %.0f s" % (_nuit.heure - debut))
	_nuit.recommencer()


# Ils encaissent avant le feu, se relèvent d'un clic, courent à la salle quand le mur tombe.
func _tester_les_defenseurs() -> void:
	print("-- Les défenseurs --")
	var poste: Node3D = _nuit.postes[1]
	_verifier(_nuit.defenseurs.size() == 6 and poste.defenseurs.size() == 2, "deux par poste, %d en tout" % _nuit.defenseurs.size())
	await _images(3)
	var main: float = poste.defenseurs[0]._main.global_position.y - poste.global_position.y
	var os: Skeleton3D = poste.defenseurs[0]._corps.find_children("*", "Skeleton3D", true, false)[0]
	var hauteurs := []
	for i in os.get_bone_count():
		if os.get_bone_name(i).begins_with("Foot") or os.get_bone_name(i) == "Head_0":
			hauteurs.append((os.global_transform * os.get_bone_global_pose(i)).origin.y - poste.global_position.y)
	_verifier(hauteurs.min() > -0.05 and hauteurs.min() < 0.25 and hauteurs.max() > 1.3 and hauteurs.max() < 1.7 and main > 0.5 and main < 2.2,
		"à notre taille : pied à %.2f m, tête à %.2f m, main à %.1f m du sol" % [hauteurs.min(), hauteurs.max(), main])
	_nuit._passer(_nuit.Acte.ECHELLES)
	_nuit._attente_echelle = 1000.0
	_poser(Vector3(0, 0.05, 40))
	poste.dresser(1)
	var debut: float = _nuit.heure
	var homme: Node3D = null
	while homme == null and _nuit.heure < debut + 60.0:
		await _images(5)
		for h: Node3D in poste.defenseurs:
			if not h.debout():
				homme = h
	_verifier(homme != null and poste.cible.pv == poste.cible.pv_max, "l'ennemi s'en prend à eux avant le feu : un homme à terre après %.0f s" % (_nuit.heure - debut))
	for ennemi in _nuit.vivants():
		ennemi.subir_degats(100000000)
	_poser(homme.global_position + Vector3(0.6, 0.05, 0))
	await _images(5)
	homme.find_children("ZoneACliquer", "", true, false)[0].clic_droit()
	await _images(60)
	_verifier(not homme.debout(), "il faut le temps de le relever")
	await _images(50)
	_verifier(homme.debout() and homme.cible.est_debout(), "il est relevé")
	poste.defenseurs[0].cible.recevoir(1000000, null)
	await _images(2)
	var avant: int = _nuit.suite.cible_salle.pv_max
	_nuit.heure = 392.0
	_nuit._reculer("essai : le troisième acte est fini")
	var en_l_air := {}  # homme -> images de suite loin du sol
	var saut := 0
	for i in 60 * 38:
		await _images(1)
		for h: Node3D in _nuit.defenseurs:
			en_l_air[h] = en_l_air.get(h, 0) + 1 if h.etat == h.Etat.COURT and _au_dessus_du_sol(h) > 0.3 else 0
			saut = maxi(saut, en_l_air[h])
	_verifier(saut <= 12, "ils courent les pieds au sol ; la rambarde sautée, ils retombent en %.2f s" % (saut / 60.0))
	_verifier(_trace("le pan de la mine tremble") == 1, "le pan qui va tomber tremble d'abord")
	var arrives: int = _nuit.defenseurs.filter(func(h: Node3D) -> bool: return h.etat == h.Etat.A_LA_SALLE).size()
	_verifier(arrives == 5 and _nuit.suite.cible_salle.pv_max == avant + 5 * int(_nuit.reglages["defenseurs"]["salle_vie_chacun"]),
		"le mur tombé, les cinq debout ont couru à la grande salle : sa porte tient mieux")
	_nuit.recommencer()


# La grande charge vient à chaque aube : l'armée tient ses rangs jusqu'au choc, puis elle tombe
# là où passent les chevaux, et de proche en proche.
func _tester_la_charge() -> void:
	print("-- La charge --")
	var regles: Dictionary = _nuit.reglages["charge"]
	_verifier(not regles.has("partielle") and not regles.has("feux_en_tout"), "une seule charge, sans feux d'alarme")
	var lui: Personnage = root.get_node("Joueur").personnage
	lui.immortel = true  # il ne se bat pas : sa mort finirait la nuit avant l'aube
	_nuit.recommencer()
	_fin.clear()
	_poser(Vector3(-20, 7.05, 60))
	_nuit.heure = 402.5
	_nuit._passer(_nuit.Acte.MINE)
	_nuit.suite._entree_dans = 100000.0
	await _images(60 * 3)
	_nuit.heure = _nuit.suite.aube_s() - 60.0
	await _images(60 * 20)
	_verifier(_plus_dure_montee() < 1.5, "une fois la crête passée, aucun cheval ne grimpe aux falaises (%.1f m au pire, d'un mètre à l'autre)" % _plus_dure_montee())
	_verifier(_nuit.suite.seigneur != null, "le chef est entré")
	_nuit.suite.seigneur.global_position = Vector3(6.0, 0.1, 26.0)  # sur le passage
	_nuit.suite.seigneur.distance_detection = 0.0
	_nuit.heure = _nuit.suite.aube_s() - 23.5
	var front: float = _nuit.armee.front
	var choc_a := -1.0
	var deja := {}
	for morceau in ["la débandade gagne 40 m", "la débandade gagne 200 m", "toute l'armée est brisée", "la charge brise l'armée au pied du mur", "l'armée ne s'en va pas"]:
		deja[morceau] = _trace(morceau)
	var dit := func(morceau: String) -> int: return _trace(morceau) - int(deja[morceau])
	for i in 50 * 6:
		await _images(10)
		if _nuit.charge.a_choque and choc_a < 0.0:
			choc_a = _nuit.heure
		if not _nuit.charge.a_choque:
			front = minf(front, _nuit.armee.front)  # elle peut entrer dans la cour, jamais reculer
	_verifier(_nuit.charge.a_choque, "%d cavaliers sont descendus, le choc à %.0f s de l'aube" % [_nuit.charge._nombre, choc_a - _nuit.suite.aube_s()])
	_verifier(_trace("la grande charge viendra : 48 cavaliers") >= 1, "le journal dit qu'elle viendra")
	_verifier(dit.call("la débandade gagne 40 m") == 1 and dit.call("la débandade gagne 200 m") == 1 and dit.call("toute l'armée est brisée") == 1,
		"la débandade, de proche en proche, au journal : %s" % _derniere_trace("débandade"))
	_verifier(dit.call("la charge brise l'armée au pied du mur") == 1 and dit.call("l'armée ne s'en va pas") == 1, "elle ne s'en va pas : brisée sur place, au choc")
	_verifier(_nuit.armee.front <= front + 0.5, "l'armée n'a jamais reculé (front au plus près %.0f m, à la fin %.0f m)" % [front, _nuit.armee.front])
	_verifier(_fin == [true] and _nuit.acte == _nuit.Acte.AUBE, "la charge gagne la nuit")
	_verifier(_nuit.charge.fuite_finie() and _nuit.vivants().is_empty(), "il ne reste personne debout")
	lui.immortel = false
	_nuit.recommencer()


func _derniere_trace(morceau: String) -> String:
	var lignes := _lignes.filter(func(l: String) -> bool: return "[siege]" in l and morceau in l)
	return lignes[-1].strip_edges() if not lignes.is_empty() else "(aucune)"


# De la crête à la cour, sur tous les chemins : la plus grande montée en un mètre.
func _plus_dure_montee() -> float:
	var pire := 0.0
	for chemin: PackedVector3Array in _nuit.charge._chemins:
		var haut := 0
		for k in 34:  # la crête est là ; plus loin, un point plus haut serait une falaise
			if chemin[k].y > chemin[haut].y:
				haut = k
		for k in range(haut + 1, chemin.size() - 1):
			pire = maxf(pire, chemin[k + 1].y - chemin[k].y)
	return pire


# La nuit tenue, un coffre ; meilleur si les nôtres sont debout. Perdue, rien.
func _tester_le_coffre() -> void:
	print("-- Le coffre de l'aube --")
	var regles: Dictionary = _nuit.reglages["recompense"]
	_verifier(Coffre.merite(6, 6) == 1.0 and Coffre.merite(0, 6) == 0.5 and Coffre.merite(3, 6) == 0.75, "la nuit vaut la moyenne des défenseurs et de la charge, toujours là")
	var inventaire: Inventaire = root.get_node("Joueur").inventaire
	for belle: bool in [true, false]:
		root.get_node("Joueur").gains_fixes.clear()  # sans hasard : comme un nouveau héros, sa pièce revient
		_nuit.recommencer()
		_fin.clear()
		await _images(3)
		if not belle:
			for homme: Node3D in _nuit.defenseurs:
				homme.cible.recevoir(100000000, null)
			await _images(3)
		_nuit._voir_l_aube()
		await _images(60 * int(regles["apres_s"]) - 60)
		_verifier(_nuit.coffre == null, "il n'est pas là tout de suite")
		await _images(120)
		var coffre: Node3D = _nuit.coffre
		_verifier(coffre != null and coffre.objets.size() == int(regles["choix"]), "le coffre est là, avec %d pièces au choix" % (coffre.objets.size() if coffre != null else 0))
		if coffre == null:
			continue
		var permises: Array = Coffre.raretes(Coffre.merite(6 if belle else 0, 6), regles).keys()
		if GainsFixes.actif():  # sans hasard : la pièce fixe de « coffre:aube », quelle que soit la nuit
			permises = GainsFixes.reglages()["sources"][GainsFixes.SOURCE_AUBE]["objets"].map(func(o: Dictionary) -> String: return o["rarete"])
		_verifier(coffre.objets.all(func(cle: String) -> bool: return Butin.objet_possede(cle)["rarete"] in permises), "%s : %s" % ["belle nuit" if belle else "tous à terre", coffre.objets])
		_poser(coffre.global_position + Vector3(0, 0.1, 1.2))
		await _images(5)
		_verifier(coffre.a_portee() and coffre.clic_droit() and coffre.fenetre.est_ouverte(), "à portée, il s'ouvre")
		var cle: String = coffre.objets[0]
		var avant: int = inventaire.compter(cle)
		coffre.fenetre.pris.emit({}, cle)
		_verifier(inventaire.compter(cle) == avant + 1 and not coffre.fenetre.est_ouverte() and not coffre.clic_droit(), "une pièce prise, il est vide")
	_nuit.recommencer()
	await _images(3)
	_nuit.perdre("essai du coffre")
	await _images(60 * 8)
	_verifier(_nuit.coffre == null, "la nuit perdue : pas de coffre")
	_nuit.recommencer()


func _au_dessus_du_sol(qui: Node3D) -> float:
	var ici := qui.global_position
	var rayon := PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 0.8, ici + Vector3.DOWN * 12.0, 1)
	rayon.exclude = [_heros.get_rid()]
	var sol := qui.get_world_3d().direct_space_state.intersect_ray(rayon)
	return ici.y - sol["position"].y if not sol.is_empty() else INF


func _tester_le_belier() -> void:
	print("-- Le bélier --")
	_nuit._passer(_nuit.Acte.BELIER)
	_nuit._attente_echelle = 1000.0
	_nuit.heure = 240.0
	_poser(Vector3(-20, 0.05, 30))
	_nuit.porte.poser_des_etais(2)
	var arrivee := -1.0
	while not _nuit.porte.est_tombee() and _nuit.heure < 389.0:
		await _images(5)
		if arrivee < 0.0 and _nuit.belier.frappe():
			arrivee = _nuit.heure - 240.0
	_verifier(arrivee > 28.0 and arrivee < 36.0, "il met %.0f s à monter la chaussée" % arrivee)
	_verifier(_nuit.porte.est_tombee() and _trace("un étai casse") >= 2, "deux étais puis huit planches : la porte tombe à %d:%02d" % [int(_nuit.heure) / 60, int(_nuit.heure) % 60])
	await _images(60 * 20)
	_verifier(_nuit.vivants().size() >= 3, "ils entrent : %d dans la place" % _nuit.vivants().size())
	_nuit.recommencer()
	# Huit pierres, pas une de moins, et huit en haut du tas.
	var belier: Node3D = _nuit.belier
	belier.venir(1000.0)
	for i in 60 * 30:
		await physics_frame
		if belier.frappe():
			break
	var tas: int = _nuit.preparatifs._pierres.size()
	for i in tas - 1:
		belier.ecraser()
	var encore: bool = belier.frappe()
	belier.ecraser()
	_verifier(tas == 8 and encore and not belier.frappe(), "%d pierres en haut ; sept ne suffisent pas, la huitième le brise" % tas)
	_nuit.recommencer()


# Le mur tombe, puis la herse : trop tard, trop tôt, relevée.
func _tester_le_repli() -> void:
	print("-- La mine, la brèche et la herse --")
	_nuit.heure = 392.0
	_nuit._reculer("essai : le troisième acte est fini")
	_poser(Vector3(-12, 9.05, 0.4))
	var avant: int = root.get_node("Joueur").personnage.obtenir_pv()
	await _images(60 * 12)
	_verifier(_nuit.suite.mur_tombe and _nuit.acte == _nuit.Acte.REPLI, "le pan de la mine est tombé")
	_verifier(root.get_node("Joueur").personnage.obtenir_pv() < avant, "qui restait dessus l'a payé")
	root.get_node("Joueur").personnage.restaurer_tout()
	_poser(Vector3(20, 7.05, 66))
	await _images(60 * 14)
	_verifier(_trace("un ennemi passe la brèche") >= 1, "ils entrent par la brèche")
	_nuit.suite.herse.lacher()
	await _images(60 * 25)
	var dehors: int = _nuit.vivants().filter(func(e: Node3D) -> bool: return e.global_position.z < 46.0).size()
	# Une place reste gardée pour sa brute (nuit.gd, place_libre) : moins de monde devant.
	_verifier(dehors >= 1 and _nuit.suite.herse.cible.pv < _nuit.suite.herse.cible.pv_max, "%d ennemis s'arrêtent à la herse et la frappent" % dehors)
	var debut: float = _nuit.heure
	while _nuit.en_cours() and _nuit.heure < debut + 240.0:
		await _images(20)
		root.get_node("Joueur").personnage.restaurer_tout()  # il ne se défend pas, et leur chef le cherche : ici, on juge la porte
	_verifier(_trace("la herse est enfoncée") == 1, "personne ne la défend : elle cède")
	_verifier(not _nuit.en_cours() and _trace("la porte de la grande salle cède") == 1, "puis la salle, %.0f s après la herse baissée : la nuit est perdue (%s)" % [_nuit.heure - debut, ", ".join(_nuit.histoire.slice(-3))])
	_nuit.recommencer()


# --- Les pilotes -----------------------------------------------------------------------

func _poser(ou: Vector3) -> void:
	_pilote.poser(ou)


func _derouler(tient: float, seulement := -1) -> void:
	var delta := 1.0 / 60.0
	_pilote.tient = tient
	_pilote.seulement = seulement
	_pilote.prepare = 3 if seulement < 0 else 0
	var veille := {}
	for i in 60 * 60 * 14:
		await physics_frame
		if not _fin.is_empty():
			return
		_pilote.jouer(delta)
		if i % (60 * 30) == 0:
			veille = {"heure": int(_nuit.heure), "acte": _nuit.acte, "debout": _nuit.vivants().size(), "coups": _nuit.porte.coups,
				"pris": _nuit.postes.map(func(p: Node3D) -> bool: return p.est_pris), "heros": _heros.global_position.round()}
			print("   ", veille)


func _tester_le_pilote() -> void:
	print("-- Le pilote qui tient --")
	_nuit.recommencer()
	_fin.clear()
	_nuit.plus_grand_nombre = 0
	_poser(Vector3(0, 0.05, 24))
	await _derouler(HABILE)
	_verifier(_fin == [true], "il tient jusqu'à l'aube (%d:%02d)" % [int(_nuit.heure) / 60, int(_nuit.heure) % 60])
	_verifier(_nuit.traces.visibles > 500, "la nuit a laissé ses traces : %d flèches, armes et corps" % _nuit.traces.visibles)
	await _images(60 * 25)
	# Le seigneur des morts n'attend pas qu'une place se libère (suite.gd) : lui seul peut faire le sixième.
	_verifier(_nuit.plus_grand_nombre <= (6 if "seigneur" in _nuit.quand_le_plus else 5), "jamais plus de cinq ennemis debout, leur chef à part (%d, %s)" % [_nuit.plus_grand_nombre, _nuit.quand_le_plus])
	_verifier(_trace("préparé :") >= 3, "trois préparatifs dans le temps de l'attente")
	for morceau in ["les premiers feux", "l'assaut commence", "échelle posée", "échelle renversée", "le bélier vient", "le mur a tenu", "le mur tombe", "la herse tombe", "le seigneur des morts entre", "un cor, loin", "la charge brise l'armée", "l'aube"]:
		_verifier(_trace(morceau) > 0, "journal : « %s »" % morceau)
	var vus := _ceux_qui_tiennent_voient_l_aube(NUITS[0])
	for graine: int in NUITS.slice(1):
		await _ouvrir(graine)
		_poser(Vector3(0, 0.05, 24))
		await _derouler(HABILE)
		_verifier(_fin == [true], "nuit %d : il tient aussi" % graine)
		await _images(60 * 25)
		vus += _ceux_qui_tiennent_voient_l_aube(graine)
	_verifier(vus > 0, "en %d nuits, il en reste pour le voir (%d) : sinon la règle n'aurait rien prouvé" % [NUITS.size(), vus])
	await _ouvrir(NUITS[0])


# La règle (defenseur.gd, voir_l_aube) : à l'aube, tous ceux qui ne sont pas à terre reviennent au bord du
# second mur. Rend combien ils sont.
func _ceux_qui_tiennent_voient_l_aube(graine: int) -> int:
	var tiennent: Array = _nuit.defenseurs.filter(func(h: Node3D) -> bool: return h.etat != h.Etat.A_TERRE)
	var au_bord: Array = tiennent.filter(func(h: Node3D) -> bool: return h.etat == h.Etat.DEBOUT and h.global_position.z > 45.0)
	_verifier(au_bord.size() == tiennent.size(), "nuit %d, à l'aube : %d des nôtres à terre, et les %d autres sont tous au bord du second mur (%d)" % [
		graine, _nuit.defenseurs.size() - tiennent.size(), tiennent.size(), au_bord.size()])
	return au_bord.size()


func _tester_le_maladroit() -> void:
	print("-- Le maladroit qui perd --")
	_nuit.recommencer()
	_fin.clear()
	_poser(Vector3(0, 0.05, 24))
	await _derouler(HESITANT, 1)
	_verifier(_fin == [false], "il ne garde que le milieu, sans rien préparer : la nuit est perdue à %d:%02d" % [int(_nuit.heure) / 60, int(_nuit.heure) % 60])
	_verifier(_nuit.heure > 120.0, "mais pas tout de suite : il a eu le temps de jouer")
	await _images(60 * 12)
	_verifier(_nuit.attente() and _nuit.vivants().is_empty(), "la nuit recommence du début")


# Un héros mort ne revient pas dans la nuit : elle est perdue, sans rien prendre à la porte.
func _tester_la_chute_du_heros() -> void:
	_nuit.recommencer()
	_nuit._passer(_nuit.Acte.ECHELLES)
	_nuit._attente_echelle = 1000.0
	_fin.clear()
	await _images(3)
	var salle: Node3D = _nuit.suite.cible_salle
	var avant: int = salle.pv
	var lui: Personnage = root.get_node("Joueur").personnage
	lui.definir_pv(0)
	await _images(3)
	_verifier(_fin == [false] and salle.pv == avant and _trace("la nuit est perdue : le héros est tombé") > 0,
		"le héros tombe : la nuit est perdue, la porte n'y est pour rien")
	lui.restaurer_tout()
	await _images(3)


# Aux échelles, au bélier, dans la cour, ou la porte enfoncée : une seule mort, la quête à refaire,
# aucune partie perdue, la carte rouverte. Sur la vraie carte, sans rien écrire : Sauvegarde.actif est faux.
func _tester_la_vraie_mort() -> void:
	print("-- La vraie mort --")
	await _fermer_le_banc()  # son héros mourrait en même temps, et la perte compterait double
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var pertes := [0]
	var parties_perdues := [0]
	sauvegarde.partie_perdue.connect(func() -> void: parties_perdues[0] += 1)
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: pertes[0] += int("retour au château" in l))
	Catalogue.choisir_reglages("")
	Nuit.sans_perte = false
	var nuit := await _ouvrir_la_carte()
	sauvegarde.actif = false
	var lui: Personnage = root.get_node("Joueur").personnage
	_verifier(not sauvegarde.tout_perdu() and sauvegarde.quete_refaite() and nuit.vraie_mort() and "tu meurs" in nuit.etat_porte.phrase(),
		"la mort y coûte ce qu'elle coûte sur la carte d'essai ; l'écran dit : « %s »" % nuit.etat_porte.phrase().replace("\n", " "))

	print("   /immortel protège")
	lui.immortel = true
	_mettre_a(nuit, nuit.Acte.ECHELLES)
	lui.modifier_pv(-100000000)
	await _images(40)
	_verifier(lui.est_vivant() and nuit.en_cours() and not sauvegarde.quitter_tue, "un coup mortel ne le tue pas, et quitter ne coûte rien")
	nuit.suite.cible_salle.recevoir(100000000, null)
	await _images(60 * 12)
	_verifier(pertes[0] == 0 and lui.est_vivant() and nuit.attente(), "la porte cède : la nuit recommence, la partie est là")
	lui.immortel = false

	print("   Une nuit d'essai ne coûte rien")
	nuit.aller_au_moment(PackedStringArray(["belier"]))
	lui.modifier_pv(-lui.obtenir_pv())
	await _images(60 * 25)
	_verifier(pertes[0] == 0 and lui.est_vivant() and is_instance_valid(nuit) and nuit.attente(), "il se relève, la nuit repart du début")
	_verifier(not nuit.vraie_mort() and "ne risque rien" in nuit.ce_qu_on_joue(), "et c'est toujours un essai, jusqu'à ce que la carte soit rouverte")
	current_scene.queue_free()
	await _images(5)
	nuit = await _ouvrir_la_carte()
	_verifier(nuit.vraie_mort() and get_nodes_in_group("mort_gratuite").is_empty(), "la carte rouverte : la vraie nuit")

	var attendues := 0
	for ou: String in ["aux échelles", "au bélier", "dans la cour", "la porte enfoncée"]:
		print("   Mort : %s" % ou)
		attendues += 1
		_mettre_a(nuit, {"aux échelles": nuit.Acte.ECHELLES, "au bélier": nuit.Acte.BELIER}.get(ou, nuit.Acte.REPLI))
		await _images(40)
		_verifier(sauvegarde.quitter_tue, "pendant l'assaut, quitter compte comme une mort")
		if ou == "la porte enfoncée":
			nuit.suite.cible_salle.recevoir(100000000, null)
		else:
			lui.modifier_pv(-lui.obtenir_pv())
		await _images(5)
		_verifier(pertes[0] == attendues and not lui.est_vivant() and nuit.acte == nuit.Acte.PERDU, "il meurt, et sa quête est à refaire, une seule fois")
		for i in 60 * 40:
			await physics_frame
			if not is_instance_valid(nuit):
				break
		await _images(120)
		_verifier(not is_instance_valid(nuit) and pertes[0] == attendues and current_scene.nuit.attente(), "la carte se rouvre, il s'est relevé une seule fois")
		nuit = current_scene.nuit
		sauvegarde.actif = false
	_verifier(parties_perdues[0] == 0, "en quatre morts, aucune partie perdue")


func _mettre_a(nuit: Node3D, acte: int) -> void:
	nuit._passer(acte)
	nuit._attente_echelle = 100000.0
	nuit._belier_dans = 100000.0


func _fermer_le_banc() -> void:
	if _banc != null:
		_banc.queue_free()
		_banc = null
		await process_frame


func _ouvrir_la_carte() -> Node3D:
	change_scene_to_file(Cartes.CARTES["grand_siege"]["scene"])
	var avant := current_scene
	for i in 60 * 60:
		await physics_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	await _images(120)
	return current_scene.nuit


# --- La vraie carte --------------------------------------------------------------------

# Tout le reste se joue sur le banc. Ici, la scène du menu, avec tous les systèmes de la carte d'essai.
func _tester_la_vraie_carte() -> void:
	print("-- La vraie carte --")
	await _fermer_le_banc()
	root.get_node("Joueur").reinitialiser()  # une partie neuve : le héros des essais d'avant a déjà le niveau
	Catalogue.choisir_reglages("")
	var choix: Dictionary = Cartes.CARTES.get("grand_siege", {})
	_verifier(not choix.is_empty(), "elle est dans le menu")
	if choix.is_empty():
		return
	change_scene_to_file(choix["scene"])
	for i in 60 * 60:
		await physics_frame
		if current_scene != null and current_scene.scene_file_path == choix["scene"]:
			break
	await _images(120)
	var nuit: Node3D = current_scene.get("nuit") if current_scene != null else null
	_verifier(nuit != null and nuit.attente(), "la nuit commence par l'attente")
	if nuit == null:
		return
	var heros: CharacterBody3D = current_scene.get_node("Player")
	_verifier(heros.is_on_floor() and absf(heros.global_position.y) < 1.0, "le héros est debout dans la cour basse (%s)" % heros.global_position.round())
	var joueur: Node = root.get_node("Joueur")
	_verifier(joueur.personnage.obtenir_niveau() == int(nuit.reglages["heros"]["niveau"]) and joueur.personnage.equipement.obtenir("torse") != ""
		and joueur.inventaire.possede("potion_vie"), "une partie neuve reçoit de quoi se battre : niveau %d, %d pièces, %d potions" % [
		joueur.personnage.obtenir_niveau(), joueur.personnage.equipement.vers_dictionnaire().size(), joueur.inventaire.compter("potion_vie")])
	_verifier(get_nodes_in_group("pnj_amicaux").is_empty() and get_nodes_in_group("vagues").is_empty(), "rien de l'autre carte n'est venu avec")
	var avant: float = nuit.heure
	await _images(60)
	_verifier(nuit.heure > avant, "l'heure avance toute seule")


# La nuit reste chez elle : la carte de jeu et Jeanzantest s'ouvrent après elle comme sans elle.
func _tester_les_autres_cartes() -> void:
	for nom: String in ["jeu", "jeanzantest"]:
		var carte: Dictionary = Cartes.CARTES[nom]
		_verifier(not "grand_siege" in carte["reglages"], "%s : ses réglages ne viennent pas d'ici" % carte["nom"])
		change_scene_to_file(carte["scene"])
		for i in 60 * 60:
			await physics_frame
			if current_scene != null and current_scene.scene_file_path == carte["scene"]:
				break
		await _images(60)
		_verifier(current_scene.scene_file_path == carte["scene"] and Monde.ouvert == "" and current_scene.get("nuit") == null \
			and current_scene.find_children("*", "", true, false).all(func(n: Node) -> bool:
				return n.get_script() == null or not "grand_siege" in (n.get_script() as Script).resource_path),
			"%s : ouverte après la nuit, sans rien d'elle" % carte["nom"])
