extends Node
## =============================================================================
## commande_restart.gd — /restart : une partie neuve sans fermer le jeu
## =============================================================================
## Système « commande_restart », posé par vagues_chateau.gd. Tapée une fois, elle dit ce
## qui sera perdu et ne change rien. Retapée dans les DELAI_S, elle ouvre la partie neuve
## qu'on a après une mort : recommencer(), dans vagues_chateau.gd.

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


func executer(_arguments: PackedStringArray) -> String:
	if get_node("../../Player/RetourAuSpawn").en_cours():
		return "Cette partie est déjà finie : la suivante arrive."
	if _confirmation.is_stopped():
		_confirmation.start(DELAI_S)
		return "Tu vas perdre toute ta partie : niveau, cartes, équipement, sac, or et coffre, tout sauf ton record de vagues. " \
			+ "Pour confirmer, retape /restart dans les %d secondes." % DELAI_S
	_confirmation.stop()
	_vagues.recommencer()
	return "Voilà une partie neuve."
