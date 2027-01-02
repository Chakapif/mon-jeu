extends "res://scripts/test_pouvoirs.gd"
## =============================================================================
## test_meteores_mur.gd — La pluie de météores s'arrête devant un mur
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_meteores_mur.gd
## Le réglage « murs_arretent » à vrai (Jeanzantest l'a à faux : test_meteores_visee.gd).
## Devant la vraie muraille ouest du château et sa porte, puis en terrain libre, où
## rien ne doit changer. La base (la carte, les squelettes) vient de test_pouvoirs.gd.

const EffetsDanger := preload("res://scripts/effets_danger.gd")
const Calques := preload("res://scripts/calques.gd")
## La face ouest de la muraille, au milieu de la courtine à côté de la porte.
const MUR := Vector3(59.06, 0.0, 4.5)
const PORTE := Vector3(60.0, 0.0, -10.0)
## La face de la muraille nord, vue de la cour.
const MUR_DE_LA_COUR := Vector3(94.0, 0.0, -29.06)
const REMPART := Vector3(60.0, 5.28, 2.0)
const RAYON := 7.0
## Un squelette au bord du cercle : le météore vise ses pieds, un peu plus loin.
const DEMI_CORPS := 0.5

var _impacts: Array[Vector3] = []
var _dessin: Array[Vector3] = []  # les sommets du cercle dessiné, au milieu de la pluie


func _lancer() -> void:
	await _ouvrir()
	Catalogue.obtenir_capacite("pluie_meteores")["murs_arretent"] = true
	node_added.connect(_suivre)
	await _style("robe_magicien", "baton")
	for distance: float in [2.0, 3.0, 6.0, 9.0, 12.0]:
		await _face_au_mur("Dehors, le mur à %.0f m" % distance, MUR, Vector3.LEFT, distance)
	for distance: float in [3.0, 8.0]:
		await _face_au_mur("Dans la cour, le mur à %.0f m" % distance, MUR_DE_LA_COUR, Vector3.BACK, distance)
	await _de_biais()
	await _par_la_porte()
	await _sur_le_rempart()
	await _perche_sur_le_rempart()
	await _en_avancant()
	await _ce_qui_n_est_pas_un_mur()
	await _terrain_libre()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


func _suivre(noeud: Node) -> void:
	if noeud is Node3D and noeud.is_in_group("projectiles_joueur"):
		noeud.tree_exiting.connect(func() -> void: _impacts.append(noeud.global_position))


# Le héros là, tourné vers [param vers], sans personne.
func _venir(ici: Vector3, vers: Vector3) -> void:
	await _preparer()
	_joueur.global_position = ici + Vector3.UP * 0.2
	_regarder((vers - ici).normalized())
	_viser_a(12.0)
	await _temps(0.4)


func _regarder(direction: Vector3) -> void:
	_joueur.get_node("CameraPivot").rotation.y = atan2(-direction.x, -direction.z)


# Incline la caméra pour mettre le cercle à [param metres] du héros (ultimes.gd).
func _viser_a(metres: float) -> void:
	var fiche := Catalogue.obtenir_capacite("pluie_meteores")
	_incliner(lerpf(fiche["regard_pieds_deg"], fiche["regard_loin_deg"], metres / float(fiche["distance"])))


# Ce que fait la souris : la caméra à [param degres] au-dessus de l'horizon.
func _incliner(degres: float) -> void:
	var camera: Node3D = _joueur.camera_rig
	camera.tourner(0.0, deg_to_rad(degres) - camera.pitch_pivot.rotation.x - camera.levee(), false)


func _squelette(place: Vector3) -> CharacterBody3D:
	return await _poser(place + Vector3.UP * 0.2 - _joueur.global_position, 900000)


# Toute la pluie. Ce qui est dessiné est noté après 2 s.
func _pleuvoir() -> void:
	seed(7)
	_impacts.clear()
	_dessin.clear()
	_pouvoirs.remplir_la_jauge()
	var pv: int = _donnees.personnage.obtenir_pv()
	_verifier(_combat.lancer("pluie_meteores"), "elle part")
	await _temps(2.0)
	var centre: Vector3 = _pouvoirs.ultimes.centre_du_cercle(_joueur.global_position)
	for maillage: MeshInstance3D in _pouvoirs.ultimes._zone:
		for sommet in maillage.mesh.get_faces():
			_dessin.append(maillage.global_transform * sommet)
	await _temps(4.5)
	var dehors := _impacts.filter(func(p: Vector3) -> bool: return Vector2(p.x - centre.x, p.z - centre.z).length() > RAYON + DEMI_CORPS)
	_verifier(_impacts.size() == 16 and dehors.is_empty(), "%d météores, tous dans le cercle %s" % [_impacts.size(), dehors])
	_verifier(_donnees.personnage.obtenir_pv() == pv, "le héros n'est pas blessé")


# Le plus loin derrière le mur : en mètres, 0 à son pied. [param face] : le côté du héros.
func _au_dela(points: Array[Vector3], pied: Vector3, face: Vector3) -> float:
	return points.map(func(p: Vector3) -> float: return (pied - p).dot(face)).max()


func _hauteur(points: Array[Vector3]) -> float:
	return points.map(func(p: Vector3) -> float: return p.y).max()


func _face_au_mur(titre: String, pied: Vector3, face: Vector3, distance: float) -> void:
	print("\n-- %s --" % titre)
	await _venir(pied + face * distance, pied)
	var cote := face.cross(Vector3.UP)
	var devant: Array = []
	for ecart: float in [-3.0, 0.0, 3.0]:
		devant.append(await _squelette(pied + face * 0.55 + cote * ecart))
	devant.append(await _squelette(pied + face * minf(distance * 0.5, 5.0) + cote))
	var derriere := [await _squelette(pied - face * 2.5), await _squelette(pied - face * 6.0)]
	await _pleuvoir()
	_verifier(devant.all(func(e: Node) -> bool: return _perdu(e) > 0), "ceux du pied du mur et celui d'entre deux sont touchés %s" % [devant.map(_perdu)])
	_verifier(derriere.all(func(e: Node) -> bool: return _perdu(e) == 0), "personne derrière le mur %s" % [derriere.map(_perdu)])
	_verifier(_au_dela(_impacts, pied, face) < 0.0 and _hauteur(_impacts) < 1.0, "les météores tombent devant, au sol (%.2f m, %.2f m de haut)" % [_au_dela(_impacts, pied, face), _hauteur(_impacts)])
	var bout := _au_dela(_dessin, pied, face)
	_verifier(bout < 0.1 and bout > -1.0 and _hauteur(_dessin) < 0.5, "le cercle dessiné s'arrête à son pied (%.2f m), sans y grimper (%.2f m)" % [bout, _hauteur(_dessin)])


func _de_biais() -> void:
	print("\n-- Le mur de biais --")
	await _venir(MUR + Vector3(-3.0, 0.0, -3.0), MUR)
	var devant := [await _squelette(MUR + Vector3(-0.55, 0.0, -2.0)), await _squelette(MUR + Vector3(-0.55, 0.0, 2.0)), await _squelette(MUR + Vector3(-2.0, 0.0, 0.0))]
	var derriere := await _squelette(MUR + Vector3(2.5, 0.0, 2.0))
	await _pleuvoir()
	_verifier(devant.all(func(e: Node) -> bool: return _perdu(e) > 0) and _perdu(derriere) == 0, "ceux de devant, pas celui de derrière %s, %d" % [devant.map(_perdu), _perdu(derriere)])
	_verifier(_au_dela(_impacts, MUR, Vector3.LEFT) < 0.0 and _au_dela(_dessin, MUR, Vector3.LEFT) < 0.1 and _hauteur(_dessin) < 0.5,
		"météores et dessin restent devant (%.2f m, %.2f m)" % [_au_dela(_impacts, MUR, Vector3.LEFT), _au_dela(_dessin, MUR, Vector3.LEFT)])


# Debout sur le rempart, rien ne le gêne : ni vers le dehors, ni vers la cour.
func _sur_le_rempart() -> void:
	for cas in [["le dehors", Vector3.LEFT], ["la cour", Vector3.RIGHT]]:
		print("\n-- Du haut du rempart, vers %s --" % cas[0])
		await _venir(REMPART, REMPART + cas[1])
		_verifier(_joueur.global_position.y > 5.0, "il est en haut (%.1f m)" % _joueur.global_position.y)
		var en_bas: Array = []
		for place in [Vector2(10.0, 0.0), Vector2(13.0, -2.0), Vector2(14.0, 1.0)]:
			en_bas.append(await _squelette(Vector3(REMPART.x, 0.0, REMPART.z + place.y) + cas[1] * place.x))
		var dans_le_dos := await _squelette(Vector3(REMPART.x, 0.0, REMPART.z) - cas[1] * 5.0)
		await _pleuvoir()
		_verifier(en_bas.all(func(e: Node) -> bool: return _perdu(e) > 0) and _perdu(dans_le_dos) == 0, "ceux d'en bas, pas celui de l'autre côté %s, %d" % [en_bas.map(_perdu), _perdu(dans_le_dos)])


# La porte est ouverte : la pluie y passe, sans toucher ceux que la muraille cache.
func _par_la_porte() -> void:
	print("\n-- Par la porte ouverte --")
	await _venir(PORTE + Vector3.LEFT * 10.0, PORTE)
	var vus := [await _squelette(PORTE + Vector3(-3.5, 0.0, -4.0)), await _squelette(PORTE + Vector3(-3.5, 0.0, 4.0)), await _squelette(PORTE + Vector3(3.5, 0.0, 0.0))]
	var cache := await _squelette(PORTE + Vector3(2.5, 0.0, 6.5))
	await _pleuvoir()
	_verifier(vus.all(func(e: Node) -> bool: return _perdu(e) > 0), "dehors de chaque côté, et dans l'axe de la porte %s" % [vus.map(_perdu)])
	_verifier(_perdu(cache) == 0, "pas celui que la muraille cache (%d)" % _perdu(cache))
	var perdus := _impacts.filter(func(p: Vector3) -> bool: return p.y > 1.0 or p.x > MUR.x and absf(p.z - PORTE.z) > 3.5)
	_verifier(perdus.is_empty(), "aucun météore ne se perd %s" % [perdus])


# On le voit d'en bas, mais le cercle dessiné ne monte pas là-haut : les météores non plus.
func _perche_sur_le_rempart() -> void:
	print("\n-- Un squelette sur le rempart --")
	await _venir(MUR + Vector3.LEFT * 6.0, MUR)
	var en_haut := await _squelette(MUR + Vector3(0.4, 5.28, 0.0))
	var en_bas := await _squelette(MUR + Vector3(-2.0, 0.0, 0.0))
	await _pleuvoir()
	_verifier(en_haut.global_position.y > 5.0 and _perdu(en_bas) > 0 and _perdu(en_haut) == 0, "celui d'en bas est touché, pas celui d'en haut (%d, %d)" % [_perdu(en_bas), _perdu(en_haut)])
	_verifier(_hauteur(_impacts) < 1.0, "aucun météore en haut (%.2f m)" % _hauteur(_impacts))


# À côté de la porte, le mur retient le cercle pendant qu'il avance : ce qu'il voit par
# l'ouverture change, le dessin aussi.
func _en_avancant() -> void:
	print("\n-- En avançant vers le mur --")
	var pilier := PORTE + Vector3(0.0, 0.0, 3.8)
	await _venir(pilier + Vector3.LEFT * 10.0, pilier)
	var ultimes: Node = _pouvoirs.ultimes
	ultimes.commencer(Catalogue.obtenir_capacite("pluie_meteores"))
	await _temps(0.2)
	var avant: Vector3 = ultimes._ancre.global_position
	_joueur.global_position.x += 4.0
	_joueur.reset_physics_interpolation()
	await _temps(0.2)
	var montre: PackedVector3Array = ultimes._zone[0].mesh.get_faces()
	ultimes._effacer_la_zone()
	ultimes._dessiner_le_cercle()
	_verifier(avant.distance_to(ultimes._ancre.global_position) < 0.05, "le cercle est resté au pied du mur")
	_verifier(montre == ultimes._zone[0].mesh.get_faces(), "le dessin montré est à jour")
	ultimes.arreter()


# Un bloc à quatre mètres devant le héros, posé au sol. [param pente] : penché, en degrés.
func _bloc(taille: Vector3, rond := false, calque := Calques.DECOR, pente := 0.0) -> StaticBody3D:
	var corps := StaticBody3D.new()
	corps.collision_layer = calque
	if rond:
		var tronc := CylinderShape3D.new()
		tronc.radius = taille.x * 0.5
		tronc.height = taille.y
		_ajouter(corps, tronc, Vector3.UP * taille.y * 0.5)
	else:
		var boite := BoxShape3D.new()
		boite.size = taille
		_ajouter(corps, boite, Vector3.UP * taille.y * 0.5)
	corps.position = PLAINE + Vector3(0.0, 0.0, 4.0)
	corps.rotation.x = deg_to_rad(-pente)
	return corps


func _ajouter(corps: StaticBody3D, forme: Shape3D, place: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.position = place
	corps.add_child(collision)


# Vingt marches de 30 cm, larges de 8 m : il monte à 6 m de haut.
func _escalier() -> StaticBody3D:
	var corps := StaticBody3D.new()
	for i in 20:
		var marche := BoxShape3D.new()
		marche.size = Vector3(8.0, 0.3 * (i + 1), 0.35)
		_ajouter(corps, marche, Vector3(0.0, 0.15 * (i + 1), 0.35 * i))
	corps.position = PLAINE + Vector3(0.0, 0.0, 3.0)
	return corps


func _ce_qui_n_est_pas_un_mur() -> void:
	print("\n-- Un arbre, un rocher, une pente, un escalier, un mur --")
	await _preparer()
	_viser_a(12.0)
	_pouvoirs.ultimes.commencer(Catalogue.obtenir_capacite("pluie_meteores"))
	for cas in [["un arbre de la carte", _bloc(Vector3(1.0, 6.0, 1.0), true, Calques.ARBRES), 12.0],
			["le plus gros arbre des îles, 1,7 m", _bloc(Vector3(1.7, 6.0, 1.7), true), 12.0],
			["un poteau", _bloc(Vector3(0.3, 6.0, 0.3)), 12.0],
			["un rocher de 2 m", _bloc(Vector3(3.0, 2.0, 3.0)), 12.0],
			["un muret de 1,5 m", _bloc(Vector3(8.0, 1.5, 0.5)), 12.0],
			["une pente de 35 degrés", _bloc(Vector3(8.0, 0.5, 30.0), false, Calques.DECOR, 35.0), 12.0],
			["un escalier", _escalier(), 12.0],
			["un mur de 5 m", _bloc(Vector3(8.0, 5.0, 0.5)), 3.25]]:
		current_scene.add_child(cas[1])
		await _temps(0.1)
		var ici := _joueur.global_position
		var loin := ici.distance_to(_pouvoirs.ultimes.centre_du_cercle(ici))
		_verifier(absf(loin - cas[2]) < 0.1, "%s : le cercle est à %.2f m (attendu %.2f)" % [cas[0], loin, cas[2]])
		cas[1].free()
	_pouvoirs.ultimes.arreter()


# Partout sur la carte, loin du château et des tours du dôme (à 162 m) : le centre à
# douze mètres, le même disque.
func _terrain_libre() -> void:
	print("\n-- En terrain libre, rien ne change --")
	await _preparer()
	_viser_a(12.0)
	var ultimes: Node = _pouvoirs.ultimes
	ultimes.commencer(Catalogue.obtenir_capacite("pluie_meteores"))
	var espace := _joueur.get_world_3d().direct_space_state
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 3
	var essais := 0
	var pentes := 0
	var fautes := []
	while essais < 1500:
		var x := hasard.randf_range(-145.0, 145.0)
		var z := hasard.randf_range(-145.0, 145.0)
		if Rect2(35.0, -55.0, 110.0, 110.0).has_point(Vector2(x, z)):
			continue
		var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 40.0, z), Vector3(x, -10.0, z), 1))
		if sol.is_empty() or sol.collider.name != "Sol":
			continue
		essais += 1
		pentes += int(sol.normal.y < 0.9)
		_regarder(Vector3.FORWARD.rotated(Vector3.UP, hasard.randf() * TAU))
		ultimes._ecart = ultimes.ecart_vise()  # sans attendre qu'il glisse
		var centre: Vector3 = ultimes.centre_du_cercle(sol.position)
		if absf(centre.distance_to(sol.position) - 12.0) > 0.001:
			fautes.append([sol.position.snapped(Vector3.ONE * 0.1), snappedf(centre.distance_to(sol.position), 0.1)])
	_verifier(fautes.is_empty(), "%d endroits, dont %d en pente : toujours à 12 m %s" % [essais, pentes, fautes.slice(0, 10)])
	_regarder(Vector3.BACK)
	ultimes._ecart = ultimes.ecart_vise()
	ultimes._effacer_la_zone()
	await _temps(0.3)
	var temoin := EffetsDanger.disque(ultimes._ancre, 7.0, Color.RED, 8.0) as MeshInstance3D
	var dessin: MeshInstance3D = ultimes._zone[0]
	_verifier(dessin.mesh.get_faces() == temoin.mesh.get_faces(), "le même disque, au triangle près (%d points)" % temoin.mesh.get_faces().size())
	temoin.free()
	ultimes.arreter()
