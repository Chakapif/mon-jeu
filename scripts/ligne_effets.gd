extends Control
## =============================================================================
## ligne_effets.gd — Ce qui agit sur quelqu'un : une icône, son nom, les secondes qui restent
## =============================================================================
## Mode d'emploi, en cinq lignes :
##   const LigneEffets := preload("res://scripts/ligne_effets.gd")
##   LigneEffets.montrer(qui, "Étranglé", "etrangle", 4.0)  # qui : la BarreBoss d'un boss, un ennemi ou le héros
##   LigneEffets.montrer(qui, "Étranglé", "etrangle", 6.0)  # redit : le temps repart de 6 s
##   LigneEffets.retirer(qui, "Étranglé")                   # fini plus tôt ; sinon il part seul
##   Icône : un nom d'effets_visibles.json (« etourdi », « a_decouvert »…) ou un chemin res://….
##
## Système « effets_visibles » (carte d'essai et ses mondes, issue 1958). Un boss : sa barre fine
## du haut, qui a une fonction ligne_effets() (barre_boss.gd, « barres_en_haut ») ; la barre
## cachée, ses effets s'effacent. Un ennemi ordinaire ou le héros : effets_portes.gd, une case
## au-dessus de la barre plate de l'ennemi (« barres_plates »), une petite ligne sous les barres
## du héros. Le système éteint (carte de jeu, Jeanzantest) : rien ne se montre, rien ne
## s'écrit ; éteint en route (F1), ce qui était montré s'efface aussitôt. Tailles, couleurs et icônes :
## effets_visibles.json. Au journal : chaque effet montré, relancé, fini. Aucun calcul tant
## qu'aucun effet n'est là ; jamais la souris.

const SYSTEME := "effets_visibles"
const REGLAGES := "res://scripts/bdd/data/effets_visibles.json"
const EFFETS_PORTES := "res://scripts/effets_portes.gd"  # lu au premier besoin : il connaît ce script
## Redit avec moins que cela de plus qu'il ne restait : le même effet, sans ligne au journal.
const MEME_DUREE_S := 0.25
const ETEINT := "le système s'éteint"

static var _reglages := {}

## Le nom de qui porte ces effets, pour le journal.
var porteur := ""

var _genre := {}         # le bloc d'effets_visibles.json : « boss »…
var _rangee := HBoxContainer.new()
var _cases := {}         # nom -> {"reste", "montre", "case", "texte"}
var _avec_noms := true   # faux quand tout ne tient pas dans la largeur : les secondes seules


## Pose ou relance un effet sur [param qui] (voir l'en-tête). [param duree] en secondes ;
## zéro ou moins le retire.
static func montrer(qui: Object, nom: String, icone: String, duree: float) -> void:
	var ligne := _ligne_de(qui)
	if ligne != null:
		ligne.poser(nom, icone, duree)
		return
	var portes := _portes(qui)
	if portes != null:
		portes.poser(qui, nom, icone, duree)


## Retire un effet avant la fin de son temps. Sans effet s'il n'est pas là.
static func retirer(qui: Object, nom: String) -> void:
	var ligne := _ligne_de(qui)
	if ligne != null:
		ligne.oter(nom, "retiré")
		return
	var portes := _portes(qui, false)
	if portes != null:
		portes.oter(qui, nom, "retiré")


## Vrai là où les effets se montrent : le système « effets_visibles » (carte d'essai et ses mondes).
static func actif() -> bool:
	return Catalogue.a_un_systeme(SYSTEME) and Catalogue.systeme_actif(SYSTEME)


static func reglages() -> Dictionary:
	if _reglages.is_empty():
		var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
		_reglages = lu if lu is Dictionary else {}
	return _reglages


static func _ligne_de(qui: Object) -> Node:
	if not is_instance_valid(qui) or not qui.has_method("ligne_effets"):
		return null
	return qui.ligne_effets()


# Un ennemi ordinaire ou le héros : le nœud de sa carte (effets_portes.gd), ou null.
# [param creer] : faux pour retirer, rien n'est créé pour un effet qui n'a jamais été montré.
static func _portes(qui: Object, creer := true) -> Node:
	if not is_instance_valid(qui) or not (qui is Node3D) or qui.has_method("ligne_effets"):
		return null
	return load(EFFETS_PORTES).pour(qui, creer)


## [param genre] : le bloc d'effets_visibles.json qui donne les tailles (« boss », « heros »).
func _init(genre := "boss") -> void:
	name = "LigneEffets"
	_genre = reglages().get(genre, {})
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE  # le jeu en pause, le temps d'un effet ne passe pas
	visible = false
	_rangee.name = "Rangee"
	_rangee.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rangee.alignment = BoxContainer.ALIGNMENT_BEGIN if str(_genre.get("aligne", "")) == "gauche" else BoxContainer.ALIGNMENT_CENTER
	_rangee.add_theme_constant_override("separation", int(_genre.get("ecart_px", 10)))
	add_child(_rangee)
	_rangee.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_rangee.offset_top = float(_genre.get("marge_px", 2.0))
	resized.connect(_ajuster)


# Godot allume _process à l'entrée dans la scène : éteint tant qu'aucun effet n'est là.
func _ready() -> void:
	set_process(not _cases.is_empty())


func poser(nom: String, icone: String, duree: float) -> void:
	if duree <= 0.0:
		oter(nom, "retiré")
		return
	if _cases.has(nom):
		var connu: Dictionary = _cases[nom]
		if duree > float(connu["reste"]) + MEME_DUREE_S:
			_noter("%s repart pour %.1f s" % [nom, duree])
		connu["reste"] = duree
		_ecrire(connu, nom)
		return
	var texte := Label.new()
	texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texte.add_theme_font_size_override("font_size", int(_genre.get("texte_px", 12)))
	texte.add_theme_color_override("font_outline_color", Color.BLACK)
	texte.add_theme_constant_override("outline_size", 4)
	var case := HBoxContainer.new()
	case.name = "Effet%d" % (_rangee.get_child_count() + 1)
	case.mouse_filter = Control.MOUSE_FILTER_IGNORE
	case.add_theme_constant_override("separation", 3)
	var image := _image(icone, nom)
	if image != null:
		case.add_child(image)
	case.add_child(texte)
	_rangee.add_child(case)
	_cases[nom] = {"reste": duree, "montre": -1, "case": case, "texte": texte}
	_noter("%s, %.1f s" % [nom, duree])
	_ajuster()
	set_process(true)


func oter(nom: String, pourquoi: String) -> void:
	if not _cases.has(nom):
		return
	var case: Control = _cases[nom]["case"]
	_cases.erase(nom)
	_rangee.remove_child(case)
	case.queue_free()
	_noter("%s fini (%s)" % [nom, pourquoi])
	_ajuster()
	set_process(not _cases.is_empty())


## Tout s'efface d'un coup : la barre se cache, le combat finit.
func vider(pourquoi: String) -> void:
	for nom: String in _cases.keys():
		oter(nom, pourquoi)


## Les effets montrés, dans l'ordre : [{"nom", "reste"}]. Pour les essais et qui veut savoir.
func en_cours() -> Array:
	var liste: Array = []
	for nom: String in _cases:
		liste.append({"nom": nom, "reste": float(_cases[nom]["reste"])})
	return liste


# Ne tourne que tant qu'un effet est montré.
func _process(delta: float) -> void:
	if not actif():
		vider(ETEINT)
		return
	for nom: String in _cases.keys():
		var case: Dictionary = _cases[nom]
		case["reste"] = float(case["reste"]) - delta
		if float(case["reste"]) <= 0.0:
			oter(nom, "son temps est passé")
		elif ceili(float(case["reste"])) != int(case["montre"]):
			_ecrire(case, nom)


# Arrondi au-dessus : jamais « 0 s » tant que l'effet agit.
func _ecrire(case: Dictionary, nom: String) -> void:
	case["montre"] = ceili(float(case["reste"]))
	(case["texte"] as Label).text = ("%s %d s" % [nom, case["montre"]]) if _avec_noms else "%d s" % case["montre"]


# La place prise sous la barre, et les noms s'ils tiennent dans la largeur. Seulement quand un
# effet arrive ou part, ou que la barre change de largeur.
func _ajuster() -> void:
	visible = not _cases.is_empty()
	if visible:
		for avec: bool in [true, false]:
			_avec_noms = avec
			for nom: String in _cases:
				_ecrire(_cases[nom], nom)
			if size.x <= 0.0 or _rangee.get_combined_minimum_size().x <= size.x:
				break
	var hauteur := _rangee.get_combined_minimum_size().y + _rangee.offset_top if visible else 0.0
	if not is_equal_approx(custom_minimum_size.y, hauteur):
		custom_minimum_size.y = hauteur


# L'icône sur une pastille sombre : elle se lit aussi sur le ciel clair et sur la neige.
func _image(icone: String, nom: String) -> Control:
	var fiche: Dictionary = reglages().get("icones", {}).get(icone, {})
	var chemin := str(fiche.get("image", icone))
	if not ResourceLoader.exists(chemin):
		_noter("%s : pas d'icône « %s », le nom seul" % [nom, icone])
		return null
	var cote := float(_genre.get("icone_px", 16.0))
	var image := TextureRect.new()
	image.texture = load(chemin)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2(cote, cote)
	image.modulate = Color(str(fiche.get("couleur", "#ffffff")))
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var boite := StyleBoxFlat.new()
	boite.bg_color = Color(str(_genre.get("pastille", "#000000a6")))
	boite.set_corner_radius_all(3)
	boite.set_content_margin_all(1)
	var pastille := PanelContainer.new()
	pastille.add_theme_stylebox_override("panel", boite)
	pastille.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pastille.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pastille.add_child(image)
	return pastille


func _noter(message: String) -> void:
	if is_inside_tree():
		get_node("/root/Debug").noter("effet", "%s : %s" % [porteur if porteur != "" else "?", message])
