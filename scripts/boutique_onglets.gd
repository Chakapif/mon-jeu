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
## Sur une carte sans hasard, un troisième onglet, « À venir » : en gris, ce que ce marchand
## vendra quand la réputation aura monté, chaque ligne avec la réputation qui l'ouvrira ; une
## phrase dit la réputation et comment elle monte, une autre ce qui ne se vendra jamais.
## Système "tout_vendre" : le clic droit sur le sac ouvre un menu (vendre, protéger de
## la vente) au lieu de vendre, et un bouton vend tout ce qui n'est ni une potion, ni un
## outil, ni protégé.

const RayonMarchand := preload("res://scripts/rayon_marchand.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const SYSTEME_TOUT_VENDRE := "tout_vendre"
enum {ACHETER, VENDRE, A_VENIR}
enum {MENU_VENDRE, MENU_PROTEGER}  # les lignes du menu, dans l'ordre

## Le panneau : jusqu'à la barre de sorts, en 1280 x 720.
const TAILLE := Vector2(1256.0, 572.0)
const BAS := 140.0
const TAILLE_CASE := Vector2(60, 60)
const TAILLE_CASE_GRAND_SAC := Vector2(48, 48)  # huit colonnes : les rachats gardent leur place
const LARGEUR_COLONNE := 400.0
const HAUTEUR_COLONNE := 430.0  # la place entre les onglets et la légende
const TAILLE_LEGENDE := 12
## Au-delà, un bouton montre la suite : douze grandes ventes font près de 300 lignes.
const LIGNES_RACHAT := 40
## La pointe de la souris est à 6 pixels du bord du menu, et le texte commence après
## l'image du pointeur (« taille » dans curseurs.json : 36).
const POINTE_DANS_LE_MENU := 6.0
const TEXTE_APRES_LE_POINTEUR := 44
## Une info-bulle s'ouvre à 10 pixels de la pointe (Godot) : son texte aussi commence après.
const MARGE_DES_BULLES := 34

var onglets: TabContainer
var rayon: RayonMarchand
var niveau: Label
var bouton_tout_vendre: Button
var bouton_plus: Button
var menu: PopupMenu
var a_venir: RayonMarchand  # l'onglet « À venir » : les mêmes lignes, grises
var suite: Label  # la réputation, et comment elle monte
var jamais: Label  # ce qui ne se vendra à aucune réputation

var _cle_du_menu := ""
var _a_venir := {}  # clé -> réputation : les lignes grises du rayon
var _toutes_les_ventes := false


func _mettre_en_page() -> void:
	onglets.current_tab = ACHETER
	_toutes_les_ventes = false
	_annoncer_la_suite()


# L'onglet « À venir » : ce que ce marchand vendra de mieux plus tard (Marchand.a_venir), au
# niveau du joueur et avec la tendance qui lui sert, comme ce qui est en vente. Caché sur une
# carte où le stock est tiré au sort. Textes provisoires.
func _annoncer_la_suite() -> void:
	onglets.set_tab_hidden(A_VENIR, not GainsFixes.actif())
	_a_venir = {}
	if not GainsFixes.actif():
		return
	var joueur := _joueur()
	var reputation: int = joueur.quetes.reputation()
	for annonce: Dictionary in Marchand.a_venir(_pnj.id_pnj, reputation):
		var cle: String = annonce["cle"]
		if Butin.a_un_niveau(cle):
			cle = Butin.au_niveau(joueur, Butin.objet_possede(cle)["id"], Butin.objet_possede(cle)["rarete"])
		_a_venir[cle] = int(annonce["reputation"])
	var prochaine: int = _a_venir.values().min() if not _a_venir.is_empty() else -1
	onglets.set_tab_title(A_VENIR, "À venir" if prochaine < 0 else "À venir : réputation %d" % prochaine)
	suite.text = "Ta réputation : %s. Elle monte en finissant des quêtes. %s" % [joueur.quetes.texte_reputation(),
		"Rien de plus à venir ici : tout ce que vend %s est en vente." % titre.text if prochaine < 0
		else "Ces articles ne s'achètent pas encore : chaque ligne dit la réputation qui l'ouvrira."]
	jamais.text = _ce_qui_ne_se_vend_pas()
	get_node("/root/Debug").noter("marchand", "chez %s, réputation %d, à venir : %s" % [get_node("/root/Debug").id_de(_pnj), reputation,
		"rien" if _a_venir.is_empty() else ", ".join(_a_venir.keys().map(func(cle: String) -> String: return "%s à %d" % [cle, _a_venir[cle]]))])


# « Le légendaire ne se vend pas… » : pourquoi le rayon ne montera pas plus haut. "" chez qui ne
# vend pas d'équipement.
func _ce_qui_ne_se_vend_pas() -> String:
	var dernier := Catalogue.paliers_reputation().size() - 1
	var couleurs := GainsFixes.couleurs_du_marchand(dernier)
	var la_plus_belle := GainsFixes.couleur_du_marchand(dernier)
	var gagnes: Array = []  # les emplacements de ce marchand où la plus belle couleur ne se vendra pas
	var vend_de_l_equipement := false
	for cle: String in _articles():
		if not Butin.a_un_niveau(cle):
			continue
		vend_de_l_equipement = true
		var objet := Catalogue.obtenir_objet(cle)
		var places := Catalogue.lister_emplacements().filter(func(e: Dictionary) -> bool: return e["accepte"] == objet["emplacement"])
		var nom := str(places[0]["nom"]) if not places.is_empty() else str(objet["emplacement"])
		if couleurs.get(Butin.objet_possede(cle)["id"], la_plus_belle) != la_plus_belle and nom not in gagnes:
			gagnes.append(nom)
	if not vend_de_l_equipement:
		return ""
	var phrases: Array = ["Le légendaire ne se vend pas : il se gagne."]
	if not gagnes.is_empty():
		phrases.append("%s : %s non plus, il se gagne sur les boss et dans les quêtes." % [", ".join(gagnes),
			"l'" + str(Catalogue.obtenir_rarete(la_plus_belle).get("nom", la_plus_belle)).to_lower()])
	return " ".join(phrases)


func fermer() -> void:
	super()
	menu.hide()


func _rafraichir() -> void:
	if not est_ouvert():
		return
	var joueur := _joueur()
	var sac: Inventaire = joueur.inventaire
	var cases := sac.nombre_de_cases()
	bourse.afficher(sac.pieces)
	place.text = "Sac : %d / %d" % [sac.places_prises(), cases]
	niveau.text = "équipement de niveau %d" % joueur.personnage.obtenir_niveau() \
		if Catalogue.systeme_actif(Butin.SYSTEME_NIVEAU) else ""
	rayon.montrer_stock(_articles(), sac.pieces, joueur.personnage.obtenir_niveau())
	a_venir.montrer_stock({}, sac.pieces, joueur.personnage.obtenir_niveau(), _a_venir)
	var rachats: Array = joueur.marchand.rachats
	var montrees := rachats.size() if _toutes_les_ventes else mini(rachats.size(), LIGNES_RACHAT)
	_montrer_rachats(rachats.slice(0, montrees), sac.pieces)
	bouton_plus.visible = montrees < rachats.size()
	bouton_plus.text = "Voir les %d lignes plus anciennes" % (rachats.size() - montrees)
	grille_sac.afficher(_objets_du_sac(sac.vers_dictionnaire()), cases)
	var ventes := Marchand.a_vendre(sac)
	bouton_tout_vendre.disabled = ventes.is_empty()
	bouton_tout_vendre.text = "Tout vendre : %s" % ("rien à vendre" if ventes.is_empty() else _bilan(ventes))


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


# Le cadenas, et ce que propose le clic droit.
func _objets_du_sac(sac: Dictionary) -> Array:
	var objets := super(sac)
	if Catalogue.systeme_actif(SYSTEME_TOUT_VENDRE):
		for objet: Dictionary in objets.filter(func(o: Dictionary) -> bool: return not o.is_empty()):
			objet["protege"] = _joueur().inventaire.est_protege(objet["cle"])
			if objet["protege"]:
				objet["detail"] = "Clic droit : ne plus protéger"
			elif objet["detail"].begins_with("Clic droit"):
				objet["detail"] += ", ou protéger de la vente"
	return objets


# "12 objets pour 3 argent 20 cuivre"
func _bilan(ventes: Array) -> String:
	var objets := 0
	var prix := 0
	for vente: Dictionary in ventes:
		objets += vente["quantite"]
		prix += vente["prix"]
	return "%d objet%s pour %s" % [objets, "s" if objets > 1 else "", Butin.texte_monnaie(prix)]


func _vendre_tout() -> void:
	var sac: Inventaire = _joueur().inventaire
	var journal: Node = get_node("/root/Debug")
	var ventes: Array = _joueur().marchand.vendre_tout(sac)
	if ventes.is_empty():
		return
	var quantites := {}
	for vente: Dictionary in ventes:
		quantites[vente["cle"]] = int(quantites.get(vente["cle"], 0)) + vente["quantite"]
	for cle: String in quantites:
		_noter("vendu", cle, quantites[cle], Marchand.prix_rachat(cle) * quantites[cle])
	journal.noter("marchand", "tout vendre : %s, chez %s" % [_bilan(ventes), journal.id_de(_pnj)])
	_conclure("", "Vendu : %s." % _bilan(ventes))


# Clic droit sur une case du sac.
func _ouvrir_menu(cle: String) -> void:
	if not Catalogue.systeme_actif(SYSTEME_TOUT_VENDRE):
		_vendre(cle)
		return
	# Un PopupMenu ouvert bouton enfoncé prend le relâchement pour un choix : un clic
	# un peu long vendrait l'objet.
	while Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		await get_tree().process_frame
	if not est_ouvert():
		return
	_cle_du_menu = cle
	var protege: bool = _joueur().inventaire.est_protege(cle)
	menu.clear()
	menu.add_item("Vendre pour %s" % Butin.texte_monnaie(Marchand.prix_rachat(cle)), MENU_VENDRE)
	menu.set_item_disabled(MENU_VENDRE, protege)
	menu.add_item("Ne plus protéger" if protege else "Protéger de la vente", MENU_PROTEGER)
	menu.reset_size()
	menu.popup(Rect2i(_coin_du_menu(get_viewport().get_mouse_position()), menu.size))


# La souris tombe au milieu de la première des deux lignes. Le menu reste dans l'écran.
# Un cadre épais (le fer) entoure les lignes : un clic dessus ne choisirait rien.
func _coin_du_menu(souris: Vector2) -> Vector2i:
	var cadre := menu.get_theme_stylebox("panel")
	var lignes := menu.size.y - cadre.get_minimum_size().y
	var coin := souris - Vector2(maxf(POINTE_DANS_LE_MENU, cadre.get_margin(SIDE_LEFT) + 2.0),
		cadre.get_margin(SIDE_TOP) + lignes / 4.0)
	return Vector2i(coin.clamp(Vector2.ZERO, get_viewport().get_visible_rect().size - Vector2(menu.size)))


func _sur_choix(choix: int) -> void:
	if choix == MENU_VENDRE:
		_vendre(_cle_du_menu)
	else:
		_proteger(_cle_du_menu, not _joueur().inventaire.est_protege(_cle_du_menu))


func _proteger(cle: String, oui: bool) -> void:
	var sac: Inventaire = _joueur().inventaire
	var journal: Node = get_node("/root/Debug")
	sac.proteger(cle, oui)
	journal.noter_objet("protégé de la vente" if oui else "plus protégé de la vente",
		cle, sac.compter(cle), "chez %s" % journal.id_de(_pnj), "marchand")
	_conclure("", "%s : %s" % ["Protégé de la vente" if oui else "Peut de nouveau se vendre", _nom(cle)])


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
	panneau.theme_type_variation = &"FenetrePleine"
	panneau.theme = _info_bulles_opaques()
	ThemeInterface.habiller(panneau, "boutique")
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
	onglets.add_child(_onglet_a_venir())
	onglets.set_tab_title(ACHETER, "Acheter")
	onglets.set_tab_title(VENDRE, "Vendre")
	onglets.set_tab_title(A_VENIR, "À venir")
	onglets.tab_changed.connect(_sur_changement_d_onglet)

	message = Label.new()
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	contenu.add_child(message)
	menu = PopupMenu.new()
	menu.add_theme_constant_override("item_start_padding", TEXTE_APRES_LE_POINTEUR)
	menu.id_pressed.connect(_sur_choix)
	add_child(menu)


# Celles de Godot laissent lire les prix au travers. Ici seulement : le thème commun
# vaudrait aussi pour la carte de jeu.
func _info_bulles_opaques() -> Theme:
	var style: StyleBox = ThemeInterface.d_origine().get_stylebox("panel", "FenetrePleine").duplicate()
	style.set_content_margin_all(8)
	style.content_margin_left = MARGE_DES_BULLES
	var theme := Theme.new()
	theme.set_stylebox("panel", "TooltipPanel", style)
	return theme


func _entete() -> HBoxContainer:
	var entete := HBoxContainer.new()
	entete.add_theme_constant_override("separation", 16)
	titre = Label.new()
	titre.theme_type_variation = &"Titre"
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
	bouton_fermer = _bouton_cadre()
	bouton_fermer.text = "Fermer"
	bouton_fermer.pressed.connect(fermer)
	entete.add_child(bouton_fermer)
	return entete


func _onglet_acheter() -> Control:
	var page := VBoxContainer.new()
	rayon = RayonMarchand.new()
	rayon.largeur_colonne = LARGEUR_COLONNE
	rayon.hauteur_max = 0.0  # elle prend la place qui reste
	rayon.hauteur_colonne = HAUTEUR_COLONNE
	rayon.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rayon.demande.connect(_acheter)
	page.add_child(rayon)
	var legende := Label.new()
	legende.text = "Un clic achète. Bord vert : mieux que ce que vous portez. Prix en rouge : trop cher pour l'instant."
	legende.add_theme_font_size_override("font_size", TAILLE_LEGENDE)
	page.add_child(legende)
	return page


# Ce qui n'est pas encore en vente : la même liste que « Acheter », entre deux phrases.
func _onglet_a_venir() -> Control:
	var page := VBoxContainer.new()
	suite = Label.new()
	suite.add_theme_font_size_override("font_size", RayonMarchand.TAILLE_TITRE)
	page.add_child(suite)
	a_venir = RayonMarchand.new()
	a_venir.largeur_colonne = LARGEUR_COLONNE
	a_venir.hauteur_max = 0.0  # elle prend la place qui reste
	a_venir.hauteur_colonne = HAUTEUR_COLONNE
	a_venir.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(a_venir)
	jamais = Label.new()
	jamais.add_theme_font_size_override("font_size", TAILLE_LEGENDE)
	page.add_child(jamais)
	return page


func _onglet_vendre() -> Control:
	var page := HBoxContainer.new()
	page.add_theme_constant_override("separation", 24)
	grille_sac = GrilleSac.new()
	var grand := int(Catalogue.reglages_butin().get("cases_sac", 0)) > GrilleSac.CASES_PETIT_SAC
	grille_sac.taille = TAILLE_CASE_GRAND_SAC if grand else TAILLE_CASE
	grille_sac.utilise.connect(_ouvrir_menu)
	var a_vendre := _rubrique(page, "Votre sac : clic droit sur une case pour vendre", grille_sac)
	a_vendre.size_flags_horizontal = Control.SIZE_FILL
	bouton_tout_vendre = _bouton_cadre()
	bouton_tout_vendre.tooltip_text = "Restent dans le sac : potions, outils et objets protégés."
	bouton_tout_vendre.pressed.connect(_vendre_tout)
	bouton_tout_vendre.visible = Catalogue.systeme_actif(SYSTEME_TOUT_VENDRE)
	a_vendre.add_child(bouton_tout_vendre)
	var liste := GridContainer.new()
	liste.columns = 2
	liste_rachat = liste
	var a_racheter := _rubrique(page, "Racheter, au prix de vente", liste)
	a_racheter.visible = Catalogue.systeme_actif("rachat_marchand")
	bouton_plus = _bouton_cadre()
	bouton_plus.pressed.connect(func() -> void:
		_toutes_les_ventes = true
		_rafraichir())
	a_racheter.add_child(bouton_plus)
	return page


# Le fond d'un bouton ordinaire se confond avec celui de la fenêtre : l'aspect vient du
# thème commun (assets/interface/themes/commun.tres).
func _bouton_cadre() -> Button:
	var bouton := Button.new()
	bouton.theme_type_variation = &"BoutonCadre"
	bouton.focus_mode = Control.FOCUS_NONE
	return bouton


# Un titre, et dessous [param liste], qui défile si elle est longue.
func _rubrique(parent: Control, nom: String, liste: Control) -> VBoxContainer:
	var colonne := VBoxContainer.new()
	colonne.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(colonne)
	var etiquette := Label.new()
	etiquette.text = nom
	etiquette.theme_type_variation = &"Rubrique"
	colonne.add_child(etiquette)
	var defilement := ScrollContainer.new()
	defilement.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	colonne.add_child(defilement)
	defilement.add_child(liste)
	return colonne
