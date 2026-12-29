extends Panel
## =============================================================================
## panneau_talents.gd — La fenêtre de l'arbre de talents
## =============================================================================
## Créée par hud.gd, qui l'ouvre et la ferme comme le sac ou le journal. Un onglet
## (TabBar) par branche de data/talents.json, une ligne par palier, et « Mon héros »,
## qui réunit tout ce qui est pris. De simples Control : les paliers remplacent les liens,
## il n'y a pas de graphe à dessiner (GraphEdit est un éditeur, trop pour une grille fixe).
## L'onglet ouvert reste d'une partie à l'autre (« onglet_talents » du compte, sauvegarde.gd).
##
## Système "maitre_d_armes" : un bouton par arbre enregistré, en haut. Ouverte par
## le maître (aller_chez), la fenêtre permet de changer d'arbre et de reprendre des
## points ; elle se ferme quand le joueur s'éloigne de lui, comme la boutique.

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
const PORTEE_FERMETURE := 4.5  # m, comme la boutique

var _talents: RefCounted  # talents.gd
var _cases: Array = []
var _prises: Array = []  # les cases de « Mon héros »
var _onglets := TabBar.new()
var _corps := MarginContainer.new()  # une page par onglet, une seule visible
var _pages: Array[String] = []  # ce que montre chaque onglet : HEROS ou une branche
var _consignes := {}  # id de branche -> ce qui la réveille
var _heros := VBoxContainer.new()
var _points := Label.new()
var _message := Label.new()
var _tout_reprendre := Button.new()
var _titre := Label.new()
var _boutons_d_arbre: Array = []
var _maitre: Node3D = null  # celui à qui le joueur parle
## Met les sorts dans la barre ; null tant que hud.gd ne l'a pas branchée.
var pose: Node = null
var _libres := HFlowContainer.new()  # les sorts appris qui n'ont pas de case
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
	droite.add_child(_sans_case())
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
			_maitre = null
			_talents.chez_le_maitre = false)


func _ready() -> void:
	get_parent().resized.connect(_se_placer)
	_se_placer()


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
	if not visible or pose == null:
		return
	var barre := _sorts.obtenir_barre()
	var ids := _sorts.obtenir_sorts_connus().map(func(sort: Sort) -> String: return sort.id).filter(
		func(id: String) -> bool: return id not in barre)
	if ids == _libres.get_meta("ids", []):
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


## Avant d'ouvrir la fenêtre : le joueur parle au maître d'armes [param pnj].
func aller_chez(pnj: Node3D) -> void:
	_maitre = pnj
	_talents.chez_le_maitre = true


func _exit_tree() -> void:
	_talents.chez_le_maitre = false


func _process(_delta: float) -> void:
	if not visible or not _talents.chez_le_maitre:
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
	for i in _boutons_d_arbre.size():
		_boutons_d_arbre[i].text = "Arbre %d (%d)" % [i + 1, _talents.points_enregistres(i)]
		_boutons_d_arbre[i].set_pressed_no_signal(i == _talents.utilise)
	_points.add_theme_color_override("font_color", CaseTalent.LIBRE if restants > 0 else CaseTalent.FERME)
	_tout_reprendre.disabled = _talents.points_mis() == 0 and attendent == 0
	_nommer_les_onglets()
	for id: String in _consignes:
		_consignes[id].text = _consigne(id, _talents.est_eveillee(id))
	_montrer_le_heros()
	for case in _cases + _prises:
		if pose != null:
			case.aide_du_sort = _aide_du_sort()
		case.rafraichir()
	_montrer_les_libres()


func _consigne(id: String, eveillee: bool) -> String:
	if not _talents.branche(id).has("tenue") or _talents.toutes_les_branches():
		return "Toujours active"
	if not eveillee and CaseTalent.attend_une_place(_talents.branche(id)["tenue"]) \
			and _talents.talents_perdus().any(func(t: Dictionary) -> bool: return t["branche"] == id):
		return "%s : ton sac est plein" % _talents.nom_de_la_tenue(id)
	return ("Active : tu portes %s" if eveillee else "Il faut porter : %s") \
		% _talents.nom_de_la_tenue(id)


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
	_tout_reprendre.visible = Catalogue.arbre_talents().get("reprise", false)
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
		_onglets.add_tab(_nom_de_l_onglet(id))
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


func _nom_de_l_onglet(id: String) -> String:
	return "Mon héros" if id == HEROS else String(_talents.branche(id)["nom"])


# Le nombre entre parenthèses : les points mis là. Rien s'il n'y en a pas.
func _nommer_les_onglets() -> void:
	for i in _pages.size():
		var mis: int = _talents.points_mis("" if _pages[i] == HEROS else _pages[i])
		_onglets.set_tab_title(i, _nom_de_l_onglet(_pages[i]) + (" (%d)" % mis if mis > 0 else ""))


# Une branche : ce qui la réveille s'il faut une tenue, puis deux cases par palier.
func _page(branche: Dictionary) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = "Branche_" + String(branche["id"])
	page.add_theme_constant_override("separation", ECART)
	var consigne := Label.new()
	consigne.add_theme_font_size_override("font_size", 12)
	consigne.visible = branche.has("tenue") and not _talents.toutes_les_branches()
	_consignes[branche["id"]] = consigne
	page.add_child(consigne)
	var grille := _grille()
	page.add_child(grille)
	for donnees: Dictionary in _dans_l_ordre(branche["id"]):
		_cases.append(_case(donnees, grille))
	return page


func _dans_l_ordre(id_branche: String) -> Array:
	var talents: Array = _talents.talents(id_branche)
	talents.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["palier"] < b["palier"])
	return talents


func _grille() -> GridContainer:
	var grille := GridContainer.new()
	grille.columns = 2
	grille.add_theme_constant_override("h_separation", 6)
	grille.add_theme_constant_override("v_separation", ECART)
	return grille


func _case(donnees: Dictionary, grille: GridContainer) -> CaseTalent:
	var case := CaseTalent.new(_talents, donnees)
	case.point_demande.connect(_mettre)
	case.reprise_demandee.connect(_reprendre)
	grille.add_child(case)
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
			_heros.remove_child(ancien)
			ancien.queue_free()
		_prises.clear()
		if pose != null:
			pose.survole = ""
		var grilles := {}
		for donnees: Dictionary in pris:
			var id_branche: String = donnees["branche"]
			if not grilles.has(id_branche):
				var titre := Label.new()
				titre.name = "Titre_" + id_branche
				titre.add_theme_font_size_override("font_size", 14)
				_heros.add_child(titre)
				grilles[id_branche] = _grille()
				_heros.add_child(grilles[id_branche])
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
		var titre := _heros.get_node_or_null("Titre_" + id_branche) as Label
		if titre != null:
			titre.text = "%s — %s" % [_talents.branche(id_branche)["nom"], _compter_points(_talents.points_mis(id_branche), "mis")]


# Un sort remplacé dans la barre reste appris : il se reprend ici.
func _sans_case() -> HFlowContainer:
	var titre := Label.new()
	titre.text = "Sans case :"
	titre.add_theme_font_size_override("font_size", 12)
	_libres.name = "SansCase"
	_libres.visible = false
	_libres.add_theme_constant_override("h_separation", 4)
	_libres.add_theme_constant_override("v_separation", 4)
	_libres.custom_minimum_size.x = LARGEUR_DROITE
	_libres.add_child(titre)
	return _libres


func _mode_d_emploi() -> Label:
	var paliers: PackedStringArray = []
	for palier in Catalogue.arbre_talents()["paliers"]:
		paliers.append(str(int(palier)))
	var texte := Label.new()
	texte.text = "Sort appris : glisse-le dans ta barre, ou survole-le et appuie sur sa touche.\n" \
		+ "Clic gauche : mettre un point.\nClic droit : le reprendre%s.\n" \
		% (", chez le maître d'armes" if _talents.s_enregistre() else "") \
		+ ("Après une mort, ton arbre se remet niveau après niveau.\n" if _talents.s_enregistre() else "") \
		+ ("Mélange les branches : tous tes talents agissent, quelle que soit ta tenue.\n" if _talents.toutes_les_branches()
			else "La tenue portée au torse choisit la branche. Les autres gardent leurs points.\n") \
		+ "Les rangées s'ouvrent à %s points dans la branche." % ", ".join(paliers)
	texte.add_theme_font_size_override("font_size", 12)
	texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texte.custom_minimum_size.x = LARGEUR_DROITE
	texte.modulate.a = 0.75
	return texte


func _mettre(id: String) -> void:
	var premier: bool = _talents.rang(id) == 0
	var refus: String = _talents.refus(id)
	if _talents.mettre(id):
		_dire("")
		_noter_point("point mis", id)
		if premier and pose != null and _talents.talent(id).has("debloque"):
			pose.annoncer(_talents.talent(id)["debloque"])
		modifie.emit()
	else:
		var case := find_child("Talent_" + id, true, false)
		_dire(refus if case.sort_a_poser() == "" or pose == null
			else "%s. Pour le ranger : glisse-le dans ta barre, ou survole-le et appuie sur %s" % [refus, pose.touches()])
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
	var refus: String = _talents.refus_de_vider()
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
	_noter("%s : %s %d/%d, reste %d" % [quoi, _designer(id), _talents.rang(id),
		_talents.rang_max(_talents.talent(id)), _talents.points_restants()])


func _designer(id: String) -> String:
	return "%s (%s)" % [id, _talents.talent(id)["nom"]]


static func _compter_points(nombre: int, etat: String) -> String:
	var s := "s" if nombre > 1 else ""
	return "%d point%s %s" % [nombre, s, etat if etat == "mis" else etat + s]
