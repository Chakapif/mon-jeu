extends CanvasLayer
## =============================================================================
## fenetre_enchanteresse.gd — Chez Mélusine : la pièce, l'enchantement, le sacrifice
## =============================================================================
## Dans scenes/enchanteresse.tscn. S'ouvre au clic droit sur un personnage
## « enchanteur » (dialogue.gd). Trois listes numérotées, de gauche à droite. À l'ouverture,
## la première pièce qu'il peut payer et le sacrifice le moins cher sont déjà choisis : il ne
## reste que la rune. Sous « 3. », « Détruit pour toujours. » Ce qui manque se lit sous le titre de sa colonne et à côté du bouton.
## Rien n'est payé ni détruit avant « Oui ».
## Les règles sont dans enchantements.gd. Fermeture : Échap, l'éloignement, ou
## l'ouverture d'une autre fenêtre.

const Butin := preload("res://scripts/butin.gd")
const Enchantements := preload("res://scripts/enchantements.gd")
const Liste := preload("res://scripts/liste_par_emplacement.gd")
const AffichageMonnaie := preload("res://scripts/affichage_monnaie.gd")
const BoutonCadre := preload("res://scripts/bouton_cadre.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const FournisseurJoueur := preload("res://scripts/fournisseur_donnees_personnage_joueur.gd")

## Tant qu'un nœud est dans ce groupe, Échap n'ouvre pas le menu (menu_pause.gd).
const GROUPE := &"fenetres_ouvertes"
const PORTEE_FERMETURE := 4.5  # m
const TAILLE := Vector2(1120.0, 560.0)
const BAS := 150.0  # au-dessus de la barre de sorts
const TAILLE_ICONE := 24
const TAILLE_TEXTE := 13
const LARGEURS := [360.0, 400.0, 300.0]
const TAILLE_RAISON := 17
const DORE := Color("#e8c987")
const MANQUE := Color("#ff9d6b")
const DETRUIT := Color("#ff5c50")
const MOT_DETRUIT := "Détruit pour toujours."
const ENCHANTE := Color("#b99cff")
const CHOISI := Color("#4b3f6b")

var panneau: PanelContainer
var titre: Label
var bourse: HBoxContainer      # affichage_monnaie.gd
var liste_pieces: VBoxContainer
var liste_choix: VBoxContainer
var liste_sac: VBoxContainer
var bilan: Label
var mot_prix: Label
var prix: HBoxContainer        # affichage_monnaie.gd
var bouton_enchanter: Button
var bouton_oui: Button
var bouton_non: Button
var bouton_fermer: Button
var avis: Array[Label] = []    # sous chaque titre : ce qui manque dans cette colonne

var emplacement := ""
var enchantement := ""
var sacrifice := ""

var _pnj: Node3D
var _donnees: FournisseurJoueur
var _reussite := ""   # ce qui vient d'être fait, jusqu'au clic suivant
var _a_confirmer := false
var _relecture_prevue := false

@onready var _joueur: Node = get_node("/root/Joueur")


func _ready() -> void:
	layer = 3
	_donnees = FournisseurJoueur.new(_joueur)
	_construire()
	panneau.visible = false
	_joueur.inventaire.change.connect(_sur_changement)
	_joueur.personnage.equipement.change.connect(_sur_changement)
	_brancher.call_deferred()


# Le dialogue et les autres fenêtres sont à la carte, qui n'est pas encore prête.
func _brancher() -> void:
	var monde := _monde()
	if monde == null or not monde.has_node("Dialogue"):
		return
	monde.get_node("Dialogue").enchanteur_demande.connect(ouvrir)
	monde.get_node("Dialogue").conversation_ouverte.connect(fermer)
	monde.get_node("Dialogue").commerce_demande.connect(fermer.unbind(1))
	if monde.has_node("Hud"):
		monde.get_node("Hud").panneau_ouvert_change.connect(fermer)
	if monde.has_node("Carte"):
		monde.get_node("Carte").ouverte.connect(fermer)


func _monde() -> Node:
	var heros := get_tree().get_first_node_in_group("joueur")
	return heros.get_parent() if heros != null else null


func est_ouverte() -> bool:
	return panneau.visible


func ouvrir(pnj: Node3D) -> void:
	for nom in ["Dialogue", "Boutique", "Carte"]:
		var autre := _monde().get_node_or_null(nom)
		if autre != null:
			autre.fermer()
	if _monde().has_node("Hud"):
		_monde().get_node("Hud")._fermer_tous_les_panneaux()
	_pnj = pnj
	emplacement = ""
	enchantement = ""
	sacrifice = ""
	_reussite = ""
	_a_confirmer = false
	add_to_group(GROUPE)
	titre.text = Catalogue.obtenir_pnj(pnj.id_pnj).get("nom", "Enchantements")
	panneau.visible = true
	pnj.faire("bonjour")
	get_node("/root/Debug").noter("fenetre", "ouverte : enchantements, %s" % titre.text)
	_rafraichir()


func fermer() -> void:
	if not est_ouverte():
		return
	remove_from_group(GROUPE)
	panneau.visible = false
	_pnj = null


func _process(_delta: float) -> void:
	if not est_ouverte():
		return
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros == null or not is_instance_valid(_pnj) \
			or heros.global_position.distance_to(_pnj.global_position) > PORTEE_FERMETURE:
		fermer()


# Avant le HUD et le ciblage : Échap ne ferme que cette fenêtre.
func _input(evenement: InputEvent) -> void:
	if est_ouverte() and evenement.is_action_pressed("pause"):
		fermer()
		get_viewport().set_input_as_handled()


# --- Les choix du joueur -------------------------------------------------------------

func choisir_piece(place: String) -> void:
	emplacement = place
	enchantement = ""
	_reprendre()


func choisir_enchantement(id: String) -> void:
	enchantement = id
	_reprendre()


func choisir_sacrifice(cle: String) -> void:
	sacrifice = cle
	_reprendre()


func _reprendre() -> void:
	_reussite = ""
	_a_confirmer = false
	_rafraichir()


func demander() -> void:
	if Enchantements.refus(_joueur, emplacement, enchantement, sacrifice) == "":
		_a_confirmer = true
		_rafraichir()


func confirmer() -> void:
	if not _a_confirmer:
		return
	_a_confirmer = false
	var cle: String = _joueur.personnage.equipement.a_lui(emplacement)
	var raison := Enchantements.enchanter(_joueur, emplacement, enchantement, sacrifice)
	_reussite = raison
	if raison == "":
		_reussite = "%s : la rune %s est gravée." % [_nom(cle), Enchantements.nom_sur(_joueur.personnage.equipement.a_lui(emplacement))]
		enchantement = ""
		sacrifice = ""
		if is_instance_valid(_pnj):
			_pnj.faire("travail")
	_rafraichir()


# --- L'affichage ------------------------------------------------------------------------

# Payer et détruire changent le sac plusieurs fois : une seule relecture.
func _sur_changement() -> void:
	if est_ouverte() and not _relecture_prevue:
		_relecture_prevue = true
		_rafraichir.call_deferred()


func _rafraichir() -> void:
	_relecture_prevue = false
	if not est_ouverte():
		return
	_choisir_d_office()
	bourse.afficher(_joueur.inventaire.pieces)
	for liste: Container in [liste_pieces, liste_choix, liste_sac]:
		for enfant in liste.get_children():
			liste.remove_child(enfant)
			enfant.queue_free()
	_montrer_les_pieces()
	_montrer_les_choix()
	_montrer_le_sac()
	_montrer_le_bilan()


# Les emplacements dont la pièce portée peut recevoir une rune.
func _places() -> Array:
	return Catalogue.lister_emplacements().map(func(e: Dictionary) -> String: return e["id"]).filter(
		func(place: String) -> bool: return not Enchantements.choix(_joueur.personnage.equipement.a_lui(place), 1).is_empty())


func _sacrifices() -> Array:
	var permis := Enchantements.a_sacrifier(_joueur)
	permis.sort_custom(func(a: String, b: String) -> bool: return Butin.prix(a) < Butin.prix(b))
	return permis


# Un choix qui manque, ou qui n'existe plus. La rune, elle, reste toujours à choisir. Si l'un des
# deux change pendant « Tu confirmes ? », ce n'est plus ce qu'il a accepté : la question est à refaire.
func _choisir_d_office() -> void:
	var avant := [emplacement, sacrifice]
	var places := _places()
	if emplacement not in places:
		enchantement = ""
		var payables := places.filter(func(place: String) -> bool:
			return Enchantements.prix(_joueur.personnage.equipement.a_lui(place)) <= _joueur.inventaire.pieces)
		emplacement = "" if places.is_empty() else places[0] if payables.is_empty() else payables[0]
	var permis := _sacrifices()
	if sacrifice not in permis:
		sacrifice = "" if permis.is_empty() else permis[0]
	if [emplacement, sacrifice] != avant:
		_a_confirmer = false


func _montrer_les_pieces() -> void:
	for place: String in _places():
		var cle: String = _joueur.personnage.equipement.a_lui(place)
		var pose := Enchantements.nom_sur(cle)
		_ligne(liste_pieces, cle, _nom(cle), "rune : %s" % pose if pose != "" else "sans rune",
			place == emplacement, choisir_piece.bind(place), ENCHANTE if pose != "" else Color("#8a8a8a"))
	if liste_pieces.get_child_count() == 0:
		_mot(liste_pieces, "Tu ne portes aucune pièce à graver.\nMets d'abord un équipement de ton sac.")


func _montrer_les_choix() -> void:
	if emplacement == "":
		return
	var cle: String = _joueur.personnage.equipement.a_lui(emplacement)
	for un: Dictionary in Enchantements.choix(cle, _joueur.personnage.obtenir_niveau()):
		var bouton := _ligne(liste_choix, "", un["nom"], un["effet"], un["id"] == enchantement,
			choisir_enchantement.bind(un["id"]), Color("#c9c9c9"))
		if un["icone"] != "" and ResourceLoader.exists(un["icone"]):
			bouton.icon = load(un["icone"])
		bouton.set_meta("id", un["id"])


func _montrer_le_sac() -> void:
	var permis := _sacrifices()
	for cle: String in permis:
		var nombre: int = _joueur.inventaire.vers_dictionnaire()[cle]
		_ligne(liste_sac, cle, _nom(cle) + (" ×%d" % nombre if nombre > 1 else ""), "", cle == sacrifice,
			choisir_sacrifice.bind(cle), Color.WHITE)
	if permis.is_empty():
		_mot(liste_sac, "Aucun équipement dans ton sac.\nLes objets protégés n'apparaissent pas.")


func _montrer_le_bilan() -> void:
	var raison := Enchantements.refus(_joueur, emplacement, enchantement, sacrifice)
	var cle: String = _joueur.personnage.equipement.a_lui(emplacement)
	prix.visible = cle != ""
	mot_prix.visible = prix.visible
	if prix.visible:
		prix.afficher(Enchantements.prix(cle))
	bouton_enchanter.visible = not _a_confirmer
	bouton_enchanter.disabled = raison != ""
	bouton_oui.visible = _a_confirmer
	bouton_non.visible = _a_confirmer
	if _a_confirmer:
		var ancien := Enchantements.nom_sur(cle)
		bilan.text = "%s sera détruit pour toujours.%s Tu confirmes ?" % [_nom(sacrifice),
			"" if ancien == "" else " La rune %s disparaîtra." % ancien]
	elif _reussite != "":
		bilan.text = _reussite
	else:
		bilan.text = raison if raison != "" else "Tout est prêt."
	var manque: bool = raison != "" and not _a_confirmer and _reussite == ""
	bilan.add_theme_color_override("font_color", MANQUE if manque else DORE)
	for i in avis.size():
		avis[i].text = raison if manque and i == _colonne_du_manque() else ""
	var prevenu: bool = avis[2].text == "" and sacrifice != ""  # une raison de refus passe devant
	if prevenu:
		avis[2].text = MOT_DETRUIT
	avis[2].add_theme_color_override("font_color", DETRUIT if prevenu else MANQUE)


# La colonne où se règle ce qui manque. Trop chère : une autre pièce coûte peut-être moins.
func _colonne_du_manque() -> int:
	var cle: String = _joueur.personnage.equipement.a_lui(emplacement)
	if emplacement == "":
		return 0
	if enchantement == "" or str(Catalogue.obtenir_objet(cle).get("enchantement", "")) == enchantement:
		return 1
	return 2 if sacrifice == "" else 0


func _nom(cle: String) -> String:
	var rarete: String = Catalogue.obtenir_objet(cle).get("rarete", "commun")
	return Butin.nom(cle) if rarete == "commun" else "%s (%s)" % [Butin.nom(cle), Catalogue.obtenir_rarete(rarete).get("nom", rarete)]


func _ligne(liste: Container, cle: String, texte: String, dessous: String, choisi: bool, action: Callable, couleur_dessous: Color) -> Button:
	var bouton := Button.new()
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.theme_type_variation = &"LigneObjet"
	bouton.alignment = HORIZONTAL_ALIGNMENT_LEFT
	bouton.text = texte
	bouton.set_meta("cle", cle)
	bouton.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bouton.add_theme_font_size_override("font_size", TAILLE_TEXTE + 1)
	bouton.add_theme_constant_override("icon_max_width", TAILLE_ICONE)
	if cle != "":
		var apparence := _donnees.montrer_objet(cle)
		Liste.teinter(bouton, Color(apparence["couleur"]))
		if apparence["icone"] != "" and ResourceLoader.exists(apparence["icone"]):
			bouton.icon = load(apparence["icone"])
			bouton.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		bouton.tooltip_text = "\n".join([apparence["rarete"]] + _donnees.effets_de(cle))
	if choisi:
		var fond := StyleBoxFlat.new()
		fond.bg_color = CHOISI
		fond.border_color = ENCHANTE
		fond.set_border_width_all(2)
		fond.set_corner_radius_all(4)
		fond.set_content_margin_all(5.0)
		for etat in ["normal", "hover", "pressed"]:
			bouton.add_theme_stylebox_override(etat, fond)
	bouton.pressed.connect(action)
	liste.add_child(bouton)
	if dessous != "":
		var mot := _mot(liste, dessous)
		mot.add_theme_color_override("font_color", couleur_dessous)
		mot.add_theme_font_size_override("font_size", TAILLE_TEXTE - 1)
	return bouton


func _mot(liste: Container, texte: String) -> Label:
	var mot := Label.new()
	mot.text = texte
	mot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mot.add_theme_font_size_override("font_size", TAILLE_TEXTE)
	mot.add_theme_color_override("font_color", Color("#9a9a9a"))
	liste.add_child(mot)
	return mot


# --- Construction -------------------------------------------------------------------------

func _construire() -> void:
	panneau = PanelContainer.new()
	panneau.name = "Panneau"
	add_child(panneau)
	panneau.mouse_force_pass_scroll_events = false  # la molette ne zoome pas derrière
	panneau.theme_type_variation = &"FenetrePleine"  # elle couvre les barres de vie et la minimap
	ThemeInterface.habiller(panneau, "enchantements")
	panneau.anchor_left = 0.5
	panneau.anchor_right = 0.5
	panneau.anchor_top = 1.0
	panneau.anchor_bottom = 1.0
	panneau.offset_left = -TAILLE.x / 2.0
	panneau.offset_right = TAILLE.x / 2.0
	panneau.offset_top = -BAS - TAILLE.y
	panneau.offset_bottom = -BAS
	var marge := MarginContainer.new()
	for cote in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		marge.add_theme_constant_override(cote, 12)
	panneau.add_child(marge)
	var contenu := VBoxContainer.new()
	contenu.add_theme_constant_override("separation", 8)
	marge.add_child(contenu)

	var entete := HBoxContainer.new()
	entete.add_theme_constant_override("separation", 24)
	contenu.add_child(entete)
	titre = Label.new()
	titre.theme_type_variation = &"Titre"
	titre.add_theme_font_size_override("font_size", 20)
	titre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entete.add_child(titre)
	bourse = AffichageMonnaie.new()
	entete.add_child(bourse)
	bouton_fermer = _bouton("Fermer", fermer)
	entete.add_child(bouton_fermer)

	var colonnes := HBoxContainer.new()
	colonnes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	colonnes.add_theme_constant_override("separation", 16)
	contenu.add_child(colonnes)
	liste_pieces = _colonne(colonnes, "1. La pièce que tu portes", LARGEURS[0])
	liste_choix = _colonne(colonnes, "2. La rune", LARGEURS[1])
	liste_sac = _colonne(colonnes, "3. Ce que tu sacrifies", LARGEURS[2])

	var bas := HBoxContainer.new()
	bas.custom_minimum_size.y = 36.0
	bas.add_theme_constant_override("separation", 16)
	contenu.add_child(bas)
	bilan = Label.new()
	bilan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bilan.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bilan.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT  # contre le prix et le bouton
	bilan.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bilan.size_flags_vertical = Control.SIZE_FILL
	bilan.add_theme_font_size_override("font_size", TAILLE_RAISON)
	bas.add_child(bilan)
	mot_prix = Label.new()
	mot_prix.text = "Prix"
	mot_prix.add_theme_color_override("font_color", DORE)
	bas.add_child(mot_prix)
	prix = AffichageMonnaie.new()
	bas.add_child(prix)
	bouton_enchanter = _bouton("Graver", demander)
	bouton_oui = _bouton("Oui, graver", confirmer)
	bouton_non = _bouton("Non", _reprendre)
	for bouton in [bouton_enchanter, bouton_oui, bouton_non]:
		bas.add_child(bouton)
	BoutonCadre.habiller([bouton_fermer, bouton_enchanter, bouton_oui, bouton_non] as Array[Button])


func _bouton(texte: String, action: Callable) -> Button:
	var bouton := Button.new()
	bouton.text = texte
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.pressed.connect(action)
	return bouton


func _colonne(parent: Control, nom: String, largeur: float) -> VBoxContainer:
	var colonne := VBoxContainer.new()
	colonne.custom_minimum_size.x = largeur
	colonne.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(colonne)
	var etiquette := Label.new()
	etiquette.text = nom
	etiquette.theme_type_variation = &"Rubrique"
	colonne.add_child(etiquette)
	var manque := Label.new()  # vide, il garde sa place : les listes ne bougent pas
	manque.add_theme_font_size_override("font_size", TAILLE_TEXTE)
	manque.add_theme_color_override("font_color", MANQUE)
	manque.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	colonne.add_child(manque)
	avis.append(manque)
	var defilement := ScrollContainer.new()
	defilement.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	colonne.add_child(defilement)
	var liste := VBoxContainer.new()
	liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	liste.add_theme_constant_override("separation", 3)
	defilement.add_child(liste)
	return liste
