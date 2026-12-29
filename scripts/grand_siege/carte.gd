extends "res://scripts/main.gd"
## =============================================================================
## carte.gd — La carte du grand siège (scenes/mondes/grand_siege.tscn)
## =============================================================================
## Les mêmes raccords que les autres cartes (main.gd), sur un autre lieu : la gorge du Verrou.
## Le terrain et la forteresse viennent des données (data/mondes/grand_siege/), la nuit de
## nuit.gd. Les systèmes de la carte d'essai qui n'ont rien à faire ici sont éteints dans
## data/mondes/grand_siege/systemes.json.

const Monde := preload("res://scripts/monde/monde.gd")
const TerrainMonde := preload("res://scripts/monde/terrain_monde.gd")
const Nuit := preload("res://scripts/grand_siege/nuit.gd")
const Tenue := preload("res://scripts/grand_siege/tenue.gd")

var nuit: Node3D

var _terrain: Node3D


func _enter_tree() -> void:
	Monde.ouvert = Nuit.MONDE
	super()
	_terrain = TerrainMonde.construire(self, Nuit.MONDE)
	nuit = Nuit.new()
	add_child(nuit)


func _ready() -> void:
	super()
	Tenue.donner_au_depart(get_node("/root/Joueur"), nuit.reglages["heros"])
	nuit.habiller_le_sol(_terrain)
	nuit.assombrir($WorldEnvironment, $Sun)


func _exit_tree() -> void:
	super()
	Monde.ouvert = ""


# Pas de carte ni de minicarte : la leur montre un autre pays. Les feux et les cors guident.
func _raccorder_cartes() -> void:
	$Minimap.visible = false
	$Minimap.process_mode = Node.PROCESS_MODE_DISABLED
