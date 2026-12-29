extends "res://scripts/panneau_metier.gd"
## Ce que le geste du prospecteur (geste_veine.gd) a besoin de dire : le vrai dessin est
## sur la roche. Ici, une consigne, trois losanges, et la barre du levier.

const LEVIER := Rect2(85.0, 8.0, 300.0, 12.0)
const FROID := Color("#8fb6c4")
const VIF := Color("#fff3d0")


func _init(quel: RefCounted) -> void:
	geste = quel
	essais = quel.coups()
	taille = Vector2(470.0, 46.0)
	consigne = "Clic droit sur la lueur, dans la roche"


func _process(delta: float) -> void:
	super(delta)
	if geste.en_levier or geste.notes.size() == geste.coups() - 1 and not geste.en_pause():
		_ligne.text = "Lâche : récolte sûre. Garde le clic : le filon éclate, écarte-toi !"


func _dessiner(sur: Control) -> void:
	if not geste.en_levier:
		return
	sur.draw_rect(LEVIER.grow(2.0), Color("#0c0a09"))
	var plein := LEVIER
	plein.size.x *= geste.tension
	sur.draw_rect(plein, FROID.lerp(VIF, geste.tension))
	sur.draw_rect(LEVIER.grow(2.0), Color("#7a6a48"), false, 1.2)
