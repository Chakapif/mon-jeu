extends AnimatableBody3D
## =============================================================================
## pont_du_navire.gd — Le corps du navire : il avance et porte ceux qui sont dessus
## =============================================================================
## Godot porte déjà qui a les pieds sur un AnimatableBody3D. Il ne porte pas qui est en
## l'air : player.gd refait sa vitesse à chaque image, et un saut laisserait le héros
## derrière. Ceux-là, et les corps tombés, avancent donc ici d'autant que le navire.
##
## Le modèle : « Pres » et « Loin » (le même, allégé), « Collision » (ce qui se touche,
## jamais dessiné), « Planche… » (sur l'écoutille). x vers la côte, z vers la proue, y = 0 à la surface de l'eau.

const Calques := preload("res://scripts/calques.gd")
const MODELE := "res://assets/navire_fantome/navire.glb"
## La cloche de bronze, à la place de l'ancienne (quaternius/chateau/cloche.glb) : son origine est à l'axe.
const CLOCHE := preload("res://assets/objets/cloche_de_bronze.glb")
const CLOCHE_ECHELLE := 0.64  # la hauteur de l'ancienne, 0,73 m
const VOILE := preload("res://scripts/navire/voile_dechiree.gdshader")
const LOIN_M := 90.0
const FONDU_M := 6.0
const BALANCEMENT := 34.0  # degrés

var reglages: Dictionary
var planches: Array[Node3D] = []  # clouées sur l'écoutille (trappe_clouee.gd)
var nombre_de_planches := 0

var _lanternes: Array[Dictionary] = []
var _cloche: Node3D


func _init(les_reglages: Dictionary) -> void:
	name = "Pont"
	reglages = les_reglages
	collision_layer = Calques.DECOR
	collision_mask = 0
	sync_to_physics = false  # déplacé ici, à chaque pas
	process_physics_priority = -10


func _ready() -> void:
	var modele: Node3D = (load(MODELE) as PackedScene).instantiate()
	modele.name = "Modele"
	add_child(modele)
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		if maille.name.begins_with("Planche"):
			planches.append(maille)
			continue
		if maille.name.begins_with("Collision"):
			_solide(maille)
			maille.queue_free()
			continue
		var de_loin := maille.name.begins_with("Loin")
		maille.visibility_range_begin = LOIN_M if de_loin else 0.0
		maille.visibility_range_end = 0.0 if de_loin else LOIN_M + FONDU_M
		if de_loin:
			maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_dechirer(maille)
	nombre_de_planches = planches.size()
	_allumer()


func _solide(maille: MeshInstance3D) -> void:
	var forme := CollisionShape3D.new()
	forme.shape = maille.mesh.create_trimesh_shape()
	(forme.shape as ConcavePolygonShape3D).backface_collision = true
	add_child(forme)
	forme.transform = maille.global_transform if not is_inside_tree() else global_transform.affine_inverse() * maille.global_transform


# Les voiles mortes : la même toile, trouée et délavée par le nuanceur.
func _dechirer(maille: MeshInstance3D) -> void:
	for i in maille.mesh.get_surface_count():
		var toile := maille.mesh.surface_get_material(i) as BaseMaterial3D
		if toile == null or not toile.resource_name.to_lower().contains("sail"):
			continue
		var morte := ShaderMaterial.new()
		morte.shader = VOILE
		morte.set_shader_parameter("toile", toile.albedo_texture)
		maille.set_surface_override_material(i, morte)


# --- Avancer ------------------------------------------------------------------------

func avancer(pas: Vector3, equipage: Array) -> void:
	global_position += pas
	for heros: Node3D in get_tree().get_nodes_in_group("joueur"):
		var vol := heros.get_node_or_null("VolPlane")
		if heros is CharacterBody3D and porte(heros) and not heros.is_on_floor() and (vol == null or not vol.actif()):
			heros.global_position += pas
	for mort: CharacterBody3D in equipage:
		if "poste" in mort:
			mort.poste += pas
		if not mort.is_physics_processing() or not mort.is_on_floor():
			mort.global_position += pas


## Vrai si [param corps] est sur le pont ou juste au-dessus. La rampe n'en est pas.
func porte(corps: Node3D) -> bool:
	var ici := to_local(corps.global_position)
	var boite: Dictionary = reglages["pont"]
	return absf(ici.x) <= float(boite["demi_x"]) and ici.z >= float(boite["de_z"]) and ici.z <= float(boite["a_z"]) \
		and ici.y >= float(boite["de_y"]) and ici.y <= float(boite["a_y"])


## Le même point, posé sur le pont ; [param place] est dans le repère du navire.
func au_sol(place: Vector3) -> Vector3:
	var de := to_global(Vector3(place.x, reglages["pont"]["a_y"], place.z))
	var rayon := PhysicsRayQueryParameters3D.create(de, de + Vector3.DOWN * 16.0, Calques.DECOR)
	var touche := get_world_3d().direct_space_state.intersect_ray(rayon)
	return to_local(touche["position"]) if touche.get("collider") == self else Vector3(place.x, reglages["pont"]["de_y"], place.z)


## Le point du pont le plus proche de [param ici] où l'on tient debout et d'où l'on peut
## marcher : ni contre le bastingage, ni dans la chaloupe.
func place_libre(ici: Vector3) -> Vector3:
	var libre: Dictionary = reglages["libre"]
	var place := Vector3(clampf(ici.x, -float(libre["demi_x"]), float(libre["demi_x"])), ici.y,
		clampf(ici.z, float(libre["de_z"]), float(libre["a_z"])))
	var chaloupe: Dictionary = libre["chaloupe"]
	if place.z > float(chaloupe["de_z"]) and place.z < float(chaloupe["a_z"]) and absf(place.x) < float(chaloupe["demi_x"]):
		place.x = float(chaloupe["demi_x"]) * (1.0 if place.x >= 0.0 else -1.0)
	return place


## Vers le bord le plus proche, dans le monde.
func vers_le_bord(corps: Node3D) -> Vector3:
	return global_basis.x * (1.0 if to_local(corps.global_position).x >= 0.0 else -1.0)


# --- Les lanternes et la cloche -----------------------------------------------------

func _allumer() -> void:
	var fiche: Dictionary = reglages["lanterne"]
	var teinte := Color(fiche["couleur"][0], fiche["couleur"][1], fiche["couleur"][2])
	var boule := SphereMesh.new()
	boule.radius = 0.09
	boule.height = 0.18
	boule.radial_segments = 10
	boule.rings = 5
	for lanterne: Dictionary in reglages["lanternes"]:
		var lampe := OmniLight3D.new()
		lampe.light_color = teinte
		lampe.light_energy = fiche["force"]
		lampe.omni_range = fiche["portee_m"]
		lampe.shadow_enabled = false
		lampe.distance_fade_enabled = true
		lampe.distance_fade_begin = 70.0
		lampe.distance_fade_length = 25.0
		lampe.position = Vector3(lanterne["place"][0], lanterne["place"][1], lanterne["place"][2])
		add_child(lampe)
		var flamme := MeshInstance3D.new()
		flamme.mesh = boule
		flamme.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flamme.material_override = _lueur(teinte)
		lampe.add_child(flamme)
		var halo := MeshInstance3D.new()
		var carre := QuadMesh.new()
		carre.size = Vector2.ONE * 4.2
		halo.mesh = carre
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.material_override = _halo(teinte)
		lampe.add_child(halo)
		_lanternes.append({"lampe": lampe, "coup": int(lanterne["coup"])})


# La brume ne les éteint pas : c'est par elles qu'on devine le navire de loin.
func _lueur(teinte: Color) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.disable_fog = true
	matiere.albedo_color = teinte.lightened(0.6)
	return matiere


# Le halo : un rond qui s'efface jusqu'à zéro avant le bord du carré, calculé ici plutôt que
# lu dans une image, et mélangé, pas ajouté : en gl_compatibility, un carré ajouté sous la
# brume montrait ses bords.
const HALO := """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 teinte : source_color;
uniform float force = 0.55;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;  // 0 au milieu, 1 au bord
	float a = 1.0 - smoothstep(0.0, 0.95, d);
	ALBEDO = teinte;
	ALPHA = force * a * a;
}
"""


func _halo(teinte: Color) -> ShaderMaterial:
	var matiere := ShaderMaterial.new()
	matiere.shader = Shader.new()
	matiere.shader.code = HALO
	matiere.set_shader_parameter("teinte", teinte.lightened(0.3))
	return matiere


## Celles de ce coup de cloche s'éteignent.
func eteindre(coup: int) -> void:
	for lanterne: Dictionary in _lanternes:
		var lampe: OmniLight3D = lanterne["lampe"]
		if lanterne["coup"] != coup or not lampe.visible:
			continue
		var meurt := create_tween()
		meurt.tween_property(lampe, "light_energy", 0.0, 1.2)
		meurt.tween_callback(lampe.hide)


func poser_la_cloche(fiche: Dictionary) -> void:
	_cloche = Node3D.new()
	_cloche.name = "Cloche"
	_cloche.position = Vector3(fiche["place"][0], fiche["place"][1], fiche["place"][2])
	add_child(_cloche)
	var bronze: Node3D = CLOCHE.instantiate()
	bronze.scale = Vector3.ONE * CLOCHE_ECHELLE
	var debug := get_node_or_null("/root/Debug") if is_inside_tree() else null
	if debug != null:
		debug.noter("objets", "Cloche du navire : modèle %s (remplace quaternius/chateau/cloche.glb)" % CLOCHE.resource_path.get_file())
	var terni := StandardMaterial3D.new()
	terni.albedo_color = Color(0.13, 0.15, 0.12)
	terni.metallic = 0.6
	terni.roughness = 0.7
	for maille: MeshInstance3D in bronze.find_children("*", "MeshInstance3D", true, false):
		maille.material_override = terni
	_cloche.add_child(bronze)


func sonner(son: String) -> void:
	if son != "":
		get_node("/root/Sons").jouer(son, _cloche.global_position)
	var balance := create_tween().set_trans(Tween.TRANS_SINE)
	for i in 6:
		balance.tween_property(_cloche, "rotation_degrees:x", BALANCEMENT * (1.0 - i / 6.0) * (1.0 if i % 2 == 0 else -1.0), 0.45)
	balance.tween_property(_cloche, "rotation_degrees:x", 0.0, 0.45)
