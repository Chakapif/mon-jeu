extends "res://scripts/main.gd"
## =============================================================================
## carte.gd — La carte des mines (scenes/mondes/mines.tscn)
## =============================================================================
## Les mêmes raccords que les autres cartes (main.gd), les mêmes vagues que Jeanzantest
## (vagues_chateau.gd), sur un autre lieu. Tout ce qui change est dans les données de
## scripts/bdd/data/mondes/mines/, et dans quatre scripts de ce dossier :
##   lieu.gd     le tombeau, la porte, la salle, les galeries, les torches ;
##   manches.gd  les premiers gobelins, ce qui entoure les manches ;
##   demon.gd    le démon de feu, après la dixième manche ;
##   lieu_sons.gd  la caverne, la foule et la musique du démon.
## Qui fait quoi : docs/conception/2026-12-30-mines-contrat.md.

const Monde := preload("res://scripts/monde/monde.gd")
const TerrainMonde := preload("res://scripts/monde/terrain_monde.gd")
const Lieu := preload("res://scripts/mines/lieu.gd")
const Manches := preload("res://scripts/mines/manches.gd")
const Demon := preload("res://scripts/mines/demon.gd")
const SonsDuLieu := preload("res://scripts/mines/lieu_sons.gd")
const Essais := preload("res://scenes/panneau_essais.tscn")
## Nœud de la scène -> sa place dans lieux.json.
const PLACES := {"SpawnPoint": "depart", "Player": "depart", "Pnjs/Nain": "nain", "Pnjs/Marchand": "marchand",
	"CoffrePersonnel": "coffre"}

var lieu: Lieu
var manches: Manches
var demon: Demon


func _enter_tree() -> void:
	Monde.ouvert = carte
	super()
	TerrainMonde.construire(self, carte)
	lieu = Lieu.new()
	lieu.name = "Lieu"
	add_child(lieu)
	for noeud: String in PLACES:
		get_node(noeud).position = Lieu.place(PLACES[noeud])
		if noeud != "Player":  # son corps ne tourne jamais (player.gd)
			get_node(noeud).rotation.y = Lieu.cap(PLACES[noeud])


func _ready() -> void:
	super()
	# Tous les deux avant d'être ajoutés : dans son _ready, chacun trouve l'autre.
	manches = Manches.new()
	manches.name = "Manches"
	demon = Demon.new()
	demon.name = "Demon"
	add_child(manches)
	add_child(demon)
	add_child(SonsDuLieu.new())
	add_child(Essais.instantiate())  # la liste F2, après eux : elle refuse une commande que personne n'a encore ajoutée


func _exit_tree() -> void:
	super()
	Monde.ouvert = ""


# Pas de carte ni de minicarte : la leur montre un autre pays. Seul son cadre s'en va : la
# liste des essais (F2) se range dessous, et se cache avec elle (panneau_essais.gd).
func _raccorder_cartes() -> void:
	var minicarte: Control = $Minimap/ZoneMinimap/Cadre
	minicarte.visible = false
	minicarte.process_mode = Node.PROCESS_MODE_DISABLED
	$Hud.bouton_carte.visible = false
