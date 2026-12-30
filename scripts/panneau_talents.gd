extends Panel
## =============================================================================
## panneau_talents.gd — La fenêtre de l'arbre de talents
## =============================================================================
## Créée par hud.gd, qui l'ouvre et la ferme comme le sac ou le journal. Une
## colonne par branche de data/talents.json, une ligne par palier. De simples
## Control : les paliers remplacent les liens, il n'y a pas de graphe à dessiner
## (GraphEdit est un éditeur, trop pour une grille fixe).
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
const PORTEE_FERMETURE := 4.5  # m, comme la boutique

var _talents: RefCounted  # talents.gd
var _cases: Array = []
var _entetes := {}  # id de branche -> [nom, consigne]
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
	var colonnes := HBoxContainer.new()
	colonnes.add_theme_constant_override("separation", 12)
	colonnes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	contenu.add_child(colonnes)
	for branche: Dictionary in talents.branches():
		colonnes.add_child(_colonne(branche))
	_message.name = "Message"
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.add_theme_color_override("font_color", CaseTalent.OR)
	contenu.add_child(_message)
	talents.change.connect(rafraichir)
	visibility_changed.connect(func() -> void:
		_dire("")
		if visible:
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
	for case in _cases:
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
	for id: String in _entetes:
		var eveillee: bool = _talents.est_eveillee(id)
		_entetes[id][0].text = "%s — %d" % [_talents.branche(id)["nom"], _talents.points_mis(id)]
		_entetes[id][0].modulate.a = 1.0 if eveillee else CaseTalent.paleur(self)
		_entetes[id][1].text = _consigne(id, eveillee)
	for case in _cases:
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


# Une branche : son nom, ce qui la réveille, puis deux cases par palier.
func _colonne(branche: Dictionary) -> VBoxContainer:
	var colonne := VBoxContainer.new()
	colonne.name = "Branche_" + String(branche["id"])
	colonne.add_theme_constant_override("separation", ECART)
	var nom := Label.new()
	nom.add_theme_font_size_override("font_size", 16)
	var consigne := Label.new()
	consigne.add_theme_font_size_override("font_size", 12)
	_entetes[branche["id"]] = [nom, consigne]
	colonne.add_child(nom)
	colonne.add_child(consigne)
	var grille := GridContainer.new()
	grille.columns = 2
	grille.add_theme_constant_override("h_separation", 6)
	grille.add_theme_constant_override("v_separation", ECART)
	colonne.add_child(grille)
	var talents: Array = _talents.talents(branche["id"])
	talents.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["palier"] < b["palier"])
	for donnees: Dictionary in talents:
		var case := CaseTalent.new(_talents, donnees)
		case.point_demande.connect(_mettre)
		case.reprise_demandee.connect(_reprendre)
		grille.add_child(case)
		_cases.append(case)
	if not branche.has("tenue"):
		colonne.add_child(_sans_case())
		colonne.add_child(_mode_d_emploi())
	return colonne


# Un sort remplacé dans la barre reste appris : il se reprend ici.
func _sans_case() -> HFlowContainer:
	var titre := Label.new()
	titre.text = "Sans case :"
	titre.add_theme_font_size_override("font_size", 12)
	_libres.name = "SansCase"
	_libres.visible = false
	_libres.add_theme_constant_override("h_separation", 4)
	_libres.add_theme_constant_override("v_separation", 4)
	_libres.custom_minimum_size.x = CaseTalent.TAILLE.x * 2.0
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
	texte.custom_minimum_size.x = CaseTalent.TAILLE.x * 2.0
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
