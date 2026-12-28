extends "res://scripts/boss_final/terre/cible_ver.gd"
## =============================================================================
## noeud_racines.gd — Un nœud des racines du Ver : un coup, et il brûle
## =============================================================================
## La flamme du Phénix est passée dans l'arme portée : n'importe quelle attaque, de
## n'importe quelle arme, suffit.

signal brule(degats: int)

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")

var _forme: Node3D


func _init(rayon := 1.0, bras := 2.0) -> void:
	super("Racines", 1, rayon)
	hauteur_visee = 1.6
	_forme = Formes.racines(rayon * 0.8, bras)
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
	for morceau: MeshInstance3D in _forme.find_children("*", "MeshInstance3D", true, false):
		morceau.material_override = Formes.matiere(Color("ff7a1f"), 3.0)
	var fin := create_tween()
	fin.tween_property(_forme, "scale", Vector3(1.0, 0.05, 1.0), 0.5).set_ease(Tween.EASE_IN)
	fin.tween_callback(queue_free)
