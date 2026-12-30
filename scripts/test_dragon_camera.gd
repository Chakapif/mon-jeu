extends "res://scripts/test_dragon_ile.gd"
## =============================================================================
## test_dragon_camera.gd — La caméra recule pendant le combat du dragon posé
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_dragon_camera.gd
## Assez pour voir sa gueule quand le héros est près de lui, sans à-coup, sans traverser
## un mur, et seulement sur l'île : la molette et l'angle choisis reviennent ensuite.

const PAS_MAX := 0.2         # m par image : 12 m/s
const SOUS_LA_BARRE := 0.2   # part de l'écran, depuis le haut, que prend sa barre de vie

const SUR_L_ULTIME := 0.75   # et où commence la barre de son coup ultime (0,78)

var _rig: Node3D
var _camera: Camera3D
var _saut := 0.0             # le plus grand pas de la caméra, vu du héros
var _avant := 0.0


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	root.get_node("Sauvegarde").chemin = CHEMIN
	root.get_node("Sauvegarde").demarrer()
	await _ouvrir()
	_joueur.quetes.passer("quete_premiers_os")
	_joueur.personnage.definir_niveau(NIVEAU)
	await _images(120)
	_rig = _corps.camera_rig
	_camera = _rig._camera
	physics_frame.connect(_mesurer_le_pas)

	print("\n-- Le dragon se pose --")
	await _commande_dragon()
	await _images(60)
	var choisi: float = _rig.spring_arm.spring_length
	_verifier(is_equal_approx(_loin(), choisi), "sur le pont, elle est où la molette l'a mise (%.1f m)" % _loin())
	await _poser(_sommet() + (_corps.global_position - _sommet()) * Vector3(1, 0, 1) * 0.6)
	_saut = 0.0
	await _attendre(func() -> bool: return _combat.cible.touchable, 400)
	await _images(60)
	_verifier(_loin() > choisi + 2.0 and _saut < PAS_MAX, "elle recule à %.1f m, sans à-coup (%.2f m par image au plus)" % [_loin(), _saut])
	for ecart: float in [1.0, 4.0, 8.0]:
		await _devant_sa_gueule(ecart)
	for cas: Array in [["machoire", 10.5], ["souffle", 14.0], ["boules", 12.0]]:
		await _pendant_l_annonce(cas[0], cas[1])

	print("\n-- Un mur derrière le héros --")
	var mur := _mur_derriere(3.0)
	await _images(30)
	_verifier(_loin() < 3.0, "elle reste devant (%.1f m)" % _loin())
	mur.queue_free()
	await _images(30)

	print("\n-- Il quitte l'île, puis revient --")
	_rig._zoomer(1.0)
	await _poser(_iles.to_global(_iles.trajets[0][0]) + Vector3(-6.0, 3.0, 0.0))
	_saut = 0.0
	await _images(150)
	_verifier(_revenue(choisi + 1.0) and _saut < PAS_MAX, "elle revient à la molette (%.1f m), sans à-coup (%.2f)" % [_rig.spring_arm.spring_length, _saut])
	await _poser(_autour(0.0, 5.0))
	await _images(150)
	_verifier(_loin() > choisi + 3.0, "de retour, elle recule encore (%.1f m)" % _loin())

	print("\n-- Il meurt --")
	_combat.cible.subir_degats(_combat.cible.personnage.obtenir_pv_max())
	await _images(300)
	_verifier(_revenue(choisi + 1.0), "le combat fini, elle est revenue (%.1f m)" % _rig.spring_arm.spring_length)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _loin() -> float:
	return _camera.global_position.distance_to(_rig.pitch_pivot.global_position)


func _revenue(choisi: float) -> bool:
	return is_equal_approx(_rig.spring_arm.spring_length, choisi) and absf(_camera.rotation.x) < 0.001 and is_zero_approx(_rig.recul_ajoute)


func _mesurer_le_pas() -> void:
	if is_instance_valid(_camera) and _camera.is_inside_tree():
		_saut = maxf(_saut, absf(_loin() - _avant))
		_avant = _loin()


# Le héros à [param ecart] m devant son museau, la caméra dans son dos, à l'inclinaison de départ.
func _devant_sa_gueule(ecart: float) -> void:
	var devant: Vector3 = _combat.cible.avant()
	var museau: float = (_combat._dragon.pointe("museau") - _sommet()).dot(devant)
	await _poser(_sommet() + devant * (museau + ecart))
	_corps.cap = atan2(-devant.x, -devant.z)
	_rig.rotation.y = _corps.cap + PI
	_rig.pitch_pivot.rotation.x = deg_to_rad(-20.0)
	await _images(20)
	var vues := []
	for point: Vector3 in [_os("Head.001"), _combat._dragon.pointe("museau"), _combat._dragon.pointe("menton")]:
		vues.append((_camera.unproject_position(point) / _camera.get_viewport().get_visible_rect().size).snappedf(0.01))
	var pieds := _camera.unproject_position(_corps.global_position) / _camera.get_viewport().get_visible_rect().size
	_verifier(vues.all(func(v: Vector2) -> bool: return v.x > 0.1 and v.x < 0.9 and v.y > SOUS_LA_BARRE and v.y < 0.8),
		"à %.0f m de son museau, on voit sa tête et sa gueule, sous sa barre de vie %s" % [ecart, vues])
	_verifier(pieds.y > 0.5 and pieds.y < SUR_L_ULTIME, "et le sol sous le héros, au-dessus de ses sorts (%.2f)" % pieds.y)


# Sa tête et par où sortir se voient ensemble : c'est là qu'il faut comprendre. Toute la
# zone de la mâchoire, le devant du rond sous le héros ; du souffle, ses deux bords à la hauteur du héros.
func _pendant_l_annonce(genre: String, metres: float) -> void:
	var coups: Node = _combat.ile.coups
	await _attendre(func() -> bool: return coups.etat == coups.Etat.VEILLE, 900)
	coups._reste = 1.0
	coups.prochaine = coups.reglages["attaques"].keys().find(genre)
	var devant: Vector3 = _combat.cible.avant()
	await _poser(_sommet() + devant * metres)
	_corps.cap = atan2(-devant.x, -devant.z)
	_rig.rotation.y = _corps.cap + PI
	_rig.pitch_pivot.rotation.x = deg_to_rad(-20.0)
	# Le geste au plus haut : avant qu'il jette la tête, ou pendant qu'il crache.
	await _attendre(func() -> bool: return coups.etat == coups.Etat.ANNONCE and coups.genre == genre and coups.reste() < (1.2 if genre == "boules" else 0.4), 600)
	var ecran := _camera.get_viewport().get_visible_rect().size
	var tete := (_camera.unproject_position(_os("Head.001")) / ecran).snappedf(0.01)
	var coins := []
	var points: Array = Array(coups.zones[0])
	if genre == "souffle":
		points = [1, coups.TRANCHES + 1].map(func(i: int) -> Vector2:
			return points[0].lerp(points[i], (metres - 8.0) / (14.0 * cos(PI / 4.0))))
	elif genre == "boules":  # derrière le héros, son rond passe sous la barre des sorts
		points = points.filter(func(point: Vector2) -> bool:
			return (Vector3(point.x, _corps.global_position.y, point.y) - _corps.global_position).dot(devant) < 0.5)
	for point: Vector2 in points:
		coins.append((_camera.unproject_position(Vector3(point.x, _sommet().y, point.y)) / ecran).snappedf(0.01))
	_verifier(tete.y > 0.0 and tete.x > 0.1 and tete.x < 0.9, "%s : on voit sa tête %s" % [genre, tete])
	_verifier(not coins.is_empty() and coins.all(func(v: Vector2) -> bool: return v.x > 0.0 and v.x < 1.0 and v.y > 0.2 and v.y < SUR_L_ULTIME),
		"et par où sortir du rouge, de %s à %s" % [coins.min(), coins.max()])


func _mur_derriere(ecart: float) -> StaticBody3D:
	var mur := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(12.0, 12.0, 0.5)
	mur.add_child(forme)
	current_scene.add_child(mur)
	mur.global_position = _corps.global_position + _rig.global_basis.z * ecart
	mur.global_rotation.y = _rig.global_rotation.y
	return mur
