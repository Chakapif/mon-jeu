extends Fantome
## fantome_simple.gd — Le fantôme d'un mannequin : une zone à quitter, à la couleur
## de son élément. Remplacé dès que scenes/boss_final/<élément>/fantome.tscn existe.

const Dalle := preload("res://scripts/boss_final/ossature/dalle_neant.gd")
const EffetsDanger := preload("res://scripts/effets_danger.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const ROUGE := Color(1.0, 0.1, 0.1, 0.45)

var _repere: Node3D
var _reglages: Dictionary = ReglagesBossFinal.lire("ossature")


func _ready() -> void:
	super()
	var corps := CapsuleMesh.new()
	corps.radius = 0.8
	corps.height = 3.0
	corps.material = Dalle._lueur(Color(_reglages["couleurs"][element]), 0.45)
	Dalle._maille(self, corps, Vector3(0.0, 2.0, 0.0))


func _annoncer(joueur: Node3D) -> void:
	_repere = Node3D.new()
	add_child(_repere)
	_repere.top_level = true
	_repere.global_position = joueur.global_position
	EffetsDanger.disque(_repere, float(_reglages["fantome_simple"]["rayon"]), ROUGE)


func _frapper(_joueur: Node3D) -> void:
	var rayon := float(_reglages["fantome_simple"]["rayon"])
	EffetsSorts.explosion(get_parent(), _repere.global_position, rayon)
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		if joueur.global_position.distance_to(_repere.global_position) <= rayon:
			Punitions.pour(self).appliquer(joueur, element, "fantome", self)


func _effacer() -> void:
	if _repere != null:
		_repere.queue_free()
		_repere = null
