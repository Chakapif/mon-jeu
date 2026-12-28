extends "res://scripts/fenetre_marchand.gd"
## =============================================================================
## boutique_onglets.gd — La boutique à deux onglets : Acheter, Vendre
## =============================================================================
## Système "boutique_a_onglets" : main.gd donne ce script au nœud Boutique à la
## place de fenetre_marchand.gd, qui garde tout le commerce (acheter, vendre,
## racheter, journal, ouverture et fermeture). Ici, seulement la présentation.
##   Acheter : rayon_marchand.gd, rangé comme les récompenses de Maëlle ;
##   Vendre  : le sac, et à côté ce qu'on peut racheter.
## La bourse et le sac se lisent en haut, quel que soit l'onglet.

const RayonMarchand := preload("res://scripts/rayon_marchand.gd")
enum {ACHETER, VENDRE}

## Le panneau : jusqu'à la barre de sorts, en 1280 x 720.
const TAILLE := Vector2(1256.0, 572.0)
const BAS := 140.0
const TAILLE_CASE := Vector2(60, 60)
const LARGEUR_COLONNE := 400.0
const TAILLE_LEGENDE := 12

var onglets: TabContainer
var rayon: RayonMarchand
var niveau: Label


func _mettre_en_page() -> void:
	onglets.current_tab = ACHETER


func _rafraichir() -> void:
	if not est_ouvert():
		return
	var joueur := _joueur()
	var sac: Inventaire = joueur.inventaire
	var cases := int(Catalogue.reglages_butin().get("cases_sac", 0))
	bourse.afficher(sac.pieces)
	place.text = "Sac : %d / %d" % [sac.places_prises(), cases]
	niveau.text = "équipement de niveau %d" % joueur.personnage.obtenir_niveau() \
		if Catalogue.systeme_actif(Butin.SYSTEME_NIVEAU) else ""
	rayon.montrer_stock(_articles(), sac.pieces, joueur.personnage.obtenir_niveau())
	_montrer_rachats(joueur.marchand.rachats, sac.pieces)
	grille_sac.afficher(_objets_du_sac(sac.vers_dictionnaire()), cases)


# Une ligne par vente, qui reste la même tant que sa vente ne change pas.
func _montrer_rachats(ventes: Array, pieces: int) -> void:
	var libres := {}  # ce que dit une ligne -> les lignes qui le disent déjà
	for ligne in liste_rachat.get_children():
		libres.get_or_add(ligne.get_meta("vente"), []).append(ligne)
	for rang in ventes.size():
		var vente: Dictionary = ventes[rang]
		var dit := "%s ×%d, %d" % [vente["cle"], vente["quantite"], vente["prix"]]
		var bouton: Button = libres[dit].pop_front() if libres.get(dit, []) else _ligne_de_rachat(vente, dit)
		liste_rachat.move_child(bouton, rang)
		RayonMarchand.selon_la_bourse(bouton, pieces)
	for reste: Array in libres.values():
		for ligne: Button in reste:
			liste_rachat.remove_child(ligne)
			ligne.queue_free()


func _ligne_de_rachat(vente: Dictionary, dit: String) -> Button:
	var cle: String = vente["cle"]
	var bouton := rayon.ligne(cle, "%s ×%d" % [_nom(cle), vente["quantite"]])
	bouton.set_meta("vente", dit)
	bouton.custom_minimum_size.x = LARGEUR_COLONNE - 24.0
	bouton.tooltip_text = "\n".join([bouton.tooltip_text] + _donnees.effets_de(cle))
	liste_rachat.add_child(bouton)
	RayonMarchand.poser_prix(bouton, vente["prix"], vente["prix"])
	# Son rang au moment du clic : d'autres ventes ont pu passer devant.
	bouton.pressed.connect(func() -> void: _reprendre(cle, bouton.get_index()))
	bouton.gui_input.connect(_noter_double_clic.bind(bouton))
	return bouton


# Ce que vend CE marchand, quand le stock est partagé entre plusieurs.
func _articles() -> Dictionary:
	var marchand: Marchand = _joueur().marchand
	return marchand.call("articles_de", _pnj.id_pnj) if marchand.has_method("articles_de") else marchand.stock


# Les cases vidées par des ventes se resserrent en changeant d'onglet.
func _sur_changement_d_onglet(_onglet: int) -> void:
	message.text = ""
	_ordre_sac.clear()
	_cases.clear()
	_rafraichir()


# --- Construction -------------------------------------------------------------

func _construire() -> void:
	panneau = PanelContainer.new()
	add_child(panneau)
	# La molette reste dans la boutique : elle ne zoome pas la caméra derrière.
	panneau.mouse_force_pass_scroll_events = false
	panneau.add_theme_stylebox_override("panel", RayonMarchand.fond())
	panneau.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panneau.offset_left = -TAILLE.x / 2.0
	panneau.offset_right = TAILLE.x / 2.0
	panneau.offset_top = -BAS - TAILLE.y
	panneau.offset_bottom = -BAS
	var marge := MarginContainer.new()
	for cote in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		marge.add_theme_constant_override(cote, 8)
	panneau.add_child(marge)
	var contenu := VBoxContainer.new()
	marge.add_child(contenu)
	contenu.add_child(_entete())

	onglets = TabContainer.new()
	onglets.size_flags_vertical = Control.SIZE_EXPAND_FILL
	onglets.get_tab_bar().focus_mode = Control.FOCUS_NONE
	contenu.add_child(onglets)
	onglets.add_child(_onglet_acheter())
	onglets.add_child(_onglet_vendre())
	onglets.set_tab_title(ACHETER, "Acheter")
	onglets.set_tab_title(VENDRE, "Vendre")
	onglets.tab_changed.connect(_sur_changement_d_onglet)

	message = Label.new()
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	contenu.add_child(message)


func _entete() -> HBoxContainer:
	var entete := HBoxContainer.new()
	entete.add_theme_constant_override("separation", 16)
	titre = Label.new()
	titre.add_theme_font_size_override("font_size", 20)
	entete.add_child(titre)
	niveau = Label.new()
	niveau.add_theme_font_size_override("font_size", RayonMarchand.TAILLE_TITRE)
	niveau.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entete.add_child(niveau)
	bourse = AffichageMonnaie.new()
	entete.add_child(bourse)
	place = Label.new()
	entete.add_child(place)
	bouton_fermer = Button.new()
	bouton_fermer.text = "Fermer"
	bouton_fermer.focus_mode = Control.FOCUS_NONE
	bouton_fermer.pressed.connect(fermer)
	entete.add_child(bouton_fermer)
	return entete


func _onglet_acheter() -> Control:
	var page := VBoxContainer.new()
	rayon = RayonMarchand.new()
	rayon.largeur_colonne = LARGEUR_COLONNE
	rayon.hauteur_max = 0.0  # elle prend la place qui reste
	rayon.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rayon.demande.connect(_acheter)
	page.add_child(rayon)
	var legende := Label.new()
	legende.text = "Un clic achète. Bord vert : mieux que ce que vous portez. Prix en rouge : trop cher pour l'instant."
	legende.add_theme_font_size_override("font_size", TAILLE_LEGENDE)
	page.add_child(legende)
	return page


func _onglet_vendre() -> Control:
	var page := HBoxContainer.new()
	page.add_theme_constant_override("separation", 24)
	grille_sac = GrilleSac.new()
	grille_sac.taille = TAILLE_CASE
	grille_sac.utilise.connect(_vendre)
	_rubrique(page, "Votre sac : clic droit sur une case pour vendre", grille_sac).size_flags_horizontal = Control.SIZE_FILL
	var liste := GridContainer.new()
	liste.columns = 2
	liste_rachat = liste
	_rubrique(page, "Racheter, au prix de vente", liste).visible = Catalogue.systeme_actif("rachat_marchand")
	return page


# Un titre, et dessous [param liste], qui défile si elle est longue.
func _rubrique(parent: Control, nom: String, liste: Control) -> VBoxContainer:
	var colonne := VBoxContainer.new()
	colonne.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(colonne)
	var etiquette := Label.new()
	etiquette.text = nom
	etiquette.add_theme_color_override("font_color", Color("#e8c987"))
	colonne.add_child(etiquette)
	var defilement := ScrollContainer.new()
	defilement.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	colonne.add_child(defilement)
	defilement.add_child(liste)
	return colonne
