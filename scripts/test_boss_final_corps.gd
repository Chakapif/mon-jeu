extends SceneTree
## =============================================================================
## test_boss_final_corps.gd — Le corps du Sorcier : son allure change, pas le combat
## =============================================================================
##     godot --headless --path . --fixed-fps 60 -s scripts/test_boss_final_corps.gd

const Corps := preload("res://scripts/boss_final/sorcier/corps_sorcier.gd")
const SorcierSimple := preload("res://scripts/boss_final/ossature/sorcier_simple.gd")
## Par duel : sa taille, la grosseur de ce qu'on touche, la hauteur que l'on vise. Le corps que
## l'on voit ne les change pas : elles ne viennent que de « sorcier », dans ossature.json.
const ZONES := [[3.00, 0.660, 2.55], [3.82, 0.840, 3.24], [4.86, 1.068, 4.13],
	[6.18, 1.359, 5.25], [7.86, 1.729, 6.68], [10.00, 2.200, 8.50]]

var _erreurs := 0
var _sorcier: SorcierCombat
var _corps: Node3D
var _fiche := Corps.fiche()
var _cape_ici := {}  # os de la cape -> sa place : Godot ne la donne qu'au moment où il la calcule


func _init() -> void:
	_tout.call_deferred()


func _tout() -> void:
	var monde := Node3D.new()
	root.add_child(monde)
	current_scene = monde
	_sorcier = SorcierSimple.new()
	monde.add_child(_sorcier)
	_corps = _sorcier.apparence
	_corps.find_children("*", "SpringBoneSimulator3D", true, false)[0].modification_processed.connect(_relever_la_cape)
	await _attendre(0.2)
	await _zones_de_coup()
	await _gestes()
	await _attentes()
	await _coup_a_l_heure()
	await _marche()
	await _fissures()
	await _cape()
	_etoffe()
	await _fin()
	print("test_boss_final_corps : %s" % ("OK" if _erreurs == 0 else "%d ERREURS" % _erreurs))
	quit(0 if _erreurs == 0 else 1)


func _verifier(vrai: bool, quoi: String) -> void:
	print("  [%s] %s" % ["OK" if vrai else "ERREUR", quoi])
	if not vrai:
		_erreurs += 1


func _attendre(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		await process_frame


func _zones_de_coup() -> void:
	var regles: Dictionary = ReglagesBossFinal.lire("ossature")["sorcier"]
	for duel in ZONES.size():
		_sorcier.elements = range(duel)
		_sorcier.grandir(float(regles["taille"]) * pow(float(regles["grandit"]), duel))
		var forme: SphereShape3D = _sorcier.find_children("*", "CollisionShape3D", false, false)[0].shape
		var ici := [_sorcier.taille, forme.radius, _sorcier.hauteur_visee]
		var ecarts := range(3).map(func(i: int) -> float: return absf(ici[i] - ZONES[duel][i]))
		_verifier(ecarts.max() < 0.01 and is_equal_approx(_sorcier.rayon_corps, ici[1]),
			"duel %d : sa taille et ce qu'on touche, comme prévu (%s)" % [duel + 1, ici])
		# Le corps que l'on voit remplit bien cette zone : ni plus petit, ni plus haut.
		var haut := _hauteur()
		_verifier(absf(haut / ici[0] - 1.0) < 0.03, "duel %d : il mesure %.2f m" % [duel + 1, haut])
	_sorcier.elements = []
	_sorcier.grandir(2.0)


# De ses pieds au bout de sa couronne, au repos.
func _hauteur() -> float:
	var boite := AABB()
	for maille: MeshInstance3D in _corps.find_children("*", "MeshInstance3D", true, false):
		var sienne := maille.global_transform * maille.get_aabb()
		boite = sienne if boite.size == Vector3.ZERO else boite.merge(sienne)
	return boite.size.y


func _gestes() -> void:
	for geste: String in _fiche["gestes"]:
		if geste == "marche":
			continue
		_sorcier.jouer(geste)
		await _attendre(0.1)
		_verifier(_corps.geste() == geste, "il fait le geste « %s »" % geste)
	_sorcier.jouer("saut", 0.8)
	await _attendre(0.6)
	_verifier(_os("head").y < 1.6, "avant de sauter, il se ramasse (tête à %.2f m)" % _os("head").y)
	await _attendre(1.0)
	_verifier(_corps.geste() == "saut" and _os("head").y > 1.7, "en l'air, il y reste jusqu'au geste suivant (tête à %.2f m)" % _os("head").y)
	_sorcier.jouer("a_terre")
	await _attendre(4.0)
	_verifier(_corps.geste() == "a_terre" and _os("head").y < 0.6, "à terre, il y reste (tête à %.2f m)" % _os("head").y)
	_verifier(_os("hips").y < 0.35 and _os("chest").y < 0.4 and _corps.pointe().y > -0.05,
		"couché : bassin à %.2f m, buste à %.2f m, épée à %.2f m" % [_os("hips").y, _os("chest").y, _corps.pointe().y])
	_sorcier.jouer("touche")
	await _attendre(1.5)
	_verifier(_corps.geste() == "attente" and _os("head").y > 1.4, "un geste fini, il se remet en garde")


# Il ne reste pas figé, il change d'attente de temps en temps, et un coup demandé passe devant.
func _attentes() -> void:
	var lignes: Array[String] = []
	var noter := func(texte: String) -> void: lignes.append(texte)
	root.get_node("Debug").ligne_notee.connect(noter)
	for famille: String in _corps._fiche["attentes"]:
		if famille == "choix":
			continue
		_corps._fiche["attentes"]["choix"] = famille
		_corps.jouer("attente")
		await _attendre(1.0)
		_corps._variante_dans = 0.0
		await _attendre(0.1)
		_verifier(_corps._variante in _corps._attente()["autres"] and _corps.geste() == "attente", "« %s » : il fait « %s », et le combat voit toujours « attente »" % [famille, _corps._variante])
		var sol := INF
		for i in 8:
			await _attendre(1.0)
			sol = minf(sol, minf(_os("toes.l").y, _os("toes.r").y))
		_verifier(_corps._variante == "", "« %s » : puis il revient à son attente" % famille)
		_verifier(sol > -0.02 and sol < 0.12, "« %s » : ses pieds restent au sol (%.2f m)" % [famille, sol])
		_corps._variante_dans = 0.0
		await _attendre(0.5)
		_corps.jouer("frappe", 1.0)
		_verifier(_corps._variante == "" and _corps.geste() == "frappe", "« %s » : un coup la coupe aussitôt" % famille)
		await _attendre(3.0)
	_corps._fiche["attentes"]["choix"] = _fiche["attentes"]["choix"]
	root.get_node("Debug").ligne_notee.disconnect(noter)
	_verifier(lignes.any(func(l: String) -> bool: return l.begins_with("[sorcier] attente : « ")), "le journal dit quand il change d'attente")
	_verifier(lignes.any(func(l: String) -> bool: return l.begins_with("[sorcier] attente : revient")), "et quand il revient à la sienne")


func _os(nom: String) -> Vector3:
	var squelette: Skeleton3D = _corps.find_children("*", "Skeleton3D", true, false)[0]
	return squelette.global_transform * squelette.get_bone_global_pose(squelette.find_bone(nom)).origin


func _relever_la_cape() -> void:
	for piece in 3:
		for os in 4:
			_cape_ici["cape_%d_%d" % [piece, os]] = _os("cape_%d_%d" % [piece, os])


# L'épée tombe à l'instant où le coup touche : c'est là qu'on pare.
func _coup_a_l_heure() -> void:
	for geste: String in ["frappe", "sort", "grand_sort", "rayon", "saut"]:
		for delai: float in [2.5, 1.5, 0.5]:
			_corps.jouer(geste, delai)
			await _attendre(delai)
			var part := float(_fiche["gestes"][geste]["impact"])
			_verifier(absf(_corps.avance() - part) < 0.04, "« %s » annoncé %.1f s : au coup, %.2f du geste (voulu %.2f)" % [geste, delai, _corps.avance(), part])
	_corps.jouer("frappe", 2.5)
	await _attendre(1.6)
	_verifier(_corps.pointe().y > 2.0, "avant le coup, l'épée est levée (%.2f m)" % _corps.pointe().y)
	_sorcier.jouer("attente")
	await _attendre(0.5)
	var devant: float = (_corps.pointe() - _corps.global_position).dot(_corps.global_basis.z)
	_verifier(devant > 0.3, "en garde, l'épée est devant lui (%.2f m) : il regarde vers +Z" % devant)


func _marche() -> void:
	var pieds := []
	for i in 90:
		_sorcier.global_position.z += 5.0 / 60.0
		await process_frame
		pieds.append(_os("foot.l").z - _sorcier.global_position.z)
	_verifier(pieds.max() - pieds.min() > 0.3, "il avance : ses jambes marchent (pas de %.2f m)" % (pieds.max() - pieds.min()))
	await _attendre(0.6)
	var la := _os("foot.l").z
	await _attendre(0.3)
	_verifier(absf(_os("foot.l").z - la) < 0.05, "arrêté, ses pieds aussi")


func _fissures() -> void:
	var avant := -1.0
	for duel in ZONES.size():
		_sorcier.elements = range(duel)
		_sorcier.grandir(_sorcier.taille, 0.2)
		await _attendre(0.3)
		_verifier(_corps.fissures() > avant, "duel %d : plus fendu qu'avant (%.2f)" % [duel + 1, _corps.fissures()])
		avant = _corps.fissures()
	_verifier(is_equal_approx(avant, 1.0), "au dernier assaut, le vide le dévore")
	for allure: String in _fiche["allures"]:
		var sienne := Corps.fiche(allure)
		for liste: String in ["fissures", "contour_force", "contour_px", "reflet"]:
			_verifier(sienne[liste].size() == ZONES.size(), "allure « %s », « %s » : une valeur par duel" % [allure, liste])
		_verifier(sienne["contour_force"].max() == sienne["contour_force"][0], "allure « %s » : son contour est le plus fort au premier duel" % allure)
	_verifier(_fiche["contour_force"].max() == 0.0, "l'allure choisie n'a plus de contour violet")
	for genre: String in ["Volutes", "Filaments"]:
		var emanation: MultiMeshInstance3D = _corps.get_node(genre)
		_verifier(emanation.multimesh.instance_count == int(_fiche[genre.to_lower()]["nombre"]),
			"il émane de lui : %d %s, en un seul dessin" % [emanation.multimesh.instance_count, genre.to_lower()])


# Elle bouge, et reste hors de son corps.
# De près, elle ne doit plus être un aplat : des plis profonds, et un bas en lambeaux.
func _etoffe() -> void:
	var cape: MeshInstance3D = _corps.find_children("cape", "MeshInstance3D", true, false)[0]
	var maille := cape.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = maille[Mesh.ARRAY_VERTEX]
	var places: PackedVector2Array = maille[Mesh.ARRAY_TEX_UV]
	var couleurs: Variant = maille[Mesh.ARRAY_COLOR]
	_verifier(couleurs != null and couleurs.size() == points.size(), "la cape sait où sont ses creux et ses bords")
	_verifier(maille[Mesh.ARRAY_TEX_UV2] != null, "la cape garde sa place au repos (UV2)")
	var rang := []  # une ligne en travers, à mi-hauteur, de gauche à droite
	var bas := {}   # par dixième de largeur, jusqu'où elle descend
	for i in points.size():
		if absf(places[i].y - 0.4) < 0.009:
			rang.append(Vector2(places[i].x, points[i].z))
		var part := clampi(int(places[i].x * 10.0), 0, 9)
		bas[part] = minf(bas.get(part, 9.0), points[i].y)
	rang.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var plis := 0
	for i in range(2, rang.size() - 2):
		if rang[i].y < rang[i - 1].y and rang[i].y < rang[i + 1].y and minf(rang[i - 2].y, rang[i + 2].y) - rang[i].y > 0.002:
			plis += 1
	_verifier(plis >= 5, "à mi-hauteur, elle fait %d plis" % plis)
	_verifier(bas.values().max() - bas.values().min() > 0.15, "son bas est déchiré : de %.2f à %.2f m du sol" % [bas.values().min(), bas.values().max()])


func _cape() -> void:
	_sorcier.elements = []
	for taille: float in [2.0, 10.0]:
		_sorcier.grandir(taille)
		_sorcier.jouer("attente")
		await _attendre(1.5)
		var bouge := 0.0
		var dedans := 0.0
		var repos: Vector3 = (_cape_ici["cape_1_3"] - _os("chest")) / taille
		for geste: String in ["frappe", "grand_sort", "roule", "touche", "genou", "attente"]:
			_corps.jouer(geste)
			for i in 90:
				_sorcier.global_position.z += (3.0 if i < 45 else -3.0) / 60.0
				await process_frame
				bouge = maxf(bouge, ((_cape_ici["cape_1_3"] - _os("chest")) / taille).distance_to(repos))
				for piece in 3:
					for os in [2, 3]:
						dedans = maxf(dedans, _dans_une_jambe(_cape_ici["cape_%d_%d" % [piece, os]]) / taille)
		_verifier(bouge > 0.05 and bouge < 1.2, "%.0f m : la cape flotte (%.2f)" % [taille, bouge])
		_verifier(dedans < 0.05, "%.0f m : elle ne traverse pas ses jambes (au pire %.1f cm pour 2 m)" % [taille, dedans * 200.0])
	_sorcier.grandir(2.0)


# De combien ce point est entré dans une jambe, en mètres.
func _dans_une_jambe(point: Vector3) -> float:
	var pire := 0.0
	for piece: Array in _fiche["cape"]["corps"]:
		if piece[0] == "hips":
			continue
		var pres := Geometry3D.get_closest_point_to_segment(point, _os(piece[0]), _os(piece[1]))
		pire = maxf(pire, float(piece[2]) * _corps.global_basis.y.length() - point.distance_to(pres))
	return pire


# La mort : à genoux, il ne bouge plus ; fendu de lumière, puis comme avant.
func _fin() -> void:
	_sorcier.s_agenouiller()
	await _attendre(2.5)
	var tete := _os("head").y
	_verifier(_corps.geste() == "genou" and tete > 0.5 and tete < 1.4, "vaincu, il reste à genoux (tête à %.2f m)" % tete)
	_sorcier.menacer(0.5)
	await _attendre(0.1)
	var mailles: Array = _corps.find_children("*", "MeshInstance3D", true, false)
	_verifier(mailles.all(func(m: MeshInstance3D) -> bool: return m.material_overlay != null), "menacé, tout son corps se fend de lumière")
	_sorcier.menacer(-1.0)
	_verifier(mailles.all(func(m: MeshInstance3D) -> bool: return m.material_overlay == null), "puis plus rien")
