extends "res://outils/films/combat_esprit.gd"
## Le Ver géant, l'esprit de la terre, à l'arc : au sol, sur son dos, puis dans son ventre.

const Joue := preload("res://scripts/boss_final/terre/pilote_ver.gd")


func _init() -> void:
	element = "terre"
	titre = "Le Ver géant"


func creer_pilote() -> RefCounted:
	return Joue.new(joueur, arene)


func commenter() -> void:
	var phase: Node3D = arene.phase
	match arene.rang:
		0:
			match phase.etape:
				phase.Etape.GRONDE:
					une_fois("Il gronde", "Le sol tremble, il se déplace. Des racines attrapent qui reste sur place.", "Cours.")
				phase.Etape.ECOUTE:
					une_fois("Il écoute", "Sa tête sort. Il est aveugle et chasse au bruit.", "Ne bouge plus. Tes sorts, il ne les entend pas.")
				phase.Etape.TRAQUE:
					une_fois("Il te traque", "Le rond rouge te suit, se fige, et il jaillit.", "Attire-le contre une colonne, puis écarte-toi.")
				phase.Etape.ASSOMME:
					une_fois("Assommé", "La colonne l'a sonné. Des racines le protègent.", "Fais le tour de lui et brûle-les.")
		1:
			une_fois("Sur son dos", "Les anneaux derrière toi s'enfoncent dans le sable.", "Cours vers la tête, et saute les épines.")
			if phase.a_la_tete:
				une_fois("La tête", "Quelques secondes pour lui faire assez mal.", "Frappe le plus fort possible.")
		2:
			une_fois("Dans son ventre", "L'acide monte derrière toi, des pierres dévalent.", "Grimpe sans t'arrêter.")
			if phase.au_coeur:
				une_fois("Le cœur", "Il se défend. Le détruire tue le Ver.", "Frappe-le.")
