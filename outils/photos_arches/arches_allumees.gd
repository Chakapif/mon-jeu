extends Node3D
## =============================================================================
## arches_allumees.gd — Les cinq arches des esprits, toutes allumées, sur l'anneau de la dalle
## =============================================================================
##   essai image outils/photos_arches/arches_allumees.tscn vue.jpg 150
## Vues du sol, de 15 à 22 m : la plus proche avec son modèle entier, les autres au-delà de
## « loin_m », avec le modèle léger. Elles gardent leur lueur. Au journal « [photo] » : les
## appels de dessin, éteintes puis toutes allumées. Rien d'ici ne sert au jeu.

const Arche := preload("res://scripts/boss_final/decor/arche.gd")
const RAYON_M := 27.3     # rayon_dalle_m moins du_bord_m (sorcier.json)
const ANGLES := [130.0, 155.0, 180.0, 205.0, 230.0]
const ELEMENTS := ["air", "eau", "feu", "terre", "foudre"]

var _arches: Array[Arche] = []


func _ready() -> void:
	var monde := WorldEnvironment.new()
	monde.environment = Environment.new()
	monde.environment.background_mode = Environment.BG_COLOR
	monde.environment.background_color = Color(0.03, 0.02, 0.05)
	monde.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	monde.environment.ambient_light_color = Color(0.25, 0.22, 0.3)
	monde.environment.glow_enabled = true
	add_child(monde)
	var lune := DirectionalLight3D.new()
	lune.light_energy = 0.3
	lune.rotation_degrees = Vector3(-40.0, 30.0, 0.0)
	add_child(lune)
	var sol := MeshInstance3D.new()
	var disque := CylinderMesh.new()
	disque.top_radius = 30.0
	disque.bottom_radius = 30.0
	disque.height = 0.2
	sol.mesh = disque
	sol.position.y = -0.1
	add_child(sol)
	var vue := Camera3D.new()
	vue.position = Vector3(0.0, 1.7, -12.0)
	vue.rotation_degrees = Vector3(4.0, 0.0, 0.0)
	add_child(vue)
	vue.make_current()
	for i in ANGLES.size():
		var pied := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(ANGLES[i])) * RAYON_M
		var arche := Arche.new()
		arche.name = "Arche_" + ELEMENTS[i]
		arche.lieu = ELEMENTS[i]
		add_child(arche)
		arche.transform = Transform3D(Basis.looking_at(-pied, Vector3.UP, true), pied)
		_arches.append(arche)
	_mesurer()


func _mesurer() -> void:
	for i in 10:
		await get_tree().process_frame
	var eteintes := _compter()
	for arche in _arches:
		arche.ouvrir()
	for i in 100:
		await get_tree().process_frame
	var allumees := _compter()
	var vue := get_viewport().get_camera_3d().global_position
	var loin := ", ".join(_arches.map(func(a: Arche) -> String:
		return "%s à %.0f m" % [a.lieu, a.global_position.distance_to(vue)]))
	var debug := get_node("/root/Debug")
	debug.noter("photo", "arches éteintes : %d appels de dessin, %d objets, %d triangles" % eteintes)
	debug.noter("photo", "5 arches allumées : %d appels de dessin, %d objets, %d triangles" % allumees)
	print("PHOTO éteintes : %d appels, %d objets, %d triangles" % eteintes)
	print("PHOTO 5 allumées : %d appels, %d objets, %d triangles (%s)" % (allumees + [loin]))


func _compter() -> Array:
	return [int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))]
