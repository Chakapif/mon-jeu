extends MultiMeshInstance3D
## poussiere.gd — Des grains qui flottent autour de la caméra (poussiere.gdshader) :
## cendres, braises, neige marine, givre. Réglages : « nombre » et les noms du shader.

const GRAINS := preload("res://scripts/boss_final/monde/poussiere.gdshader")

var matiere := ShaderMaterial.new()


func _init(reglages: Dictionary) -> void:
	matiere.shader = GRAINS
	for nom: String in reglages:
		var valeur: Variant = reglages[nom]
		if nom == "couleur":
			valeur = Color(valeur[0], valeur[1], valeur[2], valeur[3])
		elif valeur is Array:
			valeur = Vector3(valeur[0], valeur[1], valeur[2])
		if nom != "nombre":
			matiere.set_shader_parameter(nom, valeur)
	var grain := QuadMesh.new()
	grain.material = matiere
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = grain
	multimesh.instance_count = int(reglages["nombre"])
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 4
	for i in multimesh.instance_count:
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
		multimesh.set_instance_custom_data(i, Color(hasard.randf(), hasard.randf(), hasard.randf(), hasard.randf()))
	# Ils suivent la caméra : jamais écartés parce qu'on ne regarde pas leur nœud.
	custom_aabb = AABB(Vector3.ONE * -400.0, Vector3.ONE * 800.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
