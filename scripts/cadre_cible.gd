extends CanvasLayer
## =========================================================================
## cadre_cible.gd — Nom et PV de la cible en haut de l'écran, et messages
## =========================================================================
## Rempli par ciblage.gd. Ne prend jamais la souris. Sous la barre de vie, « effets » : ce
## qui agit sur la cible, une case par effet, posée par qui le connaît (ecran_tisseombre.gd).

@onready var cadre: PanelContainer = $Haut/Cadre
@onready var nom: Label = $Haut/Cadre/Contenu/Nom
@onready var barre: ProgressBar = $Haut/Cadre/Contenu/PV
@onready var chiffres: Label = $Haut/Cadre/Contenu/PV/Chiffres
@onready var etiquette_message: Label = $Haut/Message

var _restant := 0.0
var effets := HBoxContainer.new()


func _ready() -> void:
	effets.name = "Effets"
	effets.alignment = BoxContainer.ALIGNMENT_CENTER
	effets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	effets.add_theme_constant_override("separation", 4)
	$Haut/Cadre/Contenu.add_child(effets)
	# Vide, la rangée ne prend aucune place : le cadre garde sa hauteur (barre_boss.gd range dessous).
	effets.visible = false
	effets.child_entered_tree.connect(func(_case: Node) -> void: effets.visible = true)
	effets.child_exiting_tree.connect(func(_case: Node) -> void: effets.visible = effets.get_child_count() > 1)


func montrer(nom_cible: String, pv: int, pv_max: int) -> void:
	cadre.visible = true
	nom.text = nom_cible
	barre.max_value = pv_max
	barre.value = pv
	chiffres.text = "%s / %s" % [lisible(pv), lisible(pv_max)]


## Par paquets de trois chiffres à partir de 10 000 : « 3 589 000 ».
static func lisible(nombre: int) -> String:
	var texte := str(nombre)
	if nombre < 10000:
		return texte
	for place in range(texte.length() - 3, 0, -3):
		texte = texte.insert(place, "\u00a0")
	return texte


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
