extends StaticBody3D
## =============================================================================
## tertre.gd — Une petite butte de terre, pour qu'une statue se voie de loin
## =============================================================================
## Une ligne « tertre » dans les repères de marche_vers_le_nord.json : rayon au sol, hauteur,
## et rayon du dessus, plat. On y monte à pied. Le relief de la carte ne change pas.

const Calques := preload("res://scripts/calques.gd")
const TERRE := "res://assets/nature/terre_battue.webp"
const TOURS := 40
const ANNEAUX := 10
const SOUS_TERRE := 0.6

var _faces := PackedVector3Array()


func _init(fiche: Dictionary) -> void:
	collision_layer = Calques.DECOR
	collision_mask = 0
	var bruit := FastNoiseLite.new()
	bruit.seed = 4
	bruit.frequency = 0.35
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for a in ANNEAUX + 1:
		var part := float(a) / ANNEAUX
		var r := float(fiche["rayon"]) * part
		var pente := 1.0 - smoothstep(float(fiche["plat"]) / float(fiche["rayon"]), 1.0, part)
		for t in TOURS:
			var angle := TAU * t / TOURS
			var bord := 1.0 + 0.14 * bruit.get_noise_2d(cos(angle) * 6.0, sin(angle) * 6.0) * part
			var y := (float(fiche["haut"]) + SOUS_TERRE) * pente - SOUS_TERRE
			y += 0.18 * bruit.get_noise_2d(cos(angle) * r * 3.0, sin(angle) * r * 3.0) * part
			st.add_vertex(Vector3(cos(angle) * r * bord, y, sin(angle) * r * bord))
	for a in ANNEAUX:
		for t in TOURS:
			var i := a * TOURS + t
			var j := a * TOURS + (t + 1) % TOURS
			for k: int in [i, j, i + TOURS, j, j + TOURS, i + TOURS]:
				st.add_index(k)
	st.generate_normals()
	var dessin := MeshInstance3D.new()
	dessin.mesh = st.commit()
	var terre := StandardMaterial3D.new()
	terre.albedo_texture = load(TERRE)
	terre.albedo_color = Color(0.42, 0.42, 0.4)
	terre.cull_mode = BaseMaterial3D.CULL_DISABLED
	terre.uv1_triplanar = true
	terre.uv1_scale = Vector3.ONE / 3.2
	terre.roughness = 1.0
	terre.metallic_specular = 0.1
	dessin.material_override = terre
	dessin.visibility_range_end = 260.0
	add_child(dessin)
	_faces = dessin.mesh.get_faces()
	var plein := ConcavePolygonShape3D.new()
	plein.backface_collision = true
	plein.set_faces(_faces)
	var forme := CollisionShape3D.new()
	forme.shape = plein
	add_child(forme)


func _ready() -> void:
	add_to_group("constructions")  # navigation_ennemis.gd


func ajouter_aux_chemins(geometrie: NavigationMeshSourceGeometryData3D) -> void:
	geometrie.add_faces(_faces, global_transform)


func cacher_aux_chemins(caches: bool) -> void:
	collision_layer = 0 if caches else Calques.DECOR


func porte(_point: Vector3) -> bool:
	return false
