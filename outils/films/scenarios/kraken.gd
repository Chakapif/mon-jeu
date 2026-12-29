extends "res://outils/films/combat_esprit.gd"
## Le Kraken, l'esprit de l'eau, à l'arc.

const Joue := preload("res://scripts/boss_final/eau/pilote_kraken.gd")


func _init() -> void:
	element = "eau"
	titre = "Le Kraken"
	limite_s = 300.0


func creer_pilote() -> RefCounted:
	return Joue.new(joueur, arene)


func regler() -> void:
	arene.hasard.seed = 11


func commenter() -> void:
	if arene.etat == arene.Etat.CONDUITE:
		une_fois("Les courants", "Ils te portent. Trois oursins dans sa gueule l'arrêtent.", "Yeux allumés : pousse un oursin vers lui, au dash.")
		if arene.phase == 1:
			une_fois("L'encre", "Cinq secondes pour regarder, puis tout est noir.", "Retiens les courants. L'eau bleue éclaire.")
		elif arene.phase == 2:
			une_fois("Le tourbillon", "Tout glisse vers sa gueule.", "Va vite. Chaque oursin poussé te fait remonter.")
	elif arene.etat == arene.Etat.SILENCE:
		une_fois("Le silence", "Tout s'arrête onze secondes.", "Frappe-le.")
	for coup in arene.coups.en_cours:
		match coup.sorte:
			"balayage":
				une_fois("La tentacule", "Elle se dresse sur ta route, puis s'abat.", "Rouge : change de courant, ou dash.")
			"etreinte":
				une_fois("L'étreinte", "Un anneau se resserre et te suit.", "Jaune : lève ton bouclier quand il se ferme.")
			"crispation":
				une_fois("La crispation", "Même sonné, il frappe là où tu es.", "Rouge : un pas de côté.")
