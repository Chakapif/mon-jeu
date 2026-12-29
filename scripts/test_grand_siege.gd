extends SceneTree
## =============================================================================
## test_grand_siege.gd — Le grand siège, un pilote le tient, un autre le perd
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_grand_siege.gd
## Sur le banc (scripts/grand_siege/banc.gd), nuit toujours pareille. Les pilotes se déplacent à
## la vitesse du héros par les vrais chemins, travaillent par les vrais clics, et frappent comme
## un héros à la hauteur des ennemis. Code 1 si échec.
## « -- pilote » : seulement le pilote. « -- maladroit » : seulement l'autre.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const VITESSE := 10.0
## Ce qu'un ennemi tient de secondes face à ce pilote : celui qui sait jouer, celui qui hésite.
const HABILE := 3.2
const HESITANT := 9.0

var _echecs := 0
var _banc: Node3D
var _nuit: Node3D
var _heros: CharacterBody3D
var _lignes: Array[String] = []
var _chemin := PackedVector3Array()
var _chemin_vers := Vector3.INF
var _coups := {}
var _fin := []


func _initialize() -> void:
	_tout.call_deferred()


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	var seul := OS.get_cmdline_user_args()
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	await _ouvrir(7)
	if seul.is_empty():
		_tester_le_lieu()
		await _tester_les_chemins()
		await _tester_une_echelle()
		await _tester_le_belier()
		await _tester_le_repli()
	if seul.is_empty() or "pilote" in seul:
		await _tester_le_pilote()
	if seul.is_empty() or "maladroit" in seul:
		await _tester_le_maladroit()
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
	_banc.nuit_prete.connect(func(nuit: Node3D) -> void: nuit.reglages["graine"] = graine)
	root.add_child(_banc)
	_nuit = _banc.nuit
	_heros = _banc.heros
	_coups.clear()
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
	var retour: Node3D = _banc.get_node("SpawnPoint")
	_verifier(retour.global_position.y > 6.5 and retour.global_position.z > 50.0, "tombé, le héros revient désormais dans la cour haute")
	root.get_node("Joueur").personnage.restaurer_tout()
	_poser(Vector3(20, 7.05, 66))
	await _images(60 * 14)
	_verifier(_trace("un ennemi passe la brèche") >= 1, "ils entrent par la brèche")
	_nuit.suite._bouger_la_herse(true)
	await _images(60 * 25)
	var dehors: int = _nuit.vivants().filter(func(e: Node3D) -> bool: return e.global_position.z < 46.0).size()
	_verifier(dehors >= 3 and _nuit.suite.cible_herse.pv < _nuit.suite.cible_herse.pv_max, "%d ennemis s'arrêtent à la herse et la frappent" % dehors)
	var debut: float = _nuit.heure
	while _nuit.en_cours() and _nuit.heure < debut + 240.0:
		await _images(20)
	_verifier(_trace("la herse est enfoncée") == 1, "personne ne la défend : elle cède")
	_verifier(not _nuit.en_cours() and _trace("la porte de la grande salle cède") == 1, "puis la salle, %.0f s après la herse baissée : la nuit est perdue" % (_nuit.heure - debut))
	_nuit.recommencer()
	_verifier(retour.global_position.y < 1.0, "une nuit neuve : il revient de nouveau dans la cour basse")


# --- Les pilotes -----------------------------------------------------------------------

func _poser(ou: Vector3) -> void:
	_heros.global_position = ou
	_heros.velocity = Vector3.ZERO
	_chemin.clear()
	_chemin_vers = Vector3.INF


# Un pas vers ce point, à la vitesse du héros. Vrai s'il y est.
func _aller(ou: Vector3, delta: float, pres := 0.7) -> bool:
	if _heros.global_position.distance_to(ou) <= pres:
		return true
	if _chemin.is_empty() or _chemin_vers.distance_to(ou) > 0.8:
		_chemin = Navigation.pour(_nuit).chemin(_heros.global_position, ou)
		_chemin_vers = ou
	var reste := VITESSE * delta
	while reste > 0.0 and not _chemin.is_empty():
		var vers := _chemin[0] - _heros.global_position
		if vers.length() <= reste:
			reste -= vers.length()
			_heros.global_position = _chemin[0]
			_chemin.remove_at(0)
		else:
			_heros.global_position += vers.normalized() * reste
			reste = 0.0
	return _chemin.is_empty()


# Il frappe celui qui est à portée : chacun tient tant de secondes.
func _se_battre(tient: float, delta: float) -> bool:
	for ennemi: CharacterBody3D in _nuit.vivants():
		if ennemi.is_physics_processing() and ennemi.global_position.distance_to(_heros.global_position) < 3.2:
			var gros := 3.0 if ennemi == _nuit.belier.brute else (9.0 if ennemi == _nuit.suite.seigneur else 1.0)
			_coups[ennemi] = _coups.get(ennemi, 0.0) + delta
			if _coups[ennemi] >= tient * gros:
				ennemi.subir_degats(100000000)
			return true
	return false


func _cliquer(objet: Node, delta: float, pres := 1.2) -> void:
	if _nuit.effort.occupe():
		return
	for zone in objet.find_children("ZoneACliquer", "", true, false):
		if zone.texte.call() != "":
			var ou: Vector3 = Navigation.pour(_nuit).au_plus_pres(zone.global_position)
			if _aller(ou, delta, pres):
				zone.clic_droit()
			return


## Celui qui sait : prépare trois choses, va au danger le plus pressant, revient toujours.
func _jouer(delta: float, tient: float, seulement := -1) -> void:
	root.get_node("Joueur").personnage.restaurer_tout()
	if _nuit.effort.occupe():
		return
	if _nuit.attente():
		if seulement >= 0:
			return
		for nom: String in ["pierres", "etayer", "signal"]:
			if not _nuit.preparatifs.fait(nom):
				_cliquer_pour(nom, delta)
				return
		_aller(Vector3(4.0, 9.05, 0.8), delta)
		return
	if _se_battre(tient, delta):
		return
	if _nuit.acte >= _nuit.Acte.MINE:
		_se_replier(delta)
		return
	# Un ennemi quelque part dans la place : le plus près d'abord.
	var but: Node3D = null
	for ennemi: Node3D in _nuit.vivants():
		if ennemi.is_physics_processing() and ennemi != _nuit.belier.brute and (seulement < 0 or ennemi.global_position.distance_to(_nuit.postes[seulement].global_position) < 8.0):
			if but == null or ennemi.global_position.distance_to(_heros.global_position) < but.global_position.distance_to(_heros.global_position):
				but = ennemi
	if but != null:
		_aller(but.global_position, delta, 2.0)
		return
	if seulement >= 0:
		_garder(_nuit.postes[seulement], delta)
		return
	if _nuit.belier.frappe() and _nuit.preparatifs.pierres() > 0:
		_cliquer(_nuit.preparatifs, delta)
		return
	for poste: Node3D in _nuit.postes:
		if poste.echelle == poste.Echelle.POSEE:
			_garder(poste, delta)
			return
	for poste: Node3D in _nuit.postes:
		if poste.est_pris:
			_cliquer(poste.get_node("Brasero"), delta)
			return
	if _nuit.belier.frappe() and _nuit.porte.etais < 2:
		_cliquer(_nuit.porte, delta)
		return
	for poste: Node3D in _nuit.postes:
		if poste.echelle != poste.Echelle.ABSENTE:
			_garder(poste, delta)
			return


# Après le mur : dans la cour haute, la herse lâchée dès la chute, puis au plus près d'abord.
func _se_replier(delta: float) -> void:
	var but: Node3D = null
	for ennemi: Node3D in _nuit.vivants():
		if ennemi.is_physics_processing() and ennemi.global_position.z > 47.0:
			if but == null or ennemi.global_position.distance_to(_heros.global_position) < but.global_position.distance_to(_heros.global_position):
				but = ennemi
	if but != null:
		_aller(but.global_position, delta, 2.0)
	elif _nuit.suite.mur_tombe and _nuit.suite._peut_couper():
		_cliquer(_nuit.suite, delta, 2.0)
	else:
		_aller(Vector3(-6.0, 7.05, 60.0), delta)


func _garder(poste: Node3D, delta: float) -> void:
	if _aller(poste.global_position + Vector3(0, 0.05, 0.2), delta) and poste.renversable():
		_cliquer(poste, delta, 3.0)


func _cliquer_pour(nom: String, delta: float) -> void:
	var p: Array = _nuit.reglages["preparatifs"][nom]["ou"]
	var ou := Vector3(p[0], p[1], p[2])
	for zone in _nuit.preparatifs.find_children("ZoneACliquer", "", true, false):
		if zone.global_position.distance_to(ou) < 0.3 and zone.texte.call() != "":
			if _aller(Navigation.pour(_nuit).au_plus_pres(ou), delta, 1.6):
				zone.clic_droit()
			return


func _derouler(tient: float, seulement := -1) -> void:
	var delta := 1.0 / 60.0
	var veille := {}
	for i in 60 * 60 * 14:
		await physics_frame
		if not _fin.is_empty():
			return
		_jouer(delta, tient, seulement)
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
	_verifier(_nuit.plus_grand_nombre <= 5, "jamais plus de cinq ennemis debout (%d)" % _nuit.plus_grand_nombre)
	_verifier(_trace("préparé :") >= 3, "trois préparatifs dans le temps de l'attente")
	for morceau in ["les premiers feux", "l'assaut commence", "échelle posée", "échelle renversée", "le bélier vient", "le mur a tenu", "le mur tombe", "la herse tombe", "le seigneur des morts entre", "des feux s'allument sur les crêtes", "l'aube"]:
		_verifier(_trace(morceau) > 0, "journal : « %s »" % morceau)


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
