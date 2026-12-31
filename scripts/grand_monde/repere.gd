extends CanvasLayer
## =============================================================================
## repere.gd — Où est le héros sur le grand monde, et de quoi sentir sa vitesse
## =============================================================================
## Posé par grand_monde.gd. En petit, sous le nom de la carte (en haut à droite) : la position et
## la distance au bord.
## Une touche (data/grand_monde/grand_monde.json, « quadrillage ») allume et éteint une ligne au sol tous les
## 100 m ; une autre (« envol ») lance le vol plané depuis le sol, faute de tremplin. Tout va au
## journal : la position toutes les quelques secondes, le bord atteint, les deux touches.

var joueur: CharacterBody3D
var reglages: Dictionary
var quadrillage := false
var etiquette: Label

var _sol: ShaderMaterial
var _cote := 8192.0
var _touche_quadrillage := KEY_L
var _touche_envol := KEY_U
var _depuis_note := 0.0
var _au_bord := false


func _init(heros: CharacterBody3D, fiche: Dictionary, sol: ShaderMaterial) -> void:
	joueur = heros
	reglages = fiche
	_sol = sol
	_cote = fiche["cote_m"]
	_touche_quadrillage = OS.find_keycode_from_string(fiche["quadrillage"]["touche"])
	_touche_envol = OS.find_keycode_from_string(fiche["envol"]["touche"])
	layer = 5


func _ready() -> void:
	allumer_quadrillage(false, "départ")
	etiquette = Label.new()
	etiquette.name = "Position"
	etiquette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiquette.add_theme_font_size_override("font_size", 13)
	etiquette.add_theme_constant_override("outline_size", 3)
	etiquette.add_theme_color_override("font_outline_color", Color.BLACK)
	# Sous le nom de la carte (menu_pause.gd), à la place de la minicarte éteinte.
	var zone := get_tree().get_first_node_in_group("zone_minimap")
	var nom: Node = zone.get_node_or_null("NomCarte") if zone != null else null
	if nom != null:
		zone.add_child(etiquette)
		zone.move_child(etiquette, nom.get_index() + 1)
	else:
		etiquette.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
		etiquette.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		add_child(etiquette)
	_ecrire()


## « x 12 · z -340 · y 0,2 », en mètres.
static func texte_lieu(lieu: Vector3) -> String:
	return "x %.0f · z %.0f · y %.1f" % [lieu.x, lieu.z, lieu.y]


## Mètres jusqu'au bord le plus proche ; négatif au-delà.
static func distance_au_bord(lieu: Vector3, cote: float) -> float:
	return cote / 2.0 - maxf(absf(lieu.x), absf(lieu.z))


func allumer_quadrillage(oui: bool, pourquoi := "touche") -> void:
	quadrillage = oui
	_sol.set_shader_parameter("quadrillage", oui)
	get_node("/root/Debug").noter("carte", "quadrillage du grand monde %s (%s), en %s" % [
		"allumé" if oui else "éteint", pourquoi, texte_lieu(joueur.global_position)])


## Le vol plané depuis le sol. Faux s'il vole déjà, ou s'il est mort.
func s_envoler() -> bool:
	var vol: Node = joueur.get_node("VolPlane")
	if vol.actif() or not joueur.get_node("CombatJoueur").est_vivant():
		get_node("/root/Debug").noter("vol", "envol demandé sur le grand monde : refusé, %s" % (
			"il vole déjà" if vol.actif() else "il est mort"))
		return false
	vol.decoller({"hauteur_saut": float(reglages["envol"]["hauteur_m"])}, false, "grand monde, touche %s" % reglages["envol"]["touche"])
	return true


func _unhandled_input(evenement: InputEvent) -> void:
	var touche := evenement as InputEventKey
	if touche == null or not touche.pressed or touche.echo:
		return
	if touche.physical_keycode == _touche_quadrillage:
		allumer_quadrillage(not quadrillage)
		get_viewport().set_input_as_handled()
	elif touche.physical_keycode == _touche_envol:
		s_envoler()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_instance_valid(joueur):
		return
	_ecrire()
	var lieu := joueur.global_position
	var bord := distance_au_bord(lieu, _cote)
	var debug := get_node("/root/Debug")
	if not _au_bord and bord < float(reglages["bord"]["atteint_m"]):
		_au_bord = true
		debug.noter("carte", "bord du grand monde atteint en %s, à %.1f m du bord" % [texte_lieu(lieu), bord])
	elif _au_bord and bord > float(reglages["bord"]["quitte_m"]):
		_au_bord = false
		debug.noter("carte", "il quitte le bord du grand monde, en %s" % texte_lieu(lieu))
	_depuis_note += delta
	if _depuis_note >= float(reglages["journal"]["position_s"]):
		_depuis_note = 0.0
		debug.noter("carte", "grand monde, héros en %s, bord à %.0f m, %.1f m/s" % [
			texte_lieu(lieu), bord, Vector2(joueur.velocity.x, joueur.velocity.z).length()])


func _ecrire() -> void:
	etiquette.text = "%s\nbord à %.0f m\n%s : quadrillage · %s : s'envoler" % [texte_lieu(joueur.global_position),
		maxf(distance_au_bord(joueur.global_position, _cote), 0.0),
		reglages["quadrillage"]["touche"], reglages["envol"]["touche"]]
