extends ProgressBar
## =============================================================================
## barre_experience.gd — Barre d'expérience, numéro de niveau, annonce de montée
## =============================================================================
## Se branche seule sur Joueur.personnage : hud.gd n'a rien à faire.

const DUREE_MESSAGE := 2.0
const TITRES := &"titre_du_milieu"  # ecran_histoire.gd y est aussi ; butin_joueur.gd se range sous eux

# Par son chemin : écrit "Joueur.", ce script échouerait au contrôle de syntaxe.
@onready var _personnage: Personnage = get_node("/root/Joueur").personnage
@onready var etiquette_niveau: Label = $EtiquetteNiveau
@onready var message_niveau: Label = $"../MessageNiveau"
@onready var _minuterie: Timer = $Minuterie

var _descente := 0.0


func _ready() -> void:
	_personnage.experience_change.connect(_sur_experience_change)
	_personnage.niveau_change.connect(_sur_niveau_change)
	_personnage.niveau_monte.connect(_sur_niveau_monte)
	message_niveau.add_to_group(TITRES)
	set_process(false)
	_minuterie.timeout.connect(func() -> void:
		message_niveau.hide()
		set_process(false))
	_sur_niveau_change(_personnage.obtenir_niveau())
	_sur_experience_change(_personnage.obtenir_experience(), _personnage.obtenir_experience_requise())


## [param requise] vaut 0 au niveau maximum : barre pleine.
func _sur_experience_change(experience: int, requise: int) -> void:
	max_value = maxi(requise, 1)
	value = experience if requise > 0 else 1


func _sur_niveau_change(niveau: int) -> void:
	etiquette_niveau.text = "Niveau %d" % niveau


func _sur_niveau_monte(niveau: int) -> void:
	message_niveau.text = "Niveau %d" % niveau
	message_niveau.show()
	set_process(true)
	_process(0.0)
	_minuterie.start(DUREE_MESSAGE)


# « Nouvel objectif » s'écrit au même endroit : tant qu'il est là, le niveau se range dessous
# (même règle que les lignes du butin, butin_joueur.gd).
func _process(_delta: float) -> void:
	var bas := 0.0
	for titre: Control in get_tree().get_nodes_in_group(TITRES):
		if titre != message_niveau and titre.is_visible_in_tree() and titre.modulate.a > 0.05 and titre.scale.x > 0.95:
			bas = maxf(bas, titre.get_global_rect().end.y)
	var haut := message_niveau.global_position.y - _descente
	_descente = maxf(bas + 4.0 - haut, 0.0) if bas > 0.0 else 0.0
	message_niveau.global_position.y = haut + _descente
