extends "res://outils/films/combat_esprit.gd"
## Le Phénix, l'esprit du feu, à l'arc, sur son lac de lave.

const Joue := preload("res://scripts/boss_final/feu/pilote_phenix.gd")


func _init() -> void:
	element = "feu"
	titre = "Le Phénix"


func creer_pilote() -> RefCounted:
	return Joue.new(joueur, arene)


func regler() -> void:
	arene.hasard.seed = 11


func commenter() -> void:
	match arene.etat:
		arene.Etat.VOL:
			une_fois("Le lac de lave", "Chaque pas durcit la lave un instant.", "Tourne autour de lui : une boucle fermée le piège.")
			if arene.vie == 1:
				une_fois("Deuxième vie", "Il nage sous la lave : on ne voit que sa lueur.", "Fais le tour de la lueur.")
			elif arene.vie == 2:
				une_fois("Troisième vie", "Trois oiseaux blancs, un seul est vrai.", "Cherche celui qui a un reflet.")
		arene.Etat.PIEGE:
			une_fois("Piégé", "Il est au sol, huit secondes.", "Frappe le plus fort possible.")
		arene.Etat.OEUF:
			une_fois("L'œuf", "S'il éclot, le Phénix renaît.", "Trois coups, vite.")
	for attaque in arene.attaques.en_cours:
		match attaque.sorte:
			"traversee":
				une_fois("La traversée", "Il file tout droit et laisse un mur de feu.", "Rouge : sors de la bande.")
			"plumes":
				une_fois("Les plumes", "Elles t'entourent, puis explosent.", "Rouge : sors du cercle.")
			"geyser":
				une_fois("Le geyser", "La lave bout sous toi, puis jaillit.", "Rouge : va plus loin.")
			"vague":
				une_fois("La vague", "Un mur de lave balaie le lac.", "Passe par le trou.")
			"aile":
				une_fois("Le coup d'aile", "Un anneau se resserre, puis il frappe.", "Jaune : lève ton bouclier.")
