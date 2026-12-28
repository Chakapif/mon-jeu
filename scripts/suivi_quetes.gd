extends CanvasLayer
## =============================================================================
## suivi_quetes.gd — Les objectifs en cours, à gauche sous les barres de vie
## =============================================================================
## Système « suivi_quetes », créé par main.gd. Il ne fait que montrer. Ce qu'il y a
## à suivre vient de sources (ajouter_source) : aujourd'hui les quêtes, plus tard
## les primes. Une source a :
##   signal change
##   suivis() -> [{"id", "titre", "objectifs": [{"texte", "fait", "total"}],
##                 "suite": quoi faire quand tout est atteint, "" avant}]
## Il ne prend jamais la souris et passe sous les autres panneaux.

const MAXIMUM := 3               # suivis montrés à la fois
const PLACE := Vector2(16, 76)   # sous la barre de mana (hud.tscn)
const LARGEUR := 260.0
const TAILLE_TITRE := 15
const TAILLE_LIGNE := 14
const COULEUR_TITRE := Color("#ffe9a8")
const COULEUR_ATTEINT := Color("#7dff8a")
const COULEUR_ECLAT := Color("#ffd23f")
const DUREE_ECLAT := 0.6         # s

var panneau: PanelContainer
var _liste: VBoxContainer
var _sources: Array[Object] = []
var _comptes := {}  # "id/numéro d'objectif" -> dernier compte montré


func _init() -> void:
	name = "SuiviQuetes"
	layer = 0
	panneau = PanelContainer.new()
	panneau.position = PLACE
	panneau.custom_minimum_size.x = LARGEUR
	panneau.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panneau.add_theme_stylebox_override("panel", fond())
	add_child(panneau)
	_liste = VBoxContainer.new()
	_liste.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_liste.add_theme_constant_override("separation", 0)
	panneau.add_child(_liste)


func ajouter_source(source: Object) -> void:
	_sources.append(source)
	source.connect("change", _actualiser)
	_actualiser()


func _actualiser() -> void:
	for ancien in _liste.get_children():
		_liste.remove_child(ancien)
		ancien.queue_free()
	var suivis: Array = []
	for source in _sources:
		suivis.append_array(source.suivis())
	var comptes := {}
	for suivi: Dictionary in suivis.slice(0, MAXIMUM):
		_ligne(suivi["titre"], TAILLE_TITRE, COULEUR_TITRE)
		for i in suivi["objectifs"].size():
			var objectif: Dictionary = suivi["objectifs"][i]
			var cle := "%s/%d" % [suivi["id"], i]
			var atteint: bool = objectif["fait"] >= objectif["total"]
			var ligne := _ligne("%s %d/%d" % [objectif["texte"], objectif["fait"], objectif["total"]],
				TAILLE_LIGNE, COULEUR_ATTEINT if atteint else Color.WHITE)
			# Pas d'éclat pour une quête qui apparaît : seulement quand elle avance.
			if objectif["fait"] > _comptes.get(cle, objectif["fait"]):
				eclat(ligne)
			comptes[cle] = objectif["fait"]
		if suivi["suite"] != "":
			_ligne(suivi["suite"], TAILLE_LIGNE, COULEUR_ATTEINT)
	_comptes = comptes
	panneau.visible = not suivis.is_empty()
	panneau.reset_size()  # il rapetisse aussi


func _ligne(texte: String, taille: int, couleur: Color) -> Label:
	var ligne := etiquette(texte, taille, couleur)
	ligne.custom_minimum_size.x = LARGEUR - 12.0
	_liste.add_child(ligne)
	return ligne


# --- L'allure, partagée avec la liste à tester (panneau_essais.gd) ---------------

static func fond() -> StyleBoxFlat:
	var boite := StyleBoxFlat.new()
	boite.bg_color = Color(0.0, 0.0, 0.0, 0.4)
	boite.set_corner_radius_all(6)
	boite.set_content_margin_all(6)
	return boite


static func etiquette(texte: String, taille: int, couleur: Color) -> Label:
	var ligne := Label.new()
	ligne.text = texte
	ligne.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ligne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ligne.add_theme_font_size_override("font_size", taille)
	ligne.add_theme_color_override("font_color", couleur)
	ligne.add_theme_color_override("font_outline_color", Color.BLACK)
	ligne.add_theme_constant_override("outline_size", 5)
	return ligne


## La ligne grossit un instant, en doré, puis reprend sa taille et sa couleur.
static func eclat(ligne: Label) -> void:
	var couleur := ligne.get_theme_color("font_color")
	var effet := ligne.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	effet.tween_method(func(part: float) -> void:
		ligne.scale = Vector2.ONE * (1.0 + 0.18 * part)
		ligne.add_theme_color_override("font_color", couleur.lerp(COULEUR_ECLAT, part)),
		1.0, 0.0, DUREE_ECLAT)
