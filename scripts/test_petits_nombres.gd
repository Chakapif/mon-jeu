extends "res://scripts/test_chiffres_degats.gd"
## =============================================================================
## test_petits_nombres.gd — Jeanzantest : petits nombres, et un seul total dans la foule
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_petits_nombres.gd

const Effets := preload("res://scripts/effets_danger.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")

const SOL := 60.0
const RAYON_ROUGE := 5.0
const DEMI_ANGLE := 50.0
const DEMI_LIGNE := 0.3


func _lancer() -> void:
	_debug = root.get_node("Debug")
	await _ouvrir("jeanzantest")
	_verifier(_affichage != null, "posé sur Jeanzantest")
	if _affichage != null:
		await _tester_un_coup()
		await _tester_le_groupe()
		await _tester_un_long_sort()
		await _tester_ce_qu_on_ne_cache_pas()
		await _tester_la_barre_du_chateau()
		await _tester_le_plafond()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _foule(nombre: int, ecart := 1.5) -> Array:
	var foule: Array = []
	for i in nombre:
		foule.append(_squelette(Vector3((i % 5 - 2) * ecart, SOL, (i / 5 - 2) * ecart), 100000))
	return foule


func _toucher(cibles: Array, degats: int, sort: String, critique := false) -> void:
	for cible: Node3D in cibles:
		root.get_node("Joueur").coup_donne.emit(cible, sort, degats, degats, "", critique)


func _textes() -> Array:
	return _actifs().map(func(c: RefCounted) -> String: return c.texte)


# Du milieu du nombre à celui de la barre de vie de son ennemi, en pixels.
func _loin_du_sien(chiffre: RefCounted, cadre: Rect2) -> float:
	return cadre.get_center().distance_to(_barre_a_l_ecran(chiffre.cible).get_center())


func _liberer(foule: Array) -> void:
	for ennemi: Node3D in foule:
		ennemi.free()


func _tester_un_coup() -> void:
	print("-- Un coup --")
	var cible := _squelette(Vector3(0, SOL, 0), 1000)
	_regarder(Vector3(0, SOL + 2, 6), Vector3(0, SOL + 1, 0))
	await _images(2)
	var de_l_essai: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/chiffres_degats.json"))["styles"]
	for essai in [["coup_simple", 60, "sort"], ["coup_brutal", 300, "fort"], ["auto_attaque", 50, "auto"]]:
		_toucher([cible], essai[1], essai[0])
		await _images(1)
		var chiffre = _actifs()[0] if _actifs().size() == 1 else null
		_verifier(chiffre != null and chiffre.texte == str(essai[1]) and chiffre.couleur == Color.WHITE
			and chiffre.taille < de_l_essai[essai[2]]["taille"] and chiffre.ecran != Vector2.INF,
			"%s : %s, blanc, %d pixels au lieu de %d" % [essai[0], _textes(), chiffre.taille if chiffre != null else 0, de_l_essai[essai[2]]["taille"]])
		await _images(40)
		_verifier(_actifs().is_empty(), "effacé en moins de 0,7 s")
		await _vider()
	_toucher([cible], 200, "coup_simple", true)
	await _images(1)
	var dore = _actifs()[0] if _actifs().size() == 1 else null
	_verifier(dore != null and dore.texte == "200!" and dore.couleur == Color("ffe98a") and dore.taille == int(de_l_essai["critique"]["taille"]),
		"critique : doré, comme avant %s" % [_textes()])
	await _vider()
	cible.free()


func _tester_le_groupe() -> void:
	print("-- Un coup dans un groupe --")
	var foule := _foule(20)
	_regarder(Vector3(0, SOL + 5, 11), Vector3(0, SOL + 1, 0))
	await _images(2)
	_toucher(foule.slice(0, 5), 120, "boule_de_feu")
	await _images(1)
	_verifier(_textes() == ["120", "120", "120", "120", "120"], "5 ennemis : chacun le sien %s" % [_textes()])
	await _vider()
	_toucher(foule, 240, "boule_de_feu")
	await _images(1)
	_verifier(_textes() == ["4 800"], "20 ennemis : un seul total %s" % [_textes()])
	if _actifs().size() == 1:
		var milieu := Vector3.ZERO
		for ennemi: Node3D in foule:
			milieu += ennemi.global_position / foule.size()
		var ecart: float = absf(_actifs()[0].ecran.x - _camera.unproject_position(milieu).x)
		_verifier(_actifs()[0].ecran != Vector2.INF and ecart < 60.0 and _actifs()[0].couleur == Color.WHITE,
			"au milieu du groupe, à %.0f pixels près" % ecart)
	await _images(50)
	_verifier(_actifs().is_empty(), "puis il s'efface")
	await _vider()
	_liberer(foule)


func _tester_un_long_sort() -> void:
	print("-- Seize météores --")
	var foule := _foule(25)
	await _images(2)
	var pire := 0
	var premier = null
	var meme := true
	for impact in 16:
		# Chacun touche huit ennemis, jamais les mêmes que le précédent.
		var touches: Array = []
		for i in 8:
			touches.append(foule[(impact * 3 + i) % 25])
		_toucher(touches, 130, "pluie_meteores")
		for i in 19:
			await process_frame
			pire = maxi(pire, _actifs().size())
			if premier == null and not _actifs().is_empty():
				premier = _actifs()[0]
			meme = meme and _actifs().has(premier)
	_verifier(pire == 1 and meme and _textes() == ["16 640"], "un seul total du premier au dernier, %d au plus : %s" % [pire, _textes()])
	await _images(75)
	_verifier(_actifs().is_empty(), "il s'efface peu après le dernier")
	_toucher(foule.slice(0, 8), 130, "pluie_meteores")
	await _images(1)
	_verifier(_textes() == ["1 040"], "le sort suivant repart de zéro %s" % [_textes()])
	await _vider()
	_liberer(foule)


# Vrai si, à l'écran, [param point] montre le sol de la zone rouge ou de la ligne jaune.
func _sur_une_zone(point: Vector2) -> bool:
	var ou = Plane(Vector3.UP, SOL).intersects_ray(_camera.project_ray_origin(point), _camera.project_ray_normal(point))
	if ou == null:
		return false
	var dans_le_cone: bool = Vector2(ou.x, ou.z).length() <= RAYON_ROUGE - 0.1 \
		and absf(Vector2(0, 1).angle_to(Vector2(ou.x, ou.z))) <= deg_to_rad(DEMI_ANGLE - 2.0)
	return dans_le_cone or absf(ou.x + 4.0) <= DEMI_LIGNE and absf(ou.z) <= 8.0


func _tester_ce_qu_on_ne_cache_pas() -> void:
	print("-- Barres de vie, zone rouge, ligne jaune --")
	var foule := _foule(25)
	var brute := _squelette(Vector3(0, SOL, 0), 100000)
	Effets.cone(brute, Vector3.BACK, RAYON_ROUGE, DEMI_ANGLE, Color.RED)
	var ligne := MeshInstance3D.new()
	ligne.mesh = PlaneMesh.new()
	ligne.mesh.size = Vector2(DEMI_LIGNE * 2.0, 16.0)
	ligne.add_to_group("lignes_de_tir")
	current_scene.add_child(ligne)
	ligne.global_position = Vector3(-4.0, SOL + 0.05, 0.0)
	var couverts := {"barres": 0, "zones": 0}
	var dehors := 0
	var loin := 0.0
	var poses := 0
	var voulus := 0
	# Les deux dernières : la foule au bord de l'écran, à droite puis à gauche.
	for vue in [[Vector3(0, 5, 11), 0.0], [Vector3(3, 3, 8), 0.0], [Vector3(-6, 9, 6), 0.0], [Vector3(0, 5, 11), -13.5], [Vector3(0, 5, 11), 13.5]]:
		_regarder(vue[0] + Vector3(0, SOL, 0), Vector3(vue[1], SOL + 1, 0))
		await _images(2)
		for essai in [[foule, "boule_de_feu"], [foule.slice(20, 25), "coup_simple"], [foule.slice(0, 3), "tir_puissant"]]:
			_toucher(essai[0], 135, essai[1])
			for image in 30:
				await process_frame
				for chiffre in _actifs():
					voulus += 1
					if chiffre.ecran == Vector2.INF:
						continue
					poses += 1
					var cadre := Rect2(chiffre.ecran.x - chiffre.largeur / 2.0, chiffre.ecran.y - chiffre.taille * 0.75,
						chiffre.largeur, chiffre.taille * 0.75)
					if not Rect2(Vector2.ZERO, _affichage._dessin.size).encloses(cadre):
						dehors += 1
					if chiffre.genre != "total":
						loin = maxf(loin, _loin_du_sien(chiffre, cadre))
					if foule.any(func(e: Node3D) -> bool: return cadre.intersects(_barre_a_l_ecran(e))):
						couverts["barres"] += 1
					for i in 9:
						if _sur_une_zone(cadre.position + cadre.size * Vector2(i % 3, i / 3) / 2.0):
							couverts["zones"] += 1
							break
			await _vider()
	_verifier(couverts == {"barres": 0, "zones": 0}, "sur %d nombres posés, cachent : %s" % [poses, couverts])
	_verifier(dehors == 0, "%d hors de l'écran" % dehors)
	_verifier(loin <= 120.0, "chacun près de son ennemi : %.0f pixels au pire" % loin)
	_verifier(poses > voulus / 2, "la plupart trouvent une place : %d sur %d" % [poses, voulus])
	ligne.free()
	brute.free()
	_liberer(foule)


func _tester_la_barre_du_chateau() -> void:
	print("-- La barre du château, en haut de l'écran --")
	var chateau := BarreBoss.new()
	current_scene.add_child(chateau)
	chateau.definir("Château", 1000)
	chateau.visible = true
	var cible := _squelette(Vector3(0, SOL, 0), 100000)
	var derriere := 0
	var sans_place := 0
	var vus := 0
	var dehors := 0
	for essai in 24:  # il passe du haut de l'écran à dessous la barre, au milieu puis au bord droit
		var au_bord := essai >= 12
		if au_bord:
			chateau.cadre.offset_left = 0.0
			chateau.cadre.offset_right = 640.0
		_regarder(Vector3(0, SOL + 2, 6), Vector3(0, SOL - 1.6 + (essai % 12) * 0.15, 0))
		while au_bord and _barre_a_l_ecran(cible).get_center().x < _affichage._dessin.size.x - 45.0:
			_camera.global_rotate(Vector3.UP, 0.01)
		await _images(2)
		_toucher([cible], 60, "coup_simple")
		for image in 30:
			await process_frame
			for chiffre in _actifs():
				if chiffre.ecran == Vector2.INF:
					sans_place += 1
					continue
				vus += 1
				var cadre := Rect2(chiffre.ecran.x - chiffre.largeur / 2.0, chiffre.ecran.y - chiffre.taille * 0.75,
					chiffre.largeur, chiffre.taille * 0.75)
				if not Rect2(Vector2.ZERO, _affichage._dessin.size).encloses(cadre):
					dehors += 1
				if cadre.intersects(chateau.cadre.get_global_rect()):
					derriere += 1
		await _vider()
	_verifier(derriere == 0 and vus > 600 and sans_place == 0, "%d nombres vus, %d derrière elle, %d sans place" % [vus, derriere, sans_place])
	_verifier(dehors == 0, "%d hors de l'écran" % dehors)
	cible.free()
	chateau.free()


func _tester_le_plafond() -> void:
	print("-- Trop de coups à la fois --")
	var foule := _foule(25)
	_regarder(Vector3(0, SOL + 5, 11), Vector3(0, SOL + 1, 0))
	await _images(2)
	_toucher(foule, 100, "pluie_meteores")
	var pire := 0
	for i in 60:
		_toucher([foule[i % 25]], 60, "sort_%d" % i)
		await _images(1)
		pire = maxi(pire, _actifs().size())
	_verifier(pire <= 12, "60 coups différents en une seconde : %d nombres au plus" % pire)
	_toucher(foule, 100, "pluie_fleches")
	for i in 20:
		_toucher([foule[i]], 60, "autre_%d" % i)
	_verifier(_textes().has("2 500"), "le total d'une foule ne cède pas sa place")
	await _vider()
	_liberer(foule)
