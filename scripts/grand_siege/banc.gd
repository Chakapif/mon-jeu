extends Node3D
## =============================================================================
## banc.gd — Le grand siège tout seul, pour les tests et les mesures
## =============================================================================
## Une carte nue faite à partir des mêmes fichiers que la vraie : le terrain (relief.exr), la
## lumière, le héros, et la nuit. Pas de menu, pas de château, pas d'autres ennemis.
##     var banc := Banc.new()
##     root.add_child(banc)       # banc.nuit, banc.heros

const Nuit := preload("res://scripts/grand_siege/nuit.gd")
const TerrainMonde := preload("res://scripts/monde/terrain_monde.gd")
const HEROS := preload("res://scenes/player.tscn")

## Avant que la nuit commence : le moment de changer ses réglages.
signal nuit_prete(nuit: Node3D)

## Faux : sans ciel ni pluie, ni matière du sol (tests sans image).
var avec_image := true
var nuit: Node3D
var heros: CharacterBody3D


func _ready() -> void:
	name = "Banc"
	var monde := WorldEnvironment.new()
	monde.name = "WorldEnvironment"
	monde.environment = Environment.new()
	add_child(monde)
	var soleil := DirectionalLight3D.new()
	soleil.name = "Sun"
	add_child(soleil)
	nuit = Nuit.new()
	nuit_prete.emit(nuit)
	var depart := Marker3D.new()
	depart.name = "SpawnPoint"
	var ou: Array = nuit.reglages["depart"]
	depart.position = Vector3(ou[0], ou[1], ou[2])
	add_child(depart)
	heros = HEROS.instantiate()
	heros.position = depart.position
	add_child(heros)
	add_child(nuit)
	var terrain := TerrainMonde.construire(self, nuit.MONDE)
	if avec_image:
		nuit.habiller_le_sol(terrain)
		nuit.assombrir(monde, soleil)
