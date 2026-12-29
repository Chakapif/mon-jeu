extends Control
## La légende de la grande carte en parchemin : les marques elles-mêmes, puis leur nom.
## Elle remplace la ligne « Legende » de carte.tscn quand le style le demande.

const Marques := preload("res://scripts/marques_parchemin.gd")
const CarteParchemin := preload("res://scripts/carte_parchemin.gd")
const TAILLE_TEXTE := 15
const ECART := 16.0


func _init() -> void:
	visible = false  # jusqu'au premier style (NOTIFICATION_THEME_CHANGED)
	custom_minimum_size = Vector2(0.0, 26.0)


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_THEME_CHANGED:
		visible = CarteParchemin.voulue()
		queue_redraw()


func _draw() -> void:
	var m: Dictionary = CarteParchemin.reglages()["marques"]
	var milieu := size.y / 2.0
	# Le nom, la place de sa marque, et comment on la dessine.
	var lignes := [
		["Toi", 20.0, func(p: Vector2) -> void: Marques.pointe(self, p, Vector2.UP)],
		["Ennemi", 16.0, func(p: Vector2) -> void: Marques.dessin(self, p, Marques.CIRE_ROUGE, m["ennemi"])],
		["Ami", 16.0, func(p: Vector2) -> void: Marques.dessin(self, p, Marques.CIRE_VERTE, m["ami"])],
		["quête à prendre", 12.0, func(p: Vector2) -> void: Marques.signe(self, p + Vector2(0.0, 7.0), "!")],
		["à rendre", 14.0, func(p: Vector2) -> void: Marques.signe(self, p + Vector2(0.0, 7.0), "?")],
		["Départ", 18.0, func(p: Vector2) -> void: Marques.dessin(self, p, Marques.FANION, m["depart"] * 1.4)],
	]
	var police := get_theme_font("font", "Label")
	var largeurs := lignes.map(func(l: Array) -> float:
		return l[1] + 4.0 + police.get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, TAILLE_TEXTE).x)
	var x: float = (size.x - largeurs.reduce(func(a: float, b: float) -> float: return a + b) - ECART * (lignes.size() - 1)) / 2.0
	for i in lignes.size():
		lignes[i][2].call(Vector2(x + lignes[i][1] / 2.0, milieu))
		draw_string(police, Vector2(x + lignes[i][1] + 4.0, milieu + TAILLE_TEXTE * 0.35), lignes[i][0],
			HORIZONTAL_ALIGNMENT_LEFT, -1, TAILLE_TEXTE, get_theme_color("font_color", "Label"))
		x += largeurs[i] + ECART
