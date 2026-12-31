extends CanvasLayer
## =============================================================================
## bandeau_construction.gd — En bas de l'écran pendant qu'on construit
## =============================================================================
## Les pièces et leur coût, ce qu'on a en stock, et pourquoi on ne peut pas
## poser ici. Il ne fait que montrer : construction.gd décide. Il ne prend jamais la
## souris.

const NomsDeTouches := preload("res://scripts/noms_de_touches.gd")
const NOMS := {"sol": "Sol", "mur": "Mur", "porte": "Porte", "toit": "Toit", "lit": "Lit", "coffre": "Coffre",
	"armoire": "Armoire", "brasero": "Brasero", "lustre": "Lustre"}
const TOUCHES := "Clic gauche : poser   ·   Clic droit : reprendre   ·   {construire_tourner} : tourner   ·   {construire} : finir"
# La barre de sorts commence à -88 (hud.tscn). La barre d'objets, juste au-dessus, prend 38
# (hud.gd, _placer_barre_sorts).
const AU_DESSUS_DES_SORTS := -134.0
const COULEUR_CHOISIE := Color("#ffd23f")
const COULEUR_MANQUE := Color(1.0, 0.55, 0.5)

var _pieces := {}  # pièce -> Label
var _stock: Label
var _raison: Label


func _init(noms: Array) -> void:
	name = "BandeauConstruction"
	var panneau := PanelContainer.new()
	panneau.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panneau.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panneau.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panneau.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panneau.offset_top = AU_DESSUS_DES_SORTS
	panneau.offset_bottom = AU_DESSUS_DES_SORTS
	panneau.theme_type_variation = &"BandeauConstruction"
	add_child(panneau)
	var colonne := VBoxContainer.new()
	colonne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panneau.add_child(colonne)
	_raison = _ligne(colonne, 18, COULEUR_MANQUE)
	var rangee := HBoxContainer.new()
	rangee.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rangee.alignment = BoxContainer.ALIGNMENT_CENTER
	rangee.add_theme_constant_override("separation", 28)
	colonne.add_child(rangee)
	for nom: String in noms:
		_pieces[nom] = _ligne(rangee, 16, Color.WHITE)
	_stock = _ligne(colonne, 14, Color.WHITE)
	_ligne(colonne, 13, Color(1.0, 1.0, 1.0, 0.75)).text = NomsDeTouches.dans(TOUCHES, [])


func _ligne(parent: Control, taille: int, couleur: Color) -> Label:
	var ligne := Label.new()
	ligne.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ligne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ligne.add_theme_font_size_override("font_size", taille)
	ligne.modulate = couleur
	parent.add_child(ligne)
	return ligne


func montrer(choisie: String, couts: Dictionary, sac: Inventaire, posees: int, maximum: int) -> void:
	var stock := {}
	for i in _pieces.size():
		var nom: String = _pieces.keys()[i]
		var materiaux := []
		var assez := true
		for objet: String in couts[nom]:
			materiaux.append(texte_materiau(objet, int(couts[nom][objet])))
			assez = assez and sac.possede(objet, int(couts[nom][objet]))
			stock[objet] = sac.compter(objet)
		_pieces[nom].text = "%d  %s\n%s" % [i + 1, NOMS[nom], ", ".join(materiaux)]
		_pieces[nom].modulate = COULEUR_CHOISIE if nom == choisie else (Color.WHITE if assez else COULEUR_MANQUE)
	_stock.text = "Dans ton sac : %s   ·   Pièces posées : %d / %d" % [
		", ".join(stock.keys().map(func(o: String) -> String: return texte_materiau(o, stock[o]))),
		posees, maximum]


## La raison du rouge ; "" quand on peut poser.
func dire(raison: String) -> void:
	_raison.text = raison


## « 2 bûches », « 1 pierre ».
static func texte_materiau(objet: String, nombre: int) -> String:
	var nom: String = Catalogue.obtenir_objet(objet)["nom"].to_lower()
	return "%d %s%s" % [nombre, nom, "s" if nombre > 1 else ""]
