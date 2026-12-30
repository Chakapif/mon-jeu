extends HBoxContainer
## =============================================================================
## affichage_monnaie.gd — Un montant en pièces d'or, d'argent et de cuivre
## =============================================================================
## Pour la bourse du sac comme pour les prix du marchand :
##     var monnaie = preload("res://scripts/affichage_monnaie.gd").new()
##     monnaie.afficher(12345)  # 1 or, 23 argent, 45 cuivre
## Les trois pièces sont toujours montrées, même à zéro. Le découpage est
## Butin.monnaie() (butin.gd).
## new(true) : la version serrée, à droite d'une ligne, sans les pièces à zéro.

const Butin := preload("res://scripts/butin.gd")
const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const TAILLE_PIECE := Vector2(18, 18)
const TAILLE_SERREE := 12
const TEINTES := {
	"or": Color(1.0, 0.8, 0.2),
	"argent": Color(0.8, 0.84, 0.9),
	"cuivre": Color(0.85, 0.5, 0.3),
}

var _nombres := {}  # "or"/"argent"/"cuivre" -> Label
var _pieces := {}  # "or"/"argent"/"cuivre" -> TextureRect
var _serre := false


func _init(serre := false) -> void:
	_serre = serre
	add_theme_constant_override("separation", 2 if serre else 4)
	if serre:
		alignment = BoxContainer.ALIGNMENT_END
	var chemin := str(Catalogue.obtenir_objet(Butin.MONNAIE).get("icone", ""))
	for sorte in TEINTES:
		var piece := TextureRect.new()
		var photo := ObjetsRealistes.image("piece_" + sorte, "")
		if photo != "":
			piece.texture = load(photo)
		elif ResourceLoader.exists(chemin):
			piece.texture = load(chemin)
		piece.custom_minimum_size = Vector2.ONE * TAILLE_SERREE if serre else TAILLE_PIECE
		piece.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		piece.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		piece.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if photo == "":
			piece.self_modulate = TEINTES[sorte]
		piece.tooltip_text = sorte.capitalize()
		add_child(piece)
		var nombre := Label.new()
		nombre.name = sorte
		if serre:  # c'est la ligne entière qui se clique
			piece.mouse_filter = Control.MOUSE_FILTER_IGNORE
			nombre.add_theme_font_size_override("font_size", TAILLE_SERREE)
		else:
			nombre.custom_minimum_size.x = 28
		add_child(nombre)
		_nombres[sorte] = nombre
		_pieces[sorte] = piece
	afficher(0)


func afficher(montant: int) -> void:
	var parts := Butin.monnaie(montant)
	for sorte in _nombres:
		_nombres[sorte].text = str(parts[sorte])
		var utile: bool = not _serre or parts[sorte] > 0 or montant <= 0 and sorte == "cuivre"
		_nombres[sorte].visible = utile
		_pieces[sorte].visible = utile
