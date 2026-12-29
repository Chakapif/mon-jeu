extends Node
## =============================================================================
## effet_niveau_joueur.gd — Joue l'effet de montée de niveau sur le joueur
## =============================================================================
## Nœud "EffetNiveau" de scenes/player.tscn. À chaque niveau_monte, ajoute
## [member scene_effet] au joueur (elle le suit donc dans ses déplacements).
## La scène doit se supprimer elle-même quand elle a fini.
##   - plusieurs niveaux d'un coup : un seul effet ;
##   - nouvelle montée pendant l'effet : il repart du début, sans s'empiler ;
##   - chargement d'une partie : rien (niveau_monte n'est pas émis).

## L'effet à jouer : remplaçable dans l'Inspecteur, sans toucher au code.
@export var scene_effet: PackedScene

const Signes := preload("res://scripts/signes/signes.gd")

# Par son chemin, comme progression_joueur.gd.
@onready var _personnage: Personnage = get_node("/root/Joueur").personnage

var _effet: Node
var _demande := false


func _ready() -> void:
	_personnage.niveau_monte.connect(_sur_niveau_monte)


func _sur_niveau_monte(_niveau: int) -> void:
	# Différé : tous les niveaux gagnés au même instant ne font qu'un effet.
	if not _demande:
		_demande = true
		_jouer.call_deferred()


func _jouer() -> void:
	_demande = false
	if scene_effet == null:
		return
	if is_instance_valid(_effet):
		_effet.get_parent().remove_child(_effet)
		_effet.queue_free()
	_effet = Signes.scene_de_niveau(get_tree(), scene_effet).instantiate()
	get_parent().add_child(_effet)
