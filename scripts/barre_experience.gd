extends ProgressBar
## =============================================================================
## barre_experience.gd — Barre d'expérience, numéro de niveau, annonce de montée
## =============================================================================
## Se branche seule sur Joueur.personnage : hud.gd n'a rien à faire.

const DUREE_MESSAGE := 2.0

# Par son chemin : écrit "Joueur.", ce script échouerait au contrôle de syntaxe.
@onready var _personnage: Personnage = get_node("/root/Joueur").personnage
@onready var etiquette_niveau: Label = $EtiquetteNiveau
@onready var message_niveau: Label = $"../MessageNiveau"
@onready var _minuterie: Timer = $Minuterie


func _ready() -> void:
	_personnage.experience_change.connect(_sur_experience_change)
	_personnage.niveau_change.connect(_sur_niveau_change)
	_personnage.niveau_monte.connect(_sur_niveau_monte)
	_minuterie.timeout.connect(message_niveau.hide)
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
	_minuterie.start(DUREE_MESSAGE)
