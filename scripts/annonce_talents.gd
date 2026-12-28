extends PanelContainer
## =============================================================================
## annonce_talents.gd — « Ces sorts s'apprennent maintenant dans l'arbre »
## =============================================================================
## Une partie d'avant l'arbre de talents perd les sorts qui s'y apprennent : sans
## un mot, le joueur les croirait disparus. Ce message les nomme, et dit quoi faire.
## Il revient à chaque ouverture de la carte, DUREE secondes, tant qu'ils ne sont
## pas repris et qu'il reste des points (Talents.perdus) ; puis plus jamais.
## Créé par hud.gd, au-dessus de la barre de sorts. Il ne prend jamais la souris.

const DUREE := 30.0
const MARGE_BAS := 180.0  # au-dessus de « Clic droit : parler » (dialogue.tscn)
const TAILLE_TEXTE := 18

var texte := Label.new()
var _talents: RefCounted  # talents.gd
var _fenetre: Control     # l'arbre ouvert dit déjà tout
var _reste := DUREE
var _note := false


func _init(talents: RefCounted, fenetre: Control) -> void:
	_talents = talents
	_fenetre = fenetre
	name = "AnnonceTalents"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fond := StyleBoxFlat.new()
	fond.bg_color = Color(0.08, 0.08, 0.1, 0.9)
	fond.border_color = Color("#e8c987")
	fond.set_border_width_all(1)
	fond.set_corner_radius_all(6)
	fond.set_content_margin_all(12)
	add_theme_stylebox_override("panel", fond)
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
	get_node("/root/Joueur").inventaire.change.connect(rafraichir)
	rafraichir()


# Le temps ne compte pas sous l'écran « Chargement… », ni en pause.
func _process(delta: float) -> void:
	if visible and get_tree().get_first_node_in_group("prechauffage") == null:
		_reste -= delta
		if _reste <= 0.0:
			visible = false


func rafraichir() -> void:
	var perdus: Array = _talents.talents_perdus()
	visible = not perdus.is_empty() and _reste > 0.0 and not _fenetre.visible
	if not visible:
		return
	texte.text = "\n".join(_lignes(perdus))
	# Il rétrécit avec le texte, en restant posé au même endroit.
	offset_left = 0.0
	offset_right = 0.0
	offset_top = -MARGE_BAS
	offset_bottom = -MARGE_BAS
	if not _note:
		_note = true
		get_node("/root/Debug").noter("talents", "sorts à reprendre dans l'arbre : %s, %d à placer" % [
			", ".join(perdus.map(func(t: Dictionary) -> String: return t["debloque"])), _talents.points_restants()])


func _lignes(perdus: Array) -> Array:
	var noms := perdus.map(func(t: Dictionary) -> String: return t["nom"])
	var points: int = _talents.points_restants()
	var liste: String = noms[0] if noms.size() == 1 else ", ".join(noms.slice(0, -1)) + " et " + noms[-1]
	var lignes := [
		"%s s'appren%s maintenant dans l'arbre de talents." % [liste, "d" if noms.size() == 1 else "nent"],
		"Touche N : %d point%s à placer." % [points, "s" if points > 1 else ""]]
	for t: Dictionary in perdus:
		if _talents.est_eveillee(t["branche"]):
			continue
		var tenue: String = _talents.nom_de_la_tenue(t["branche"])
		lignes.append("%s : porte d'abord « %s », puis mets un point." % [t["nom"], tenue])
		if _attend_une_place(_talents.branche(t["branche"])["tenue"]):
			lignes.append("Ton sac est plein : « %s » attend une place. Libère une case, puis rouvre la partie." % tenue)
	return lignes


# Donnée au départ (butin_joueur.gd), mais pas encore reçue.
func _attend_une_place(tenue: String) -> bool:
	var joueur := get_node("/root/Joueur")
	return not (joueur.cadeaux != null and joueur.cadeaux.has(tenue)) \
		and not joueur.inventaire.vers_dictionnaire().keys().any(
			func(cle: String) -> bool: return cle.get_slice(":", 0) == tenue)
