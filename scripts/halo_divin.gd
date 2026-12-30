extends Node3D
## Le halo d'un objet divin tombé par terre : un cercle de signes gravés dans le sol, usé, dont
## les creux luisent d'un or chaud ; une lueur douce qui monte de l'objet, et de fines poussières
## d'or. De la lumière, jamais un objet posé : c'est l'objet qu'on voit d'abord. Les autres
## qualités n'ont que leur losange et leur liseré. Créé par objet_au_sol.gd.

const Calques := preload("res://scripts/calques.gd")
## Une écriture inventée, dessinée pour le jeu (outils/signes_halo.py).
const SIGNES := preload("res://assets/effets/halo_divin/signes.png")
const USURE := preload("res://assets/boss_final/neant/bruit.png")
const GRAVURE := preload("res://scripts/halo_divin_gravure.gdshader")
const LUEUR := preload("res://scripts/halo_divin_lueur.gdshader")

const OR := Color("ffb347")  # la lumière dans les creux
const DEDANS := 0.5          # m, le cercle, du centre au bord
const DEHORS := 0.86
const PARTS := 64            # tout autour, pour suivre le sol
const RANGS := 4             # en travers
const DECOLLE := 0.012       # m au-dessus du sol
const ECART_MAX := 0.35      # un sol plus haut ou plus bas : une marche, on ne la suit pas

var _gravure: MeshInstance3D


func _ready() -> void:
	_gravure = MeshInstance3D.new()
	_gravure.name = "Gravure"
	_gravure.mesh = ArrayMesh.new()  # jamais sans maillage, même avant de toucher le sol
	_gravure.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var matiere := ShaderMaterial.new()
	matiere.shader = GRAVURE
	matiere.set_shader_parameter("signes", SIGNES)
	matiere.set_shader_parameter("usure", USURE)
	matiere.set_shader_parameter("lumiere", OR)
	_gravure.material_override = matiere
	add_child(_gravure)
	add_child(_lueur())
	add_child(_poussieres("Poussieres", 36, 0.0045, 0.4, 0.13))
	add_child(_poussieres("Etincelles", 14, 0.012, 0.3, 0.5))  # plus grosses, plus hautes : vues de loin
	var lampe := OmniLight3D.new()
	lampe.light_color = Color(1.0, 0.8, 0.5)
	lampe.light_energy = 1.5
	lampe.omni_range = 3.0
	lampe.position.y = 0.45
	lampe.distance_fade_enabled = true
	lampe.distance_fade_begin = 20.0
	lampe.distance_fade_length = 8.0
	add_child(lampe)


## L'objet est arrivé : les signes se gravent dans le sol qu'il y a dessous, et tout s'allume.
func poser() -> void:
	_gravure.mesh = _anneau_sur_le_sol()
	visible = true


# Chaque point du cercle descend jusqu'au sol : sur une pente ou une bosse, rien ne flotte.
func _anneau_sur_le_sol() -> ArrayMesh:
	var espace := get_world_3d().direct_space_state
	var trace := SurfaceTool.new()
	trace.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in PARTS + 1:
		var angle := TAU * i / PARTS
		for j in RANGS + 1:
			var part := float(j) / RANGS
			var rayon := lerpf(DEHORS, DEDANS, part)
			var point := Vector3(cos(angle) * rayon, 0.0, sin(angle) * rayon)
			var ici := global_position + point
			var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
				ici + Vector3.UP * ECART_MAX, ici + Vector3.DOWN * ECART_MAX, Calques.DECOR))
			if not touche.is_empty():
				point.y = touche["position"].y - global_position.y
			trace.set_uv(Vector2(float(i) / PARTS, part))
			trace.add_vertex(point + Vector3.UP * DECOLLE)
	for i in PARTS:
		for j in RANGS:
			var a := i * (RANGS + 1) + j
			var b := a + RANGS + 1
			for sommet: int in [a, b, a + 1, b, b + 1, a + 1]:
				trace.add_index(sommet)
	trace.generate_normals()
	trace.generate_tangents()
	return trace.commit()


# Un voile de lumière, plus dense au milieu qu'au bord : on voit à travers.
func _lueur() -> MeshInstance3D:
	var forme := CylinderMesh.new()
	forme.bottom_radius = 0.3
	forme.top_radius = 0.42
	forme.height = 1.1
	forme.radial_segments = 32
	forme.rings = 1
	forme.cap_top = false
	forme.cap_bottom = false
	var matiere := ShaderMaterial.new()
	matiere.shader = LUEUR
	matiere.set_shader_parameter("usure", USURE)
	matiere.set_shader_parameter("lumiere", OR)
	forme.material = matiere
	var vue := MeshInstance3D.new()
	vue.name = "Lueur"
	vue.mesh = forme
	vue.position.y = forme.height / 2.0
	vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return vue


func _poussieres(nom: String, nombre: int, rayon: float, autour: float, elan: float) -> CPUParticles3D:
	var eclat := StandardMaterial3D.new()
	eclat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eclat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	eclat.vertex_color_use_as_albedo = true
	var grain := SphereMesh.new()
	grain.radius = rayon
	grain.height = rayon * 2.0
	grain.radial_segments = 6
	grain.rings = 3
	grain.material = eclat
	var fondu := Gradient.new()
	fondu.set_color(0, Color(OR, 0.0))
	fondu.set_color(1, Color(OR, 0.0))
	fondu.add_point(0.25, Color(1.0, 0.85, 0.55, 0.9))
	fondu.add_point(0.6, Color(OR, 0.7))
	var effet := CPUParticles3D.new()
	effet.name = nom
	effet.mesh = grain
	effet.amount = nombre
	effet.lifetime = 4.5
	effet.preprocess = 4.5
	effet.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	effet.emission_sphere_radius = autour
	effet.position.y = 0.2
	effet.direction = Vector3.UP
	effet.spread = 50.0 if elan < 0.3 else 14.0  # elles dérivent, elles ne jaillissent pas
	effet.gravity = Vector3(0.0, 0.03, 0.0)
	effet.initial_velocity_min = elan * 0.25
	effet.initial_velocity_max = elan
	effet.tangential_accel_min = -0.05
	effet.tangential_accel_max = 0.05
	effet.scale_amount_min = 0.5
	effet.scale_amount_max = 1.3
	effet.color_ramp = fondu
	effet.visibility_range_end = 30.0
	return effet
