extends "res://scripts/main.gd"
## =============================================================================
## grand_monde.gd — La base du grand monde de l'alpha (scenes/grand_monde/grand_monde.tscn)
## =============================================================================
## Un sol plat gris, centré sur l'origine, le ciel, le soleil et un bord. Le côté est une seule
## valeur, « cote_m » de data/grand_monde/grand_monde.json (8 192 m) : sol.gd en tire tout.
## Le héros naît au centre exact, (0, 0).
## Les mêmes raccords que les autres cartes (main.gd) pour le héros, sa barre et la longue-vue ;
## rien d'autre. Les réglages sont les données communes, puis data/grand_monde/reglages/ :
## aucun fichier de la carte d'essai.
##
## Éteint ici, parce que tout suppose la carte de 500 m : la minicarte et la grande carte, la
## gare, les vagues, le dragon (rien de cela n'est posé), et la partie : aucune n'est lue ni
## écrite, celles des autres cartes restent telles quelles.

const REGLAGES := "res://scripts/bdd/data/grand_monde/grand_monde.json"
const Repere := preload("res://scripts/grand_monde/repere.gd")
const Sol := preload("res://scripts/grand_monde/sol.gd")

## grand_monde.json.
var reglages: Dictionary
## Millisecondes de _enter_tree à la fin de _ready.
var duree_ouverture_ms := 0
var repere: Node

var _debut_ms := 0


static func lire_reglages() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))


# Ce que fait main.gd avant tout _ready, sans la partie ni ce que la carte de 500 m demande.
func _enter_tree() -> void:
	_debut_ms = Time.get_ticks_msec()
	reglages = lire_reglages()
	Sol.construire(self, reglages)
	if Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"]):
		get_node("/root/Joueur").relire_donnees()
		get_node("/root/Joueur").talents.perdus = []
	# La partie : ni lue ni écrite. Sauvegarde connaît seulement le nom de la carte ouverte.
	var sauvegarde := get_node("/root/Sauvegarde")
	sauvegarde.carte = carte
	sauvegarde.visite = {}
	sauvegarde.rechargement = false
	sauvegarde.actif = false
	var debug := get_node("/root/Debug")
	debug.noter("carte", "ouverte : %s" % carte)
	debug.noter("sauvegarde", "grand monde : aucune partie lue ni écrite, celles des autres cartes ne changent pas")
	get_node("/root/Exemplaires").ouvrir(carte)
	get_node("/root/Joueur").donner_le_depart()


func _ready() -> void:
	super()
	repere = Repere.new($Player, reglages, $Terrain/Sol/Mesh.mesh.material)
	repere.name = "Repere"
	add_child(repere)
	duree_ouverture_ms = Time.get_ticks_msec() - _debut_ms
	var cote: float = reglages["cote_m"]
	get_node("/root/Debug").noter("carte", "grand monde ouvert en %d ms : sol de %d m × %d m, héros en %s, bord à %.0f m" % [
		duree_ouverture_ms, cote, cote, Repere.texte_lieu($Player.global_position), Repere.distance_au_bord($Player.global_position, cote)])


# Ni minicarte ni grande carte : elles montrent la carte de 500 m. Leur place reste, le nom
# de la carte y est écrit (menu_pause.gd).
func _raccorder_cartes() -> void:
	$Minimap/ZoneMinimap/Cadre.visible = false
	$Minimap/ZoneMinimap/Cadre.process_mode = Node.PROCESS_MODE_DISABLED
	get_node("/root/Debug").noter("carte", "grand monde : minicarte et grande carte éteintes (elles supposent la carte de 500 m)")
	if $Hud.has_signal("carte_demandee"):
		$Hud.connect("carte_demandee", func() -> void:
			get_node("/root/Debug").noter("carte", "grande carte demandée : rien, elle est éteinte sur le grand monde"))
