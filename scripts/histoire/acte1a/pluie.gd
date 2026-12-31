extends Node3D
## =============================================================================
## pluie.gd — Quête 1 : il pleut, sur la route, autour du héros
## =============================================================================
## Enfant de acte1a.gd. Une averse qui suit le héros tant que l'histoire en est aux
## étapes de « quand » (data/essai/histoire/acte1a.json, clé « pluie ») ; ailleurs,
## elle cesse peu à peu. Des gouttes de Godot (GPUParticles3D), rien de plus.
## Au journal : quand elle commence, quand elle cesse.

const VEILLE_S := 1.0

var acte: Node  # acte1a.gd
var reglages: Dictionary
var gouttes: GPUParticles3D
var tombe := false
var _veille := 0.0


func _ready() -> void:
	gouttes = GPUParticles3D.new()
	gouttes.name = "Gouttes"
	gouttes.amount = int(reglages["gouttes"])
	gouttes.lifetime = float(reglages["duree_s"])
	gouttes.emitting = false
	gouttes.local_coords = false
	gouttes.visibility_aabb = AABB(Vector3(-20, -20, -20), Vector3(40, 40, 40))
	var mouvement := ParticleProcessMaterial.new()
	mouvement.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	var etendue := float(reglages["etendue_m"])
	mouvement.emission_box_extents = Vector3(etendue, 0.5, etendue)
	mouvement.direction = Vector3(0.12, -1.0, 0.05)
	mouvement.spread = 2.0
	mouvement.initial_velocity_min = float(reglages["vitesse"]) * 0.9
	mouvement.initial_velocity_max = float(reglages["vitesse"]) * 1.1
	mouvement.gravity = Vector3(0, -9.8, 0)
	mouvement.collision_mode = ParticleProcessMaterial.COLLISION_DISABLED
	gouttes.process_material = mouvement
	var forme_goutte := QuadMesh.new()
	forme_goutte.size = Vector2(0.012, float(reglages["longueur_m"]))
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = Color(str(reglages["couleur"]))
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	matiere.no_depth_test = false
	forme_goutte.material = matiere
	gouttes.draw_pass_1 = forme_goutte
	add_child(gouttes)


func _process(delta: float) -> void:
	var lui: Node3D = acte.heros()
	if lui != null:
		gouttes.global_position = lui.global_position + Vector3.UP * float(reglages["haut_m"])
		# Sous un toit (l'église noire, groupe « abris »), elle ne tombe pas sur lui.
		var abrite := get_tree().get_nodes_in_group(&"abris").any(func(a: Node) -> bool: return a.abrite(lui.global_position))
		if gouttes.visible == abrite:
			gouttes.visible = not abrite
			if tombe:
				acte.noter("pluie : %s" % ("le héros est à l'abri, elle ne se voit plus" if abrite else "le héros sort de l'abri, elle se revoit"))
	_veille -= delta
	if _veille > 0.0:
		return
	_veille = VEILLE_S
	var voulue := _voulue()
	if voulue == tombe:
		return
	tombe = voulue
	gouttes.emitting = voulue
	acte.noter("pluie : %s" % ("elle tombe, sur la route" if voulue else "elle cesse"))


func _voulue() -> bool:
	var d = acte.deroulement()
	if d == null:
		return false
	var quand: Dictionary = reglages["quand"]
	var quete := str(d.quete_en_cours().get("id", ""))
	if not quand.has(quete):
		return false
	var etapes: Array = quand[quete]
	return etapes.is_empty() or str(d.etape_en_cours().get("id", "")) in etapes
