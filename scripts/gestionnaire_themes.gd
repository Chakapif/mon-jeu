extends Node
## =========================================================================
## gestionnaire_themes.gd — Habillage de l'interface (scenes/themes.tscn)
## =========================================================================
## La table scripts/bdd/data/themes.json décrit chaque thème : identifiant,
## nom, ressource Theme et police facultative. En ajouter un = une entrée dans
## la table et une ressource .tres, sans code.
##
## Le Theme est posé sur la racine de chaque interface (un Control sans parent
## Control) : tout ce qu'elle contient en hérite, y compris ce qui est créé
## plus tard. Les autres scènes n'ont rien à déclarer.

signal theme_change(identifiant: String)

const CHEMIN_TABLE := "res://scripts/bdd/data/themes.json"
const SECTION := "interface"
const CLE := "theme"
const AffichageMonnaie := preload("res://scripts/affichage_monnaie.gd")
## Statique : les tests la redirigent avant de charger la scène.
static var chemin_reglages := "user://reglages.cfg"

var themes: Array = []
var index := 0

var _variantes := {}  # motif de nom de nœud -> variation de type
var _theme: Theme
var _racines: Array[Control] = []
var _icones: Array[TextureRect] = []
var _plaques: Array[Panel] = []


# _enter_tree et non _ready : le bouton, prêt avant son parent, lit la table.
func _enter_tree() -> void:
	if not themes.is_empty():
		return
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_TABLE))
	themes = table["themes"]
	_variantes = table.get("variantes", {})
	index = _index_de(_lire_choix())
	if index < 0:
		index = maxi(_index_de(table.get("par_defaut", "")), 0)
	_charger_theme()
	get_tree().node_added.connect(_sur_noeud)
	_parcourir.call_deferred(get_tree().root)


func theme_actuel() -> Dictionary:
	return themes[index]


## Passe au thème suivant (+1) ou précédent (-1), en boucle.
func changer(pas: int) -> void:
	choisir(posmod(index + pas, themes.size()))


func choisir(nouvel_index: int) -> void:
	index = nouvel_index
	_charger_theme()
	for racine in _racines.duplicate():
		if is_instance_valid(racine):
			racine.theme = _theme
		else:
			_racines.erase(racine)
	for icone in _icones.duplicate():
		if is_instance_valid(icone):
			_teinter(icone)
		else:
			_icones.erase(icone)
	for plaque in _plaques.duplicate():
		if is_instance_valid(plaque):
			_habiller_plaque(plaque)
		else:
			_plaques.erase(plaque)
	_enregistrer_choix()
	theme_change.emit(theme_actuel()["id"])


func _index_de(identifiant: String) -> int:
	for i in themes.size():
		if themes[i]["id"] == identifiant:
			return i
	return -1


func _charger_theme() -> void:
	var entree := theme_actuel()
	_theme = load(entree["theme"]) as Theme
	var police: String = entree.get("police", "")
	if police != "" and ResourceLoader.exists(police):
		_theme.default_font = load(police)


## --- Habillage ------------------------------------------------------------

func _parcourir(noeud: Node) -> void:
	_habiller(noeud)
	for enfant in noeud.get_children():
		_parcourir(enfant)


func _sur_noeud(noeud: Node) -> void:
	if noeud is Control:
		# Différé : les surcharges posées par la scène ou son script sont là.
		_habiller_plus_tard.call_deferred(noeud.get_instance_id())


func _habiller_plus_tard(identifiant: int) -> void:
	var noeud := instance_from_id(identifiant) as Node
	if noeud != null and noeud.is_inside_tree():
		_habiller(noeud)


func _habiller(noeud: Node) -> void:
	var controle := noeud as Control
	if controle == null:
		return
	var parent := controle.get_parent()
	var est_racine := not (parent is Control or parent is Window)
	if est_racine:
		if not _racines.has(controle):
			_racines.append(controle)
		controle.theme = _theme
	# Les cases du sac et la bourse ont des couleurs choisies pour un fond
	# foncé (rareté, or, argent) : le thème en glisse un derrière elles.
	if controle is TextureRect and controle.has_signal("utilise"):
		_poser_plaque(controle, 0.0)
	elif controle.get_script() == AffichageMonnaie:
		_poser_plaque(controle, 4.0)
	var image := controle as TextureRect
	if image != null and not parent is BaseButton and not image.has_signal("utilise") \
			and image.self_modulate == Color.WHITE and image.texture != null \
			and image.texture.resource_path.begins_with("res://assets/icones/"):
		if not _icones.has(image):
			_icones.append(image)
		_teinter(image)

	for motif in _variantes:
		if String(controle.name).match(motif):
			controle.theme_type_variation = _variantes[motif]
			# La scène porte ses propres styles : le thème doit reprendre la main.
			controle.remove_theme_stylebox_override("background")
			controle.remove_theme_stylebox_override("fill")
			return
	if controle is Button and controle.has_theme_color_override("font_color"):
		_contourer(controle)  # couleur de rareté du marchand
	if controle is Label:
		if est_racine or (parent is ProgressBar
				and not controle.has_theme_color_override("font_color")):
			controle.theme_type_variation = &"TexteSurMonde"
		elif not controle.has_theme_color_override("font_color") and (parent is BaseButton
				or parent is TextureRect or parent.get_script() == AffichageMonnaie):
			controle.theme_type_variation = &"TexteBouton"
		elif controle.has_theme_color_override("font_color"):
			_contourer(controle)  # légende de la carte


## Couleur choisie par une scène : un contour sombre la garde lisible partout.
func _contourer(controle: Control) -> void:
	if not controle.has_theme_constant_override("outline_size"):
		controle.add_theme_color_override("font_outline_color", Color.BLACK)
		controle.add_theme_constant_override("outline_size", 4)


## Fond foncé, celui des boutons, derrière un contrôle qui n'est pas un panneau.
## Enfant interne : get_child() et les conteneurs ne le voient pas.
func _poser_plaque(controle: Control, debord: float) -> void:
	if controle.has_meta("plaque"):
		return
	controle.set_meta("plaque", true)
	var plaque := Panel.new()
	plaque.show_behind_parent = true
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controle.add_child(plaque, false, Node.INTERNAL_MODE_FRONT)
	plaque.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	plaque.offset_left = -debord
	plaque.offset_right = debord
	_plaques.append(plaque)
	_habiller_plaque(plaque)


func _habiller_plaque(plaque: Panel) -> void:
	plaque.add_theme_stylebox_override("panel", _theme.get_stylebox("normal", "Button"))


## Les icônes sont blanches : sur un panneau, elles prennent la couleur du texte.
func _teinter(icone: TextureRect) -> void:
	icone.self_modulate = _theme.get_color("font_color", "Label")


## --- Réglages gardés d'une partie à l'autre --------------------------------

func _lire_choix() -> String:
	var fichier := ConfigFile.new()
	if fichier.load(chemin_reglages) != OK:
		return ""
	return String(fichier.get_value(SECTION, CLE, ""))


func _enregistrer_choix() -> void:
	# Relu avant d'écrire : les autres sections (les sons) restent intactes.
	var fichier := ConfigFile.new()
	var erreur := fichier.load(chemin_reglages)
	if erreur != OK and erreur != ERR_FILE_NOT_FOUND:
		push_warning("reglages.cfg illisible : choix du thème non enregistré")
		return
	fichier.set_value(SECTION, CLE, theme_actuel()["id"])
	fichier.save(chemin_reglages)
