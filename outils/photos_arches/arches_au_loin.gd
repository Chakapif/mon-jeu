extends Node3D
## =============================================================================
## arches_au_loin.gd — Trois arches d'esprit allumées, à 10, 22 et 40 m de la vue
## =============================================================================
##   essai image outils/photos_arches/arches_au_loin.tscn vue.jpg 150
## Pour voir si une arche garde sa lueur de loin (au-delà de « loin_m », le modèle léger).
## Rien d'ici ne sert au jeu.

const Arche := preload("res://scripts/boss_final/decor/arche.gd")
const PLACES := [Vector3(-3.5, 0.0, -10.0), Vector3(2.0, 0.0, -22.0), Vector3(9.0, 0.0, -40.0)]


func _ready() -> void:
	var monde := WorldEnvironment.new()
	monde.environment = Environment.new()
	monde.environment.background_mode = Environment.BG_COLOR
	monde.environment.background_color = Color(0.03, 0.02, 0.05)
	monde.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	monde.environment.ambient_light_color = Color(0.25, 0.22, 0.3)
	monde.environment.glow_enabled = true
	add_child(monde)
	var soleil := DirectionalLight3D.new()
	soleil.light_energy = 0.3
	soleil.rotation_degrees = Vector3(-40.0, 30.0, 0.0)
	add_child(soleil)
	var sol := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2(120.0, 120.0)
	sol.mesh = plan
	add_child(sol)
	var vue := Camera3D.new()
	vue.position = Vector3(0.0, 2.0, 0.0)
	vue.rotation_degrees = Vector3(-2.0, 0.0, 0.0)
	add_child(vue)
	vue.make_current()
	for i in PLACES.size():
		var arche := Arche.new()
		arche.lieu = ["eau", "feu", "air"][i]
		arche.position = PLACES[i]
		add_child(arche)
		arche.ouvrir()
	get_node("/root/Debug").noter("photo", "arches allumées à 10, 22 et 40 m (eau, feu, air)")
