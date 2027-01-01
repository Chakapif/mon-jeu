extends "res://scripts/histoire_acte1b/geste_tenu.gd"
## geste_de_piege.gd — Le geste de deux secondes qui arme un piège du labyrinthe (piege.gd)
## Celui de l'histoire (geste_tenu.gd : clic droit à côté, un coup reçu ou un pas de trop
## l'interrompt), avec deux choses en plus : l'écran dit pourquoi il s'est interrompu, et
## une fois fait, un clic de plus dit où en est le piège au lieu de ne rien dire.

const Refus := preload("res://scripts/refus.gd")

var piege: Node3D


func finir() -> void:
	super()
	add_to_group(ToucheFouiller.GROUPE)  # il répond encore : « ce piège est armé », « il a déjà servi »


func raison_du_refus() -> String:
	return piege.raison_du_refus() if fini else super()


func _lacher(pourquoi: String) -> void:
	super(pourquoi)
	Refus.dire(self, piege.nom(), piege.texte("frappe" if pourquoi == "frappé" else "trop_loin"))
