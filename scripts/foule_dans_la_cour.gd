extends Node
## =============================================================================
## foule_dans_la_cour.gd — « 12 squelettes dans la cour ! », à côté de la barre du château
## =============================================================================
## Posé par vagues_chateau.gd. Dit pourquoi la vie du château baisse, seulement tant que
## quelqu'un l'abîme. Un gardien compte ici pour un, même s'il fait plus de dégâts.
## Les mots : assauts.json, « mots » (« dedans », « dedans_un » et « noms », par famille).

const Assaut := preload("res://scripts/assaut.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const RYTHME_S := 0.25
const ROUGE := Color(1.0, 0.5, 0.4)

var texte := Label.new()

var _qui: Callable  # () -> les ennemis dans la cour
var _attente := 0.0


func _init(barre: BarreBoss, qui: Callable) -> void:
	name = "FouleDansLaCour"
	_qui = qui
	texte.add_theme_color_override("font_color", ROUGE)
	barre.a_cote_du_nom(texte)


func _process(delta: float) -> void:
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = RYTHME_S
	texte.text = phrase(_qui.call())


## Leur nom s'ils sont tous de la même famille, « ennemis » sinon.
static func phrase(ennemis: Array) -> String:
	if ennemis.is_empty():
		return ""
	var noms: Dictionary = Assaut.reglages()["mots"]["noms"]
	var famille: String = ennemis[0].donnees["famille"]
	if not noms.has(famille) or ennemis.any(func(e: Node) -> bool: return e.donnees["famille"] != famille):
		famille = "autres"
	if ennemis.size() == 1:
		return Assaut.mot("dedans_un") % noms[famille][0]
	return Assaut.mot("dedans") % [ennemis.size(), noms[famille][1]]
