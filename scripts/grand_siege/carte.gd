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
const Commandes := preload("res://scripts/commandes_terminal.gd")
const EmmeneMoi := preload("res://scripts/emmene_moi.gd")
const Immortel := preload("res://scripts/immortel.gd")
const Tenue := preload("res://scripts/grand_siege/tenue.gd")
const Creux := preload("res://scripts/grand_siege/creux.gd")

var nuit: Node3D

var _terrain: Node3D


func _enter_tree() -> void:
	Monde.ouvert = Nuit.MONDE
	super()
	_terrain = TerrainMonde.construire(self, Nuit.MONDE)
	nuit = Nuit.new()
	add_child(nuit)
	nuit.add_child(Creux.new())  # le héros resté dans un creux : au journal
	nuit.add_child(load("res://scripts/grand_siege/derniere_charge.gd").new())  # la dernière charge, avant l'aube


func _ready() -> void:
	super()
	if not get_node("/root/Sauvegarde").en_visite():  # le vrai siège se joue avec ce qu'on a
		Tenue.donner_au_depart(get_node("/root/Joueur"), nuit.reglages["heros"])
	nuit.habiller_le_sol(_terrain)
	nuit.assombrir($WorldEnvironment, $Sun)
	Commandes.ajouter("nuit", "repart d'un moment de la nuit : attente, echelles, belier, breche, porte", nuit.aller_au_moment)
	# D'ordinaire posée par retour_sur.gd, éteint ici : sans elle, aucun retour vers la carte d'essai.
	Commandes.ajouter("lieu", "te ramène sur la carte d'essai, ta partie comme tu l'as laissée",
		func(mots: PackedStringArray) -> String: return EmmeneMoi.commande(get_tree(), mots))
	Immortel.reprendre.call_deferred(get_tree())


func _exit_tree() -> void:
	super()
	Commandes.oublier("nuit")
	Commandes.oublier("lieu")
	Monde.ouvert = ""


# Pas de carte ni de minicarte : la leur montre un autre pays. Les feux et les cors guident.
func _raccorder_cartes() -> void:
	# Sa place reste : le bouton et la liste « À tester » y sont accrochés.
	$Minimap/ZoneMinimap/Cadre.visible = false
	$Minimap/ZoneMinimap/Cadre.process_mode = Node.PROCESS_MODE_DISABLED
