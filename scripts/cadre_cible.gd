extends CanvasLayer
## =========================================================================
## cadre_cible.gd — Nom et PV de la cible en haut de l'écran, et messages
## =========================================================================
## Rempli par ciblage.gd. Ne prend jamais la souris.

@onready var cadre: PanelContainer = $Haut/Cadre
@onready var nom: Label = $Haut/Cadre/Contenu/Nom
@onready var barre: ProgressBar = $Haut/Cadre/Contenu/PV
@onready var chiffres: Label = $Haut/Cadre/Contenu/PV/Chiffres
@onready var etiquette_message: Label = $Haut/Message

var _restant := 0.0


func montrer(nom_cible: String, pv: int, pv_max: int) -> void:
	cadre.visible = true
	nom.text = nom_cible
	barre.max_value = pv_max
	barre.value = pv
	chiffres.text = "%d / %d" % [pv, pv_max]


func cacher() -> void:
	cadre.visible = false


func message(texte: String, duree: float) -> void:
	etiquette_message.text = texte
	etiquette_message.visible = true
	_restant = duree


func _process(delta: float) -> void:
	_restant -= delta
	if _restant <= 0.0:
		etiquette_message.visible = false
