extends SceneTree
## Tests headless du Sorcier dans le Néant (ombre, vide, néant).
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_sorcier.gd
## Le combat final n'est pas lancé : une dalle, des punitions, un Sorcier. Chaque
## attaque est demandée à la main, sauf dans « Le rythme », où il joue seul.

const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Cartes := preload("res://scripts/cartes.gd")
const DalleNeant := preload("res://scripts/boss_final/ossature/dalle_neant.gd")
const Fantomes := preload("res://scripts/boss_final/ossature/fantomes.gd")
const Dalle := preload("res://scripts/gestes/dalle.gd")
const DalleEnMorceaux := preload("res://scripts/gestes/dalle_en_morceaux.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const SORCIER := "res://scenes/boss_final/sorcier/sorcier.tscn"
const HAUT := Vector3(0.0, 900.0, 0.0)
const JAMAIS := 100000.0
# La règle commune de la carte d'essai. Elle ne doit pas s'ajouter au prix d'une bascule.
## Partagé en six morceaux de moins de cinq minutes, chacun lancé à part et en parallèle ; à eux tous, les 385
## vérifications que le test entier (1228 s d'affilée le 30/12). « -- tout » : toutes les parties d'affilée, comme avant.
##   test_boss_final_sorcier.gd            le terrain jusqu'aux effets (220 s)
##   test_boss_final_sorcier_bascule.gd    ton ombre jusqu'aux issues (240 s)
##   test_boss_final_sorcier_fuite.gd      la dernière fuite, le sceau, la coupure, la vue, la suite (200 s)
##   test_boss_final_sorcier_regard.gd     le regard, l'ouverture, les fantômes qui attendent (205 s)
##   test_boss_final_sorcier_fantomes.gd   les fantômes, le rythme des duels 4 à 6 (250 s)
##   test_boss_final_sorcier_rythme.gd     le rythme, duels 1 à 3 (240 s)
const MORCEAU := ["le_terrain", "le_depart", "les_arches", "sa_place", "le_saut", "l_ombre", "la_croix", "le_cercle", "les_deux_griffes", "les_effets"]
const CHUTE := {"chute_degats_par_m": 0.0, "chute_pv_part_par_m": 0.08, "chute_sans_danger_m": 10.0, "chute_sans_danger_comptee": 0.0}

var _echecs := 0
var _joueur: CharacterBody3D
var _combat: Node
var _personnage: Personnage
var _neant: Node3D
var _sorcier: Node3D
var _punitions: Punitions
var _erreurs: Array = []


func _initialize() -> void:
	_lancer.call_deferred()


## Les parties jouées quand rien n'est demandé ; chaque autre morceau (test_boss_final_sorcier_*.gd) donne les siennes.
func _morceau() -> Array:
	return MORCEAU


func _verifier(condition: bool, intitule: String) -> void:
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _secondes(s: float) -> void:
	await _images(roundi(s * 60.0))


func _lancer() -> void:
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(60)
	root.get_node("Sauvegarde").actif = false
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # mourir rechargerait la carte
	_joueur = current_scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_personnage = root.get_node("Joueur").personnage
	# Ce que ton ombre écrit au journal de partie, pour suivre son histoire dans la sortie.
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if "ton ombre" in ligne:
			print("        journal : " + ligne))
	var seuls := Array(OS.get_cmdline_user_args())  # … -- le_regard : ce test seulement ; … -- tout : tous, d'affilée
	if "tout" in seuls:
		seuls = []
	elif seuls.is_empty():
		seuls = _morceau()  # rien de demandé : les parties de ce morceau-ci
	for nom: String in ["le_terrain", "le_depart", "les_arches", "sa_place", "le_saut", "l_ombre", "la_croix", "le_cercle", "les_deux_griffes", "les_effets",
			"ton_ombre", "le_vide", "la_bascule", "la_chute", "l_ombre_a_la_bascule", "rien_ne_touche_pendant_la_bascule", "ses_attaques_avant_la_bascule", "le_neant", "les_zones", "l_effondrement", "rien_ne_sauve_le_sol",
			"les_issues", "la_derniere_fuite", "pris_en_courant", "le_sceau", "le_regard", "la_coupure", "la_vue", "l_ouverture", "la_suite", "le_rythme", "le_rythme_fin", "les_fantomes",
			"les_fantomes_attendent", "les_grands_apres_une_reprise", "les_grands_sans_chute"]:
		if seuls.is_empty() or nom in seuls:
			await call("_tester_" + nom)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


## Un combat neuf, à la phase voulue. Rien ne part tout seul.
func _dresser(phase: int, seul := false) -> void:
	if _neant != null:
		_neant.free()
	_personnage.definir_pv_max(100000)
	_personnage.restaurer_tout()
	_combat.interrompre()
	_combat._recharges.clear()
	_neant = DalleNeant.new()
	current_scene.add_child(_neant)
	_neant.global_position = HAUT
	_punitions = Punitions.new()
	_neant.add_child(_punitions)
	_punitions.commencee.connect(func(_j, esprit: String, erreur: String, _m) -> void: _erreurs.append(esprit + "." + erreur))
	_sorcier = (load(SORCIER) as PackedScene).instantiate()
	_neant.add_child(_sorcier)
	_sorcier.preparer([_joueur], 100000, _punitions)
	_sorcier.elements = ReglagesBossFinal.ELEMENTS.slice(0, phase)
	_punitions.acquis = ReglagesBossFinal.ELEMENTS.duplicate()
	_sorcier.touchable = true
	_poser(Vector3(0.0, 0.0, 12.0))
	await _images(5)
	_sorcier.se_battre()
	if not seul:
		_figer()
	_oublier()


func _figer() -> void:
	_sorcier._attente = JAMAIS
	_sorcier._avant_grand = JAMAIS
	_sorcier._avant_bascule = JAMAIS
	_sorcier.reglages = _sorcier.reglages.duplicate(true)
	_sorcier.reglages["deplacement"]["vitesse"] = 0.0
	for fiche: Dictionary in _sorcier.reglages["phases"]:
		fiche["souffle_s"] = 500.0  # une attaque finie, la suivante ne part pas
	# Une bascule lui fait casser aussitôt le sol où l'on arrive : ici, il attend encore.
	if not _sorcier.terrain.retournees.is_connected(_attendre_encore):
		_sorcier.terrain.retournees.connect(_attendre_encore)


func _attendre_encore() -> void:
	_sorcier._attente = JAMAIS


func _oublier() -> void:
	_punitions.tout_lever()
	_erreurs.clear()


## Un point de la dalle, tourné vers le Sorcier.
func _poser(point: Vector3) -> void:
	_joueur.global_position = HAUT + point + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	var vers: Vector3 = (_sorcier.global_position if _sorcier != null else HAUT) - _joueur.global_position
	_joueur.cap = atan2(vers.x, vers.z)
	_joueur.knight.rotation.y = _joueur.cap
	_joueur.camera_rig.rotation.y = _joueur.cap + PI
	_joueur.reset_physics_interpolation()


func _parer() -> void:
	_combat._recharges.clear()
	_combat.lancer("blocage")


func _teinte_de(dalle: Dalle, case: Vector2i) -> Color:
	if dalle is DalleEnMorceaux:
		return Color(dalle._etat.get_pixelv(dalle._point(case.x) + Vector2i.DOWN), 1.0)
	return dalle._images[case].material_override.albedo_color


# Le plus loin qu'un morceau entamé peut emporter au-delà de la zone : lui-même, en entier.
func _debord(dalle: Dalle) -> float:
	return 2.0 * Array(dalle._rayons).max() if dalle is DalleEnMorceaux else 0.0


func _tester_le_terrain() -> void:
	print("\n-- Le terrain --")
	await _dresser(3)
	await _images(20)
	_verifier(_joueur.is_on_floor() and absf(_joueur.global_position.y - HAUT.y) < 0.1, "on marche sur la nouvelle dalle, à la même hauteur")
	_verifier(_neant.collision_layer == 0, "le disque de l'ossature ne porte plus")
	var bas: Dalle = _sorcier.terrain.bas
	var peintes := {}
	for case in bas.cases():
		peintes[_teinte_de(bas, case)] = true
	_verifier(peintes.size() >= 5, "les secteurs des trois éléments sont peints sur le sol (%d teintes)" % peintes.size())
	# Posé au-dessus d'un trou par le combat : décalé.
	bas.effacer(Dalle.rectangle(Vector3(0.0, 0.0, -18.0), Vector3.RIGHT, 6.0, 6.0))
	_poser(Vector3(0.0, 0.0, -18.0))
	await _images(20)
	_verifier(_joueur.is_on_floor() and _joueur.global_position.distance_to(HAUT + Vector3(0, 0, -18)) < 12.0,
		"posé au-dessus d'un trou : mis à côté")
	# Une bande de 4 m se saute ; de 8 m, non.
	var ici := HAUT + Vector3(0, 0, -10)
	var la := HAUT + Vector3(0, 0, 18)
	bas.effacer(Dalle.rectangle(Vector3.ZERO, Vector3.RIGHT, 4.0, 60.0))
	_verifier(_sorcier.terrain.place_a_portee(la, ici).distance_to(la) < 2.0, "un trou de 4 m : on peut aller de l'autre côté")
	bas.effacer(Dalle.rectangle(Vector3(0, 0, 4), Vector3.RIGHT, 4.0, 60.0))
	var place: Vector3 = _sorcier.terrain.place_a_portee(la, ici)
	_verifier(place.z < HAUT.z - 1.0 and place.distance_to(la) < 24.0, "un trou de 8 m : on reste de notre côté %s" % (place - HAUT))


## Les cinq arches : là dès le début, sur les deux dalles, jamais cassées, toujours accessibles.
func _tester_les_arches() -> void:
	print("\n-- Les cinq arches des esprits --")
	await _dresser(4)
	var terrain: Node3D = _sorcier.terrain
	var arches: Node3D = _sorcier.arches
	var tout := [Plane(Vector3.RIGHT, 100.0), Plane(Vector3.LEFT, 100.0)] as Array[Plane]
	_verifier(ReglagesBossFinal.ELEMENTS.all(func(element: String) -> bool:
		var en_bas: Node3D = arches.de(terrain.bas, element)
		var en_haut: Node3D = arches.de(terrain.haut, element)
		return (en_bas.visible and en_haut.visible and not en_bas.ouvert and not en_haut.ouvert
			and (en_bas.global_position - en_haut.global_position).slide(Vector3.UP).length() < 0.05
			and en_bas.global_basis.y.y > 0.99 and en_haut.global_basis.y.y < -0.99
			and en_bas.global_basis.z.dot(HAUT - en_bas.global_position) > 20.0)),
		"cinq en bas, debout, cinq en haut, à l'envers, aux mêmes endroits, éteintes et tournées vers le milieu")
	var entiere: float = terrain.bas.surface()
	# Un morceau qui touche le pied d'une arche tient en entier ; aucun autre.
	var pieds: Array = [terrain.bas, terrain.haut].map(func(dalle: Dalle) -> Array: return Array(dalle.numeros_frappes(dalle.protegees)))
	for dalle: Dalle in [terrain.bas, terrain.haut]:
		terrain.effacer(dalle, [tout])
	var restent: Array = [terrain.bas, terrain.haut].map(func(dalle: Dalle) -> Array: return range(dalle.combien()).filter(dalle.est_debout))
	_verifier(restent == pieds and terrain.bas.surface() < 0.06 * entiere and absf(terrain.bas.surface() - terrain.haut.surface()) < 0.5 and arches.de(terrain.bas, "feu").visible,
		"tout le reste détruit, leur sol tient : %.0f m² par dalle, %.1f %%" % [terrain.bas.surface(), 100.0 * terrain.bas.surface() / entiere])
	# Leur sol n'abrite personne.
	for attaque: String in ["implosion", "rayon", "lances", "croix"]:
		await _secondes(5.2)  # la punition d'avant l'a étourdi
		await _dresser(4)
		terrain = _sorcier.terrain
		var pied: Vector3 = _sorcier.arches.de(terrain.bas, "eau").global_position - HAUT
		_sorcier.global_position = HAUT + pied * 0.5
		_poser(pied)
		await _images(3)
		_sorcier._annoncer(attaque)
		await _secondes(2.5 + 1.5)
		_verifier(_erreurs.size() >= 1 and terrain.porte(HAUT + pied), "%s : au pied d'une arche, on est puni comme ailleurs %s, et le sol y tient" % [attaque, _erreurs])
	# À nous de garder un chemin : coupée, rien ne l'arrange.
	await _secondes(5.2)
	for cas: Array in [[0.0, "à pied"], [4.5, "en sautant"], [7.5, "avec un dash"], [12.0, "hors d'atteinte"]]:
		await _dresser(4)
		terrain = _sorcier.terrain
		_sorcier.arches.eteindre()
		var arche: Node3D = _sorcier.arches.allumer("feu")
		if cas[0] > 0.0:  # un trou en travers, large de tant, entre elle et le reste
			terrain.effacer(terrain.bas, [_sorcier.magies["vide"].zone_droite(HAUT + Vector3(35.0, 0.0, -22.5 + cas[0] / 2.0), Vector3.LEFT, cas[0], 70.0)])
		_poser(Vector3.ZERO)
		await _secondes(2.0)
		var acces: String = _sorcier.arches.acces("feu", _joueur.global_position, OutilsJoueur.elan_du_dash(_joueur, INF))
		_verifier(acces == cas[1] and terrain.porte(HAUT) and terrain.porte(HAUT + Vector3(0.0, 0.0, -22.5 + cas[0] / 2.0)) == (cas[0] == 0.0),
			"un trou de %.1f m devant l'arche : %s, et rien ne le comble" % [cas[0], acces])
		if cas[0] == 0.0:
			var passe := [false]
			arche.traverse.connect(func(_j: Node3D) -> void: passe[0] = true)
			Input.action_press("avancer")
			for i in 6 * 60:
				var vers := (arche.global_position - _joueur.global_position).slide(Vector3.UP)
				_joueur.cap = atan2(vers.x, vers.z)
				await physics_frame
				if passe[0]:
					break
			Input.action_release("avancer")
			_verifier(passe[0], "allumée, on la franchit en marchant")
			_sorcier.arches.eteindre()
			_verifier(not arche.ouvert and arche.visible, "éteinte, elle reste là")
	# Après une bascule, c'est celle de la dalle où l'on est.
	await _dresser(1)
	_sorcier._avant_bascule = 0.05
	await _secondes(4.0)
	var la: Node3D = _sorcier.arches.allumer("terre")
	_verifier(la.global_basis.y.y > 0.99 and absf(la.global_position.y - HAUT.y) < 0.1, "après une bascule, on franchit celle de notre dalle")
	_sorcier.arches.eteindre()


## Entières et symétriques : la première bascule est sans danger, le reste vient des attaques.
func _tester_le_depart() -> void:
	print("\n-- Les deux dalles au départ --")
	await _dresser(0)
	var terrain: Node3D = _sorcier.terrain
	var pareil := 0
	for i in 2000:
		var point := HAUT + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * sqrt(randf()) * 30.5
		pareil += int(terrain.bas.porte(terrain.bas.to_local(point)) == terrain.couvert(point))
	_verifier(terrain.parts() == [1.0, 1.0] and absf(terrain.bas.surface() - terrain.haut.surface()) < 0.1 and terrain.bas.surface() > 2815.0 and 2.0 * float(terrain.reglages["rayon_dalle_m"]) == float(ReglagesBossFinal.lire("ossature")["dalle"]["diametre"]),
		"entières : %.0f m² en bas, %.0f m² en haut" % [terrain.bas.surface(), terrain.haut.surface()])
	_verifier(pareil == 2000, "l'une est le miroir de l'autre (%d points sur 2000)" % pareil)
	_sorcier._avant_bascule = 0.05
	await _secondes(4.0)
	_verifier(terrain.fois == 1 and _joueur.is_on_floor() and _sorcier.moment == _sorcier.Moment.COMBAT, "la première bascule est sans danger (%d, joueur %s, lui %s)"
		% [terrain.fois, _joueur.global_position - HAUT, _sorcier.moment])


# --- Sa place ----------------------------------------------------------------------

# Il vit [param secondes], pendant que [param joueur] dit où est le joueur. Rend le plus
# grand nombre d'images de suite passées sans sol sous tout son corps. Une seule est
# permise : celle où le sol part.
func _hors_du_sol(secondes: float, joueur: Callable) -> int:
	var de_suite := 0
	var pire := 0
	for i in roundi(secondes * 60.0):
		joueur.call(i / 60.0)
		await physics_frame
		var pose: bool = not _sorcier.terrain.en_retournement and not _sorcier.en_saut() \
			and _sorcier.moment in [_sorcier.Moment.COMBAT, _sorcier.Moment.A_TERRE]
		de_suite = de_suite + 1 if pose and not _sorcier.terrain.tient(_sorcier.global_position, _sorcier.rayon_corps) else 0
		pire = maxi(pire, de_suite)
	return pire


## Ni au-delà du bord, ni au-dessus d'un trou, corps entier. Et on ne se cache pas de lui.
func _tester_sa_place() -> void:
	print("\n-- Sa place : toujours sur du sol --")
	for taille: float in [2.0, 3.8, 7.25, 10.0]:
		# On le mène exprès au bord, tout autour de la dalle.
		await _dresser(2)
		_sorcier.reglages["deplacement"]["vitesse"] = 6.0
		_sorcier.grandir(taille)
		var pire: int = await _hors_du_sol(12.0, func(temps: float) -> void:
			_poser(Vector3(0.0, 0.0, 29.2).rotated(Vector3.UP, temps * 0.9)))
		_verifier(pire <= 1, "haut de %.0f m, mené au bord : jamais dehors (%d image)" % [taille, pire])
		# Une tranchée de 8 m entre lui et le joueur : il passe, et jamais au-dessus.
		await _dresser(2)
		_sorcier.reglages["deplacement"]["vitesse"] = 6.0
		_sorcier.grandir(taille)
		_sorcier.global_position = HAUT + Vector3(-12.0, 0.0, 0.0)
		_sorcier.terrain.bas.effacer(Dalle.rectangle(Vector3(0.0, 0.0, 0.0), Vector3.BACK, 8.0, 60.0))
		pire = await _hors_du_sol(3.0, func(_t: float) -> void: _poser(Vector3(19.0, 0.0, 0.0)))
		_verifier(pire <= 1 and _sorcier.global_position.x > HAUT.x, "derrière un trou de 8 m, on n'est pas caché : il est à %.0f m" % _joueur.global_position.distance_to(_sorcier.global_position))
		# Un mur de vide avec un passage au bout : il fait le tour à pied.
		await _dresser(2)
		_sorcier.reglages["deplacement"]["vitesse"] = 6.0
		_sorcier._annoncer("griffe")
		_sorcier._reste = JAMAIS  # en pleine attaque, il ne saute pas
		_sorcier.grandir(taille)
		_sorcier.global_position = HAUT + Vector3(-9.0, 0.0, 0.0)
		_sorcier.terrain.bas.effacer(Dalle.rectangle(Vector3(0.0, 0.0, -10.5), Vector3.BACK, 5.0, 45.0))
		pire = await _hors_du_sol(12.0, func(_t: float) -> void: _poser(Vector3(19.0, 0.0, 0.0)))
		_verifier(pire == 0 and _sorcier.global_position.x > HAUT.x, "un trou à contourner : il en fait le tour (il est en %s)" % (_sorcier.global_position - HAUT))
		_sorcier._interrompre_l_attaque()
		# Poussé dehors, ou au-dessus d'un trou : il ne tombe pas.
		_sorcier.global_position = HAUT + Vector3(31.0, 0.0, 3.0)
		pire = await _hors_du_sol(0.5, func(_t: float) -> void: pass)
		_sorcier.global_position = HAUT + Vector3(0.0, 0.0, -8.0)
		pire = maxi(pire, await _hors_du_sol(0.5, func(_t: float) -> void: pass))
		_verifier(pire <= 1 and _sorcier.moment == _sorcier.Moment.COMBAT, "poussé au-dessus du vide, il est aussitôt sur du sol (%d image, il est en %s, moment %d, %d îlots)"
			% [pire, _sorcier.global_position - HAUT, _sorcier.moment, _sorcier.terrain.bas.ilots.size()])
		# Le sol part sous lui.
		await _dresser(2)
		_sorcier.grandir(taille)
		await _images(3)
		_sorcier.terrain.bas.effacer(Dalle.rectangle(Vector3(0.0, 0.0, 0.0), Vector3.BACK, 6.0, 6.0))
		pire = await _hors_du_sol(1.0, func(_t: float) -> void: pass)
		_verifier(pire <= 1 and _sorcier.global_position.distance_to(HAUT) < 9.0, "le sol part sous lui : il est aussitôt à côté, à %.1f m" % _sorcier.global_position.distance_to(HAUT))
		# Le milieu manque : l'œil s'ouvre au plus près, et la barrière est autour de lui.
		_sorcier.global_position = HAUT + Vector3(15.0, 0.0, 0.0)
		_poser(Vector3(0.0, 0.0, 14.0))
		_sorcier.magies["neant"].lancer_le_grand()
		pire = await _hors_du_sol(0.5, func(_t: float) -> void: pass)
		_verifier(pire == 0 and _sorcier.global_position.distance_to(HAUT) < 9.0, "un trou au milieu : son œil s'ouvre à %.1f m de là" % _sorcier.global_position.distance_to(HAUT))


# Il rejoint les îlots en sautant : jamais à l'abri, jamais par surprise, et sans blesser.
func _tester_le_saut() -> void:
	print("\n-- Le saut : d'un morceau de sol à l'autre --")
	# Un îlot large de 3 m autour du joueur : lui y tient à 2 m de haut, pas à 7.
	for cas: Array in [[2.0, true], [7.25, false]]:
		await _dresser(2)
		_sorcier.grandir(cas[0])
		_isoler_un_ilot()
		var vie: int = _personnage.obtenir_pv()
		var avant := _joueur.global_position.distance_to(_sorcier.global_position)
		var accroupi := 0
		var vol := 0
		var tete := 0.0
		var bouge := 0.0
		var depart: Vector3 = _sorcier.global_position
		for i in 240:
			await physics_frame
			if _sorcier.en_saut():
				vol += 1
				tete = maxf(tete, _sorcier.global_position.y - HAUT.y + _sorcier.taille)
			elif _sorcier.saut.en_cours() and vol == 0:
				accroupi += 1
				bouge = maxf(bouge, _sorcier.global_position.distance_to(depart))
		var terrain: Node3D = _sorcier.terrain
		var ici: Vector3 = _sorcier.global_position
		var meme_ilot: bool = terrain.place_a_portee(ici, _joueur.global_position, true).distance_to(ici) < 1.5
		var annonce := float(_sorcier.reglages["deplacement"]["saut"]["annonce_s"])
		_verifier(absf(accroupi / 60.0 - annonce) < 0.05 and bouge < 0.01, "haut de %.0f m : accroupi %.2f s sans bouger, puis il part" % [cas[0], accroupi / 60.0])
		_verifier(vol > 0 and not _sorcier.saut.en_cours() and terrain.tient(ici, _sorcier.rayon_corps) and absf(ici.y - terrain.hauteur_du_sol(ici)) < 0.01,
			"il vole %.2f s et se pose sur du sol plein, en %s" % [vol / 60.0, ici - HAUT])
		_verifier(meme_ilot == cas[1] and _joueur.global_position.distance_to(ici) < avant - 2.0,
			"il est %s, à %.0f m au lieu de %.0f" % ["sur notre îlot" if meme_ilot else "au plus près de notre îlot, trop petit pour lui", _joueur.global_position.distance_to(ici), avant])
		_verifier(tete < terrain.sous_le_plafond(), "sa tête reste sous l'autre dalle : %.1f m sur %.1f" % [tete, terrain.sous_le_plafond()])
		_verifier(_personnage.obtenir_pv() == vie and _erreurs.is_empty(), "son arrivée ne blesse pas")
	# Ni pendant une attaque, ni pendant l'œil, ni juste avant une bascule.
	for quand: String in ["une attaque", "l'œil", "l'attente d'une bascule proche"]:
		await _dresser(2)
		match quand:
			"une attaque":
				_sorcier._annoncer("griffe")
				_sorcier._reste = JAMAIS
			"l'œil":
				_verifier(_sorcier.magies["neant"].lancer_le_grand(), "l'œil s'ouvre")
			"l'attente d'une bascule proche":
				_sorcier._avant_bascule = 4.0
		_isoler_un_ilot()
		_verifier(await _compter_les_sauts(0.75) == 0, "il ne saute pas pendant %s" % quand)
	# Il peut s'approcher à pied, et nulle part de mieux en sautant : il marche.
	await _dresser(2)
	_sorcier.grandir(7.25)
	_isoler_un_ilot(false)
	_sorcier.reglages["deplacement"]["vitesse"] = 6.0
	var sauts := await _compter_les_sauts(4.0)
	# Le trou commence à 8 m : son corps entier tient avant, à un pas de la carte près. Il
	# s'arrête dès qu'il n'y gagnerait plus « passage_m ».
	var passage := float(_sorcier.reglages["deplacement"]["passage_m"])
	var bord: float = 8.0 - _sorcier.largeur_au_sol()
	var ou: float = _sorcier.global_position.x - HAUT.x
	_verifier(sauts == 0 and ou <= bord + 0.4 and ou >= bord - _sorcier.terrain.PAS_M - passage and _sorcier.ou_aller_au_plus_pres() == Vector3.INF,
		"sans trou devant lui, il va au plus près à pied : à %.1f m du milieu, le bord pour lui est à %.1f" % [ou, bord])
	# Arrêté en plein vol, il ne reste pas en l'air.
	await _dresser(2)
	_isoler_un_ilot()
	for i in 180:
		await physics_frame
		if _sorcier.en_saut() and _sorcier.global_position.y > HAUT.y + 1.0:
			break
	_verifier(_sorcier.en_saut(), "il est en plein vol")
	_sorcier.se_coucher()
	_verifier(not _sorcier.saut.en_cours() and _sorcier.terrain.tient(_sorcier.global_position, _sorcier.rayon_corps)
		and absf(_sorcier.global_position.y - HAUT.y) < 0.01, "mis à terre en plein vol : il est aussitôt sur du sol")


# Le joueur sur un îlot de 3 m sur 14, au bord, derrière 8 m de vide ; lui de l'autre côté.
# [param tranchee] : encore 8 m de vide devant lui, et un morceau de 6 m entre les deux.
func _isoler_un_ilot(tranchee := true) -> void:
	var dalle: Dalle = _sorcier.terrain.bas
	dalle.effacer(Dalle.rectangle(Vector3(12.0, 0.0, 0.0), Vector3.BACK, 8.0, 60.0))
	for cote: float in [-1.0, 1.0]:  # un peu plus loin s'il casse par morceaux : il en reste autant
		dalle.effacer(Dalle.rectangle(Vector3(23.0, 0.0, (8.0 + _debord(dalle) / 2.0) * cote), Vector3.BACK, 16.0, 13.0))
	if not dalle.porte(Vector3(19.0, 0.0, 0.0)):
		_verifier(false, "l'îlot du joueur tient")
	if tranchee:
		dalle.effacer(Dalle.rectangle(Vector3(-2.0, 0.0, 0.0), Vector3.BACK, 8.0, 60.0))
	_sorcier.global_position = HAUT + Vector3(-12.0, 0.0, 0.0)
	_poser(Vector3(19.0, 0.0, 0.0))


# Pendant combien d'images il est en train de sauter.
func _compter_les_sauts(secondes: float) -> int:
	var sauts := 0
	for i in roundi(secondes * 60.0):
		await physics_frame
		sauts += int(_sorcier.saut.en_cours())
	return sauts


func _tester_l_ombre() -> void:
	print("\n-- L'ombre : lances et griffe --")
	await _dresser(0)
	_sorcier._annoncer("lances")
	await _secondes(2.3)
	_verifier(_erreurs.is_empty(), "rien avant 2,5 s")
	await _secondes(0.3)
	_verifier(_erreurs == ["eau.lances"], "resté devant : touché par les lances %s" % [_erreurs])
	_oublier()
	_sorcier._annoncer("lances")
	await _secondes(1.0)
	_poser(Vector3(12.0, 0.0, 0.0))
	await _secondes(1.8)
	_verifier(_erreurs.is_empty(), "écarté : rien")
	await _dresser(0)  # les lances ont cassé le sol : on le reprend entier
	_sorcier._annoncer("griffe")
	await _secondes(2.0)
	_parer()
	await _secondes(0.7)
	_verifier(_erreurs.is_empty(), "griffe parée : rien")
	_combat.interrompre()
	await _parer_a_deux_mains("griffe", "eau", 2.0, 0.7)
	await _parer_a_deux_mains("orbe", "terre", -1.0, 0.0)
	_sorcier._annoncer("griffe")
	await _secondes(2.7)
	_verifier(_erreurs == ["eau.griffe"], "griffe sans parer : touché %s" % [_erreurs])
	# Le joueur et lui exactement au même endroit, après une bascule par exemple.
	for attaque: Array in [["ombre", "lances"], ["ombre", "croix"], ["vide", "implosion"], ["neant", "rayon"]]:
		await _dresser(0)
		var bas: Dalle = _sorcier.terrain.bas
		var pleine := bas.surface()
		for zone: Array[Plane] in _sorcier.magies[attaque[0]].zones(attaque[1], _sorcier.global_position):
			bas.effacer(zone)
		var part := 1.0 - bas.surface() / pleine
		_verifier(part > 0.01 and part < 0.2, "%s, le joueur juste sous lui : %.0f %% du sol part, pas tout, et rien ne revient" % [attaque[1], part * 100.0])


# Avec l'épée à deux mains, la parade arrête le coup, mais se paie : une petite part du prix.
func _parer_a_deux_mains(attaque: String, esprit: String, avant: float, apres: float) -> void:
	var joueur := root.get_node("Joueur")
	var arme: String = joueur.personnage.equipement.obtenir("arme")
	var bouclier: String = joueur.personnage.equipement.obtenir("bouclier")
	joueur.inventaire.ajouter("epee_deux_mains", 1)
	joueur.equiper("arme", "epee_deux_mains")
	_oublier()
	_combat._recharges.clear()
	if avant > 0.0:
		_sorcier._annoncer(attaque)
		await _secondes(avant)
	_parer()
	await _secondes(0.1)
	var vie: int = _personnage.obtenir_pv()
	if avant > 0.0:
		await _secondes(apres)
	else:  # l'orbe : son temps dépend de la distance, on le frappe tout de suite
		_verifier(_sorcier.magies["vide"].pare(_joueur, _sorcier.magies["vide"].reglages[attaque]["erreur"]), attaque + " : arrêté")
	var paye: int = vie - _personnage.obtenir_pv()
	var prix: float = _personnage.pv_max_sans_equipement() * float(_punitions._fiche(esprit, attaque, not esprit in _punitions.acquis)["part_vie"])
	_verifier(_erreurs.is_empty() and paye > 0 and paye <= prix * 0.15 + 1.0,
		"%s parée à deux mains : %d PV, l'erreur en coûte %d" % [attaque, paye, prix])
	_combat.interrompre()
	if arme != "":
		joueur.equiper("arme", arme)
	else:
		joueur.desequiper("arme")
	if bouclier != "":
		joueur.equiper("bouclier", bouclier)


func _attaques_possibles() -> Array:
	return _sorcier._magie_de.keys().filter(_sorcier._possible)


func _tester_la_croix() -> void:
	print("\n-- L'ombre : la croix, puis la diagonale --")
	await _dresser(1)
	_sorcier._annoncer("croix")
	await _secondes(2.3)
	_verifier(_erreurs.is_empty(), "rien avant 2,5 s")
	await _secondes(0.3)
	_verifier(_erreurs == ["eau.croix"], "resté sur place : touché par la croix %s" % [_erreurs])
	# Écarté une fois seulement : la diagonale le trouve là où il est allé.
	await _dresser(1)
	_sorcier._annoncer("croix")
	await _secondes(1.0)
	_poser(Vector3(2.7, 0.0, 14.7))
	await _secondes(1.6)
	_verifier(_erreurs.is_empty() and _sorcier._sorte == "rouge", "écarté : rien, et la diagonale s'annonce")
	await _secondes(1.5)
	_verifier(_erreurs == ["eau.croix"], "sans changer de place une seconde fois : touché %s" % [_erreurs])
	# Écarté deux fois.
	await _dresser(1)
	_sorcier._annoncer("croix")
	await _secondes(1.0)
	_poser(Vector3(2.7, 0.0, 14.7))
	await _secondes(2.0)
	_poser(Vector3(2.7, 0.0, 18.7))  # de l'autre côté, la première croix a laissé un trou
	await _secondes(1.2)
	_verifier(_erreurs.is_empty() and _sorcier._sorte == "", "écarté deux fois : rien, et c'est fini %s" % [_erreurs])


func _tester_le_cercle() -> void:
	print("\n-- L'ombre : le cercle de lances basses --")
	await _dresser(1)
	_sorcier._annoncer("cercle")
	await _secondes(2.2)
	_verifier(_erreurs.is_empty(), "rien avant qu'il arrive")
	await _secondes(0.4)
	_verifier(_erreurs == ["eau.cercle"], "resté au sol : touché %s" % [_erreurs])
	for avance: float in [0.55, 0.45, 0.35]:
		await _dresser(1)
		_sorcier._annoncer("cercle")
		await _secondes(2.5 - avance)
		await _sauter()
		await _secondes(1.2)
		_verifier(_erreurs.is_empty(), "sauté %.2f s avant : rien" % avance)
	await _dresser(1)
	_sorcier._annoncer("cercle")
	await _secondes(1.4)
	await _sauter()
	await _secondes(1.3)
	_verifier(_erreurs == ["eau.cercle"], "sauté une seconde trop tôt : touché %s" % [_erreurs])
	# Dès qu'il saute, elle ne le suit plus : sorti en sautant, elle se referme derrière lui.
	await _dresser(1)
	_sorcier._annoncer("cercle")
	await _secondes(1.4)
	var avant_le_saut := _joueur.global_position
	await _sauter()
	await _images(6)
	var fige: Vector3 = _sorcier.magies["ombre"]._centre_fige
	_verifier(fige != Vector3.INF and ((fige - avant_le_saut) * Vector3(1, 0, 1)).length() < 0.5, "il saute : le centre se fige là où il était")
	await _secondes(0.6)
	_poser(Vector3(10.0, 0.0, 12.0))  # retombé, il s'en va
	await _secondes(0.8)
	_verifier(_erreurs.is_empty(), "sauté puis parti plus loin : elle ne le suit plus, rien %s" % [_erreurs])
	# Courir ne sert à rien, il suit.
	await _dresser(1)
	_sorcier._annoncer("cercle")
	await _secondes(1.5)
	_poser(Vector3(10.0, 0.0, 12.0))
	await _secondes(1.1)
	_verifier(_erreurs == ["eau.cercle"], "parti plus loin sans sauter : touché %s" % [_erreurs])


func _sauter() -> void:
	Input.action_press("sauter")
	await _images(4)
	Input.action_release("sauter")


func _tester_les_deux_griffes() -> void:
	print("\n-- L'ombre : deux griffes de suite --")
	await _dresser(1)
	_sorcier._annoncer("deux_griffes")
	await _secondes(2.2)
	_parer()
	await _secondes(1.6)
	_verifier(_erreurs.is_empty() and _sorcier._sorte == "", "bouclier tenu jusqu'à la seconde : rien")
	await _dresser(1)
	_sorcier._annoncer("deux_griffes")
	await _secondes(1.2)
	_parer()
	await _secondes(1.5)
	_verifier(_erreurs.is_empty(), "levé trop tôt : il arrête encore la première")
	await _secondes(1.0)
	_verifier(_erreurs == ["eau.griffe"], "mais il est retombé pour la seconde : touché %s" % [_erreurs])
	await _dresser(1)
	_sorcier._annoncer("deux_griffes")
	await _secondes(3.7)
	_verifier(_erreurs == ["eau.griffe"], "sans parer : touché une seule fois, pas deux %s" % [_erreurs])


## Ce qu'on voit vient de scenes/effets_zone/ : le bon effet, sur le sol qui va partir et sur
## lui seul. Après le coup, ou si l'attaque est coupée, il n'en reste rien.
func _tester_les_effets() -> void:
	print("\n-- Ce qu'on voit des attaques --")
	var attendus := {"lances": ["ombre", "esquiver", 1], "croix": ["ombre", "esquiver", 1], "implosion": ["vide", "esquiver", 1],
		"rayon": ["neant", "esquiver", 1], "griffe": ["griffe", "parer", 1], "deux_griffes": ["griffe", "parer", 2],
		"orbe": ["annonce", "parer", 1], "sceau": ["annonce", "parer", 1]}
	for attaque: String in attendus:
		await _dresser(1)
		_sorcier._annoncer(attaque)
		var magie: Node3D = _sorcier.magies[_sorcier._magie_en_cours]
		var plan: Object = magie.plan_annonce()
		var effets := _effets(magie)
		await _secondes(1.0)
		_verifier(effets.size() == attendus[attaque][2] and effets.all(func(effet: EffetZone) -> bool:
			return effet.style == attendus[attaque][0] and effet.geste == attendus[attaque][1]), "%s : %s" % [attaque, attendus[attaque]])
		if plan != null:
			_verifier(effets[0]._entiers.size() == plan.numeros.size() and effets[0].sol_casse_seul,
				"%s : les %d morceaux qui vont tomber, et eux seuls" % [attaque, plan.numeros.size()])
		if attaque == "rayon":
			_verifier(effets[0].foyer.distance_to(_sorcier.depart_des_sorts()) < 0.5, "le rayon se charge à la pointe de l'épée")
		if attaque in ["griffe", "orbe", "sceau"]:
			_poser(Vector3(4.0, 0.0, 9.0))
			await _images(3)
			_verifier(effets[0].global_position.distance_to(magie.au_sol(_joueur)) < 0.1, "%s : la lumière suit le joueur" % attaque)
		await _secondes(7.0)
		_verifier(_effets(magie).is_empty() and magie._dessins.is_empty(), "%s : plus rien ensuite" % attaque)
	await _dresser(1)
	_sorcier._annoncer("cercle")
	await _secondes(1.0)
	var ombre: Node3D = _sorcier.magies["ombre"]
	_verifier(absf(ombre._vague._rayon - ombre._rayon) < 0.01, "la vague est à la distance qui blesse : %.2f m" % ombre._rayon)
	for attaque: String in ["implosion", "rayon", "cercle"]:
		await _dresser(1)
		_sorcier._annoncer(attaque)
		await _images(20)
		_sorcier._tout_couper()
		await _images(2)
		_verifier(_sorcier.magies.values().all(func(magie: Node3D) -> bool: return magie._dessins.is_empty() and _effets(magie).is_empty()),
			"%s coupé : l'annonce disparaît" % attaque)


func _effets(magie: Node3D) -> Array:
	return magie.get_children().filter(func(enfant: Node) -> bool: return enfant is EffetZone)


func _tester_ton_ombre() -> void:
	print("\n-- Ton ombre --")
	await _dresser(0)
	var magie: Node3D = _sorcier.magies["ombre"]
	var fiche: Dictionary = magie.reglages["ton_ombre"]
	_verifier(magie.lancer_le_grand() and magie.ombres.size() == 1, "elle se détache du joueur")
	var ombre: CharacterBody3D = magie.ombres[0]
	var porte: Dictionary = _personnage.equipement.vers_dictionnaire()
	_verifier(ombre.fantome["equipement"] == porte and str(ombre.arme.get("id", "")) == str(Catalogue.obtenir_objet(porte.get("arme", "")).get("id", "")),
		"elle tient l'arme du joueur")
	_verifier(ombre.pv_max == ExamenDegats.vie_pour(ombre, float(fiche["tue_en_s"]), ReglagesBossFinal.SORCIER),
		"sa vie : %.0f s de coups (%d)" % [fiche["tue_en_s"], ombre.pv_max])
	var dash: Dictionary = root.get_node("Joueur").capacite("dash")
	_verifier(not ombre._sait_dasher or is_equal_approx(ombre.reglages["dash"]["recharge_s"], dash["delai_recharge"]), "son dash revient comme le nôtre")
	await _secondes(float(fiche["naissance_s"]) - 0.4)
	_verifier(ombre.geste == ombre.Geste.AUCUN and _erreurs.is_empty(), "elle ne fait rien en naissant")
	# Loin d'elle : elle vient, et frappe.
	ombre.sorts.assign(ombre.sorts.slice(0, 1))
	_poser(Vector3(9.0, 0.0, 12.0))
	var vie := _personnage.obtenir_pv()
	await _secondes(4.0)
	_verifier(_personnage.obtenir_pv() < vie and _plat_entre(ombre, _joueur) < 6.0, "elle rejoint le joueur et le blesse (%d)" % (vie - _personnage.obtenir_pv()))
	await _tester_son_coup_dore(ombre)
	# Trois de ses coups sur lui : à terre. Elle se fige alors, sans disparaître.
	_sorcier._annoncer("lances")
	for i in int(fiche["coups_pour_tomber"]):
		ombre._toucher_le_sorcier(ombre.sorts[0])
	_verifier(_sorcier.moment == _sorcier.Moment.A_TERRE and _sorcier.examen.ouvert(), "au troisième coup d'elle, il est à terre")
	vie = _personnage.obtenir_pv()
	await _secondes(2.0)
	_verifier(magie.ombres == [ombre] and _personnage.obtenir_pv() == vie, "elle est encore là, mais ne frappe plus")
	await _secondes(6.1)
	_verifier(_sorcier.moment == _sorcier.Moment.COMBAT, "8 s plus tard, il se relève")
	# Plusieurs ensemble ; seule la mort les retire.
	for i in int(fiche["au_plus"]) - 1:
		_verifier(magie.lancer_le_grand(), "une de plus, sans retirer les autres")
	_verifier(not magie.lancer_le_grand() and magie.ombres.size() == int(fiche["au_plus"]), "jamais plus de %d" % fiche["au_plus"])
	if ombre.bouclier_leve():
		ombre._baisser_la_garde()
	ombre.subir_degats(ombre.pv_max)
	_verifier(not ombre in magie.ombres and magie.ombres.size() == int(fiche["au_plus"]) - 1, "tuée, elle part ; les autres restent")
	await _secondes(float(fiche["allure"]["disparition_s"]) + 0.2)
	_verifier(not is_instance_valid(ombre), "son corps s'est défait")
	# Une autre arme : la prochaine l'a, les anciennes gardent la leur.
	var ancienne: CharacterBody3D = magie.ombres[0]
	var avant := str(porte.get("arme", ""))
	_personnage.equipement.retirer_objet("arme")
	magie.lancer_le_grand()
	_verifier(str(magie.ombres[-1].fantome["equipement"].get("arme", "")) == "" and str(ancienne.fantome["equipement"].get("arme", "")) == avant,
		"la suivante a l'arme du moment")
	if avant != "":
		_personnage.equipement.equiper_objet("arme", avant)
	await _tester_ton_ombre_au_bord()


# Il se pare comme une griffe, et garde ses distances avec les siennes.
func _tester_son_coup_dore(ombre: CharacterBody3D) -> void:
	_oublier()
	var coup: Dictionary = ombre.reglages["sorts"]["coup_puissant"].merged({"id": "coup_puissant", "rayon_m": 3.0, "portee_m": 2.4, "recharge_s": 4.0}, true)
	_sorcier._depuis_jaune = _sorcier.JAMAIS
	_verifier(not ombre._trop_pres_d_une_jaune(coup), "son coup doré est permis")
	for pare: bool in [false, true]:
		await _secondes(2.0)  # un coup doré non paré étourdit 1,5 s : on ne pare pas étourdi
		ombre._tout_lacher("test")
		_oublier()
		_poser(ombre.global_position - HAUT + Vector3(1.2, 0.0, 0.0))
		ombre._commencer(coup, _joueur.global_position - ombre.global_position)
		_verifier(not _sorcier.jaune_permise(), "le Sorcier retient ses attaques à parer")
		await _secondes(float(coup["annonce_s"]) - 0.3)
		if pare:
			_parer()
		await _secondes(0.4)
		_verifier(_erreurs == ([] if pare else ["feu.ombre"]), "%s : %s" % ["paré" if pare else "pas paré", _erreurs])
	_sorcier._annoncer("griffe")
	_sorcier._reste = float(coup["annonce_s"])
	_verifier(ombre._trop_pres_d_une_jaune(coup) and ombre._trop_pres_d_une_jaune(ombre.sorts[0].merged({"annonce_s": coup["annonce_s"]}, true)),
		"aucun de ses coups ne tombe avec une griffe")
	_sorcier._interrompre_l_attaque()
	_oublier()


# Elle sort du rouge comme nous ; dans le vide, elle paie et remonte.
func _tester_ton_ombre_au_bord() -> void:
	await _dresser(0)
	var magie: Node3D = _sorcier.magies["ombre"]
	magie.lancer_le_grand()
	var ombre: CharacterBody3D = magie.ombres[0]
	await _secondes(2.0)
	_sorcier._annoncer("lances")
	var plan: RefCounted = _sorcier.zone_annoncee()
	ombre.global_position = _joueur.global_position + Vector3(0.0, 0.1, -1.0)
	var dedans: bool = plan.emporte(ombre.global_position)
	await _secondes(2.4)
	_verifier(dedans and not plan.emporte(ombre.global_position), "elle sort d'une zone annoncée")
	await _secondes(0.4)
	_verifier(ombre.personnage.obtenir_pv() == ombre.pv_max, "et ne tombe pas")
	ombre.global_position = HAUT + Vector3(0.0, -6.0, 0.0)
	await _images(3)
	_verifier(ombre.pv_max - ombre.personnage.obtenir_pv() == ceili(ombre.pv_max * 0.25) and ombre.global_position.y > HAUT.y - 0.5,
		"tombée, elle perd un quart de sa vie et revient au bord")


func _plat_entre(a: Node3D, b: Node3D) -> float:
	return ((a.global_position - b.global_position) * Vector3(1, 0, 1)).length()


func _tester_le_vide() -> void:
	print("\n-- Le vide : implosion et orbe --")
	await _dresser(1)
	_sorcier._annoncer("implosion")
	await _images(2)
	_poser(Vector3(8.0, 0.0, 12.0))
	var avant := _joueur.global_position
	await _secondes(0.5)
	_verifier(avant.distance_to(_joueur.global_position) > 1.0 and _joueur.is_on_floor(),
		"le point aspire (%.1f m en une demi-seconde)" % avant.distance_to(_joueur.global_position))
	_poser(Vector3(0.0, 0.0, 12.0))
	await _secondes(2.9)
	_verifier(_erreurs == ["air.implosion"], "resté dedans : il tombe dans le trou %s" % [_erreurs])
	_verifier(Punitions.nom_de("terre", "implosion") == "Effondrement gravitationnel" and _sorcier.nom_lisible("implosion") == Punitions.nom_de("terre", "implosion")
		and _sorcier.nom_lisible("griffe") == "griffe", "le joueur lit « %s »" % _sorcier.nom_lisible("implosion"))
	# Où finit un joueur immobile, juste avant que ça éclate ; il ne doit pas en réchapper.
	for loin: float in [13.5, 9.0, 6.0]:
		await _dresser(1)
		_sorcier._annoncer("implosion")
		var magie: Node3D = _sorcier.magies["vide"]
		_poser(magie._centre - HAUT + Vector3(0.0, 0.0, -loin))
		await _secondes(2.4)
		var reste := Vector2(_joueur.global_position.x - magie._centre.x, _joueur.global_position.z - magie._centre.z).length()
		await _secondes(1.0)
		_verifier(reste < 2.0 and _erreurs == ["air.implosion"], "immobile à %.1f m du centre : entraîné jusqu'à %.1f m, et il tombe dans le trou" % [loin, reste])
	await _dresser(1)
	_sorcier._annoncer("orbe")
	await _secondes(1.5)
	var tir := Node3D.new()
	tir.add_to_group("projectiles_joueur")
	current_scene.add_child(tir)
	tir.global_position = _sorcier.magies["vide"]._coeur.global_position
	await _images(3)
	_verifier(not is_instance_valid(tir), "l'orbe avale les tirs")
	await _secondes(0.6)
	_parer()
	var vie: int = _sorcier.personnage.obtenir_pv()
	await _secondes(1.2)
	_verifier(_erreurs.is_empty() and _sorcier.personnage.obtenir_pv() == vie - 1000, "paré, il repart sur le Sorcier")
	_combat.interrompre()
	_sorcier._annoncer("orbe")
	await _secondes(2.7)
	_verifier(_erreurs == ["terre.orbe"], "sans parer : touché %s" % [_erreurs])


# Un point sous la dalle du haut, ou sous un de ses trous.
func _place(couvert: bool) -> Vector3:
	var terrain: Node3D = _sorcier.terrain
	if not couvert:  # au départ, la dalle du haut est entière
		terrain.haut.effacer(Dalle.rectangle(Vector3(-10.0, 0.0, 10.0), Vector3.BACK, 10.0, 10.0))
	for p in terrain.bas.places():
		var monde: Vector3 = terrain.bas.to_global(p)
		if p.length() < 18.0 and p.length() > 4.0 and terrain.couvert(monde) == couvert \
				and terrain.entoure(terrain.haut, terrain.haut.to_local(monde)) == couvert:
			return monde
	return Vector3.INF


func _tester_la_bascule() -> void:
	print("\n-- La bascule --")
	for couvert in [true, false]:
		await _dresser(1)
		var terrain: Node3D = _sorcier.terrain
		_sorcier.global_position = _place(couvert)
		_poser(_place(true) - HAUT)
		_sorcier._avant_bascule = 2.55
		await _images(5)
		_verifier(terrain.eclaire(), "le violet s'allume 2,5 s avant")
		await _secondes(4.0)
		_verifier(terrain.fois == 1 and not terrain.en_retournement, "les dalles sont retournées")
		await _secondes(1.5)
		_verifier(_sorcier.moment == _sorcier.Moment.COMBAT and absf(_sorcier.global_position.y - HAUT.y) < 0.05
			and terrain.tient(_sorcier.global_position, _sorcier.rayon_corps), "%s, le Sorcier se pose sur du sol" % ("sous une dalle" if couvert else "rien au-dessus de lui"))
		_verifier(_joueur.is_on_floor() and absf(_joueur.global_position.y - HAUT.y) < 0.2, "le joueur aussi")


## Chaque bascule fait tomber de haut : un dash juste avant de toucher, et rien.
func _tester_la_chute() -> void:
	print("\n-- La bascule : la chute --")
	for cle: String in CHUTE:
		Catalogue._reglages[cle] = CHUTE[cle]
	var pleine := 100000
	for avance: float in [-1.0, 0.9, 0.45, 0.3, 0.1]:  # secondes avant de toucher ; -1 : jamais
		await _dresser(1)
		var terrain: Node3D = _sorcier.terrain
		var issue := []
		terrain.reception.touche_le_sol.connect(func(_j: Node3D, a_temps: bool) -> void: issue.append(a_temps))
		_sorcier.global_position = _place(true)
		_poser(_place(true) - HAUT)
		await _images(5)
		var avant := _personnage.obtenir_pv()
		_sorcier._avant_bascule = 0.05
		var dash := false
		var haut := 0.0
		for i in 240:
			await _images(1)
			haut = maxf(haut, _joueur.global_position.y - HAUT.y)
			if avance > 0.0 and not dash and terrain.reception.avant_de_toucher(_joueur) <= avance:
				dash = _combat.lancer("dash")
			if not issue.is_empty():
				break
		await _images(5)
		var perdu := 100.0 * (avant - _personnage.obtenir_pv()) / pleine
		if avance < 0.0:
			_verifier(issue == [false] and absf(perdu - 25.0) < 0.1, "sans dash, on tombe de %.1f m : %.0f %% de la vie" % [haut, perdu])
		elif avance > 0.5:
			_verifier(dash and issue == [false] and absf(perdu - 25.0) < 0.1, "dash %.2f s avant de toucher, trop tôt : %.0f %% de la vie" % [avance, perdu])
		else:
			_verifier(dash and issue == [true] and perdu == 0.0, "dash %.2f s avant de toucher : rien (%.0f %%)" % [avance, perdu])
			_verifier(terrain.porte(_joueur.global_position) and _joueur.is_on_floor(), "et il reste sur le sol")
	# Loin du centre et de côté, le demi-tour l'emporte bien plus haut : même prix.
	await _dresser(1)
	var bord := Vector3.INF
	for p: Vector3 in _sorcier.terrain.bas.places():
		var monde: Vector3 = _sorcier.terrain.bas.to_global(p)
		if p.length() > 14.0 and p.length() < 20.0 and _sorcier.terrain.entoure(_sorcier.terrain.haut, _sorcier.terrain.haut.to_local(monde)):
			bord = monde
			break
	_poser(bord - HAUT)
	_joueur.camera_rig.rotation.y = atan2(bord.x, bord.z) + PI / 2.0
	await _images(5)
	var vie := _personnage.obtenir_pv()
	var sommet := 0.0
	_sorcier._avant_bascule = 0.05
	for i in 300:
		await _images(1)
		sommet = maxf(sommet, _joueur.global_position.y - HAUT.y)
	var part := 100.0 * (vie - _personnage.obtenir_pv()) / pleine
	_verifier(sommet > 18.0 and absf(part - 25.0) < 0.1, "emporté jusqu'à %.1f m, il paie le même prix : %.0f %% de la vie" % [sommet, part])
	# Sur un îlot plus petit que le dash : il s'arrête au bord.
	await _dresser(1)
	var terrain: Node3D = _sorcier.terrain
	var ilot := _place(true)
	_sorcier.global_position = ilot
	for i in 4:  # il ne reste, en face, que 4 m sur 4, au morceau près : moins que le dash
		var sens := Vector3.BACK.rotated(Vector3.UP, i * PI / 2.0)
		terrain.haut.effacer(Dalle.rectangle(terrain.haut.to_local(ilot) * Vector3(1, 0, 1) + sens * (27.0 + _debord(terrain.haut) / 2.0), sens, 100.0, 50.0))
	_poser(ilot - HAUT)
	await _images(5)
	_sorcier._avant_bascule = 0.05
	while terrain.fois == 0:
		await _images(1)
	while terrain.reception.avant_de_toucher(_joueur) > 0.3:
		await _images(1)
	_combat.lancer("dash")
	await _secondes(1.0)
	var sol: float = terrain.hauteur_du_sol(_joueur.global_position)  # détaché, l'îlot s'enfonce un peu
	_verifier(_joueur.is_on_floor() and absf(_joueur.global_position.y - sol) < 0.1 and sol > HAUT.y - 1.0 and _erreurs.is_empty(),
		"sur un îlot de quelques mètres, le dash s'arrête au bord (parti du milieu, arrêté à %.1f m ; lui à %.2f m, son sol à %.2f m, %s)" % [((_joueur.global_position - ilot) * Vector3(1, 0, 1)).length(), _joueur.global_position.y - HAUT.y, sol - HAUT.y, _erreurs])
	_verifier(_personnage.obtenir_pv() == _personnage.obtenir_pv_max(), "et la chute ne coûte rien")


## Tombé une fois faute de dalle, il court lui aussi vers le violet, un moment.
func _tester_l_ombre_a_la_bascule() -> void:
	print("\n-- La bascule : ton ombre --")
	# Elle est emportée avec nous, et retombe avec nous.
	await _dresser(1)
	var terrain: Node3D = _sorcier.terrain
	_sorcier.global_position = _place(true)
	_poser(_place(true) - HAUT + Vector3(0.0, 0.0, 1.0))
	await _images(5)
	_sorcier.magies["ombre"].lancer_le_grand()
	var ombre: CharacterBody3D = _sorcier.magies["ombre"].ombres[0]
	_sorcier._avant_bascule = 4.0
	await _secondes(8.5)  # le temps de tomber
	_verifier(terrain.fois == 1 and is_instance_valid(ombre) and ombre in _sorcier.magies["ombre"].ombres, "à la bascule, ton ombre reste en vie")
	_verifier(ombre.global_position.y > HAUT.y - 0.5 and terrain.porte(ombre.global_position), "elle est sur la même dalle que le joueur, debout (%.1f m)"
		% (ombre.global_position.y - HAUT.y))


## Aucun coup sans sortie : le demi-tour porte le joueur, il ne peut alors rien esquiver. Ni son
## ombre ni les fantômes ne le touchent, même lancés exprès trop tard.
func _tester_rien_ne_touche_pendant_la_bascule() -> void:
	print("\n-- La bascule : rien ne touche celui qu'elle porte --")
	var la := Vector3(0.0, 0.0, 14.0)
	# Elle se bat tout près de lui pendant que la bascule approche : rien ne le touche pendant.
	await _dresser(1)
	_poser(la + Vector3(3.0, 0.0, 0.0))
	_sorcier.magies["ombre"].lancer_le_grand()
	var vu: Dictionary = await _une_bascule(5.0, {2.3: _poser.bind(la)})
	_verifier(vu["fois"] == 1 and vu["pendant"].is_empty() and vu["vie"] == 0, "ton ombre se bat près de lui (à %.1f m) : rien %s" % [vu["pres"], vu["pendant"]])
	# Rien d'elle ne part qui finirait pendant le demi-tour, vol d'un tir compris.
	await _dresser(1)
	_poser(la)
	_sorcier.magies["ombre"].lancer_le_grand()
	var ombre: CharacterBody3D = _sorcier.magies["ombre"].ombres[0]
	var marge: float = float(_sorcier.reglages["ombre"]["ton_ombre"]["avant_bascule_s"])
	var coup := {"genre": "coup_annonce", "annonce_s": 0.95}
	var tir := {"genre": "tir", "annonce_s": 0.8, "vitesse_projectile": 20.0}
	_sorcier._avant_bascule = 0.95 + marge + 0.05
	_verifier(ombre.finit_avant_la_bascule(coup, 2.0) and not ombre.finit_avant_la_bascule(tir, 10.0),
		"à %.2f s du demi-tour : son coup part, pas son tir de 10 m" % _sorcier._avant_bascule)
	_sorcier._avant_bascule = 0.9
	_verifier(not ombre.finit_avant_la_bascule(coup, 2.0), "à 0,9 s : son coup attend")
	# Lancés quand même pendant le demi-tour : perdus, le doré retenu au journal.
	_sorcier._avant_bascule = 3.0
	var vie := 0
	for i in 8 * 60:
		if _sorcier.terrain.en_retournement:
			break
		_punitions.tout_lever()
		_personnage.restaurer_tout()
		vie = _personnage.obtenir_pv()
		await _images(1)
	_verifier(_sorcier.terrain.en_retournement and is_instance_valid(ombre), "le demi-tour commence, elle est là")
	if _sorcier.terrain.en_retournement and is_instance_valid(ombre):
		ombre._joueur = _joueur
		ombre._blesser(ombre.sorts[0].merged({"genre": "tir"}, true))
		ombre._blesser({"id": "coup_puissant", "genre": "coup_annonce"})
		var retenus: Dictionary = _punitions.get("_retenus")
		_verifier(_personnage.obtenir_pv() == vie and retenus.get(_joueur, []) == ["feu/ombre"],
			"ses coups pendant le demi-tour : %d de vie perdue, retenu %s" % [vie - _personnage.obtenir_pv(), retenus.get(_joueur, [])])
	# Les vrais fantômes, demandés trop tard : leur coup tombe pendant le demi-tour.
	for cas: Array in [["air", 2.35], ["eau", 2.35], ["feu", 2.35], ["terre", 3.4]]:
		await _dresser(4)  # au dernier assaut, plus de bascule
		_poser(la)
		var fantome: Fantome = _ajouter_des_fantomes([cas[0]], false).fantomes.de(cas[0])
		vu = await _une_bascule(5.0, {cas[1]: fantome.attaquer.bind(_joueur), 0.6: _sauter if cas[0] == "terre" else func() -> void: pass})
		_verifier(vu["pendant"].is_empty() and vu["vie"] == 0 and vu["retenus"].size() == 1, "fantôme « %s » : rien %s, retenu %s" % [cas[0], vu["pendant"], vu["retenus"]])
	# Celui de la foudre a le droit de lancer ; de loin, sa boule met plus de temps que prévu.
	var retenues := 0
	for avant: float in [5.6, 5.8, 6.0, 6.2]:
		await _dresser(4)  # au dernier assaut, plus de bascule
		_poser(Vector3(0.0, 0.0, 22.0))
		var fantomes: Fantomes = _ajouter_des_fantomes(["foudre"], false).fantomes
		fantomes.de("foudre").global_position = HAUT + Vector3(0.0, 0.0, -22.5)
		var permis := [false]
		vu = await _une_bascule(7.0, {avant: func() -> void:
			permis[0] = _sorcier._fantome_permis("foudre")
			fantomes.de("foudre").attaquer(_joueur)})
		retenues += vu["retenus"].size()
		_verifier(permis[0] and vu["pendant"].is_empty() and vu["vie"] == 0, "fantôme « foudre », permis %.1f s avant, à 44 m : rien %s, retenu %s" % [avant, vu["pendant"], vu["retenus"]])
	_verifier(retenues > 0, "et sa boule arrivait bien pendant un demi-tour (%d fois sur 4)" % retenues)


## Le duel recommence après une chute : le grand sort que le joueur n'a pas encore vu vient
## d'abord. Sans chute, l'ordre ne change pas : l'œil, puis son ombre.
func _tester_les_grands_apres_une_reprise() -> void:
	print("\n-- Les grands sorts, après une reprise du duel --")
	await _dresser(1)
	_poser(Vector3(0.0, 0.0, 14.0))
	await _images(10)
	var grands: Array = _sorcier._fiche_de_la_phase()["grands"]
	_verifier(_sorcier._lancer_un_grand() and _sorcier._magie_en_cours == grands[0], "sans chute, d'abord %s" % grands[0])
	var vus: Array = _sorcier.grands_vus()
	_verifier(vus == [grands[0]], "il retient ce qu'il a lancé %s" % [vus])
	await _dresser(1)  # un Sorcier neuf, comme après une chute
	_sorcier.reprendre_les_grands(vus)
	_poser(Vector3(0.0, 0.0, 14.0))
	await _images(10)
	_verifier(_sorcier._lancer_un_grand() and _sorcier._magie_en_cours == grands[1], "après une chute, d'abord celui qu'il n'a pas vu : %s" % _sorcier._magie_en_cours)
	await _dresser(1)
	_sorcier.reprendre_les_grands(grands)  # tous vus : l'ordre de toujours
	_poser(Vector3(0.0, 0.0, 14.0))
	await _images(10)
	_verifier(_sorcier._lancer_un_grand() and _sorcier._magie_en_cours == grands[0], "tous déjà vus : l'ordre de toujours (%s)" % _sorcier._magie_en_cours)
	_sorcier.magies["neant"].couper()


## Qui ne tombe pas voit toujours les grands sorts dans l'ordre de sa fiche, chacun son tour, à
## chaque phase qui en a. Rien ici ne vient de la reprise : le même essai se joue sur un jeu d'avant elle.
func _tester_les_grands_sans_chute() -> void:
	print("\n-- Les grands sorts, sans aucune chute --")
	for phase: int in [1, 2, 3]:
		await _dresser(phase)
		_poser(Vector3(0.0, 0.0, 14.0))
		await _images(10)
		var grands: Array = _sorcier._fiche_de_la_phase()["grands"]
		var ordre := []
		for i in (6 if not grands.is_empty() else 0):
			if _sorcier._lancer_un_grand():
				ordre.append(_sorcier._magie_en_cours)
			for nom: String in grands:
				if _sorcier.magies[nom].has_method("couper"):
					_sorcier.magies[nom].couper()
			_poser(Vector3(0.0, 0.0, 14.0))
			await _images(10)
		var voulu := range(ordre.size()).map(func(i: int) -> String: return grands[i % grands.size()])
		print("        phase %d, sa fiche %s : %s" % [phase, grands, ordre])
		_verifier(ordre == voulu and (grands.is_empty() or ordre.size() == 6), "phase %d : chacun son tour, dans l'ordre de sa fiche" % phase)


## Les siennes finissent avant la lueur : aucune n'arrive jusqu'au demi-tour, il n'y a rien à retenir.
func _tester_ses_attaques_avant_la_bascule() -> void:
	print("\n-- La bascule : ses attaques finissent avant --")
	var la := Vector3(0.0, 0.0, 14.0)
	await _dresser(1)
	for attaque: String in _sorcier._magie_de.keys() + ["regard"]:
		await _dresser(1)
		_poser(la)
		_sorcier._avant_bascule = 0.1
		if attaque == "regard":
			_sorcier._rang_grand = 0
			_sorcier._lancer_un_grand()
		else:
			_sorcier._annoncer(attaque)
		var vu: Dictionary = await _une_bascule()
		_verifier(vu["fois"] == 1 and vu["pendant"].is_empty() and vu["vie"] == 0 and vu["retenus"].is_empty(), "« %s » juste avant : finie quand le sol se retourne %s, retenu %s"
			% [attaque, vu["pendant"], vu["retenus"]])


# Jusqu'à une demi-seconde après la prochaine bascule, dans [param avant_s] secondes (0 : quand elle
# vient). [param gestes] : secondes avant elle -> ce qui se fait alors. Rend ce qui l'a touché
# « pendant » et « apres », les coups « retenus », la « vie » perdue pendant, et le plus « pres »
# que son ombre soit passée pendant (« pres_apres » : ensuite). Aucune punition d'avant n'en cache une.
func _une_bascule(avant_s := 0.0, gestes := {}) -> Dictionary:
	var terrain: Node3D = _sorcier.terrain
	var vu := {"pendant": [], "retenus": [], "apres": [], "pres": INF, "pres_apres": INF, "vie": 0, "fois": 0}
	var restent := gestes.duplicate()
	if avant_s > 0.0:
		_sorcier._avant_bascule = avant_s
	_punitions.commencee.connect(func(_j, esprit: String, erreur: String, _m) -> void:
		if terrain.en_retournement or terrain.fois > 0:
			vu["pendant" if terrain.en_retournement else "apres"].append(esprit + "." + erreur))
	terrain.retournees.connect(_punitions.tout_lever)
	var vie := 0
	var ensuite := 0
	for i in 20 * 60:
		if not terrain.en_retournement and terrain.fois == 0:
			for quand: float in restent.keys():
				if _sorcier._avant_bascule <= quand:
					restent[quand].call()
					restent.erase(quand)
			_punitions.tout_lever()
			_personnage.restaurer_tout()
			vie = _personnage.obtenir_pv()
			if _joueur.global_position.y < HAUT.y - 3.0:  # une zone l'a fait tomber
				_poser(terrain.place_sure(HAUT) - HAUT)
		await _images(1)
		var ombres: Array = _sorcier.magies["ombre"].ombres
		var loin: float = INF
		for ombre: Node3D in ombres:
			loin = minf(loin, ombre.global_position.distance_to(_joueur.global_position))
		if terrain.en_retournement:
			vu["pres"] = minf(vu["pres"], loin)
			vu["vie"] = maxi(vu["vie"], vie - _personnage.obtenir_pv())
			var retenus: Variant = _punitions.get("_retenus")
			vu["retenus"] = retenus.get(_joueur, vu["retenus"]).duplicate() if retenus != null else []
		elif terrain.fois > 0:
			vu["pres_apres"] = minf(vu["pres_apres"], loin)
			ensuite += 1
			if ensuite > 30:
				break
	vu["fois"] = terrain.fois
	return vu


func _tester_le_neant() -> void:
	print("\n-- Le néant : le rayon --")
	await _dresser(2)
	var terrain: Node3D = _sorcier.terrain
	var bas: Dalle = terrain.bas
	var pleine := bas.surface()
	_sorcier._annoncer("rayon")
	await _secondes(1.0)
	_verifier(_sorcier.magies["neant"].plan_annonce() != null and bas.porte(bas.to_local(_joueur.global_position)), "annoncé en rouge, le sol est encore là")
	_poser(Vector3(8.0, 0.0, 12.0))
	await _secondes(1.7)
	var perdu := pleine - bas.surface()
	var fiche: Dictionary = _sorcier.magies["neant"].reglages["rayon"]
	var large: float = _sorcier.magies["neant"].a_sa_taille(fiche, "largeur")
	# Tout ce qui est dans la bande est parti ; rien de ce qui en est à plus d'un morceau.
	var debord := _debord(bas)
	var retrait: float = bas.retrait_m if bas is DalleEnMorceaux else 0.0
	var manques := 0
	var en_trop := 0
	for i in 2000:
		var point := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * sqrt(randf()) * 28.5
		var ecart := maxf(absf(point.x) - large / 2.0, maxf(-point.z, point.z - float(fiche["longueur"])))
		if not bas.frappe(bas.protegees, point):
			manques += int(ecart < -retrait - 0.05 and bas.porte(point))
			en_trop += int(ecart > debord + 0.05 and not bas.porte(point))
	_verifier(absf(perdu / (float(fiche["longueur"]) * large) - 1.0) < 0.12 and manques == 0 and en_trop == 0,
		"une bande de %.1f m sur %.0f m est effacée, et les morceaux qu'elle entame (%.0f m², %d points oubliés, %d en trop)" % [large, fiche["longueur"], perdu, manques, en_trop])
	_verifier(not bas.porte(Vector3(0.0, 0.0, 12.0)) and not bas.porte(Vector3(0.0, 0.0, 1.0)), "du Sorcier jusque là où était le joueur")
	_verifier(_sorcier.cause_de_chute(_joueur) == "sol_efface", "esquivé : une chute, ensuite, viendrait d'un trou")
	_poser(Vector3(0.0, 0.0, -14.0))
	_sorcier._annoncer("rayon")
	await _secondes(2.6)
	_verifier(_sorcier.cause_de_chute(_joueur) == "rayon", "resté dessous : il tombe à cause du rayon")
	await _secondes(0.9)  # poussé dans le vide, puis tombé
	_verifier(_erreurs == ["air.rayon"], "l'Esprit du vent le dit %s" % [_erreurs])
	_poser(Vector3(14.0, 0.0, 0.0))
	await _secondes(3.1)
	_oublier()
	_poser(Vector3(32.0, -1.3, 0.0))  # plus haut, on le croirait posé là par le combat
	await _secondes(0.6)
	_verifier(_erreurs == ["air.bord"], "plus loin que la dalle : tombé du bord %s" % [_erreurs])
	_sorcier.elements = []
	_oublier()
	_poser(Vector3(0.0, 0.0, 14.0))
	await _images(3)
	_poser(Vector3(32.0, -1.3, 0.0))  # plus haut, on le croirait posé là par le combat
	await _secondes(0.6)
	_verifier(_erreurs.is_empty(), "sans l'air, aucun esprit ne parle")
	perdu = pleine - bas.surface()
	_sorcier.cesser()
	_sorcier.se_battre()
	_figer()
	_verifier(is_equal_approx(pleine - bas.surface(), perdu), "une barrière plus tard, le sol manque toujours")


## Les attaques de zone détruisent le sol là où elles tombent.
func _tester_les_zones() -> void:
	print("\n-- Les zones : le sol part là où elles tombent --")
	for attaque: String in ["lances", "croix", "implosion", "rayon"]:
		await _dresser(1)
		var magie: Node3D = _sorcier.magies[_sorcier._magie_de[attaque]]
		var bas: Dalle = _sorcier.terrain.bas
		var pleine := bas.surface()
		_sorcier._annoncer(attaque)
		var plan: Object = magie.plan_annonce()
		var rouges := {}
		for i in 400:
			var point := HAUT + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf() * 29.0
			if bas.porte(bas.to_local(point)):
				rouges[point] = plan.emporte(point)
		await _secondes(1.0)
		_poser(Vector3(-13.0, 0.0, -13.0))  # loin : la zone, elle, ne bouge plus
		await _secondes(1.6)
		_verifier(rouges.values().any(func(oui: bool) -> bool: return oui) and rouges.keys().all(func(point: Vector3) -> bool:
			return bas.porte(bas.to_local(point)) != rouges[point]), "%s : tout ce qui était rouge à l'annonce est parti, rien d'autre (%.0f m²)" % [attaque, pleine - bas.surface()])
		_verifier(_erreurs.is_empty(), "%s : loin de là, rien" % attaque)
	# Au même endroit, sur le trou déjà fait : rien de plus.
	await _dresser(1)
	var sol: Dalle = _sorcier.terrain.bas
	var ici := _joueur.global_position
	var une_fois: Object = _sorcier.terrain.prevoir(_sorcier.magies["vide"].zones("implosion", ici))
	_verifier(_sorcier.terrain.effondrer(une_fois) > 0.0, "une implosion creuse un trou")
	var restait := sol.surface()
	une_fois = _sorcier.terrain.prevoir(_sorcier.magies["vide"].zones("implosion", ici))
	_sorcier.terrain.effondrer(une_fois)
	_verifier(absf(restait - sol.surface()) < 0.5, "une autre au même endroit ne détruit rien de plus")
	# Touché : blessé une fois, jeté à côté du trou, pas tombé.
	for attaque: String in ["lances", "croix"]:
		await _secondes(5.2)  # la punition d'avant l'a étourdi
		await _dresser(1)
		_punitions.acquis = []  # comme au premier duel, où tomber tue
		_sorcier._annoncer(attaque)
		await _secondes(3.2)
		_verifier(_erreurs.size() == 1 and _joueur.is_on_floor() and absf(_joueur.global_position.y - HAUT.y) < 0.1,
			"%s : resté dessous, il est touché et jeté sur du sol %s" % [attaque, _erreurs])
	# Étourdi par autre chose pendant l'annonce : le sol sous lui reste.
	await _dresser(2)
	var pleine: float = _sorcier.terrain.bas.surface()
	_sorcier._annoncer("rayon")
	await _secondes(1.0)
	Etourdissement.appliquer(_joueur, 3.0)
	await _secondes(1.8)
	_verifier(is_equal_approx(_sorcier.terrain.bas.surface(), pleine) and _joueur.is_on_floor(), "un joueur étourdi ne tombe pas à cause du rayon")
	_verifier(["lances", "croix", "implosion", "rayon"].all(func(nom: String) -> bool: return not _sorcier._possible(nom))
		and not _sorcier.magies["neant"].lancer_le_grand(), "et tant qu'il l'est, ni zone ni regard")
	_sorcier._avant_bascule = 2.4
	await _secondes(1.0)
	_verifier(_sorcier.terrain.eclaire() and _sorcier._avant_bascule > 2.3, "la bascule aussi l'attend")
	_sorcier._avant_bascule = JAMAIS
	await _secondes(2.0)


## L'effondrement gravitationnel : un trou net, là où le point noir est apparu, que ce soit
## au milieu d'un carreau de 5 m, entre quatre, ou au bord. Pris dedans, on paie une fois.
func _tester_l_effondrement() -> void:
	print("\n-- L'effondrement gravitationnel : son trou --")
	for ici: Vector3 in [Vector3(2.5, 0, 7.5), Vector3(5, 0, 10), Vector3(5, 0, 7.5), Vector3(-7, 0, 9), Vector3(0, 0, 27), Vector3(28, 0, 0), Vector3(-19, 0, -19)]:
		await _dresser(1)
		var bas: Dalle = _sorcier.terrain.bas
		var magie: Node3D = _sorcier.magies["vide"]
		_poser(ici)
		await _images(3)
		_sorcier._annoncer("implosion")
		var plan: Object = magie.plan_annonce()
		var effet: EffetZone = magie._au_sol[0][0]
		var decale: float = maxf((magie._centre - HAUT - ici).slide(Vector3.UP).length(), (effet.to_global(effet.origine) - magie._centre).slide(Vector3.UP).length())
		var rayon: float = magie.a_sa_taille(magie.reglages["implosion"], "rayon")
		var dedans := []
		var autour := []
		for i in 240:
			var point: Vector3 = magie._centre + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 24.0) * rayon * (0.16 * (i % 5 + 1) if i < 120 else 1.1 + 0.1 * (i % 5))
			if bas.porte(bas.to_local(point)) and not bas.frappe(bas.protegees, bas.to_local(point)):  # le pied d'une arche tient toujours
				(dedans if i < 120 else autour).append([point, plan.emporte(point)])
		var pleine := bas.surface()
		var vie := _personnage.obtenir_pv()
		_sorcier._reste = 0.02
		await _images(3)
		var parti := pleine - bas.surface()
		_verifier(decale < 0.1 and dedans.size() > 30 and dedans.all(func(p: Array) -> bool: return p[1] and not bas.porte(bas.to_local(p[0])))
			and autour.all(func(p: Array) -> bool: return bas.porte(bas.to_local(p[0])) != p[1]) and not bas.porte(bas.to_local(magie._centre)),
			"en %s : un trou de %.0f m², centré sur le point noir (à %.2f m), et rien d'autre que le rouge (%d points dedans, faux : %s)" % [ici, parti, decale, dedans.size(),
				(dedans.filter(func(p: Array) -> bool: return not p[1] or bas.porte(bas.to_local(p[0]))) + autour.filter(func(p: Array) -> bool: return bas.porte(bas.to_local(p[0])) == p[1])).map(func(p: Array) -> Vector3: return p[0] - HAUT)])
		await _secondes(1.5)
		_verifier(_erreurs == ["air.implosion"] and absf(1.0 - _personnage.obtenir_pv() / float(vie) - 0.15) < 0.01,
			"resté au centre, il tombe et paie une seule fois : %s, %.0f %% de sa vie" % [_erreurs, 100.0 - 100.0 * _personnage.obtenir_pv() / vie])


# La part d'une dalle entière que gardent les pieds des arches.
func _part_des_arches(dalle: Dalle) -> float:
	if not dalle is DalleEnMorceaux:
		return 0.035
	var tenus := 0.0
	for i: int in dalle.numeros_frappes(dalle.protegees):
		tenus += dalle._aires[i]
	return tenus / dalle.surface()


## Aucune aide cachée : une zone emporte toujours tout ce qu'elle montre, jusqu'au dernier
## morceau, et ne touche jamais l'autre dalle. Seul le sol des arches tient. Sans sol, personne
## ne se bloque.
func _tester_rien_ne_sauve_le_sol() -> void:
	print("\n-- Rien ne sauve le sol --")
	for graine in 3:
		seed(graine)
		await _dresser(0)
		var terrain: Node3D = _sorcier.terrain
		var restes := []  # le sol qu'une zone montrait, et qu'elle a laissé
		var ailleurs := 0
		var dehors := []
		var parts := []
		var lent := 0
		var passees := 0
		# Le pied des arches tient toujours, au morceau entier près : on ne descend pas plus bas.
		var pied := _part_des_arches(terrain.bas)
		var taille: Dictionary = ReglagesBossFinal.lire("ossature")["sorcier"]
		while terrain.parts().max() > pied + 0.005 and passees < 300:
			_sorcier.elements = ReglagesBossFinal.ELEMENTS.slice(0, mini(passees / 12, 4))
			_sorcier.grandir(float(taille["taille"]) * pow(float(taille["grandit"]), _sorcier.phase()))
			var attaque: String = ["lances", "croix", "implosion", "rayon"][passees % 4]
			var ici: Vector3 = terrain.sol_le_plus_proche(HAUT + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf() * 28.0)
			if ici != Vector3.INF:
				_joueur.global_position = ici
				_sorcier.se_placer(ici + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * (5.0 + 0.5 * _sorcier.taille))
				var en_haut: float = terrain.haut.surface()
				var avant := Time.get_ticks_usec()
				var plan: Object = terrain.prevoir(_sorcier.magies[_sorcier._magie_de[attaque]].zones(attaque, ici))
				var vises: Array = terrain.cases_sures(terrain.bas).keys().map(terrain._au_pas).filter(func(point: Vector3) -> bool:
					return plan.touche(point) and not terrain.bas.frappe(terrain.bas.protegees, terrain.bas.to_local(point)))
				terrain.effondrer(plan)
				lent = maxi(lent, Time.get_ticks_usec() - avant)
				restes.append_array(vises.filter(terrain.porte).map(_sol_laisse.bind(terrain.bas, plan.zones)).filter(func(m2: float) -> bool: return m2 > Dalle.MORCEAU_MIN))
				ailleurs += int(terrain.haut.surface() != en_haut)
				_sorcier.moment = _sorcier.Moment.COMBAT  # rien ne tourne ici : la retombée est finie
				_sorcier._garder_du_sol(1.0)
				var place: Vector3 = terrain.place_du_corps(HAUT, _sorcier.rayon_corps)
				# À 3 cm près : juste sur le joint de deux morceaux, un point ne trouve aucun sol.
				if place != Vector3.INF and not terrain.tient(_sorcier.global_position, _sorcier.rayon_corps * 0.98):
					dehors.append([passees, place - HAUT, _sorcier.global_position - HAUT])
			passees += 1
			if passees % 2 == 0:
				terrain.basculer([], Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU))
				terrain.finir_le_tour()
			if passees % 12 == 0:
				parts.append(terrain.parts().map(func(part: float) -> int: return roundi(part * 100.0)))
		_verifier(restes.is_empty() and terrain.parts().max() < pied + 0.02, "%d zones : chacune a emporté tout le sol qu'elle montrait %s. Il reste %.1f %% (les arches : %.1f %%) ; en %%, toutes les 12 : %s"
			% [passees, restes, 100.0 * terrain.parts().max(), 100.0 * pied, parts])
		_verifier(ailleurs == 0, "et rien sur l'autre dalle")
		_verifier(dehors.is_empty(), "et lui est toujours sur du sol plein, tant qu'il a la place %s" % [dehors])
		print("        le calcul le plus long : %.0f ms" % (lent / 1000.0))
		await _images(30)


# Les m² de cette zone encore pleins sous ce point : une miette de moins de MORCEAU_MIN reste.
func _sol_laisse(point: Vector3, dalle: Dalle, zones: Array) -> float:
	var ici := dalle.to_local(point)
	var reste := 0.0
	for morceau: PackedVector3Array in dalle.morceaux_de(dalle.case_de(ici)):
		if Geometry2D.is_point_in_polygon(Vector2(ici.x, ici.z), Dalle.a_plat(morceau)):
			for zone: Array[Plane] in zones:
				reste = maxf(reste, Dalle.aire(Dalle.couper(morceau, zone)))
	return reste


## Dur, mais toujours possible : pas de zone dont le joueur ne pourrait pas sortir.
func _tester_les_issues() -> void:
	print("\n-- Les zones : toujours une issue --")
	# [largeur du vide autour de son îlot de 6 m, l'effondrement reste-t-il possible]
	for cas: Array in [[0.0, true], [4.0, true], [12.0, false]]:
		await _dresser(4)
		_sorcier.global_position = HAUT + Vector3(0.0, 0.0, -20.0)
		_poser(Vector3(0.0, 0.0, 8.0))
		await _images(5)
		var bas: Dalle = _sorcier.terrain.bas
		var vide: float = cas[0]
		if vide > 0.0:
			for i in 4:
				var sens := Vector3.BACK.rotated(Vector3.UP, i * PI / 2.0)
				bas.effacer(Dalle.rectangle(Vector3(0.0, 0.0, 8.0) + sens * (3.0 + vide / 2.0), sens, 6.0 + vide * 2.0, vide))
		var debut := Time.get_ticks_usec()
		var possible: bool = _sorcier._possible("implosion")
		var ms := (Time.get_ticks_usec() - debut) / 1000.0
		_verifier(possible == cas[1] and _sorcier.sans_issue.has("implosion") != cas[1],
			"%.0f m de vide autour de lui : l'effondrement est %s (calcul : %.0f ms)" % [vide, "lancé" if possible else "remplacé", ms])
		_verifier(_sorcier._possible("griffe"), "les attaques qui ne cassent rien restent possibles")
	# Avec son dash, il saute plus loin.
	_combat._recharges.clear()
	var elan := OutilsJoueur.elan_du_dash(_joueur, 2.0)
	_combat._recharges["dash"] = 5.0
	_verifier(elan > 0.0 and OutilsJoueur.elan_du_dash(_joueur, 2.0) == 0.0, "le dash lui fait gagner %.1f m, seulement s'il est prêt" % elan)
	# Au dernier assaut, l'effondrement tombe quand même : c'est le but.
	await _dresser(5)
	_poser(Vector3(0.0, 0.0, 8.0))
	await _images(5)
	_verifier(_sorcier._possible("implosion") and _sorcier.sans_issue.is_empty(), "au dernier assaut, l'effondrement n'est jamais remplacé")


## Au dernier assaut, l'effondrement s'évite de justesse, et seulement avec un dash prêt.
func _tester_la_derniere_fuite() -> void:
	print("\n-- Le dernier effondrement : combien de temps pour réagir ? --")
	for avec_dash: bool in [true, false]:
		var retards := []  # vers chaque côté, le plus long retard dont on se sort, en partant du centre
		for cote in 5:  # le bord du trou est irrégulier : d'un côté à l'autre, il est plus ou moins loin
			var au_plus := -1.0
			for dixiemes in range(4 if avec_dash else 0, 16):
				if not await _s_enfuir(TAU * cote / 5.0, dixiemes / 10.0, avec_dash):
					break
				au_plus = dixiemes / 10.0
			retards.append(au_plus)
		var moyen: float = retards.reduce(func(total: float, retard: float) -> float: return total + retard) / retards.size()
		_verifier(moyen >= 0.6 and moyen <= 1.0 and retards.min() >= 0.4 if avec_dash else moyen <= 0.4,
			"%s : on en sort en partant au plus tard %.1f s après l'annonce, en moyenne ; selon le côté : %s" % ["avec un dash" if avec_dash else "sans dash", moyen, retards])


# Il court droit vers ce côté, [param retard] s après l'annonce. Vrai s'il s'en sort.
func _s_enfuir(cap: float, retard: float, avec_dash: bool) -> bool:
	await _dresser(5)
	_sorcier.global_position = HAUT + Vector3(0.0, 0.0, -20.0)
	_poser(Vector3.ZERO)
	await _images(5)
	_sorcier._annoncer("implosion")
	await _secondes(retard)
	_joueur.cap = cap
	Input.action_press("avancer")
	await _images(1)
	if avec_dash:
		_combat.lancer("dash")
	await _secondes(3.0 - retard)
	Input.action_release("avancer")
	return _erreurs.is_empty() and _joueur.is_on_floor()


## La zone montrée est celle qui touche : encore dedans quand elle frappe, même à un pas du
## bord et en pleine course, on tombe. En sautant par-dessus, on passe.
func _tester_pris_en_courant() -> void:
	print("\n-- Pris dans une zone en courant --")
	for saute: bool in [false, true]:
		await _dresser(1)
		_sorcier.global_position = HAUT + Vector3(0.0, 0.0, -20.0)
		_poser(Vector3.ZERO)
		await _images(5)
		_sorcier._annoncer("rayon")
		var plan: Object = _sorcier.magies["neant"].plan_annonce()
		await _images(143)
		_joueur.cap = PI / 2.0  # de côté, au plus court
		Input.action_press("avancer")
		if saute:
			Input.action_press("sauter")
		var dedans := false
		while _sorcier._sorte != "":
			dedans = plan.touche(_joueur.global_position)
			await _images(1)
		Input.action_release("sauter")
		await _secondes(1.0)
		Input.action_release("avancer")
		if saute:
			_verifier(dedans and _erreurs.is_empty() and _joueur.is_on_floor(), "en plein saut quand le rayon part : il passe par-dessus")
		else:
			_verifier(dedans and _erreurs == ["air.rayon"], "à un pas du bord, en pleine course : il tombe quand même %s" % [_erreurs])


func _tester_le_sceau() -> void:
	print("\n-- Le néant : le sceau --")
	await _dresser(2)
	_poser(Vector3(0.0, 0.0, 9.0))
	_verifier(_combat.lancer("lancer_poignards"), "le joueur lance un sort")
	await _secondes(1.0)
	_combat._recharges.erase("dash")
	_combat.lancer("dash")
	await _secondes(1.0)
	_sorcier._annoncer("sceau")
	await _secondes(2.6)
	_verifier(_combat.recharge_restante("lancer_poignards") > 9.5, "touché : ce sort est effacé 10 s (%.1f)" % _combat.recharge_restante("lancer_poignards"))
	_verifier(_combat.recharge_restante("dash") < 5.0 and _erreurs.is_empty(), "ni le dash, ni la vie")
	_sorcier._annoncer("lances")
	_poser(Vector3(12.0, 0.0, 0.0))
	await _secondes(2.6)
	_sorcier.magies["ombre"].lancer_le_grand()
	_sorcier._annoncer("sceau")
	await _secondes(2.0)
	_parer()
	await _secondes(0.6)
	_verifier(_sorcier._scelles.has("ombre") and not _sorcier._scelles.has("neant"), "paré : il perd la magie d'avant %s" % [_sorcier._scelles])
	_verifier(_sorcier.magies["ombre"].ombres.size() == 1 and _sorcier.magies["ombre"].ombres[0]._figee()
		and _attaques_possibles().all(func(nom: String) -> bool: return _sorcier._magie_de[nom] != "ombre"), "ton ombre se fige, plus de lances")
	_sorcier.sceller("vide")
	_sorcier._avant_bascule = 2.6
	await _secondes(1.0)
	_verifier(not _sorcier.terrain.eclaire() and _sorcier._avant_bascule > 9.0, "vide effacé : la bascule prévue n'a pas lieu")
	await _secondes(9.5)
	_verifier(_sorcier._scelles.is_empty(), "10 s plus tard, tout lui revient")


## Le joueur en [param place], qui regarde vers le milieu ou lui tourne le dos ; l'œil
## s'ouvre, le gong sonne. Rend la part de chaque dalle qui est tombée.
func _un_regard(place: Vector3, de_dos: bool, plongee := -20.0, demi_tour_s := 2.4) -> Array:
	_poser(place)
	_joueur.camera_rig.pitch_pivot.rotation.x = deg_to_rad(plongee)
	await _images(20)
	var avant: Array = _sorcier.terrain.parts()
	_sorcier.magies["neant"].lancer_le_grand()
	await _secondes(demi_tour_s)
	if de_dos:
		_joueur.cap += PI
		_joueur.camera_rig.tourner(PI, 0.0, true)
	await _secondes(3.0 - demi_tour_s + 0.05)
	var apres: Array = _sorcier.terrain.parts()
	return [avant[0] - apres[0], avant[1] - apres[1]]


# Un morceau dont on ne voit qu'un bout tombe en entier.
func _se_voit(dalle: Dalle, camera: Camera3D, point: Vector3) -> bool:
	var i: int = dalle.morceau_sous(dalle.to_local(point)) if dalle.has_method("morceau_sous") else -1
	if i < 0 or camera.is_position_in_frustum(point):
		return camera.is_position_in_frustum(point)
	var tour: PackedVector3Array = dalle.contours(PackedInt32Array([i]))[0]
	for j in tour.size():
		for part: float in [0.0, 0.25, 0.5, 0.75]:
			if camera.is_position_in_frustum(dalle.to_global(tour[j].lerp(tour[(j + 1) % tour.size()], part))):
				return true
	return false


## Un peu après le gong, s'il le regarde encore, tout ce que montre l'écran tombe, et rien
## d'autre ; s'il ne le regarde plus, rien ne tombe.
func _tester_le_regard() -> void:
	print("\n-- Le néant : le regard --")
	var notes := []
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if "regard " in ligne:
			notes.append(ligne))
	for de_dos: bool in [false, true]:
		await _dresser(2)
		var neant: Node3D = _sorcier.magies["neant"]
		var terrain: Node3D = _sorcier.terrain
		_poser(Vector3(0.0, 0.0, 12.0))
		await _images(20)
		neant.lancer_le_grand()
		await _secondes(1.0)
		_verifier(terrain.parts() == [1.0, 1.0], "pendant que l'œil s'ouvre, le sol tient")
		if de_dos:
			_joueur.cap += PI
			_joueur.camera_rig.tourner(PI, 0.0, true)
		await _secondes(1.75)
		if de_dos:
			_verifier(neant._allumees.is_empty() and terrain.parts() == [1.0, 1.0], "de dos, au gong : rien ne s'éclaire")
			notes.clear()
			await _secondes(0.32)
			_verifier(terrain.parts() == [1.0, 1.0] and terrain.porte(_joueur.global_position),
				"de dos : rien ne tombe, sur aucune des deux dalles (%s)" % [terrain.parts()])
			_verifier(notes.any(func(n: String) -> bool: return "rien ne tombe" in n and "° de lui" in n),
				"le journal dit l'angle de la caméra et que rien ne tombe (%s)" % [notes])
			_verifier(not neant.l_occupe() and neant._allumees.is_empty(), "il reprend aussitôt ses attaques")
			await _secondes(0.5)
			_verifier(_joueur.global_position.y > HAUT.y - 0.2, "le joueur reste debout")
			continue
		_verifier(neant._allumees.size() == 2 and terrain.parts() == [1.0, 1.0], "au gong, ce qui va tomber s'éclaire")
		await _secondes(0.2)
		var camera: Camera3D = _joueur.camera_rig.get_node("PitchPivot/SpringArm3D/Camera3D")
		var vus := {}
		# Ce qui tient, même vu : sous lui, au pied des arches.
		var tient := {terrain.bas: neant.ce_qui_se_voit()[0][2] + terrain.bas.protegees, terrain.haut: terrain.haut.protegees}
		for dalle: Dalle in [terrain.bas, terrain.haut]:
			for i in 600:
				var point: Vector3 = (terrain.global_position if dalle == terrain.bas else terrain.global_position + Vector3.UP * 16.4) \
					+ Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * sqrt(randf()) * 29.0
				if not dalle.frappe(tient[dalle], dalle.to_local(point)):
					vus[[dalle, point]] = _se_voit(dalle, camera, point)
		await _secondes(0.12)
		var justes := vus.keys().filter(func(cle: Array) -> bool: return cle[0].porte(cle[0].to_local(cle[1])) != vus[cle]).size()
		_verifier(justes >= vus.size() - 12, "de face : tout morceau qui se voit tombe, rien d'autre (%d points sur %d)" % [justes, vus.size()])
		_verifier(not terrain.porte(_joueur.global_position), "sous ses pieds, le sol part aussi")
		_verifier(notes.any(func(n: String) -> bool: return "il le regarde" in n), "le journal dit qu'il le regardait (%s)" % [notes.slice(-1)])
		_verifier(terrain.tient(_sorcier.global_position, _sorcier.rayon_corps) and _sorcier.moment == _sorcier.Moment.COMBAT and _sorcier.touchable,
			"lui ne tombe pas, et son morceau de sol tient")
		_verifier(not neant.l_occupe() and neant._allumees.is_empty(), "il reprend aussitôt ses attaques")
		await _secondes(0.5)
		_verifier(_joueur.global_position.y < HAUT.y - 0.2, "le joueur tombe")
	# De dos, où qu'il soit, quelle que soit la taille du Sorcier et la hauteur de la vue : rien ne
	# tombe. De face, ce que montre l'écran.
	for taille: float in [2.0, 7.25]:
		for place: float in [6.0, 28.5]:
			for plongee: float in [-20.0, 10.0]:
				await _dresser(2)
				_sorcier.grandir(taille)
				await _secondes(4.0)  # la vue recule
				var cout: Array = await _un_regard(Vector3(0.0, 0.0, place), true, plongee)
				_verifier(cout == [0.0, 0.0], "de dos à %.0f m du milieu, lui haut de %.0f m, vue à %+.0f° : rien ne tombe (%.1f %% en bas, %.1f %% en haut)"
					% [place, taille, plongee, cout[0] * 100.0, cout[1] * 100.0])
		await _dresser(2)
		_sorcier.grandir(taille)
		await _secondes(4.0)
		var face: Array = await _un_regard(Vector3(0.0, 0.0, 14.0), false)
		_verifier(face[0] > 0.05, "de face à 14 m, lui haut de %.0f m : son écran tombe (%.1f %% en bas, %.1f %% en haut)" % [taille, face[0] * 100.0, face[1] * 100.0])
	# Une demi-seconde après le gong, pas plus. À temps, la dalle reste entière ; en retard, elle
	# tombe. 0,40 s avant le gong : le cas d'un premier duel, qui perdait du sol en réussissant.
	for essai: Array in [[0.44, "reussi", "retourné 0,44 s après le gong : à temps"], [0.58, "trop_tard", "retourné 0,58 s après le gong : trop tard"],
			[-0.40, "reussi", "retourné 0,40 s avant le gong : à temps"], [-1.5, "reussi", "retourné bien avant : à temps"]]:
		await _dresser(2)
		var issues := []
		_sorcier.magies["neant"].incantation.issue.connect(func(nom: String) -> void: issues.append(nom))
		_poser(Vector3(0.0, 0.0, 12.0))
		await _images(5)
		var avant: Array = _sorcier.terrain.parts()
		_sorcier.magies["neant"].lancer_le_grand()
		await _secondes(2.5 + float(essai[0]))
		_joueur.camera_rig.tourner(PI, 0.0, true)
		await _secondes(maxf(1.0, 0.7 - float(essai[0])))
		var intacte: bool = _sorcier.terrain.parts() == avant
		_verifier(issues == [essai[1]] and intacte == (essai[1] == "reussi"), "%s %s, la dalle %s" % [essai[2], issues, "intacte" if intacte else "entamée"])
	# Au ras du bord de l'écran, il ne compte pas comme vu : la marge est pour le joueur.
	await _dresser(2)
	_poser(Vector3(0.0, 0.0, 12.0))
	await _images(5)
	var neant_bord: Node3D = _sorcier.magies["neant"]
	neant_bord.lancer_le_grand()
	var camera_bord: Camera3D = _joueur.camera_rig.get_node("PitchPivot/SpringArm3D/Camera3D")
	var largeur: float = camera_bord.get_viewport().get_visible_rect().size.x
	var marge := float(_sorcier.reglages["neant"]["regard"]["bord_ecran"])
	var juge := false
	for pas in 240:
		_joueur.camera_rig.tourner(deg_to_rad(0.4), 0.0, true)
		await _images(1)
		# Le plus loin du bord de tous ses points encore à l'écran : sous la marge, il est au ras.
		var dedans := -1.0
		for part: float in [0.05, 0.5, 0.95]:
			for cote: float in [-1.0, 0.0, 1.0]:
				var point: Vector3 = _sorcier.global_position + Vector3.UP * _sorcier.taille * part + camera_bord.global_basis.x * _sorcier.rayon_corps * cote
				if camera_bord.is_position_in_frustum(point):
					var x := camera_bord.unproject_position(point).x
					dedans = maxf(dedans, minf(x, largeur - x) / largeur)
		if dedans < 0.0:
			break
		if dedans < marge * 0.8:
			_verifier(not neant_bord.incantation.vu(), "au ras du bord (%.1f %% de l'écran), il ne compte pas comme vu" % (dedans * 100.0))
			juge = true
			break
	_verifier(juge, "on l'a bien amené au ras du bord")
	neant_bord.couper()
	# On lui tourne le dos, même tout contre lui ou quand il est au milieu avec nous.
	for place: Vector3 in [Vector3(0.0, 0.0, 3.0), Vector3.ZERO]:
		for taille: float in [2.0, 7.25]:
			await _dresser(2)
			_sorcier.grandir(taille)
			_sorcier.global_position = HAUT + Vector3(-9.0, 0.0, 4.0)
			_poser(place)
			await _images(5)
			_sorcier.magies["neant"].lancer_le_grand()
			var milieu := (_sorcier.global_position - HAUT).length()
			_joueur.cap = atan2(_joueur.global_position.x - _sorcier.global_position.x, _joueur.global_position.z - _sorcier.global_position.z)
			_joueur.camera_rig.rotation.y = _joueur.cap + PI
			await _secondes(3.6)
			_verifier(_joueur.global_position.y > HAUT.y - 0.2 and milieu < 6.5,
				"à %.0f m du milieu, lui haut de %.0f m et à %.1f m du milieu : lui tourner le dos suffit" % [place.length(), taille, milieu])
	_joueur.camera_rig.pitch_pivot.rotation.x = deg_to_rad(-20.0)


func _tester_la_coupure() -> void:
	print("\n-- La barrière coupe tout --")
	await _dresser(4)
	_sorcier.global_position = HAUT + Vector3(6.0, 0.0, 0.0)
	_sorcier.magies["ombre"].lancer_le_grand()
	_sorcier._annoncer("griffe")
	await _secondes(1.0)
	_sorcier.incanter()
	await _images(3)
	_verifier(_sorcier.magies["ombre"].ombres.is_empty() and _sorcier.magies["ombre"].get_child_count() == 0, "ni attaque, ni ombre")
	_verifier(_sorcier.global_position.distance_to(HAUT) < 0.1, "il est revenu au milieu")
	await _secondes(3.0)
	_verifier(_erreurs.is_empty(), "rien ne touche plus")
	_sorcier.se_battre()
	_figer()
	_sorcier._avant_bascule = 0.05
	await _secondes(0.5)
	_sorcier.cesser()
	await _images(2)
	_verifier(not _sorcier.terrain.en_retournement and _sorcier.terrain.bas.global_basis.y.y > 0.999, "une bascule en cours se finit d'un coup, d'aplomb")


func _tester_la_vue() -> void:
	print("\n-- La vue recule quand il grandit --")
	await _dresser(4)
	var vue: Node3D = _joueur.camera_rig
	var avant: float = vue.spring_arm.spring_length
	_sorcier.grandir(10.0)
	await _secondes(5.0)
	var recul := (10.0 - float(_sorcier.reglages["camera"]["des_m"])) * float(_sorcier.reglages["camera"]["recul_par_metre"])
	_verifier(is_equal_approx(vue.spring_arm.spring_length, avant + recul), "à 10 m de haut, la vue est %.0f m plus loin" % recul)
	# Un joueur qui n'a rien réglé : 5 m derrière, 20° de plongée. La barre finit à 8 % du haut.
	vue.spring_arm.spring_length = 5.0 + recul
	vue.pitch_pivot.rotation.x = deg_to_rad(-20.0)
	for taille: float in [5.25, 7.25]:
		_sorcier.grandir(taille)
		await _secondes(4.0)
		var loin: Dictionary = _sorcier.reglages["deplacement"]
		_sorcier.global_position = _joueur.global_position - vue.global_basis.z * Vector3(1, 0, 1) * (float(loin["distance"]) + float(loin["distance_par_metre"]) * taille)
		await _images(3)
		var camera: Camera3D = vue.get_node("PitchPivot/SpringArm3D/Camera3D")
		var tete := camera.unproject_position(_sorcier.global_position + Vector3.UP * taille)
		var part := tete.y / camera.get_viewport().get_visible_rect().size.y
		_verifier(part > 0.08 and part < 0.5, "haut de %.0f m, sa tête est sous sa barre de vie (à %.0f %% du haut)" % [taille, part * 100.0])
	_sorcier.grandir(10.0)
	await _secondes(5.0)
	avant = vue.spring_arm.spring_length - recul
	vue._zoomer(-vue.zoom_pas)
	_verifier(is_equal_approx(vue.spring_arm.spring_length, avant + recul - vue.zoom_pas), "la molette marche toujours")
	_neant.free()
	_neant = null
	_verifier(is_equal_approx(vue.spring_arm.spring_length, avant - vue.zoom_pas) and is_zero_approx(vue.recul_ajoute), "combat fini : la vue du joueur est rendue")


## Coupé pendant qu'une zone et sa jaune s'annoncent ensemble : il ne reste rien des deux.
func _tester_la_suite() -> void:
	print("\n-- Une jaune à la suite d'une zone --")
	seed(5)
	await _dresser(4, true)
	for i in 40 * 60:
		await _images(1)
		_personnage.restaurer_tout()
		if _joueur.global_position.y < HAUT.y - 1.0:
			_poser(_sorcier.terrain.place_sure(HAUT) - HAUT)
		if _sorcier._suite.get("annoncee", false):
			break
	var jaune: Array = _sorcier.jaune_annoncee()
	_verifier(_sorcier._sorte == "rouge" and jaune.size() == 2 and _sorcier._magie_de[jaune[0]] != _sorcier._magie_en_cours,
		"%s s'annonce pendant %s, d'une autre magie" % [jaune, _sorcier._attaque])
	_sorcier.incanter()
	await _images(3)
	_verifier(_sorcier.jaune_annoncee().is_empty() and _sorcier.magies.values().all(func(magie: Node3D) -> bool: return magie._dessins.is_empty()),
		"la barrière coupe les deux")
	_oublier()
	await _secondes(3.0)
	_verifier(_erreurs.is_empty(), "et plus rien ne tombe %s" % [_erreurs])


## Il joue seul deux minutes à chaque duel, comme en vrai, et une au dernier assaut. On note
## chaque attaque et chaque bascule.
# Le premier duel apprend les règles : quel que soit le tirage, en 20 s le rayon a effacé
# du sol et la gravité s'est retournée.
func _tester_l_ouverture() -> void:
	print("\n-- L'ouverture du premier duel --")
	for graine in 4:
		seed(graine)
		await _dresser(0, true)
		var terrain: Node3D = _sorcier.terrain
		var pleine: float = terrain.bas.surface()
		var rayon := [JAMAIS, 0.0]  # quand, et combien de m² il a effacés
		var bascule := JAMAIS
		for i in 45 * 60:
			await _images(1)
			_personnage.restaurer_tout()
			if _joueur.global_position.y < HAUT.y - 1.0:
				_poser(terrain.place_sure(HAUT) - HAUT)
			if terrain.fois == 0 and rayon[0] == JAMAIS and terrain.bas.surface() < pleine - 1.0:
				rayon = [i / 60.0 if _sorcier.attaque_en_cours() == "rayon" else JAMAIS, pleine - terrain.bas.surface()]
			if terrain.fois > 0 and bascule == JAMAIS:
				bascule = i / 60.0
		_verifier(rayon[0] < 20.0 and rayon[1] > 40.0 and bascule < 20.0 and terrain.fois >= 2,
			"tirage %d : le rayon efface %.0f m² à %.1f s, la gravité se retourne à %.1f s, %d fois en 45 s" % [
				graine, rayon[1], rayon[0], bascule, terrain.fois])


# Comme un joueur qui a compris l'œil : au bord, le dos tourné, son écran ne montre presque
# rien à faire tomber. Sinon une dalle s'use d'un coup, et ses zones attendent l'autre.
func _tourner_le_dos(angle: float) -> void:
	var dehors := Vector3(cos(angle), 0.0, sin(angle))
	if ((_joueur.global_position - HAUT) * Vector3(1, 0, 1)).length() < 24.0:
		_poser(_sorcier.terrain.place_sure(HAUT + dehors * 28.5) - HAUT)
	dehors = ((_joueur.global_position - HAUT) * Vector3(1, 0, 1)).normalized()
	_joueur.camera_rig.rotation.y = atan2(-dehors.x, -dehors.z)


## Coupé en deux morceaux : le début et les duels 1 à 3 (le_rythme), puis les duels 4 à 6 (le_rythme_fin). Chaque
## duel a son propre tirage : les jouer à part ne change rien à ce qu'ils vérifient.
func _tester_le_rythme(graine := 7, duels := [0, 1, 2]) -> void:
	print("\n-- Le rythme --" if 0 in duels else "\n-- Le rythme : les duels 4 à 6 --")
	seed(graine)
	if 0 in duels:
		await _dresser(0, false)
		for magie: Node3D in _sorcier.magies.values():
			for attaque: String in magie.attaques("rouge") + magie.attaques("jaune"):
				_verifier(magie.has_method("_annoncer_" + attaque) and magie.has_method("_frapper_" + attaque), "%s sait s'annoncer et frapper" % attaque)
		for phase in 5:
			await _dresser(phase)
			_verifier(_sorcier._attaques("zone").size() == 4 and _sorcier._attaques("rouge").size() == 1 and _sorcier._attaques("jaune").size() == 4
				and _sorcier.reglages["phases"][phase]["grands"].size() == 2, "duel %d : ses neuf attaques et ses deux grands sorts" % (phase + 1))
		_sorcier._sacs.clear()
		var tirees := []
		for i in 100:
			tirees.append(_sorcier._tirer_une("zone")[0])
		_verifier(_sorcier._attaques("zone").all(func(nom: String) -> bool: return absi(tirees.count(nom) - (40 if nom == "rayon" else 20)) <= 2),
			"le rayon sort deux fois plus que les trois autres qui cassent le sol : %d fois sur 100" % tirees.count("rayon"))
		_verifier(range(1, 100).all(func(k: int) -> bool: return tirees[k] != tirees[k - 1]), "jamais deux fois de suite le même")
		# Celle du sac est impossible : il en prend une autre, mais pas celle qu'il vient de lancer.
		_sorcier._lancee["zone"] = "implosion"
		_sorcier._derniere["zone"] = "rayon"
		_verifier(range(20).all(func(_k: int) -> bool: return _sorcier._une_autre("zone") not in ["implosion", ""]),
			"celle qui en remplace une autre n'est jamais celle qu'il vient de lancer")
		_sorcier._lancee.clear()
	for phase: int in duels:
		seed(graine + 10 * phase)  # chaque duel a son tirage, quoi qu'aient tiré ceux d'avant
		await _dresser(phase, true)
		var fiche: Dictionary = _sorcier.reglages["phases"][phase]
		var vues := {}
		var jaunes: Array = []
		var lueurs := []  # quand le violet s'allume
		var pendant_la_lueur := 0
		var vide := 0
		var plus_long_vide := 0
		var avant := ""
		var eclairait := false
		var grands := {}
		var cycles: Array = [""]  # une lettre par attaque, coupé après chaque jaune
		var bascules := []    # quand la dalle se pose
		var yeux := []        # quand l'œil s'ouvre
		var zones := []       # quand il casse le sol
		var noms_zones := []  # et avec quoi
		var suite := []       # toutes, dans l'ordre
		var de_trop := []     # l'écart, quand il a cassé la dalle déjà la plus usée
		var tournait := false
		var oeil := false
		var nom_avant := ""
		var suivait := false
		var suites := []      # une jaune annoncée pendant une zone : [depuis quand on voit la zone, l'écart entre les deux coups]
		var secondes: int = [182, 122, 122, 122, 122, 62][phase]  # au premier duel, peu de bascules : plus long, pour une vraie moyenne
		for i in secondes * 60:
			await _images(1)
			if i % 6 == 0:  # il court en rond : ni chute, ni place fixe
				_personnage.restaurer_tout()
				var angle := i / 60.0 * 0.5
				if _sorcier.magies["neant"].l_occupe():
					_tourner_le_dos(angle)
				elif _joueur.global_position.y < HAUT.y - 1.0 or not _sorcier.terrain.porte(_joueur.global_position):
					_poser(_sorcier.terrain.place_sure(HAUT) - HAUT)
				elif not _sorcier.terrain.en_retournement and _joueur.is_on_floor():
					var but: Vector3 = _sorcier.terrain.place_sure(HAUT + Vector3(cos(angle), 0.0, sin(angle)) * 12.0)
					_joueur.global_position = _joueur.global_position.move_toward(but, 1.0)
			var sorte: String = _sorcier._sorte
			var eclaire: bool = _sorcier.terrain.eclaire()
			var suit: bool = _sorcier._suite.get("annoncee", false)
			if suit and not suivait:
				suites.append([_sorcier._temps_de(_sorcier._attaque)[0] - _sorcier._reste, _sorcier._suite["reste"] - _sorcier._reste])
			suivait = suit
			if sorte != "" and (avant == "" or _sorcier._attaque != nom_avant):
				vues[_sorcier._attaque] = vues.get(_sorcier._attaque, 0) + 1
				cycles[-1] += _sorcier._attaque + " "
				if _sorcier.sorte_de(_sorcier._attaque) == "zone":
					zones.append(i / 60.0)
					noms_zones.append(_sorcier._attaque)
					var restes: Array = _sorcier.terrain.parts()
					if restes[1] - restes[0] > 0.021:
						de_trop.append(restes)
				suite.append(_sorcier._attaque)
				if sorte == "jaune":
					cycles.append("")
					jaunes.append(i / 60.0 + _sorcier._reste)  # l'instant du coup
			pendant_la_lueur += int(sorte != "" and eclaire)
			if eclaire and not eclairait:
				lueurs.append(i / 60.0)
			if not _sorcier.magies["ombre"].ombres.is_empty():
				grands["ombre"] = true
			if _sorcier.magies["neant"].l_occupe():
				if not oeil:
					yeux.append(i / 60.0)
				grands["neant"] = true
			oeil = _sorcier.magies["neant"].l_occupe()
			var occupe: bool = sorte != "" or eclaire or _sorcier.terrain.en_retournement or _sorcier.magies["neant"].l_occupe() \
				or _sorcier.moment != _sorcier.Moment.COMBAT
			vide = 0 if occupe else vide + 1
			plus_long_vide = maxi(plus_long_vide, vide)
			if tournait and not _sorcier.terrain.en_retournement:
				bascules.append(i / 60.0)
			tournait = _sorcier.terrain.en_retournement
			avant = sorte
			nom_avant = _sorcier._attaque
			eclairait = eclaire
		print("        phase %d : %s, jaunes à %s, %d bascule(s), sol %s, grands %s, plus long calme %.1f s" % [
			phase + 1, vues, jaunes, lueurs.size(), _sorcier.terrain.parts(), grands.keys(), plus_long_vide / 60.0])
		_verifier(vues.keys().all(func(nom: String) -> bool: return _sorcier._magie_de[nom] in fiche["magies"]) and vues.size() >= 6,
			"phase %d : %d attaques différentes en %d s" % [phase + 1, vues.size(), secondes])
		_verifier(range(1, jaunes.size()).all(func(k: int) -> bool: return jaunes[k] - jaunes[k - 1] >= 7.49), "au moins 7,5 s entre deux jaunes")
		_verifier(range(1, cycles.size()).all(func(k: int) -> bool: return cycles[k] != cycles[k - 1]), "jamais deux cycles pareils de suite %s" % [cycles])
		var ecarts := range(1, lueurs.size()).map(func(k: int) -> float: return snappedf(lueurs[k] - lueurs[k - 1], 0.1))
		_verifier(lueurs.is_empty() if _sorcier.bascule_s() == 0.0 else lueurs.size() >= 2 and ecarts.all(func(ecart: float) -> bool:
			return ecart >= _sorcier.bascule_s() - 0.1), "bascule toutes les %.0f s au moins : %s" % [_sorcier.bascule_s(), ecarts])
		_verifier(pendant_la_lueur == 0, "aucune attaque pendant la lueur")
		# Un passage pris par l'œil ne compte pas : c'est lui qui casse le sol, une zone n'a plus la place.
		var dedans := func(k: int, t: float) -> bool: return t >= bascules[k - 1] and t < bascules[k]
		var sans_oeil := range(1, bascules.size()).filter(func(k: int) -> bool:
			return not yeux.any(func(t: float) -> bool: return dedans.call(k, t)))
		var passages := sans_oeil.map(func(k: int) -> int:
			return zones.filter(func(t: float) -> bool: return dedans.call(k, t)).size())
		var permis: Array = _sorcier.reglages["rythme"]["zones_par_passage"][phase]
		var voulu: float = permis.reduce(func(total: float, n: float) -> float: return total + n, 0.0) / permis.size()
		var fait: float = float(passages.reduce(func(total: int, n: int) -> int: return total + n, 0)) / maxi(passages.size(), 1)
		_verifier(passages.all(func(n: int) -> bool: return n <= 2) and (passages.is_empty() or fait >= voulu * 0.7 and fait <= voulu * 1.3),
			"zones entre deux bascules : %s, soit %.2f en moyenne (%.2f voulu) ; %d passage(s) pris par l'œil" % [passages, fait, voulu, yeux.size()])
		_verifier(_sorcier.bascule_s() == 0.0 or de_trop.is_empty(), "il ne casse jamais la dalle déjà la plus usée %s ; à la fin, en %% : %s" % [de_trop,
			_sorcier.terrain.parts().map(func(part: float) -> int: return roundi(part * 100.0))])
		var attentes := range(1, zones.size()).map(func(k: int) -> float: return snappedf(zones[k] - zones[k - 1], 0.1))
		# Quatre passages de suite au plus : l'œil en prend, et une zone attend l'autre dalle quand
		# celle-ci est la plus usée. Mesuré sur plusieurs tirages : 37 s au pire.
		_verifier(attentes.all(func(t: float) -> bool: return t < 40.0), "il casse le sol %d fois en %d s, à %s s d'écart" % [zones.size(), secondes, attentes])
		# Là où la gravité se retourne trop vite pour deux attaques, une jaune suit la zone.
		var suite_ici: bool = _sorcier.reglages["rythme"]["suite"]["duels"][phase]
		_verifier(suites.is_empty() != suite_ici and suites.all(func(s: Array) -> bool: return s[0] >= 0.49 and s[1] >= 0.49),
			"une jaune à la suite d'une zone : %d fois ; la zone se voit depuis 0,5 s, et les deux coups ont 0,5 s d'écart %s" % [suites.size(),
				suites.map(func(s: Array) -> Array: return [snappedf(s[0], 0.01), snappedf(s[1], 0.01)])])
		if suite_ici:
			_verifier(jaunes.size() >= secondes / 25 and _sorcier._attaques("jaune").all(func(nom: String) -> bool: return vues.has(nom)),
				"à parer : %d fois en %d s, les quatre %s" % [jaunes.size(), secondes, vues])
		_verifier(range(1, noms_zones.size()).all(func(k: int) -> bool: return noms_zones[k] != noms_zones[k - 1]), "jamais deux rayons de suite, même avec une autre attaque entre les deux %s" % [noms_zones])
		var repetees := range(1, suite.size()).filter(func(k: int) -> bool: return suite[k] == suite[k - 1]).size()
		print("        %d attaques : %d qui cassent, %d à esquiver sans casse, %d à parer ; %d répétition(s) immédiate(s)" % [
			suite.size(), zones.size(), suite.count("cercle"), jaunes.size(), repetees])
		_verifier(plus_long_vide <= 155, "jamais plus de 2,5 s de calme")
		_verifier(fiche["grands"].size() == 0 or not grands.is_empty(), "un grand sort au moins %s" % [grands.keys()])


func _tester_le_rythme_fin() -> void:
	await _tester_le_rythme(7, [3, 4, 5])


## Ce que le Sorcier regarde dans combat_final.gd.
class FauxCombat extends Node3D:
	var fantomes: Fantomes


# Trois fantômes, dont celui du Phénix : son attaque se pare aussi.
func _tester_les_fantomes(graine := 7) -> void:
	print("\n-- Avec les fantômes --")
	seed(graine)
	await _dresser(3, true)
	var combat := _ajouter_des_fantomes(["air", "eau", "feu"])
	var phenix: Fantome = combat.fantomes.de("feu")
	var coups := []  # [seconde où il faut parer, par qui]
	var avant := ""
	var attaquait := false
	for i in 150 * 60:
		await _images(1)
		_personnage.restaurer_tout()
		if _joueur.global_position.y < HAUT.y - 1.0 or not _sorcier.terrain.porte(_joueur.global_position):
			_poser(_sorcier.terrain.place_sure(HAUT) - HAUT)
		if _sorcier._sorte == "jaune" and avant != "jaune":
			coups.append([i / 60.0 + 2.5, "lui"])
		if phenix.en_attaque() and not attaquait:
			coups.append([i / 60.0 + 2.5, "fantôme"])
		avant = _sorcier._sorte
		attaquait = phenix.en_attaque()
	print("        à parer : ", coups)
	var nombre := func(qui: String) -> int: return coups.filter(func(coup: Array) -> bool: return coup[1] == qui).size()
	# Selon le tirage, lui demande deux à cinq parades en 150 s.
	_verifier(nombre.call("fantôme") >= 2 and nombre.call("lui") >= 2, "le Sorcier et le fantôme demandent tous deux de parer")
	_verifier(range(1, coups.size()).all(func(k: int) -> bool: return coups[k][0] - coups[k - 1][0] >= 7.4),
		"toujours le temps de relever le bouclier entre deux")


## Pendant le demi-tour, le joueur est emporté : il ne pourrait rien esquiver.
func _tester_les_fantomes_attendent() -> void:
	print("\n-- Les fantômes attendent la fin d'un demi-tour --")
	for element: String in ReglagesBossFinal.ELEMENTS:
		var duree: float = await _tour_avant_un_demi_tour(element, true, 0.1)
		_verifier(duree > 0.0 and duree < 7.0, "%s : son tour vient trop tard, il attaque après le demi-tour (%.1f s plus tard)" % [element, duree])
	_verifier(await _tour_avant_un_demi_tour("air", true, -0.1) < 0.1, "s'il a le temps de finir avant, il n'attend pas")
	_verifier(await _tour_avant_un_demi_tour("air", false, 0.1) < 0.1, "réglage « fantomes_attendent » à false : il attaque sans attendre")


# Son tour vient quand il manque [param manque] s avant la bascule pour finir son attaque.
# Rend les secondes attendues, ou -1 s'il attaquait pendant le demi-tour.
func _tour_avant_un_demi_tour(element: String, attendent: bool, manque: float) -> float:
	await _dresser(2)
	var fantomes := _ajouter_des_fantomes([element]).fantomes
	_sorcier.reglages["bascule"]["fantomes_attendent"] = attendent
	_sorcier._avant_bascule = float(_sorcier.reglages["bascule"]["fantomes_s"][element]) - manque
	fantomes._attente = 0.0
	for i in 10 * 60:
		await _images(1)
		if fantomes.de(element).en_attaque():
			return -1.0 if _sorcier.terrain.en_retournement else i / 60.0
	return INF


func _ajouter_des_fantomes(elements: Array, mannequins := true) -> FauxCombat:
	# Dans le jeu, il n'y a qu'un combat sur la carte : celui-ci prend la place du sien.
	for autre in get_nodes_in_group("boss_final"):
		autre.remove_from_group("boss_final")
	var combat := FauxCombat.new()
	combat.add_to_group("boss_final")
	combat.fantomes = Fantomes.new()
	combat.fantomes.mannequins = mannequins
	combat.fantomes.joueurs = [_joueur]
	combat.add_child(combat.fantomes)
	_neant.add_child(combat)
	for element: String in elements:
		combat.fantomes.ajouter(element, HAUT + Vector3(0.0, 5.0, -20.0))
	combat.fantomes.activer(true)
	combat.fantomes.permis = _sorcier._fantome_permis  # dans le vrai combat : à se_battre()
	return combat
