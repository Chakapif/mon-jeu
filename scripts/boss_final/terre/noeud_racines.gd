extends "res://scripts/boss_final/terre/cible_ver.gd"
## =============================================================================
## noeud_racines.gd — Un nœud des racines du Ver : un coup, et il brûle
## =============================================================================
## La flamme du Phénix est passée dans l'arme portée : n'importe quelle attaque, de
## n'importe quelle arme, suffit.

signal brule(degats: int)

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const Flammes := preload("res://scripts/boss_final/feu/flammes.gd")
const BRULENT := preload("res://scripts/boss_final/terre/racines_qui_brulent.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const FLAMMES_PAR_NOEUD := 22
const BRULE_S := 0.7

var _forme: Node3D
var _etendue := 1.0  # jusqu'où vont ses bras, en mètres


func _init(rayon := 1.0, bras := 2.0) -> void:
	super("Racines", 1, rayon)
	hauteur_visee = 1.6
	_forme = Formes.racines(rayon * 0.8, bras)
	_etendue = maxf(rayon, bras * 0.7)
	apparence = _forme
	add_child(_forme)
	touchable = true


func subir_degats(montant: int) -> void:
	if not est_vivant() or montant <= 0 or not touchable:
		return
	bruler()
	brule.emit(montant)


## Le feu le mange (coup du héros, ou Esprit du feu qui libère quelqu'un).
func bruler() -> void:
	if not est_vivant():
		return
	mourir()
	var ecorce := Formes.Chairs.matiere("ecorce")
	var habit := ShaderMaterial.new()
	habit.shader = BRULENT
	habit.set_shader_parameter("bruit", BRUIT)
	habit.set_shader_parameter("ecorce", ecorce.albedo_texture)
	habit.set_shader_parameter("teinte", ecorce.albedo_color)
	habit.set_shader_parameter("part", 0.0)
	for morceau: MeshInstance3D in _forme.find_children("*", "MeshInstance3D", true, false):
		morceau.material_override = habit
	var places := []
	for i in FLAMMES_PAR_NOEUD:
		var loin := Vector2.from_angle(i * 2.39996) * sqrt((i + 0.5) / FLAMMES_PAR_NOEUD) * _etendue
		places.append(Vector3(loin.x, 0.0, loin.y))
	var feu := Flammes.semer(self, Flammes.matiere(1.7, Color.TRANSPARENT), places)
	feu.matiere.set_shader_parameter("force", 0.0)
	feu.matiere.render_priority = 3  # le sable est dessiné avec ce qui est transparent : elles passent après lui
	var fin := create_tween()
	fin.tween_property(feu.matiere, "shader_parameter/force", 1.0, 0.12)
	fin.parallel().tween_property(habit, "shader_parameter/part", 1.0, BRULE_S)
	fin.tween_property(feu.matiere, "shader_parameter/force", 0.0, 0.4)
	fin.tween_callback(queue_free)
