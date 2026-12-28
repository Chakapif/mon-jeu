extends Panel
## =============================================================================
## panneau_talents.gd — La fenêtre de l'arbre de talents
## =============================================================================
## Créée par hud.gd, qui l'ouvre et la ferme comme le sac ou le journal. Une
## colonne par branche de data/talents.json, une ligne par palier. De simples
## Control : les paliers remplacent les liens, il n'y a pas de graphe à dessiner
## (GraphEdit est un éditeur, trop pour une grille fixe).

## Le joueur a mis ou repris un point.
signal modifie

const CaseTalent := preload("res://scripts/case_talent.gd")
const TAILLE := Vector2(1044, 472)
## Entre le cadre de la cible, en haut, et les barres du bas, qu'on voit toujours.
const HAUT := 96.0
## Place laissée à droite pour la minimap.
const MARGE_DROITE := 216.0
const ECART := 7

var _talents: RefCounted  # talents.gd
var _cases: Array = []
var _entetes := {}  # id de branche -> [nom, consigne]
var _points := Label.new()
var _message := Label.new()
var _tout_reprendre := Button.new()


func _init(talents: RefCounted) -> void:
	_talents = talents
	name = "PanneauTalents"
	visible = false
	mouse_force_pass_scroll_events = false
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
		rafraichir()
		if visible:
			_noter("fenêtre ouverte : %s, %d à placer" % [
				_compter_points(_talents.points_mis(), "mis"), _talents.points_restants()]))


func _ready() -> void:
	get_parent().resized.connect(_se_placer)
	_se_placer()


# Centrée, sauf quand la fenêtre du jeu est trop étroite : à gauche de la minimap.
func _se_placer() -> void:
	var largeur: float = get_parent().size.x
	position.x = maxf(minf((largeur - size.x) / 2.0, largeur - MARGE_DROITE - size.x), 0.0)


func rafraichir() -> void:
	if not visible:
		return
	var restants: int = _talents.points_restants()
	_points.text = "%d point%s à placer" % [restants, "s" if restants > 1 else ""]
	_points.add_theme_color_override("font_color", CaseTalent.LIBRE if restants > 0 else CaseTalent.FERME)
	_tout_reprendre.disabled = _talents.points_mis() == 0
	for id: String in _entetes:
		var eveillee: bool = _talents.est_eveillee(id)
		_entetes[id][0].text = "%s — %d" % [_talents.branche(id)["nom"], _talents.points_mis(id)]
		_entetes[id][0].modulate.a = 1.0 if eveillee else CaseTalent.PALE
		_entetes[id][1].text = _consigne(id, eveillee)
	for case in _cases:
		case.rafraichir()


func _consigne(id: String, eveillee: bool) -> String:
	if not _talents.branche(id).has("tenue"):
		return "Toujours active"
	return ("Active : tu portes %s" if eveillee else "Il faut porter : %s") \
		% _talents.nom_de_la_tenue(id)


func _haut() -> HBoxContainer:
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 24)
	var titre := Label.new()
	titre.text = "Talents"
	titre.add_theme_font_size_override("font_size", 20)
	ligne.add_child(titre)
	_points.name = "Points"
	_points.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ligne.add_child(_points)
	_tout_reprendre.name = "ToutReprendre"
	_tout_reprendre.text = "Tout reprendre"
	_tout_reprendre.focus_mode = Control.FOCUS_NONE
	_tout_reprendre.visible = Catalogue.arbre_talents().get("reprise", false)
	_tout_reprendre.pressed.connect(func() -> void:
		_noter("tout repris : " + _compter_points(_talents.points_mis(), "rendu"))
		_talents.vider()
		_dire("Tous les points sont rendus")
		modifie.emit())
	ligne.add_child(_tout_reprendre)
	return ligne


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
		colonne.add_child(_mode_d_emploi())
	return colonne


func _mode_d_emploi() -> Label:
	var paliers: PackedStringArray = []
	for palier in Catalogue.arbre_talents()["paliers"]:
		paliers.append(str(int(palier)))
	var texte := Label.new()
	texte.text = "Clic gauche : mettre un point.\nClic droit : le reprendre.\n" \
		+ "La tenue portée au torse choisit la branche. Les autres gardent leurs points.\n" \
		+ "Les rangées s'ouvrent à %s points dans la branche." % ", ".join(paliers)
	texte.add_theme_font_size_override("font_size", 12)
	texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texte.custom_minimum_size.x = CaseTalent.TAILLE.x * 2.0
	texte.modulate.a = 0.75
	return texte


func _mettre(id: String) -> void:
	var refus: String = _talents.refus(id)
	if _talents.mettre(id):
		_dire("")
		_noter_point("point mis", id)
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
