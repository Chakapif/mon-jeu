extends SceneTree
## =============================================================================
## test_talos_chasse.gd — Talos chasse le héros dans les couloirs (le nouveau combat, en chantier)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_talos_chasse.gd
## Après « -- » : choix, eveil, rochers, abri, genoux, marche. « -- marche 120 » : deux minutes
## de marche au lieu de dix ; « sans_garde » en plus : le témoin, où les murs ne lui gardent
## pas sa route (il erre, deux vérifications tombent). Sans rien : tout, avec dix minutes de marche, murs mobiles compris
## (trois à cinq minutes de calcul).

const Commandes := preload("res://scripts/commandes_terminal.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Chasse := preload("res://scripts/mondes/talos/chasse.gd")

var _echecs := 0
var _heros: CharacterBody3D
var _lieu: Node3D
var _murs: Node3D
var _talos: Chasse
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Talos, la chasse ===")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var recus := OS.get_cmdline_user_args()
	var parties := ["choix", "eveil", "rochers", "abri", "genoux", "marche"]
	var veut := func(partie: String) -> bool:
		return partie in recus or not parties.any(func(p: String) -> bool: return p in recus)
	change_scene_to_file("res://scenes/essai.tscn")
	while current_scene == null or current_scene.scene_file_path != "res://scenes/essai.tscn":
		await process_frame
	await _pas(10)
	_heros = current_scene.get_node("Player")
	var passage := PassageMonde.de(_heros)
	Commandes.executer("/monde labyrinthe")
	await _attendre(func() -> bool: return passage.ailleurs() and not passage._en_route, 40.0)
	_lieu = passage.monde
	if _lieu == null or _lieu.combat == null:
		_verifier(false, "/monde labyrinthe mène au labyrinthe, et Talos y est")
		quit(1)
		return
	_murs = _lieu.murs
	await _choix(veut.call("choix"))
	if veut.call("eveil"):
		await _eveil()
	if veut.call("rochers"):
		await _rochers()
	if veut.call("abri"):
		await _abri()
	if veut.call("genoux"):
		await _genoux()
	if veut.call("marche"):
		var nombres := Array(recus).filter(func(a: String) -> bool: return a.is_valid_float())
		await _marche(float(nombres[0]) if not nombres.is_empty() else 600.0, "sans_garde" in recus)
	_personnage().immortel = false
	Commandes.executer("/monde")
	_verifier(await _attendre(func() -> bool: return not passage.ailleurs() and not passage._en_route, 15.0), "/monde ramène sur la carte")
	print("RÉSULTAT : %s" % ("SUCCÈS" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _pas(combien: int) -> void:
	for i in combien:
		await physics_frame


func _attendre(condition: Callable, secondes: float) -> bool:
	for i in int(secondes * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


func _placer(ou: Vector2) -> void:
	_heros.global_position = _lieu.to_global(Vector3(ou.x, _lieu.hauteur(ou.x, ou.y) + 0.1, ou.y))
	_heros.velocity = Vector3.ZERO
	_heros.reset_physics_interpolation()


func _case_heros() -> int:
	var p := _plan_heros()
	return _murs.case_de(p.x, p.y)


func _plan_heros() -> Vector2:
	var p := _lieu.to_local(_heros.global_position)
	return Vector2(p.x, p.z)


func _journal(texte: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return texte in l)


# Les murs ne bougent plus, le temps d'un essai court.
func _figer_les_murs() -> void:
	_lieu.rythme_des_murs = 9999.0
	_lieu._avant = 9999.0


# À neuf et en marche, le héros à l'abri des coups mortels.
func _recommencer(heros: Vector2) -> void:
	_personnage().immortel = true
	_personnage().restaurer_tout()
	_placer(heros)
	_talos.recommencer()
	_talos._avant_coup = 99.0
	_figer_les_murs()
	_lignes.clear()
	await _pas(3)


# --- L'ancien combat reste celui du jeu ---------------------------------------------------

func _choix(dire: bool) -> void:
	if dire:
		print("-- Le choix du combat")
		_verifier(str(_lieu.combat.get_script().resource_path).ends_with("talos/talos.gd"),
			"sans rien changer, c'est l'ancien combat du parvis qui attend : le nouveau est en chantier")
		_verifier(Commandes.existe("talos"), "la commande /talos existe dans le labyrinthe")
	var reponse: Variant = Commandes.executer("/talos chasse")
	_talos = _lieu.combat as Chasse
	if dire:
		_verifier(_talos != null and _talos.etat == Chasse.Etat.ATTEND, "/talos chasse pose le nouveau combat, Talos au repos (%s)" % str(reponse))
		_verifier(_journal("le combat de Talos : chasse"), "au journal : le combat choisi")
		_verifier(_lieu.retour_permis(), "le portail du retour est ouvert tant qu'il dort")
	if _talos == null:
		_verifier(false, "le nouveau combat est posé")
		quit(1)


# --- L'éveil : le fil se rompt ---------------------------------------------------------------

func _eveil() -> void:
	print("-- L'éveil")
	_personnage().immortel = true
	_verifier(not _lieu.fil_rompu, "avant lui, le fil tient")
	_placer(Vector2(0.0, -66.0))
	_verifier(await _attendre(func() -> bool: return _talos.etat == Chasse.Etat.MARCHE, 8.0), "le héros sur le parvis : il s'éveille et se met en marche")
	_verifier(_lieu.fil_rompu and not _lieu.fil.noue(), "le fil est rompu")
	_verifier(_journal("[labyrinthe] le fil se rompt"), "au journal : le fil se rompt")
	var gelees: Dictionary = _lieu._cases_du_fil()
	var route: Array[int] = _talos.route_gardee()
	var attendues := {}
	for c in route:
		attendues[c] = true
	var des_pieges: Dictionary = _talos.pieges.cases_gelees() if _talos.get("pieges") != null else {}
	attendues.merge(des_pieges)
	_verifier(gelees.size() == attendues.size() and attendues.keys().all(func(c: int) -> bool: return gelees.has(c)),
		"le fil ne gèle plus rien : les murs bougent partout, sauf sur la route de Talos vers le héros (%d case(s)) et dans les couloirs des pièges neufs (%d)" % [route.size(), des_pieges.size()])
	_verifier(is_equal_approx(_lieu.rythme_des_murs, float(_talos.chasse["murs_toutes_les_s"])), "les murs mugissent plus souvent : toutes les %.0f s" % _lieu.rythme_des_murs)
	_verifier(not _lieu.retour_permis(), "le portail du retour s'éteint pendant le combat")
	_verifier(_talos.corps_a_menager().size() == 1, "les murs le ménagent : il est parmi les corps à ne pas enfermer")
	_verifier(not _talos.vulnerable() and is_equal_approx(_talos.cible.facteur, 0.1), "debout, il encaisse presque tout : un coup vaut %.0f %%" % (_talos.cible.facteur * 100.0))
	var clous: Array = _talos.corps.get("_clous") if _talos.corps.get("_clous") != null else []
	_verifier(clous.all(func(c: Node3D) -> bool: return not c.visible), "plus de clou au talon")


# --- Le rocher, que les murs arrêtent ----------------------------------------------------------

func _rochers() -> void:
	print("-- Le rocher")
	var fini := [null]
	var sur_fin := func(n: String, touche: bool, _p: bool) -> void:
		if n == "rocher":
			fini[0] = touche
	_talos.attaque_finie.connect(sur_fin)
	# À découvert sur le parvis, loin de lui : il le voit, le bloc arrive.
	await _recommencer(_talos.ici() + Vector2(0.0, 19.0))
	await _pas(30)
	_verifier(_talos._voit, "à découvert sur le parvis, il voit le héros")
	_talos._avant_coup = 0.0
	_verifier(await _attendre(func() -> bool: return fini[0] != null, 12.0) and fini[0] == true, "le héros qui reste à découvert reçoit le rocher (%s)" % str(fini[0]))
	# Le héros passe derrière le mur de l'enclos pendant qu'il arme son bras : le mur prend le bloc.
	fini[0] = null
	await _recommencer(_talos.ici() + Vector2(0.0, 19.0))
	_talos._lancer("rocher")
	await _pas(20)
	_placer(_murs.milieu(_murs.case_en(7, 0)))
	_verifier(await _attendre(func() -> bool: return fini[0] != null, 12.0) and fini[0] == false, "passé derrière un mur, le héros n'est pas touché (%s)" % str(fini[0]))
	_verifier(_journal("le rocher se brise sur un mur") and int(_talos.compte.get("rocher arrêté", 0)) == 1, "au journal : le rocher se brise sur un mur")
	await _pas(100)
	_verifier(not _talos._voit, "derrière le mur, il ne le voit plus : il ne lance plus rien")
	_talos.attaque_finie.disconnect(sur_fin)


# --- Derrière un mur, ses coups ne passent pas --------------------------------------------------

func _abri() -> void:
	print("-- À l'abri d'un mur")
	# Deux cases voisines de couloir, un mur debout entre elles.
	var mur: RefCounted = null
	for p: RefCounted in _murs.passages:
		if not p.ouvert and p.haut == 1.0 and _murs.salle(p.a) == "" and _murs.salle(p.b) == "":
			mur = p
			break
	_verifier(mur != null, "un mur debout entre deux cases de couloir")
	if mur == null:
		return
	var resultats := []
	for abrite: bool in [true, false]:
		var fini := [null]
		var sur_fin := func(n: String, touche: bool, _p: bool) -> void:
			if n == "balayage":
				fini[0] = touche
		_talos.attaque_finie.connect(sur_fin)
		var chez_lui: Vector2 = _murs.milieu(mur.a)
		var de_l_autre_cote: Vector2 = mur.ou + (_murs.milieu(mur.b) - mur.ou).normalized() * 2.2
		await _recommencer(de_l_autre_cote if abrite else chez_lui + (mur.ou - chez_lui).normalized() * 2.0)
		_talos.poser_en(chez_lui, (mur.ou - chez_lui).angle())
		_talos._avant_coup = 99.0
		await _pas(2)
		_talos._lancer("balayage")
		await _attendre(func() -> bool: return fini[0] != null, 10.0)
		_talos.attaque_finie.disconnect(sur_fin)
		resultats.append(fini[0])
	_verifier(resultats[0] == false and resultats[1] == true,
		"le balayage ne passe pas un mur debout : derrière, rien (%s) ; du même côté, touché (%s)" % [str(resultats[0]), str(resultats[1])])


# --- À genoux : le moment de frapper ----------------------------------------------------------

func _genoux() -> void:
	print("-- À genoux")
	await _recommencer(_talos.ici() + Vector2(0.0, 6.0))
	var pv: Callable = func() -> int: return _talos.cible.personnage.obtenir_pv()
	var avant: int = pv.call()
	_talos.cible.subir_degats(1000)
	var debout: int = avant - pv.call()
	_verifier(_talos.mettre_a_genoux("un essai"), "un piège le met à genoux")
	await _pas(5)
	_verifier(_talos.etat == Chasse.Etat.GENOU and _talos.vulnerable() and _talos.signe.allume, "il est à genoux, le signe blanc « frappe maintenant » allumé")
	avant = pv.call()
	_talos.cible.subir_degats(1000)
	var a_genoux: int = avant - pv.call()
	_verifier(debout > 0 and a_genoux >= debout * 9, "debout un coup de 1000 en vaut %d, à genoux %d : dix fois plus" % [debout, a_genoux])
	_verifier(not _talos.mettre_a_genoux("un autre"), "déjà à genoux, un second piège ne compte pas")
	var duree := float(_talos.chasse["genoux_s"])
	await _pas(int((duree - 1.0) * 60.0))
	_verifier(_talos.etat == Chasse.Etat.GENOU, "il y reste %.0f s" % duree)
	_verifier(await _attendre(func() -> bool: return _talos.etat == Chasse.Etat.MARCHE, 2.0) and not _talos.signe.allume, "puis il se relève, le signe éteint")
	_verifier(_talos.releves == 1 and is_equal_approx(_talos._allure(), 1.0), "relevé une fois ; rien ne change (colère éteinte, allure %.2f)" % _talos._allure())
	_verifier(_journal("un essai : il tombe à genoux") and _journal("[talos] il se relève (1)"), "au journal : il tombe à genoux, il se relève")
	_verifier(pv.call() > 0 and _talos.est_vivant(), "il meurt quand sa vie est vide, pas avant")
	_talos.cible.subir_degats(100000000)
	await _pas(3)
	_verifier(not _talos.est_vivant() and _journal("[talos] vaincu") and _lieu.retour_permis() and _lieu.rythme_des_murs == 0.0,
		"sa vie vide, il meurt debout comme à genoux : le retour s'ouvre, les murs reprennent leur rythme")


# --- Dix minutes de marche, murs mobiles compris -------------------------------------------------

# Le temps qu'on lui laisse pour rejoindre un héros qui ne bouge plus.
const DELAI := 240.0


# Le héros saute d'un bout à l'autre du labyrinthe et attend ; Talos le rejoint à pied, par les passages.
func _marche(secondes: float, sans_garde := false) -> void:
	print("-- La marche : %.0f s, les murs bougent" % secondes)
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 20270101
	await _recommencer(Vector2(0.0, -66.0))
	_talos._avant_coup = 1.0
	_lieu.rythme_des_murs = float(_talos.chasse["murs_toutes_les_s"])
	if sans_garde:
		# Le témoin : sans la route gardée, les deux dernières vérifications de la marche tombent.
		_talos.chasse["route_gardee"] = false
		print("  TÉMOIN : les murs ne gardent pas sa route")
	_lieu._avant = 2.0
	var mouvements := [0]
	var compter := func(_n: int) -> void: mouvements[0] += 1
	_murs.bouge.connect(compter)
	var bassin: String = _murs._fermee
	var temps := 0.0
	var etape := 0.0
	var etapes := 0
	var rejoints := 0
	var rejoint := false
	var manques := 0
	var cases_au_depart := 0
	var delais: Array[float] = []
	var plus_courte := 0
	var allongee := 0
	var a_travers := 0
	var dans_un_mur := 0
	var pied_au_dela := 0
	var sans_route := 0.0
	var pire_sans_route := 0.0
	var chemin := 0.0
	var avant: Vector2 = _talos.ici()
	var avant_case: int = _murs.case_de(avant.x, avant.y)
	while temps < secondes and _talos.est_vivant():
		await physics_frame
		temps += 1.0 / 60.0
		etape -= 1.0 / 60.0
		var ici: Vector2 = _talos.ici()
		var case: int = _murs.case_de(ici.x, ici.y)
		chemin += ici.distance_to(avant)
		# Jamais à travers un mur : d'une case à l'autre, seulement par un passage qu'on franchit.
		if case != avant_case and case >= 0 and avant_case >= 0 and not _murs.libre_entre(avant, ici):
			a_travers += 1
			print("    à %.1f s : passé de la case %d à la case %d sans passage, en %s" % [temps, avant_case, case, ici])
		# Jamais dans un mur ni dans un pilier : un demi-mètre de marge au moins. La porte de la
		# mer n'est pas un passage des murs : sous elle, il est dans l'axe.
		var sous_la_porte: bool = case == _talos._porte_de_la_mer() and ici.y < _murs.milieu(case).y and absf(ici.x) < 1.0
		if case >= 0 and not sous_la_porte and _murs.serrer(ici, 0.5).distance_to(ici) > 0.05:
			dans_un_mur += 1
			if dans_un_mur <= 5:
				print("    à %.1f s : son milieu en %s, case %d (milieu %s), trop près d'un mur ; %s %s" % [temps, ici, case, _murs.milieu(case), Chasse.Etat.keys()[_talos.etat], _talos.attaque])
		# Le héros ne tombe pas : le combat ne doit pas recommencer pendant la marche.
		if int(temps * 60.0) % 30 == 0:
			_personnage().restaurer_tout()
		for pied: Vector2 in _talos._pieds:
			if _murs.case_de(pied.x, pied.y) >= 0 and case >= 0 and not _talos._libre(ici, pied):
				pied_au_dela += 1
				if pied_au_dela <= 5:
					print("    à %.1f s : un pied en %s, lui en %s, un mur entre eux ; %s %s" % [temps, pied, ici, Chasse.Etat.keys()[_talos.etat], _talos.attaque])
		sans_route = 0.0 if _talos.a_une_route else sans_route + 1.0 / 60.0
		pire_sans_route = maxf(pire_sans_route, sans_route)
		# Les murs lui gardent sa route : tant que le héros ne bouge pas, elle ne rallonge jamais.
		var lui := _case_heros()
		if case >= 0 and lui >= 0 and etapes > 0:
			var longue: int = _murs.trajet(case, lui).size()
			if longue > 0 and plus_courte > 0 and longue > plus_courte + 1:
				allongee += 1
				if allongee <= 5:
					print("    à %.1f s : sa route passe de %d à %d cases, le héros n'a pas bougé" % [temps, plus_courte, longue])
			if longue > 0:
				plus_courte = longue if plus_courte == 0 else mini(plus_courte, longue)
		# Le héros ne bouge plus jusqu'à ce que Talos l'ait rejoint ; on compte le temps qu'il met.
		if not rejoint and etapes > 0 and ici.distance_to(_plan_heros()) < 9.0:
			rejoint = true
			rejoints += 1
			delais.append(DELAI - etape)
			print("    étape %d : rejoint en %.0f s (%d cases de route au départ)" % [etapes, DELAI - etape, cases_au_depart])
			etape = hasard.randf_range(3.0, 8.0)
		avant = ici
		avant_case = case
		if etape <= 0.0:
			if not rejoint and etapes > 0:
				manques += 1
				print("    étape %d : PAS rejoint en %.0f s (%d cases de route au départ, %d à la fin) ; lui en %s, le héros en %s" % [
					etapes, DELAI, cases_au_depart, _murs.trajet(case, _case_heros(), true).size(), ici, _plan_heros()])
			etapes += 1
			rejoint = false
			etape = DELAI
			# Une case au hasard, loin de lui ; une fois sur six, le parvis. Ni la tour, ni le bassin qui se ferme.
			var ou := Vector2(hasard.randf_range(-12.0, 12.0), hasard.randf_range(-98.0, -70.0))
			if hasard.randf() > 0.17:
				for essai in 40:
					var c := hasard.randi_range(0, _murs.large * _murs.long - 1)
					if c != _murs._pleine and _murs.salle(c) != bassin and _murs.milieu(c).distance_to(ici) > 30.0:
						ou = _murs.milieu(c) + Vector2(hasard.randf_range(-1.5, 1.5), hasard.randf_range(-1.5, 1.5))
						break
			_placer(ou)
			plus_courte = 0
			cases_au_depart = _murs.trajet(case, _murs.case_de(ou.x, ou.y), true).size() if case >= 0 and _murs.case_de(ou.x, ou.y) >= 0 else 0
	_murs.bouge.disconnect(compter)
	var pas_faits := int(_talos.compte.get("pas", 0))
	print("  %.0f s : %d pas, %.0f m, %d mouvements de murs, il a rejoint le héros %d fois, manqué %d ; au plus %.1f s sur place, %.1f s sans route" % [
		temps, pas_faits, chemin, mouvements[0], rejoints, manques, _talos.plus_long_arret_s, pire_sans_route])
	print("  ce qu'il a fait : %s" % str(_talos.compte))
	_verifier(temps >= secondes - 0.1 and not _journal("le combat recommence"), "il marche %.0f s d'une traite, sans que le combat recommence" % secondes)
	_verifier(a_travers == 0, "il ne passe jamais d'une case à l'autre à travers un mur (%d fois)" % a_travers)
	_verifier(dans_un_mur == 0, "son milieu n'est jamais dans un mur ni dans un pilier (%d images)" % dans_un_mur)
	_verifier(pied_au_dela == 0, "aucun de ses pieds ne se pose de l'autre côté d'un mur debout (%d images)" % pied_au_dela)
	_verifier(_talos.plus_long_arret_s < 8.0, "il ne se coince jamais : au plus %.1f s sur place loin du héros (un mur met %.1f s à rentrer)" % [_talos.plus_long_arret_s, float(_lieu._donnees["murs"]["bouge_s"])])
	_verifier(pire_sans_route < 8.0, "il a toujours une route vers le héros : au plus %.1f s sans (le temps d'un mur)" % pire_sans_route)
	_verifier(mouvements[0] >= int(secondes / 20.0), "les murs ont bougé pendant sa marche : %d fois" % mouvements[0])
	_verifier(chemin > secondes * 1.5 and pas_faits > int(secondes / 2.0), "il marche vraiment : %.0f m en %d pas" % [chemin, pas_faits])
	_verifier(allongee == 0, "les murs lui gardent sa route : tant que le héros ne bouge pas, elle ne rallonge jamais (%d images)" % allongee)
	delais.sort()
	_verifier(manques == 0 and (rejoints >= 3 or secondes < 300.0), "où que soit le héros, il le rejoint à pied en moins de %.0f s : %d fois, en %s s (le plus long)" % [DELAI, rejoints, "%.0f" % delais[-1] if not delais.is_empty() else "-"])
	_verifier(_journal("[talos] ses pas s'entendent"), "au journal : ses pas s'entendent quand il approche")
	_verifier(_journal("le linteau tombe en poussière") and not _lieu.decor.linteau_debout(), "au journal : il arrache le linteau de la porte de la mer en entrant")
