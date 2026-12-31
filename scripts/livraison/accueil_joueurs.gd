extends Node
## =============================================================================
## accueil_joueurs.gd — L'écran d'accueil de la version des joueurs
## =============================================================================
## Ajouté par accueil.gd quand joueurs.gd est actif : un grand bouton pour l'histoire
## (« Jouer », « Continuer » s'il y a une partie), et un bouton discret, « Autres mondes »,
## qui ouvre la liste de toutes les autres cartes. Rien n'est caché : ce qui se joue se
## trouve là. Les textes : data/joueurs.json, « accueil ». Il se met dans la colonne de
## l'accueil, à la place de nos boutons : ouvrir une carte reste l'affaire d'accueil.gd.

const Cartes := preload("res://scripts/cartes.gd")
const PartieDecouverte := preload("res://scripts/partie_decouverte.gd")
const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const DOUX := Color(0.75, 0.78, 0.84)
const ETAT := Color(0.95, 0.85, 0.5)

var _accueil: Control
var _textes: Dictionary
var _jouer: VBoxContainer
var _autres: VBoxContainer
var _bouton_jouer: Button
var _bouton_autres: Button


func _ready() -> void:
	name = "AccueilJoueurs"
	_accueil = get_parent()
	_textes = VersionJoueurs.donnees()["accueil"]
	var colonne: Control = _accueil.get_node("Centre/Panneau/Marge/Colonne")
	for enfant: Control in colonne.get_children():
		enfant.visible = enfant.name == "Titre"
	_jouer = _page(colonne, "Jouer")
	_autres = _page(colonne, "AutresMondes")
	_creer_jouer()
	_creer_les_autres()
	montrer_les_autres(false)
	_noter("ouvert : « %s », %d autres mondes" % [_bouton_jouer.text, _autres.get_node("Liste").get_child_count()])


func _page(colonne: Control, nom: String) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = nom
	page.add_theme_constant_override("separation", 14)
	colonne.add_child(page)
	return page


## « Continuer » quand une partie attend, même finie par une mort en plein combat : l'état le dit.
static func mot_du_bouton(etat: String, textes: Dictionary) -> String:
	return textes["continuer"] if etat.begins_with("Niveau") or etat.begins_with("Quitté") else textes["jouer"]


func _creer_jouer() -> void:
	var histoire: String = _textes["histoire"]
	var etat := _etat(histoire)
	var mot := mot_du_bouton(etat, _textes)
	_bouton_jouer = _bouton(_jouer, mot, Vector2(420, 110), 36, _accueil.choisir.bind(histoire))
	_bouton_jouer.name = "Bouton"
	var continue_: bool = mot == _textes["continuer"]
	_texte(_jouer, etat if continue_ else str(_textes["jouer_texte"]), 460.0, ETAT if continue_ else DOUX)
	var ecart := Control.new()
	ecart.custom_minimum_size.y = 28.0
	_jouer.add_child(ecart)
	_bouton_autres = _bouton(_jouer, _textes["autres"], Vector2(220, 40), 18, montrer_les_autres.bind(true))
	_bouton_autres.name = "Autres"
	_bouton_autres.flat = true
	var quitter := _bouton(_jouer, "Quitter", Vector2(220, 40), 18, func() -> void:
		_noter("le jeu se ferme")
		get_tree().quit())
	quitter.flat = true


func _creer_les_autres() -> void:
	var liste := VBoxContainer.new()
	liste.name = "Liste"
	liste.add_theme_constant_override("separation", 12)
	_autres.add_child(liste)
	if PartieDecouverte.proposee():
		var commencee := FileAccess.file_exists(PartieDecouverte.chemin("avancee.json"))
		_ligne(liste, "Decouverte", "Découverte guidée", _textes["decouverte"],
			"Reprendre où tu en étais" if commencee else "", _accueil.ouvrir_la_decouverte)
	for carte: String in _accueil.boutons:
		if carte != _textes["histoire"]:
			var fiche: Dictionary = VersionJoueurs.cartes({carte: Cartes.CARTES[carte]})[carte]
			var etat := _etat(carte)
			_ligne(liste, carte, fiche["nom"], fiche["explication"], "" if etat == "Nouvelle partie" else etat,
				_accueil.choisir.bind(carte))
	var retour := _bouton(_autres, _textes["retour"], Vector2(220, 44), 18, montrer_les_autres.bind(false))
	retour.name = "Retour"


# Le nom à gauche, sur son bouton ; ce que c'est, et la partie en cours, à droite.
func _ligne(liste: Control, id: String, nom: String, texte: String, etat: String, action: Callable) -> void:
	var rangee := HBoxContainer.new()
	rangee.name = id
	rangee.add_theme_constant_override("separation", 20)
	liste.add_child(rangee)
	_bouton(rangee, nom, Vector2(300, 64), 22, action).name = "Bouton"
	var droite := VBoxContainer.new()
	droite.alignment = BoxContainer.ALIGNMENT_CENTER
	rangee.add_child(droite)
	_texte(droite, texte, 560.0, DOUX).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if etat != "":
		_texte(droite, etat, 560.0, ETAT).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func montrer_les_autres(oui: bool) -> void:
	if oui:
		_noter("« %s » ouvert" % _textes["autres"])
	_jouer.visible = not oui
	_autres.visible = oui
	((_autres.get_node("Liste").get_child(0).get_node("Bouton") if oui else _bouton_jouer) as Button).grab_focus()


func _unhandled_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("ui_cancel") and _autres.is_visible_in_tree():
		montrer_les_autres(false)
		get_viewport().set_input_as_handled()


func _etat(carte: String) -> String:
	return _accueil.etat_sauvegarde(get_node("/root/Sauvegarde").chemin_de(carte))


func _bouton(parent: Control, texte: String, taille: Vector2, police: int, action: Callable) -> Button:
	var bouton := Button.new()
	bouton.text = texte
	bouton.custom_minimum_size = taille
	bouton.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bouton.add_theme_font_size_override("font_size", police)
	bouton.pressed.connect(action)
	parent.add_child(bouton)
	return bouton


func _texte(parent: Control, texte: String, largeur: float, couleur: Color) -> Label:
	var ligne := Label.new()
	ligne.text = texte
	ligne.custom_minimum_size.x = largeur
	ligne.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ligne.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ligne.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ligne.add_theme_color_override("font_color", couleur)
	parent.add_child(ligne)
	return ligne


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("carte", "accueil des joueurs, %s" % message)
