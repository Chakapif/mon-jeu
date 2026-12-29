extends "res://outils/films/combat_esprit.gd"
## Le Griffon, l'esprit de l'air, à l'arc.

const Joue := preload("res://scripts/boss_final/air/pilote_griffon.gd")


func _init() -> void:
	element = "air"
	titre = "Le Griffon"


func creer_pilote() -> RefCounted:
	return Joue.new(joueur, arene, arme)


func regler() -> void:
	arene.griffon.tirage.seed = 11


func commenter() -> void:
	var griffon: Node3D = arene.griffon
	match griffon.etat:
		griffon.Etat.FLECHE:
			une_fois("Le piqué", "Il monte tout droit, puis tombe sur ton ombre.", "Attire-le sur le Roc, et esquive quand le sol rougit.")
		griffon.Etat.PLANTE:
			une_fois("Le bec coincé", "Sur le Roc, il reste planté cinq secondes.", "Frappe !")
		griffon.Etat.AILES:
			une_fois("La rafale", "Il ouvre les ailes, puis le vent balaie tout.", "Cours aux Ruines, derrière un mur.")
		griffon.Etat.COUVE:
			une_fois("Le Nid", "Rien ne le blesse, et il finit par se soigner.", "Va l'y chercher et pare ses serres.")
		griffon.Etat.SERRES:
			une_fois("Les serres", "Il griffe au Nid, ou celui qui ne bouge plus.", "Jaune : lève ton bouclier.")
		griffon.Etat.VAINCU:
			une_fois("Vaincu", "Il s'incline, et l'autel s'allume.", "Touche l'autel.")
