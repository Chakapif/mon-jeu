extends CanvasLayer
## =============================================================================
## fenetre_marchand.gd — La boutique : stock à gauche, sac du joueur à droite
## =============================================================================
## Un clic sur une ligne achète ou vend UN exemplaire. Une ligne épuisée reste à
## sa place, grisée : un double clic ne tombe jamais sur l'article voisin.
## Échap, l'éloignement ou l'ouverture d'un autre panneau ferment la fenêtre.

const PORTEE_FERMETURE := 4.5  # m
const TAILLE_ICONE := 28

var panneau: PanelContainer
var titre: Label
var bourse: Label
var message: Label
var liste_stock: VBoxContainer
var liste_sac: VBoxContainer
var bouton_fermer: Button

var _pnj: Node3D
var _ordre_sac: Array = []  # clés montrées côté joueur, dans l'ordre
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	layer = 3
	_rng.randomize()
	_construire()
	panneau.visible = false
	_joueur().inventaire.change.connect(_rafraichir)


func est_ouvert() -> bool:
	return panneau.visible


func ouvrir(pnj: Node3D) -> void:
	_pnj = pnj
	_joueur().marchand.renouveler_si_besoin(_joueur().quetes, _rng)
	get_node("/root/Sauvegarde").demander_sauvegarde()
	titre.text = Catalogue.obtenir_pnj(pnj.id_pnj).get("nom", "Marchand")
	message.text = ""
	_ordre_sac.clear()
	panneau.visible = true
	_rafraichir()


func fermer() -> void:
	panneau.visible = false
	_pnj = null


func _process(_delta: float) -> void:
	if not est_ouvert():
		return
	var corps := get_tree().get_first_node_in_group("joueur") as Node3D
	if corps == null or not is_instance_valid(_pnj) \
			or corps.global_position.distance_to(_pnj.global_position) > PORTEE_FERMETURE:
		fermer()


func _unhandled_key_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("pause") and est_ouvert():
		fermer()
		get_viewport().set_input_as_handled()


func _acheter(cle: String) -> void:
	_conclure(_joueur().marchand.acheter(cle, _joueur().inventaire), "Acheté : %s" % _nom(cle))


func _vendre(cle: String) -> void:
	_conclure(_joueur().marchand.vendre(cle, _joueur().inventaire), "Vendu : %s" % _nom(cle))


func _conclure(refus: String, reussite: String) -> void:
	message.text = refus if refus != "" else reussite
	if refus == "":
		get_node("/root/Sauvegarde").demander_sauvegarde()
	_rafraichir()


func _rafraichir() -> void:
	if not est_ouvert():
		return
	var donnees := _joueur()
	bourse.text = "Vos pièces : %d    Sac : %d / %d" % [donnees.inventaire.pieces,
		donnees.inventaire.places_prises(), int(Catalogue.reglages_butin().get("cases_sac", 0))]
	_vider(liste_stock)
	for cle in donnees.marchand.stock:
		_ligne(liste_stock, cle, donnees.marchand.stock[cle], Marchand.prix_achat(cle), _acheter)
	_vider(liste_sac)
	var sac: Dictionary = donnees.inventaire.vers_dictionnaire()
	for cle in sac:
		if not _ordre_sac.has(cle):
			_ordre_sac.append(cle)
	for cle in _ordre_sac:
		_ligne(liste_sac, cle, int(sac.get(cle, 0)), Marchand.prix_rachat(cle), _vendre)


func _ligne(liste: VBoxContainer, cle: String, quantite: int, prix: int, action: Callable) -> void:
	var objet := Catalogue.obtenir_objet(cle)
	var bouton := Button.new()
	bouton.set_meta("cle", cle)
	bouton.text = "%s ×%d — %d pièces" % [_nom(cle), quantite, prix]
	bouton.alignment = HORIZONTAL_ALIGNMENT_LEFT
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.disabled = quantite <= 0
	var rarete := Catalogue.obtenir_rarete(objet.get("rarete", "commun"))
	var couleur := Color(rarete.get("couleur", "#ffffff"))
	for etat in ["font_color", "font_hover_color", "font_pressed_color"]:
		bouton.add_theme_color_override(etat, couleur)
	var icone: String = objet.get("icone", "")
	if icone != "" and ResourceLoader.exists(icone):
		bouton.icon = load(icone)
		bouton.add_theme_constant_override("icon_max_width", TAILLE_ICONE)
	bouton.tooltip_text = "%s\nDégâts %d, armure %d\n%s" % [rarete.get("nom", ""),
		objet.get("degats", 0), objet.get("armure", 0), objet.get("description", "")]
	bouton.pressed.connect(action.bind(cle))
	liste.add_child(bouton)


## "Épée (Rare)" ; la rareté commune ne se dit pas.
func _nom(cle: String) -> String:
	var objet := Catalogue.obtenir_objet(cle)
	var rarete: String = objet.get("rarete", "commun")
	if rarete == "commun":
		return objet.get("nom", cle)
	return "%s (%s)" % [objet.get("nom", cle), Catalogue.obtenir_rarete(rarete).get("nom", rarete)]


func _vider(liste: VBoxContainer) -> void:
	for enfant in liste.get_children():
		liste.remove_child(enfant)
		enfant.queue_free()


# Par son chemin : écrit "Joueur.", ce script échouerait au contrôle de syntaxe.
func _joueur() -> Node:
	return get_node("/root/Joueur")


# --- Construction -------------------------------------------------------------

func _construire() -> void:
	panneau = PanelContainer.new()
	add_child(panneau)
	# Centré, à taille fixe : les longues listes défilent.
	for cote in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		panneau.set_anchor(cote, 0.5)
	panneau.offset_left = -390.0
	panneau.offset_right = 390.0
	panneau.offset_top = -220.0
	panneau.offset_bottom = 220.0
	var marge := MarginContainer.new()
	for cote in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		marge.add_theme_constant_override(cote, 12)
	panneau.add_child(marge)
	var contenu := VBoxContainer.new()
	contenu.add_theme_constant_override("separation", 8)
	marge.add_child(contenu)

	var entete := HBoxContainer.new()
	contenu.add_child(entete)
	titre = Label.new()
	titre.add_theme_font_size_override("font_size", 20)
	titre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entete.add_child(titre)
	bouton_fermer = Button.new()
	bouton_fermer.text = "Fermer"
	bouton_fermer.focus_mode = Control.FOCUS_NONE
	bouton_fermer.pressed.connect(fermer)
	entete.add_child(bouton_fermer)
	bourse = Label.new()
	contenu.add_child(bourse)

	var colonnes := HBoxContainer.new()
	colonnes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	colonnes.add_theme_constant_override("separation", 16)
	contenu.add_child(colonnes)
	liste_stock = _colonne(colonnes, "Acheter")
	liste_sac = _colonne(colonnes, "Vendre (votre sac)")
	message = Label.new()
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	contenu.add_child(message)


func _colonne(parent: Control, nom: String) -> VBoxContainer:
	var colonne := VBoxContainer.new()
	colonne.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(colonne)
	var etiquette := Label.new()
	etiquette.text = nom
	colonne.add_child(etiquette)
	var defilement := ScrollContainer.new()
	defilement.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	colonne.add_child(defilement)
	var liste := VBoxContainer.new()
	liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defilement.add_child(liste)
	return liste
