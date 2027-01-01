extends Node
## =============================================================================
## commande_restart.gd — /restart : une partie neuve sans fermer le jeu
## =============================================================================
## Système « commande_restart », posé par vagues_chateau.gd. Tapée une fois, elle dit ce
## qui sera perdu et ne change rien. Retapée dans les DELAI_S, elle ouvre la partie neuve
## qu'on a après une mort : recommencer(), dans vagues_chateau.gd. Avec un mot derrière,
## « /restart non », elle n'efface rien et oublie la première demande.

const Catalogue := preload("res://scripts/bdd/catalogue.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const NOM := "restart"
const DELAI_S := 10.0

var _vagues: Node
var _confirmation := Timer.new()  # tourne : la prochaine demande confirme


func _init(vagues: Node) -> void:
	name = "CommandeRestart"
	_vagues = vagues
	# En vrai temps : le chat ouvert met le jeu en pause.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_confirmation.one_shot = true
	_confirmation.ignore_time_scale = true
	add_child(_confirmation)


func _ready() -> void:
	Commandes.ajouter(NOM, "recommencer une partie neuve : tu perds tout, sauf ton record de vagues", executer)


# Les commandes passent d'une carte à l'autre : ailleurs, celle-ci n'existe pas.
func _exit_tree() -> void:
	Commandes.oublier(NOM)


func executer(arguments: PackedStringArray) -> String:
	if not arguments.is_empty():
		_confirmation.stop()
		return Commandes.refuser("Annulé : /restart n'a rien effacé. Pour une partie neuve, tape /restart tout seul.")
	if get_node("../../Player/RetourAuSpawn").en_cours():
		return Commandes.refuser("Cette partie est déjà finie : la suivante arrive.")
	if _confirmation.is_stopped():
		_confirmation.start(DELAI_S)
		return Commandes.refuser("Tu vas perdre toute ta partie : niveau, cartes, équipement, sac, or et coffre, tout sauf ton record de vagues. " \
			+ "Pour confirmer, retape /restart dans les %d secondes." % DELAI_S)
	_confirmation.stop()
	return "Voilà une partie neuve." if _vagues.recommencer() else _sans_partie_neuve()


# Le fichier n'a pas pu s'écrire, ou mourir ne fait plus tout perdre (F1) : la carte reste
# ouverte et le héros perd ce que retire _perdre_a_la_mort(), dans retour_au_spawn.gd.
func _sans_partie_neuve() -> String:
	var perdu: PackedStringArray = []
	if Catalogue.systeme_actif("niveaux_perdus_a_la_mort"):
		perdu.append("tes niveaux")
	if Catalogue.systeme_actif("equipement_perdu_a_la_mort"):
		perdu.append("ton équipement")
	if not perdu.is_empty():
		perdu.append("tes cartes")
	return "Pas de partie neuve cette fois : la carte n'a pas été rechargée. Les vagues repartent de la première. %sTon or, tes potions et ton coffre restent." \
		% ("" if perdu.is_empty() else "Tu as perdu %s. " % ", ".join(perdu))
