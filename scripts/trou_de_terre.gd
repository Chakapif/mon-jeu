extends MeshInstance3D
## Le trou que laisse un choc : de la terre retournée et son bourrelet, posés sur le sol,
## qui s'effacent au bout d'un moment. Sans collision, sans feu : pour un cratère qui
## brûle, voir meteorite_vue.gd.
##     const Trou := preload("res://scripts/trou_de_terre.gd")
##     Trou.poser(monde, point, 3.0, 20.0)

const Calques := preload("res://scripts/calques.gd")
const TERRE := preload("res://assets/matieres/terre.webp")
const TERRE_RELIEF := preload("res://assets/matieres/terre_relief.webp")
const TRANCHES := 26
## Du centre au bord : part du rayon, hauteur (part du rayon), clarté, opacité.
const PROFIL := [[0.0, 0.015, 0.65, 1.0], [0.4, 0.02, 0.7, 1.0], [0.62, 0.05, 0.82, 1.0], [0.8, 0.15, 1.0, 1.0],
	[0.98, 0.1, 1.0, 0.85], [1.28, 0.01, 1.0, 0.0]]


## [param relief] : hauteur du bourrelet, plus basse pour un grand trou qui cacherait le butin.
static func poser(monde: Node3D, centre: Vector3, rayon: float, duree: float, relief := 1.0) -> MeshInstance3D:
	var trou: MeshInstance3D = (load("res://scripts/trou_de_terre.gd") as GDScript).new()
	trou.name = "TrouDeTerre"
	trou.top_level = true
	trou.position = centre
	trou.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	monde.add_child(trou, true)
	trou._creuser(rayon, relief)
	var fin := trou.create_tween()
	fin.tween_interval(duree * 0.7)
	fin.tween_property(trou.material_override, "albedo_color:a", 0.0, duree * 0.3)
	fin.tween_callback(trou.queue_free)
	return trou


func _creuser(rayon: float, relief: float) -> void:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cran: Array in PROFIL:
		for i in TRANCHES:
			var bosse: float = cran[1] * rayon * relief * (0.6 + 0.8 * absf(sin(i * 2.7 + cran[0] * 5.0)))
			var large: float = cran[0] * rayon * (0.9 + 0.2 * absf(sin(i * 1.9)))
			var ici := _au_sol(Vector3.FORWARD.rotated(Vector3.UP, i * TAU / TRANCHES) * large) + Vector3.UP * bosse
			outil.set_uv(Vector2(ici.x + position.x, ici.z + position.z) * 0.45)
			outil.set_color(Color(cran[2], cran[2], cran[2], cran[3]))
			outil.add_vertex(ici)
	for a in PROFIL.size() - 1:
		for i in TRANCHES:
			var j := (i + 1) % TRANCHES
			for sommet: int in [a * TRANCHES + i, (a + 1) * TRANCHES + j, (a + 1) * TRANCHES + i,
					a * TRANCHES + i, a * TRANCHES + j, (a + 1) * TRANCHES + j]:
				outil.add_index(sommet)
	outil.generate_normals()
	outil.generate_tangents()
	mesh = outil.commit()
	var matiere := StandardMaterial3D.new()
	matiere.albedo_texture = TERRE
	matiere.albedo_color = Color(0.62, 0.56, 0.5)
	matiere.vertex_color_use_as_albedo = true
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.normal_enabled = true
	matiere.normal_texture = TERRE_RELIEF
	matiere.roughness = 1.0
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = matiere


# Le sol sous un point donné par rapport au centre, lui aussi par rapport au centre.
func _au_sol(ecart: Vector3) -> Vector3:
	var ici := position + ecart
	var requete := PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 3.0, ici + Vector3.DOWN * 5.0, Calques.DECOR)
	for heros: CollisionObject3D in get_tree().get_nodes_in_group("joueur"):
		requete.exclude += [heros.get_rid()]
	var sol := get_world_3d().direct_space_state.intersect_ray(requete)
	return ecart if sol.is_empty() else sol["position"] - position
