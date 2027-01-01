extends CanvasLayer
## =============================================================================
## fenetre_marchand.gd — La boutique : stock à gauche, sac du joueur à droite
## =============================================================================
## Un clic sur une ligne du stock achète UN exemplaire ; un clic droit sur une
## case du sac en vend un. Ce qui est épuisé garde sa place (ligne grisée, case
## vide) : un double clic ne tombe jamais sur l'article voisin.
## Système "vendre_les_blancs" : un bouton sous le sac vend d'un clic gauche tout
## l'équipement blanc qu'il contient.
## Échap, l'éloignement ou l'ouverture d'un autre panneau ferment la fenêtre.
## Sur la carte d'essai, boutique_onglets.gd en hérite : même commerce, autre
## présentation.

const Butin := preload("res://scripts/butin.gd")
const AffichageMonnaie := preload("res://scripts/affichage_monnaie.gd")
const GrilleSac := preload("res://scripts/grille_sac.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const Outils := preload("res://scripts/outils.gd")
const FournisseurJoueur := preload("res://scripts/fournisseur_donnees_personnage_joueur.gd")
const Reparation := preload("res://scripts/reparation_du_chateau.gd")

const SYSTEME_BLANCS := "vendre_les_blancs"
const PORTEE_FERMETURE := 4.5  # m
const ECHANGES := {"acheté": "achat", "vendu": "vente", "racheté": "rachat"}
const TAILLE_ICONE := 28

var panneau: PanelContainer
var titre: Label
var bourse: HBoxContainer  # affichage_monnaie.gd
var place: Label
var message: Label
var liste_stock: VBoxContainer
var grille_sac: GridContainer  # grille_sac.gd
var bouton_blancs: Button
var liste_rachat: Container
var bouton_fermer: Button

var _donnees: FournisseurJoueur
var _relecture_prevue := false
var _pnj: Node3D
var _ordre_sac: Array = []  # clés montrées côté joueur, dans l'ordre
var _cases := {}  # clé -> nombre de cases qu'elle a occupées depuis l'ouverture
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	layer = 3
	_rng.randomize()
	_donnees = FournisseurJoueur.new(_joueur())
	_construire()
	panneau.visible = false
	_joueur().inventaire.change.connect(_sur_changement)


func est_ouvert() -> bool:
	return panneau.visible


func ouvrir(pnj: Node3D) -> void:
	_pnj = pnj
	_joueur().marchand.renouveler_si_besoin(_joueur().quetes, _rng,
		_joueur().personnage.obtenir_niveau(), _joueur().personnage.arme_de_combat())
	_joueur().marchand.proposer_une_tenue(_joueur(), _rng)
	get_node("/root/Sauvegarde").demander_sauvegarde()
	titre.text = Catalogue.obtenir_pnj(pnj.id_pnj).get("nom", "Marchand")
	message.text = _pourquoi_il_en_manque()
	_ordre_sac.clear()
	_cases.clear()
	_mettre_en_page()
	panneau.visible = true
	get_node("/root/Debug").noter("fenetre", "ouverte : marchand, %s" % titre.text)
	_rafraichir()


# Dit à l'ouverture, quand il manque quelque chose : pourquoi, et quand cela revient. Textes provisoires.
func _pourquoi_il_en_manque() -> String:
	var marchand: Marchand = _joueur().marchand
	if _pnj.id_pnj in marchand.pilles:
		return "Son étal a brûlé : il vend ce qu'il a sauvé. Rebâti avec %d bûches, il sera de nouveau plein." % int(
			Catalogue.reglages_horloge()["pillage"]["rebatir"])
	if Catalogue.systeme_actif("histoire") and 0 in marchand.articles_de(_pnj.id_pnj).values().map(func(n: Variant) -> int: return int(n)):
		return "Ce qui est épuisé revient quand ta quête est finie."
	return ""


func _mettre_en_page() -> void:
	# La colonne « Rachat » demande une fenêtre plus large.
	var rachat := Catalogue.systeme_actif("rachat_marchand")
	liste_rachat.get_parent().get_parent().visible = rachat
	panneau.offset_left = -540.0 if rachat else -390.0
	panneau.offset_right = -panneau.offset_left
	# Un nom d'objet long élargit une colonne : la fenêtre reste au milieu.
	panneau.grow_horizontal = Control.GROW_DIRECTION_BOTH if rachat else Control.GROW_DIRECTION_END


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
	var refus: String = _joueur().refus_d_acheter(cle)
	if refus == "":
		refus = _joueur().marchand.acheter(cle, _joueur().inventaire)
	if _conclure(refus, "Acheté : %s" % _nom(cle)):
		_noter("acheté", cle, 1, Marchand.prix_achat(cle))


func _vendre(cle: String) -> void:
	if _conclure(_joueur().marchand.vendre(cle, _joueur().inventaire), "Vendu : %s" % _nom(cle)):
		_noter("vendu", cle, 1, Marchand.prix_rachat(cle))


func _blancs_du_sac() -> Array:
	return Marchand.blancs_a_vendre(_joueur().inventaire, [Styles.dague_du_sac(_joueur())])


func _vendre_les_blancs() -> void:
	var ventes: Array = _joueur().marchand.vendre_le_lot(_blancs_du_sac(), _joueur().inventaire)
	if ventes.is_empty():
		return
	_conclure("", "Vendu : %s" % _total_des_blancs(ventes))
	for vente: Dictionary in ventes:
		_noter("vendu", vente["cle"], vente["quantite"], vente["prix"])


# "7 objets blancs, 12 argent 40 cuivre"
func _total_des_blancs(ventes: Array) -> String:
	var objets := 0
	var prix := 0
	for vente: Dictionary in ventes:
		objets += vente["quantite"]
		prix += vente["prix"]
	return "%d %s, %s" % [objets, "objets blancs" if objets > 1 else "objet blanc", Butin.texte_monnaie(prix)]


# Le second clic d'un double clic tomberait sur la vente qui a pris la place.
func _reprendre(cle: String, rang: int) -> void:
	if liste_rachat.get_child(rang).get_meta("double", false):
		return
	var vente: Dictionary = _joueur().marchand.rachats[rang]
	var refus: String = _joueur().refus_d_acheter(cle)
	if refus == "":
		refus = _joueur().marchand.reprendre(rang, _joueur().inventaire)
	if _conclure(refus, "Racheté : %s" % _nom(cle)):
		_noter("racheté", vente["cle"], vente["quantite"], vente["prix"])


# Les deux journaux : rien à l'écran.
func _noter(quoi: String, cle: String, quantite: int, prix: int) -> void:
	get_node("/root/Debug").noter_objet(quoi, cle, quantite,
		"chez %s, pour %s" % [get_node("/root/Debug").id_de(_pnj), Butin.texte_monnaie(prix)], "marchand")
	JournalObjets.noter({cle: quantite}, "%s à %s pour %s" % [ECHANGES[quoi], titre.text, Butin.texte_monnaie(prix)])


# Renvoie vrai si l'échange a eu lieu.
func _conclure(refus: String, reussite: String) -> bool:
	message.text = refus if refus != "" else reussite
	if refus == "":
		get_node("/root/Sauvegarde").demander_sauvegarde()
	_relecture_prevue = false
	_rafraichir()
	return refus == ""


# Une vente retire l'objet, puis ajoute l'argent : une seule relecture, et aucune si
# _conclure() l'a déjà faite.
func _sur_changement() -> void:
	if est_ouvert() and not _relecture_prevue:
		_relecture_prevue = true
		_relire.call_deferred()


func _relire() -> void:
	if _relecture_prevue:
		_relecture_prevue = false
		_rafraichir()


func _rafraichir() -> void:
	if not est_ouvert():
		return
	var donnees := _joueur()
	bourse.afficher(donnees.inventaire.pieces)
	var cases: int = donnees.inventaire.nombre_de_cases()
	place.text = "Sac : %d / %d" % [donnees.inventaire.places_prises(), cases]
	_vider(liste_stock)
	for cle in donnees.marchand.articles_de(_pnj.id_pnj):
		_ligne(liste_stock, cle, donnees.marchand.stock[cle], Marchand.prix_achat(cle), _acheter)
	_vider(liste_rachat)
	var rang := 0
	for vente in donnees.marchand.rachats:
		var bouton := _ligne(liste_rachat, vente["cle"], vente["quantite"], vente["prix"], _reprendre.bind(rang))
		bouton.gui_input.connect(_noter_double_clic.bind(bouton))
		rang += 1
	grille_sac.afficher(_objets_du_sac(donnees.inventaire.vers_dictionnaire()), cases)
	bouton_blancs.visible = Catalogue.systeme_actif(SYSTEME_BLANCS)
	if bouton_blancs.visible:
		var blancs := _blancs_du_sac()
		bouton_blancs.disabled = blancs.is_empty()
		bouton_blancs.text = "Aucun objet blanc à vendre" if blancs.is_empty() else "Vendre " + _total_des_blancs(blancs)


func _noter_double_clic(evenement: InputEvent, bouton: Button) -> void:
	if evenement is InputEventMouseButton and evenement.pressed:
		bouton.set_meta("double", evenement.double_click)


# Une entrée par case ; {} pour la place laissée par ce qui vient d'être vendu.
func _objets_du_sac(sac: Dictionary) -> Array:
	for cle in sac:
		if not _ordre_sac.has(cle):
			_ordre_sac.append(cle)
	var objets: Array = []
	for cle in _ordre_sac:
		var objet := Catalogue.obtenir_objet(cle)
		var pile := maxi(int(objet.get("pile_max", 1)), 1)
		var restant := int(sac.get(cle, 0))
		_cases[cle] = maxi(int(_cases.get(cle, 0)), ceili(float(restant) / pile))
		for i in _cases[cle]:
			if restant <= 0:
				objets.append({})
				continue
			var rarete := Catalogue.obtenir_rarete(objet.get("rarete", "commun"))
			objets.append({
				"nom": _nom(cle), "quantite": mini(restant, pile), "cle": cle,
				"icone": objet.get("icone", ""), "couleur": rarete.get("couleur", "#ffffff"),
				"detail": "Un outil ne se vend pas, sauf s'il t'en reste un aussi bon." \
					if Outils.est_un_outil(cle) and not Outils.est_en_trop(cle, _joueur().inventaire) \
					else "Clic droit : vendre pour %s" % Butin.texte_monnaie(Marchand.prix_rachat(cle)),
			})
			restant -= pile
	return objets


func _ligne(liste: VBoxContainer, cle: String, quantite: int, prix: int, action: Callable) -> Button:
	var objet := Catalogue.obtenir_objet(cle)
	var bouton := Button.new()
	bouton.set_meta("cle", cle)
	# Avec son niveau, un nom prend toute la largeur : le prix passe dessous.
	var suite := "\n" if Catalogue.systeme_actif(Butin.SYSTEME_NIVEAU) else " "
	bouton.text = "%s%s×%d — %s" % [_nom(cle), suite, quantite, Butin.texte_monnaie(prix)]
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
		bouton.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		bouton.add_theme_constant_override("icon_max_width", TAILLE_ICONE)
	var apports := "Dégâts %d, armure %d" % [objet.get("degats", 0), objet.get("armure", 0)]
	if Catalogue.systeme_actif(Butin.SYSTEME_16):  # colliers, anneaux, bijoux : vie et mana
		apports = "\n".join(_donnees.effets_de(cle) + [_donnees.comparaison(cle)]).strip_edges()
	if Outils.effet(cle) != "":
		apports = Outils.effet(cle)
	bouton.tooltip_text = "%s\n%s\n%s" % [rarete.get("nom", ""), apports,
		Styles.description(objet, Styles.style_de(_joueur().personnage.equipement))]
	for ligne in [Styles.precision(objet), Styles.ses_sorts(objet)]:
		if ligne != "":
			bouton.tooltip_text += "\n" + ligne
	bouton.pressed.connect(action.bind(cle))
	liste.add_child(bouton)
	return bouton


## "Épée (Rare)", "Épée, niveau 25 (Rare)" ; la rareté commune ne se dit pas.
func _nom(cle: String) -> String:
	var rarete: String = Catalogue.obtenir_objet(cle).get("rarete", "commun")
	if rarete == "commun":
		return Butin.nom(cle)
	return "%s (%s)" % [Butin.nom(cle), Catalogue.obtenir_rarete(rarete).get("nom", rarete)]


func _vider(liste: Container) -> void:
	for enfant in liste.get_children():
		liste.remove_child(enfant)
		enfant.queue_free()


# Par son chemin : écrit "Joueur.", ce script échouerait au contrôle de syntaxe.
func _joueur() -> Node:
	return get_node("/root/Joueur")


# --- Construction -------------------------------------------------------------

func _construire() -> void:
	panneau = PanelContainer.new()
	panneau.theme = GrilleSac.theme_des_infobulles()
	panneau.add_to_group("panneaux")
	add_child(panneau)
	# La molette reste dans la boutique : elle ne zoome pas la caméra derrière.
	panneau.mouse_force_pass_scroll_events = false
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
	var finances := HBoxContainer.new()
	finances.add_theme_constant_override("separation", 24)
	contenu.add_child(finances)
	bourse = AffichageMonnaie.new()
	finances.add_child(bourse)
	place = Label.new()
	finances.add_child(place)
	if Reparation.actif():
		finances.add_child(Reparation.new(_conclure))

	var colonnes := HBoxContainer.new()
	colonnes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	colonnes.add_theme_constant_override("separation", 16)
	contenu.add_child(colonnes)
	liste_stock = _colonne(colonnes, "Acheter")
	grille_sac = GrilleSac.new()
	grille_sac.s_elargit = false  # trois colonnes étroites : un grand sac défile
	grille_sac.utilise.connect(_vendre)
	var sac := _colonne(colonnes, "Vendre (clic droit sur une case)")
	sac.add_child(grille_sac)
	bouton_blancs = Button.new()
	# Le fond d'un bouton ordinaire se confond avec celui de la fenêtre.
	bouton_blancs.theme_type_variation = &"BoutonCadre"
	bouton_blancs.focus_mode = Control.FOCUS_NONE
	bouton_blancs.tooltip_text = "Restent dans ton sac : les objets de couleur, les potions, les outils,\net la dague du coup de dague de l'elfe."
	bouton_blancs.pressed.connect(_vendre_les_blancs)
	sac.get_parent().get_parent().add_child(bouton_blancs)
	liste_rachat = _colonne(colonnes, "Rachat")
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
