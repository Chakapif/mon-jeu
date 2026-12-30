extends Node3D
## Vorndrak s'en va, blessé : il passe bas au-dessus du joueur, son ombre court sur le sol, puis
## il monte se tenir au loin (duel_dragons.gd, _se_retirer). Sans ce passage, il partait
## hors de vue, plus haut que le regard. Aucun coup : c'est seulement pour le voir partir.
##
## Réglages : « passage » dans « retrait », de bdd/data/duel_dragons.json.

const Calques := preload("res://scripts/calques.gd")

var reglages: Dictionary

var _dragon: Node3D
var _depart: Transform3D
var _bas: Vector3
var _temps := 0.0
var _ombre: MeshInstance3D


## [param au_large] : où il se tiendra, en points du monde.
func partir(dragon: Node3D, joueur: Node3D, au_large: Vector3) -> void:
	_dragon = dragon
	_depart = dragon.corps().global_transform
	var file := (au_large - _depart.origin) * Vector3(1, 0, 1)
	_bas = joueur.global_position + file.normalized() * 4.0
	_bas.y = joueur.global_position.y + float(reglages["bas_m"])
	_ombre = _dessiner_l_ombre(float(reglages["ombre_m"]))
	add_child(_ombre)


## Une image de plus ; [param au_large] a pu bouger avec le joueur. Vrai une fois là-haut.
func avancer(delta: float, au_large: Vector3) -> bool:
	_temps += delta
	var part := minf(_temps / float(reglages["duree_s"]), 1.0)
	var ou := _place(part, au_large)
	var sens := _place(minf(part + 0.02, 1.02), au_large) - ou
	var pose := Transform3D(_depart.basis, ou)
	if sens.length() > 0.01 and absf(sens.normalized().y) < 0.98:
		pose.basis = _depart.basis.orthonormalized().slerp(Basis.looking_at(sens, Vector3.UP, true), smoothstep(0.0, 0.2, part))
	_dragon.imposer(pose, 1.0 - smoothstep(0.75, 1.0, part))
	_suivre_l_ombre(_dragon.corps().global_position)
	return part >= 1.0


# Deux arcs qui se rejoignent au plus bas, à plat, au-dessus du joueur.
func _place(part: float, au_large: Vector3) -> Vector3:
	var milieu := float(reglages["part_du_bas"])
	var file := ((au_large - _depart.origin) * Vector3(1, 0, 1)).normalized()
	if part < milieu:
		var descente := part / milieu
		return _depart.origin.bezier_interpolate(_depart.origin.lerp(_bas, 0.4), _bas - file * _depart.origin.distance_to(_bas) * 0.35, _bas, descente)
	var montee := (part - milieu) / (1.0 - milieu)
	return _bas.bezier_interpolate(_bas + file * _bas.distance_to(au_large) * 0.35, _bas.lerp(au_large, 0.7), au_large, montee)


# Plus il vole haut, plus elle s'efface.
func _suivre_l_ombre(ou: Vector3) -> void:
	var touche := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(ou, ou + Vector3.DOWN * 80.0, Calques.OBSTACLES))
	_ombre.visible = not touche.is_empty()
	if touche.is_empty():
		return
	var normale: Vector3 = touche["normal"]
	var devant := _dragon.corps().global_basis.z.slide(normale).normalized()
	if devant.is_zero_approx():
		return
	_ombre.global_transform = Transform3D(Basis(normale.cross(devant), normale, devant), touche["position"] + normale * 0.3)
	var haut: float = ou.y - Vector3(touche["position"]).y
	_ombre.material_override.albedo_color.a = 0.6 * (1.0 - smoothstep(10.0, 45.0, haut))


static func _dessiner_l_ombre(large: float) -> MeshInstance3D:
	var degrade := Gradient.new()
	degrade.set_color(0, Color.WHITE)
	degrade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var rond := GradientTexture2D.new()
	rond.gradient = degrade
	rond.fill = GradientTexture2D.FILL_RADIAL
	rond.fill_from = Vector2(0.5, 0.5)
	rond.fill_to = Vector2(0.5, 0.0)
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_texture = rond
	matiere.albedo_color = Color(0.0, 0.0, 0.0, 0.0)
	var plat := PlaneMesh.new()
	plat.size = Vector2(large, large * 0.6)  # les ailes en travers
	var ombre := MeshInstance3D.new()
	ombre.mesh = plat
	ombre.material_override = matiere
	ombre.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ombre.top_level = true
	return ombre
