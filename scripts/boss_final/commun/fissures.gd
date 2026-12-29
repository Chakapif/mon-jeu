extends RefCounted
## fissures.gd — Un corps qui se fend : des traits de lumière, de 0 (rien) à 1 (partout).
##     var fissures := Fissures.new()
##     fissures.poser(corps, Color.RED)
##     fissures.montrer(0.5)
##     fissures.retirer()

const MATIERE := preload("res://scripts/boss_final/commun/fissures.gdshader")

var _habits := {}  # maille -> ce qu'elle portait par-dessus


func poser(corps: Node, couleur: Color) -> void:
	retirer()
	var fiche: Dictionary = ReglagesBossFinal.lire("commun")["examen"]["fissures"]
	for maille: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		if maille.mesh == null:
			continue
		var matiere := ShaderMaterial.new()
		matiere.shader = MATIERE
		matiere.set_shader_parameter("couleur", couleur)
		matiere.set_shader_parameter("force", fiche["force"])
		# Autant de morceaux sur un petit corps que sur un géant.
		matiere.set_shader_parameter("densite",
			float(fiche["par_corps"]) / maxf(maille.mesh.get_aabb().get_longest_axis_size(), 0.001))
		matiere.set_shader_parameter("avance", 0.0)
		_habits[maille] = maille.material_overlay
		maille.material_overlay = matiere


func vide() -> bool:
	return _habits.is_empty()


func montrer(avance: float) -> void:
	for maille in _habits:
		if is_instance_valid(maille):
			(maille.material_overlay as ShaderMaterial).set_shader_parameter("avance", avance)


func retirer() -> void:
	for maille in _habits:
		if is_instance_valid(maille):
			maille.material_overlay = _habits[maille]
	_habits.clear()
