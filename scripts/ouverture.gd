extends Node
## =============================================================================
## ouverture.gd — Rien ne frappe le héros tant que la carte n'a pas fini de s'ouvrir
## =============================================================================
## La carte s'ouvre par à-coups : l'écran « Chargement… » (prechauffage.gd), puis de longues
## images où des fichiers se lisent encore. Les ennemis, eux, avancent et frappent déjà : une
## partie rouverte devant une vague perdait un cinquième de sa vie avant de pouvoir bouger.
## Tant que ce nœud est là, aucun coup ne porte (combat_joueur.gd, _pas_encore_ouvert()).
## Il s'en va quand le jeu tourne rond : CALMES images de suite, chacune sous CALME_MS ; au plus
## tard AU_PLUS_S après l'écran de chargement. Au journal : combien de temps, combien de coups.
##
## Créé par main.gd. Rien sans fenêtre (tests, --headless) : là, rien ne se fige.

const GROUPE := &"ouverture"
const CALME_MS := 250
const CALMES := 20
const AU_PLUS_S := 45.0

## Coups arrêtés, pour le journal.
var coups := 0

var _debut := Time.get_ticks_msec()
var _derniere := 0
var _sans_ecran_depuis := 0
var _calmes := 0


func _ready() -> void:
	name = "Ouverture"
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		queue_free()
		return
	add_to_group(GROUPE)


func _process(_delta: float) -> void:
	var maintenant := Time.get_ticks_msec()
	var image := maintenant - _derniere
	_derniere = maintenant
	if get_tree().get_first_node_in_group("prechauffage") != null:
		_sans_ecran_depuis = 0
		return
	if _sans_ecran_depuis == 0:
		_sans_ecran_depuis = maintenant
		return
	if avancer(image) or maintenant - _sans_ecran_depuis > AU_PLUS_S * 1000.0:
		get_node("/root/Debug").noter("carte", "ouverture finie en %.1f s, dont %.1f s après l'écran de chargement ; %d coup(s) arrêté(s)" % [
			(maintenant - _debut) / 1000.0, (maintenant - _sans_ecran_depuis) / 1000.0, coups])
		remove_from_group(GROUPE)
		queue_free()


## Une image de [param ms] de plus. Vrai quand le jeu tourne rond.
func avancer(ms: int) -> bool:
	_calmes = _calmes + 1 if ms < CALME_MS else 0
	return _calmes >= CALMES
