extends PanelContainer
## =============================================================================
## annonce_talents.gd — « 23 points de talents à placer, touche N »
## =============================================================================
## Une partie d'avant l'arbre de talents perd les sorts qui s'y apprennent : sans
## un mot, le joueur les croirait disparus. Une seule ligne ; les détails sont dans la
## fenêtre, sur le sort à reprendre (case_talent.gd).
## L'arbre a changé depuis sa dernière partie : une fois, l'annonce dit aussi pourquoi ses
## points sont à replacer, même s'il n'y a perdu aucun sort (Talents.changement_a_dire()).
## Son premier point (Talents.premier_point_a_mettre()) s'annonce aussi, jusqu'à ce qu'il le place.
## Il revient à chaque ouverture de la carte, DUREE secondes, tant qu'ils ne sont
## pas repris et qu'il reste des points (Talents.perdus) ; puis plus jamais.
## Créé par hud.gd, au-dessus de la barre de sorts. Il ne prend jamais la souris.

const NomsDeTouches := preload("res://scripts/noms_de_touches.gd")
const DUREE := 30.0
const MARGE_BAS := 180.0  # au-dessus de « Clic droit : parler » (dialogue.tscn)
const TAILLE_TEXTE := 18

var texte := Label.new()
var _talents: RefCounted  # talents.gd
var _fenetre: Control     # l'arbre ouvert dit déjà tout
var _reste := DUREE
var _note := ""  # le dernier texte écrit au journal
var _montre := false


func _init(talents: RefCounted, fenetre: Control) -> void:
	_talents = talents
	_fenetre = fenetre
	name = "AnnonceTalents"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme_type_variation = &"Annonce"
	texte.name = "Texte"
	texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texte.add_theme_font_size_override("font_size", TAILLE_TEXTE)
	add_child(texte)
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_top = -MARGE_BAS
	offset_bottom = -MARGE_BAS


func _ready() -> void:
	_talents.change.connect(rafraichir)
	_fenetre.visibility_changed.connect(rafraichir)
	rafraichir()


# Le temps ne compte pas sous l'écran « Chargement… », ni en pause.
func _process(delta: float) -> void:
	if visible and get_tree().get_first_node_in_group("prechauffage") == null:
		_reste -= delta
		if _reste <= 0.0:
			visible = false
			_talents.changement_dit()


func rafraichir() -> void:
	# Sans point à placer, rien à reprendre aujourd'hui : il ne l'annonce pas.
	var perdus: Array = _talents.talents_perdus() if _talents.points_restants() > 0 else []
	var change: bool = _talents.changement_a_dire()
	if change and _montre and _fenetre.visible:
		_talents.changement_dit()  # il l'a lu, et il ouvre l'arbre
	var remise: bool = _talents.barre_remise
	var premier: bool = _talents.premier_point_a_mettre()
	visible = (change or remise or premier or not perdus.is_empty()) and _reste > 0.0 and not _fenetre.visible
	if not visible:
		return
	_montre = true
	var points: int = _talents.points_restants()
	texte.text = "%d point%s à placer, touche %s" % [points, "s de talents" if points > 1 else " de talent",
		NomsDeTouches.des_actions(["talents"])]
	if premier and not change and perdus.is_empty():
		texte.text = ("Ton premier point de talent" if points == 1 else "%d points de talents" % points) \
			+ " : touche %s, apprends un sort" % NomsDeTouches.des_actions(["talents"])
	if remise:
		texte.text = "Ta barre de sorts est remise en place." + ("\n" + texte.text if points > 0 else "")
	if change:
		var touche: String = NomsDeTouches.des_actions(["talents"])
		texte.text = "L'arbre de talents a changé : un point tous les %d niveaux, et chaque sort en coûte un, parade et esquive comprises.\n%s" % [
			int(Catalogue.arbre_talents()["niveaux_par_point"]),
			"%d point%s rendu%s, à placer : touche %s" % [points, "s" if points > 1 else "", "s" if points > 1 else "", touche] if points > 0
			else "Ton premier point vient au niveau %d" % _talents.niveau_du_prochain_point()]
		if not _talents.places_gardees().is_empty():
			texte.text += ". Tes sorts d'avant attendent, grisés dans la barre."
	# Il rétrécit avec le texte, en restant posé au même endroit.
	offset_left = 0.0
	offset_right = 0.0
	offset_top = -MARGE_BAS
	offset_bottom = -MARGE_BAS
	if _note != texte.text and premier and not change and perdus.is_empty():
		_note = texte.text
		get_node("/root/Debug").noter("talents", "annoncé : « %s »" % texte.text)
	elif _note == "":
		_note = texte.text
		get_node("/root/Debug").noter("talents", "%ssorts à reprendre dans l'arbre : %s, %d à placer" % ["annoncé, l'arbre a changé ; " if change else "",
			", ".join(perdus.map(func(t: Dictionary) -> String: return t["debloque"])), points])
