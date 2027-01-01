extends Panel
## =============================================================================
## panneau_talents.gd — La fenêtre de l'arbre de talents
## =============================================================================
## Créée par hud.gd, qui l'ouvre et la ferme comme le sac ou le journal. Un onglet
## (TabBar) par branche de data/talents.json, et « Mon héros », qui réunit tout ce qui est
## pris. Une ligne par sort : le sort, puis les options qui le transforment, une seule à la
## fois. De simples Control : il n'y a pas de graphe à dessiner (GraphEdit est un éditeur).
## L'onglet ouvert reste d'une partie à l'autre (« onglet_talents » du compte, sauvegarde.gd).
##
## Système "maitre_d_armes" : un bouton par arbre enregistré, en haut. Changer d'avis est
## gratuit partout, hors combat. Ouverte par le maître (aller_chez), la fenêtre se ferme
## quand le joueur s'éloigne de lui, comme la boutique.

## Le joueur a mis ou repris un point, ou changé d'arbre.
signal modifie
## Le joueur s'est éloigné du maître d'armes : à fermer.
signal trop_loin

const CaseTalent := preload("res://scripts/case_talent.gd")
const CaseSortLibre := preload("res://scripts/case_sort_libre.gd")
const PoseDeSort := preload("res://scripts/pose_de_sort.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const TAILLE := Vector2(1044, 472)
## Entre le cadre de la cible, en haut, et les barres du bas, qu'on voit toujours.
const HAUT := 96.0
## Place laissée à droite pour la minimap.
const MARGE_DROITE := 216.0
const ECART := 7
## La colonne de droite : les sorts sans case et le mode d'emploi, quel que soit l'onglet.
const LARGEUR_DROITE := 236.0
## L'onglet qui réunit tous les talents pris.
const HEROS := "heros"
const COMPTE := "onglet_talents"  # dans Sauvegarde.compte
const LISTE_D_ESSAIS := "res://scripts/panneau_essais.gd"
## « Mon héros » : deux colonnes de cases par branche, deux branches côte à côte.
const COLONNES_DU_HEROS := 2
const ICONE_D_ONGLET := 16  # px
const TAILLE_D_ONGLET := 14
const MARGE_D_ONGLET := 6.0  # px, de chaque côté du nom
const DOUBLE_CLIC_MS := 400
const PORTEE_FERMETURE := 4.5  # m, comme la boutique

var _talents: RefCounted  # talents.gd
var _cases: Array = []
var _prises: Array = []  # les cases de « Mon héros »
var _onglets := TabBar.new()
var _corps := MarginContainer.new()  # une page par onglet, une seule visible
var _pages: Array[String] = []  # ce que montre chaque onglet : HEROS ou une branche
var _heros := VBoxContainer.new()
var _points := Label.new()
var _message := Label.new()
var _tout_reprendre := Button.new()
var _titre := Label.new()
var _boutons_d_arbre: Array = []
var _pris_a := 0  # ms : le dernier talent pris
var _maitre: Node3D = null  # celui à qui le joueur parle
## Met les sorts dans la barre ; null tant que hud.gd ne l'a pas branchée.
var pose: Node = null
var _libres := HFlowContainer.new()  # les sorts appris qui n'ont pas de case
var _rangee: PanelContainer = null   # leur rangée, au-dessus de la barre (hud.gd)
var _hud: CanvasLayer = null
var _sorts: CarnetSorts


func _init(talents: RefCounted) -> void:
	_talents = talents
	name = "PanneauTalents"
	visible = false
	mouse_force_pass_scroll_events = false
	ThemeInterface.habiller(self, "talents")
	position.y = HAUT
	size = TAILLE
	var contenu := VBoxContainer.new()
	contenu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
	contenu.add_theme_constant_override("separation", ECART)
	add_child(contenu)
	contenu.add_child(_haut())
	var milieu := HBoxContainer.new()
	milieu.add_theme_constant_override("separation", 14)
	milieu.size_flags_vertical = Control.SIZE_EXPAND_FILL
	contenu.add_child(milieu)
	milieu.add_child(_faire_les_onglets())
	var droite := VBoxContainer.new()
	droite.add_theme_constant_override("separation", ECART)
	droite.custom_minimum_size.x = LARGEUR_DROITE
	droite.add_child(_mode_d_emploi())
	milieu.add_child(droite)
	_message.name = "Message"
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.add_theme_color_override("font_color", CaseTalent.OR)
	contenu.add_child(_message)
	talents.change.connect(rafraichir)
	visibility_changed.connect(func() -> void:
		_dire("")
		if visible:
			montrer(str(get_node("/root/Sauvegarde").compte.get(COMPTE, "")))
			rafraichir()
			_noter("fenêtre ouverte%s : %s, %d à placer" % [" chez " + _maitre.id_pnj if _maitre != null else "",
				_compter_points(_talents.points_mis(), "mis"), _talents.points_restants()])
		else:
			if pose != null:
				pose.oublier()
			_maitre = null)


func _ready() -> void:
	get_parent().resized.connect(_se_placer)
	_se_placer()
	_serrer_les_onglets()
	visibility_changed.connect(func() -> void: _cacher_la_liste_d_essais(visible))
	tree_exiting.connect(_cacher_la_liste_d_essais.bind(false))


# Les sept onglets tiennent à 1280 de large : moins de marge de chaque côté du nom.
func _serrer_les_onglets() -> void:
	for nom: String in ["tab_selected", "tab_unselected", "tab_hovered", "tab_disabled", "tab_focus"]:
		var fond := _onglets.get_theme_stylebox(nom)
		if fond == null:
			continue
		fond = fond.duplicate()
		fond.content_margin_left = MARGE_D_ONGLET
		fond.content_margin_right = MARGE_D_ONGLET
		_onglets.add_theme_stylebox_override(nom, fond)
	_onglets.add_theme_constant_override("h_separation", 4)


# La fenêtre est trop large pour laisser voir la liste d'essais (F2, à droite) : elle la
# cache le temps d'être ouverte, sans toucher à son état, que F2 garde.
func _cacher_la_liste_d_essais(cacher: bool) -> void:
	for liste in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var script: Script = liste.get_script()
		if script != null and script.resource_path == LISTE_D_ESSAIS:
			liste.visible = not cacher


## Par hud.gd : la barre de sorts où poser ceux qu'on apprend ici.
func brancher_la_barre(hud: CanvasLayer, sorts: CarnetSorts) -> void:
	_sorts = sorts
	pose = PoseDeSort.new(hud, self, sorts)
	add_child(pose)
	pose.dit.connect(_dire)
	pose.change.connect(modifie.emit)
	sorts.change.connect(_montrer_les_libres)
	for case in _cases + _prises:
		_brancher(case)
	# Les sorts appris sans case : une rangée juste au-dessus de la barre, fenêtre ouverte ou non.
	_rangee = PanelContainer.new()
	_rangee.name = "RangeeSansCase"
	_rangee.visible = false
	_rangee.add_child(_sans_case())
	hud.get_node("Racine").add_child(_rangee)
	tree_exiting.connect(_rangee.queue_free)
	visibility_changed.connect(_placer_la_rangee)
	_hud = hud
	hud.get_node("Racine").resized.connect(_placer_la_rangee)
	hud.barre_sorts.resized.connect(_placer_la_rangee)
	_montrer_les_libres()


func _brancher(case: Control) -> void:
	case.survol_change.connect(func(id: String, dessus: bool) -> void:
		if dessus:
			pose.survole = id
		elif pose.survole == id:
			pose.survole = "")
	case.pose_demandee.connect(pose.choisir)
	case.glissement_rate.connect(pose.rater)


# « Glisse-le dans ta barre, ou survole-le et appuie sur 1 à 6 ».
func _aide_du_sort() -> String:
	return "Glisse-le dans ta barre, ou survole-le et appuie sur %s\nOu clic droit, puis clique la case" % pose.touches()


# Les sorts appris sans case, dans l'ordre où ils l'ont été.
func _montrer_les_libres() -> void:
	if pose == null:
		return
	var barre := _sorts.barre_a_lui()
	var ids := _sorts.obtenir_sorts_connus().map(func(sort: Sort) -> String: return sort.id).filter(
		func(id: String) -> bool: return id not in barre)
	if ids == _libres.get_meta("ids", []):
		_placer_la_rangee.call_deferred()
		return
	_libres.set_meta("ids", ids)
	for ancien in _libres.get_children().slice(1):
		_libres.remove_child(ancien)
		ancien.queue_free()
	pose.survole = ""
	_libres.visible = not ids.is_empty()
	for id: String in ids:
		var case := CaseSortLibre.new(id, _aide_du_sort())
		_libres.add_child(case)
		_brancher(case)
	_placer_la_rangee.call_deferred()


# Au-dessus de la barre d'objets, centrée sur la barre de sorts, par-dessus le reste. Si la
# fenêtre ouverte est dessous, la rangée s'efface : ses cases montrent déjà ces sorts.
func _placer_la_rangee() -> void:
	if _rangee == null or _hud == null:
		return
	_rangee.visible = _libres.visible and not _sorts.est_pretee()
	if not _rangee.visible:
		return
	_rangee.get_parent().move_child(_rangee, -1)
	var barre: Control = _hud.barre_sorts
	var objets: Control = _hud.get("_barre_objets")
	var haut: float = objets.position.y if objets != null and objets.visible else barre.position.y
	_rangee.size = _rangee.get_combined_minimum_size()
	_rangee.position = Vector2(barre.position.x + (barre.size.x - _rangee.size.x) / 2.0, haut - _rangee.size.y - 6.0)
	_rangee.visible = not (visible and get_rect().intersects(_rangee.get_rect()))


# Une case refaite pendant son propre clic : elle reste dans l'arbre jusqu'à la fin de l'image,
# cachée et renommée, pour que ceux qui écoutent encore ce clic la trouvent (debug_evenements.gd).
func _retirer(ancien: Node) -> void:
	if ancien.is_queued_for_deletion():
		return
	ancien.name = "Parti_%d" % ancien.get_instance_id()
	for dedans: Node in ancien.find_children("*", "", true, false):
		dedans.name = "Parti_%d" % dedans.get_instance_id()
	if ancien is CanvasItem:
		ancien.visible = false
	ancien.queue_free()


## Avant d'ouvrir la fenêtre : le joueur parle au maître d'armes [param pnj].
func aller_chez(pnj: Node3D) -> void:
	_maitre = pnj


func _process(_delta: float) -> void:
	if not visible or _maitre == null:
		return
	var corps := get_tree().get_first_node_in_group("joueur") as Node3D
	if corps == null or not is_instance_valid(_maitre) \
			or corps.global_position.distance_to(_maitre.global_position) > PORTEE_FERMETURE:
		trop_loin.emit()


# Centrée, sauf quand la fenêtre du jeu est trop étroite : à gauche de la minimap.
func _se_placer() -> void:
	var largeur: float = get_parent().size.x
	position.x = maxf(minf((largeur - size.x) / 2.0, largeur - MARGE_DROITE - size.x), 0.0)


func rafraichir() -> void:
	if not visible:
		return
	var restants: int = _talents.points_restants()
	# Son prénom seulement : la ligne porte aussi les points et les arbres.
	_titre.text = "Talents" if _maitre == null else "Talents — " + _maitre.donnees["nom"].get_slice(",", 0)
	_points.text = "%d point%s à placer" % [restants, "s" if restants > 1 else ""]
	var attendent: int = _talents.points_en_attente()
	if attendent > 0:
		_points.text += ", %d en attente" % attendent
	if restants == 0 and _talents.points_mis() > 0:
		_points.text += " ; les replacer est gratuit, hors combat"
	for i in _boutons_d_arbre.size():
		_boutons_d_arbre[i].text = "Arbre %d (%d)" % [i + 1, _talents.points_enregistres(i)]
		_boutons_d_arbre[i].set_pressed_no_signal(i == _talents.utilise)
	_points.add_theme_color_override("font_color", CaseTalent.LIBRE if restants > 0 else CaseTalent.FERME)
	_tout_reprendre.disabled = _talents.points_mis() == 0 and attendent == 0
	_nommer_les_onglets()
	_montrer_le_heros()
	for case in _cases + _prises:
		if pose != null:
			case.aide_du_sort = _aide_du_sort()
		case.rafraichir()
	_montrer_les_libres()


func _haut() -> HBoxContainer:
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 24)
	_titre.name = "Titre"
	_titre.text = "Talents"
	_titre.theme_type_variation = &"Titre"
	_titre.add_theme_font_size_override("font_size", 20)
	ligne.add_child(_titre)
	_points.name = "Points"
	_points.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ligne.add_child(_points)
	if _talents.s_enregistre():
		ligne.add_child(_choix_d_arbre())
	_tout_reprendre.name = "ToutReprendre"
	_tout_reprendre.text = "Tout reprendre"
	_tout_reprendre.focus_mode = Control.FOCUS_NONE
	_tout_reprendre.pressed.connect(_vider)
	ligne.add_child(_tout_reprendre)
	return ligne


# Un bouton par arbre enregistré ; celui de l'arbre utilisé reste enfoncé.
func _choix_d_arbre() -> HBoxContainer:
	var rangee := HBoxContainer.new()
	rangee.name = "Arbres"
	for i in _talents.combien_d_arbres():
		var bouton := Button.new()
		bouton.name = "Arbre_%d" % (i + 1)
		bouton.toggle_mode = true
		bouton.focus_mode = Control.FOCUS_NONE
		bouton.pressed.connect(_utiliser.bind(i))
		rangee.add_child(bouton)
		_boutons_d_arbre.append(bouton)
	return rangee


# --- Les onglets ----------------------------------------------------------------

# « Mon héros », puis un onglet par branche. Trop d'onglets pour la largeur : la barre de
# Godot défile, avec ses flèches ou la molette.
func _faire_les_onglets() -> VBoxContainer:
	var boite := VBoxContainer.new()
	boite.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boite.add_theme_constant_override("separation", ECART)
	_onglets.name = "Onglets"
	_onglets.clip_tabs = true
	_onglets.scrolling_enabled = true
	_onglets.focus_mode = Control.FOCUS_NONE  # Espace saute, il ne change pas d'onglet
	_onglets.add_theme_constant_override("icon_max_width", ICONE_D_ONGLET)
	_onglets.add_theme_font_size_override("font_size", TAILLE_D_ONGLET)  # les sept tiennent à 1280 de large
	_onglets.tab_changed.connect(_montrer_la_page)
	_onglets.tab_clicked.connect(_sur_onglet)
	boite.add_child(_onglets)
	_corps.size_flags_vertical = Control.SIZE_EXPAND_FILL
	boite.add_child(_corps)
	_pages.append(HEROS)
	_corps.add_child(_page_du_heros())
	for branche: Dictionary in _talents.branches():
		_pages.append(branche["id"])
		_corps.add_child(_page(branche))
	for id in _pages:
		_onglets.add_tab(_nom_de_l_onglet(id), _icone_de_l_onglet(id))
	_montrer_la_page(_onglets.current_tab)
	return boite


func _montrer_la_page(numero: int) -> void:
	for i in _corps.get_child_count():
		(_corps.get_child(i) as Control).visible = i == numero


## Ouvre l'onglet [param id] : une branche, ou HEROS. Inconnu : la première branche.
func montrer(id: String) -> void:
	_onglets.current_tab = _pages.find(id) if id in _pages else mini(1, _pages.size() - 1)
	_onglets.ensure_tab_visible(_onglets.current_tab)


## L'onglet ouvert : une branche, ou HEROS.
func onglet() -> String:
	return _pages[_onglets.current_tab]


# Choisi par le joueur : retrouvé à la prochaine ouverture, et dans la partie suivante.
func _sur_onglet(numero: int) -> void:
	var compte: Dictionary = get_node("/root/Sauvegarde").compte
	if compte.get(COMPTE) == _pages[numero]:
		return
	compte[COMPTE] = _pages[numero]
	_noter("onglet : %s" % _nom_de_l_onglet(_pages[numero]))
	modifie.emit()


# Celle de la branche (« icone » dans talents.json) ; « Mon héros » et une branche sans icône : aucune.
func _icone_de_l_onglet(id: String) -> Texture2D:
	var chemin: String = "" if id == HEROS else String(_talents.branche(id).get("icone", ""))
	return load(chemin) as Texture2D if chemin != "" and ResourceLoader.exists(chemin) else null


func _nom_de_l_onglet(id: String) -> String:
	return "Mon héros" if id == HEROS else String(_talents.branche(id)["nom"])


# Le nombre entre parenthèses : les points mis là. Rien s'il n'y en a pas.
func _nommer_les_onglets() -> void:
	for i in _pages.size():
		var mis: int = _talents.points_mis("" if _pages[i] == HEROS else _pages[i])
		_onglets.set_tab_title(i, _nom_de_l_onglet(_pages[i]) + (" (%d)" % mis if mis > 0 else ""))


# Une branche : une ligne par sort ou par règle. Trop haute, elle défile.
func _page(branche: Dictionary) -> ScrollContainer:
	var page := ScrollContainer.new()
	page.name = "Branche_" + String(branche["id"])
	page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var lignes := VBoxContainer.new()
	lignes.add_theme_constant_override("separation", ECART)
	page.add_child(lignes)
	if branche.has("regle"):  # ce qui vaut pour toute la branche, en une ligne
		var regle := Label.new()
		regle.name = "Regle"
		regle.text = branche["regle"]
		regle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lignes.add_child(regle)
	if _groupes(branche["id"]).is_empty():
		var vide := Label.new()
		vide.name = "Vide"
		vide.text = "Rien dans cette branche pour l'instant."
		lignes.add_child(vide)
	for groupe: Dictionary in _groupes(branche["id"]):
		var ligne := HBoxContainer.new()
		ligne.add_theme_constant_override("separation", 5)
		lignes.add_child(ligne)
		if groupe.has("sort"):
			_cases.append(_case(groupe["sort"], ligne))
		else:
			ligne.add_child(_titre_du_groupe(groupe["titre"]))
		for i in groupe["options"].size():
			if i > 0:
				ligne.add_child(_ou())
			_cases.append(_case(groupe["options"][i], ligne))
	return page


# Ce que montre une branche, dans l'ordre : {"sort" ou "titre", "options"}.
func _groupes(id_branche: String) -> Array:
	var groupes: Array = []
	var ou := {}
	for t: Dictionary in _dans_l_ordre(id_branche):
		# Sous le sort qu'elle transforme, si elle en demande un seul ; sinon avec son choix.
		var voulu: Array = _talents.demandes(t)
		var sous_un_sort: bool = voulu.size() == 1 and not _talents.talent(voulu[0]).is_empty()
		var cle: String = voulu[0] if sous_un_sort else t.get("choix", t["id"])
		if not ou.has(cle):
			ou[cle] = {"options": []}
			groupes.append(ou[cle])
		if cle == t["id"]:
			ou[cle]["sort"] = t
		else:
			ou[cle]["options"].append(t)
			if not sous_un_sort:
				ou[cle]["titre"] = Catalogue.arbre_talents()["choix"].get(cle, cle)
	return groupes


func _titre_du_groupe(texte: String) -> Label:
	var titre := Label.new()
	titre.text = texte + "\nune seule option"
	titre.custom_minimum_size = CaseTalent.TAILLE
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titre.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	titre.add_theme_font_size_override("font_size", 13)
	return titre


func _ou() -> Label:
	var ou := Label.new()
	ou.text = "ou"
	ou.custom_minimum_size.x = 18.0
	ou.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ou.add_theme_font_size_override("font_size", 12)
	ou.modulate.a = 0.7
	return ou


# Rangée par rangée ; dans une rangée, l'ordre de talents.json.
func _dans_l_ordre(id_branche: String) -> Array:
	var talents: Array = _talents.talents(id_branche)
	return talents.filter(func(t: Dictionary) -> bool: return t["palier"] <= 1) \
		+ talents.filter(func(t: Dictionary) -> bool: return t["palier"] > 1)


func _grille(colonnes := 4) -> GridContainer:
	var grille := GridContainer.new()
	grille.columns = colonnes
	grille.add_theme_constant_override("h_separation", 6)
	grille.add_theme_constant_override("v_separation", ECART)
	return grille


func _case(donnees: Dictionary, boite: Container) -> CaseTalent:
	var case := CaseTalent.new(_talents, donnees)
	case.point_demande.connect(_mettre)
	case.reprise_demandee.connect(_reprendre)
	boite.add_child(case)
	return case


# Tout ce qu'il a pris, toutes branches réunies.
func _page_du_heros() -> ScrollContainer:
	var page := ScrollContainer.new()
	page.name = "MonHeros"
	page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_heros.add_theme_constant_override("separation", ECART)
	_heros.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(_heros)
	return page


# Refaite seulement quand un talent entre ou sort de la liste.
func _montrer_le_heros() -> void:
	var pris: Array = []
	for id_branche: String in _pages.slice(1):
		pris.append_array(_dans_l_ordre(id_branche).filter(func(t: Dictionary) -> bool: return _talents.rang(t["id"]) > 0))
	var ids := pris.map(func(t: Dictionary) -> String: return t["id"])
	if ids != _heros.get_meta("ids", [""]):
		_heros.set_meta("ids", ids)
		for ancien in _heros.get_children():
			_retirer(ancien)
		_prises.clear()
		if pose != null:
			pose.survole = ""
		var grilles := {}
		# Côte à côte : tout ce qu'il a pris se voit d'un coup, sans faire défiler.
		var blocs := HFlowContainer.new()
		blocs.name = "Branches"
		blocs.add_theme_constant_override("h_separation", 3 * ECART)
		blocs.add_theme_constant_override("v_separation", ECART)
		_heros.add_child(blocs)
		for donnees: Dictionary in pris:
			var id_branche: String = donnees["branche"]
			if not grilles.has(id_branche):
				var bloc := VBoxContainer.new()
				bloc.name = "Bloc_" + id_branche
				bloc.add_theme_constant_override("separation", ECART)
				blocs.add_child(bloc)
				var titre := Label.new()
				titre.name = "Titre_" + id_branche
				titre.add_theme_font_size_override("font_size", 14)
				bloc.add_child(titre)
				grilles[id_branche] = _grille(COLONNES_DU_HEROS)
				bloc.add_child(grilles[id_branche])
			var case := _case(donnees, grilles[id_branche])
			case.name = "Pris_" + String(donnees["id"])
			_prises.append(case)
			if pose != null:
				_brancher(case)
		if pris.is_empty():
			var vide := Label.new()
			vide.name = "Vide"
			vide.text = "Aucun talent pour l'instant. Ouvre une branche et mets ton premier point."
			_heros.add_child(vide)
	for id_branche: String in _pages.slice(1):
		var titre := _heros.find_child("Titre_" + id_branche, true, false) as Label
		if titre != null:
			titre.text = "%s — %s" % [_talents.branche(id_branche)["nom"], _compter_points(_talents.points_mis(id_branche), "mis")]


# Un sort remplacé dans la barre reste appris : il se reprend ici.
func _sans_case() -> HFlowContainer:
	var titre := Label.new()
	titre.text = "À ranger dans la barre :"
	titre.tooltip_text = "Des sorts appris qui n'ont pas de case. Glisse-les dans la barre, ou survole-les et appuie sur le numéro de la case"
	titre.mouse_filter = Control.MOUSE_FILTER_PASS
	titre.add_theme_font_size_override("font_size", 14)
	titre.add_theme_color_override("font_color", CaseTalent.OR)
	_libres.name = "SansCase"
	_libres.visible = false
	_libres.add_theme_constant_override("h_separation", 4)
	_libres.add_theme_constant_override("v_separation", 4)
	_libres.add_child(titre)
	return _libres


func _mode_d_emploi() -> Label:
	var texte := Label.new()
	var arbre: Dictionary = Catalogue.arbre_talents()
	texte.text = "Ton arme frappe seule ; tout sort s'apprend ici.\n" \
		+ "Un point tous les %d niveaux, %d au plus par branche.\n" % [int(arbre["niveaux_par_point"]), int(arbre["au_plus_par_branche"])] \
		+ "Un clic prend, un second clic rend le point.\n" \
		+ "Replacer tes points est gratuit, hors combat.\n" \
		+ "Mélange les branches : tout ce que tu prends agit.\n" \
		+ "Coup ultime : après %d points dans sa branche.\n" % int(arbre["paliers"][-1]) \
		+ "Sort appris : glisse-le dans ta barre, ou survole-le et appuie sur sa touche.\n" \
		+ ("Après une mort, ton arbre se remet niveau après niveau." if _talents.s_enregistre() and Catalogue.systeme_actif("tout_perdu_a_la_mort") else "")
	texte.add_theme_font_size_override("font_size", 12)
	texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texte.custom_minimum_size.x = LARGEUR_DROITE
	texte.modulate.a = 0.75
	return texte


# Un clic prend, un second rend. Pas un double clic : il prendrait et rendrait aussitôt.
func _mettre(id: String) -> void:
	if _talents.rang(id) > 0:
		if Time.get_ticks_msec() - _pris_a > DOUBLE_CLIC_MS:
			_reprendre(id)
		return
	var remplace: String = _talents.pris_a_la_place(id)
	var refus: String = _talents.refus(id)
	if _talents.mettre(id):
		_pris_a = Time.get_ticks_msec()
		_dire("")
		var quoi := "choix pris" if _talents.talent(id).has("choix") or _talents.talent(id).has("demande") else "point mis"
		_noter_point(quoi if remplace == "" else "choix changé, %s rendu" % remplace, id)
		if pose != null and _talents.talent(id).has("debloque"):
			pose.annoncer(_talents.talent(id)["debloque"])
		modifie.emit()
	else:
		_dire(refus)
		_noter("refusé : %s, %s" % [_designer(id), refus])


func _reprendre(id: String) -> void:
	var refus: String = _talents.refus_de_reprise(id)
	if _talents.reprendre(id):
		_dire("")
		_noter_point("point repris", id)
		modifie.emit()
	else:
		_dire(refus)
		_noter("reprise refusée : %s, %s" % [_designer(id), refus])


func _vider() -> void:
	var refus: String = _talents.refus_de_changer()
	var rendus: int = _talents.points_mis()
	if _talents.vider():
		_dire("Tous les points sont rendus")
		_noter("tout repris : " + _compter_points(rendus, "rendu"))
		modifie.emit()
	else:
		_dire(refus)
		_noter("tout reprendre refusé : " + refus)


func _utiliser(numero: int) -> void:
	var refus: String = _talents.refus_d_arbre(numero)
	if _talents.utiliser(numero):
		_dire("Tu utilises maintenant l'arbre %d" % (numero + 1))
		_noter("arbre changé : %d, %s, %d à placer" % [numero + 1,
			_compter_points(_talents.points_mis(), "mis"), _talents.points_restants()])
		modifie.emit()
	else:
		_dire(refus)
		_noter("changement refusé : arbre %d, %s" % [numero + 1, refus])
	rafraichir()  # refusé : l'ancien bouton reste enfoncé


func _dire(texte: String) -> void:
	_message.text = texte


# --- Fichier de partie --------------------------------------------------------

func _noter(message: String) -> void:
	get_node("/root/Debug").noter("talents", message)


func _noter_point(quoi: String, id: String) -> void:
	_noter("%s : %s, reste %d" % [quoi, _designer(id), _talents.points_restants()])


func _designer(id: String) -> String:
	return "%s (%s)" % [id, _talents.talent(id)["nom"]]


static func _compter_points(nombre: int, etat: String) -> String:
	var s := "s" if nombre > 1 else ""
	return "%d point%s %s" % [nombre, s, etat if etat == "mis" else etat + s]
