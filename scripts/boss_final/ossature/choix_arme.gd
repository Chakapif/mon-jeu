extends "res://scripts/boss_final/ossature/autel.gd"
## choix_arme.gd — Une des six armes du Néant, dressée sur la dalle : le premier
## clic (ou F) la prend. Les autres s'effacent alors (combat_final.gd).

var objet := ""

var _arme: Node3D


func _creer_pierre() -> void:
	super()
	var chemin: String = Catalogue.obtenir_objet(objet).get("modele", "")
	if chemin == "" or not ResourceLoader.exists(chemin):
		return
	_arme = (load(chemin) as PackedScene).instantiate()
	add_child(_arme)
	_arme.position.y = 2.4
	_arme.scale = Vector3.ONE * 1.6


func _process(delta: float) -> void:
	if _arme != null:
		_arme.rotate_y(delta)
