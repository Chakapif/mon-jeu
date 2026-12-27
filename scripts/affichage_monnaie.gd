extends HBoxContainer
## =============================================================================
## affichage_monnaie.gd — Un montant en pièces d'or, d'argent et de cuivre
## =============================================================================
## Pour la bourse du sac comme pour les prix du marchand :
##     var monnaie = preload("res://scripts/affichage_monnaie.gd").new()
##     monnaie.afficher(12345)  # 1 or, 23 argent, 45 cuivre
## Les trois pièces sont toujours montrées, même à zéro. Le découpage est
## Butin.monnaie() (butin.gd).

const Butin := preload("res://scripts/butin.gd")
const TAILLE_PIECE := Vector2(18, 18)
const TEINTES := {
	"or": Color(1.0, 0.8, 0.2),
	"argent": Color(0.8, 0.84, 0.9),
	"cuivre": Color(0.85, 0.5, 0.3),
}

var _nombres := {}  # "or"/"argent"/"cuivre" -> Label


func _init() -> void:
	add_theme_constant_override("separation", 4)
	var chemin := str(Catalogue.obtenir_objet(Butin.MONNAIE).get("icone", ""))
	for sorte in TEINTES:
		var piece := TextureRect.new()
		piece.texture = load(chemin) as Texture2D if ResourceLoader.exists(chemin) else null
		piece.custom_minimum_size = TAILLE_PIECE
		piece.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		piece.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		piece.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		piece.self_modulate = TEINTES[sorte]
		piece.tooltip_text = sorte.capitalize()
		add_child(piece)
		var nombre := Label.new()
		nombre.name = sorte
		nombre.custom_minimum_size.x = 28
		add_child(nombre)
		_nombres[sorte] = nombre
	afficher(0)


func afficher(montant: int) -> void:
	var parts := Butin.monnaie(montant)
	for sorte in _nombres:
		_nombres[sorte].text = str(parts[sorte])
