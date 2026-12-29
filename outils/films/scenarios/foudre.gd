extends "res://outils/films/combat_esprit.gd"
## L'Élémentaire, l'esprit de la foudre, à l'épée.

const Joue := preload("res://scripts/boss_final/foudre/pilote_foudre.gd")
const PASSAGES := {
	"pont": ["Le pont", "La porte ouverte, son passage paraît.", "Traverse."],
	"obstacles": ["Les obstacles", "Des murs de foudre foncent sur toi.", "Rouge : dash. Jaune : bouclier. Au ras du sol : saute."],
	"memoire": ["La mémoire", "Un chemin s'allume, puis s'éteint. Les autres dalles sont creuses.", "Retiens-le et refais-le."],
	"mur": ["Le mur", "L'Élémentaire plonge sur toi. Lui seul casse le mur.", "Attends au pied du mur, pars au dernier moment."],
	"balayage": ["Les murs qui balaient", "Ils viennent vers toi, et leur trou glisse.", "Place-toi dans le trou."],
	"labyrinthe": ["Le labyrinthe", "Chaque porte ne laisse passer que sa charge.", "Change de charge aux petits pylônes."],
	"echiquier": ["L'échiquier", "Une dalle paraît, puis tombe 2,5 secondes après.", "Avance sans t'arrêter."],
}


func _init() -> void:
	element = "foudre"
	titre = "L'Élémentaire de foudre"
	arme = "epee"


func creer_pilote() -> RefCounted:
	return Joue.new(joueur, arene)


func relacher(joue: RefCounted) -> void:
	joue.lacher_tout()


func commenter() -> void:
	var phase: Node3D = arene.phase
	if phase == null:
		return
	match arene.rang:
		1:
			_les_pylones(phase)
		2:
			une_fois("Les quatre morceaux", "Les contraires te poursuivent, les semblables te fuient.", "Amène un bleu près d'un violet, puis dash.")
			if not phase.cordes.is_empty():
				une_fois("Les deux cordes", "Elles balaient le sol, l'une après l'autre.", "Saute chacune.")
			if arene.elementaire.touchable:
				une_fois("À terre", "Il ne bouge plus, quelques secondes.", "Frappe le plus fort possible.")
		3:
			if phase.assemblage != null:
				une_fois("Le sanctuaire", "Sept portes, assemblées au hasard à chaque combat.", "Trouve les quatre charges qui allument le sommet.")
	if not arene.ciel._annonces.is_empty():
		une_fois("L'éclair", "Un cercle rouge au sol, puis la foudre tombe.", "Sors du cercle, ou dash.")
	if not arene.attaques.boules().is_empty():
		une_fois("La boule de foudre", "Elle te suit et t'étourdit.", "Jaune : lève ton bouclier.")


func _les_pylones(phase: Node3D) -> void:
	if phase.passage != null:
		var nom: String = arene.chemin.etapes[phase.etape][1]
		if PASSAGES.has(nom) and (phase.porte.franchissable or nom == "memoire"):
			une_fois(PASSAGES[nom][0], PASSAGES[nom][1], PASSAGES[nom][2])
	elif phase.etape == 0:
		une_fois("La porte et les deux pylônes", "Boule bleue : positif. Anneau violet : négatif.", "Prends la charge que dit le symbole, pose-la devant la porte.")
	elif phase.etape == 1:
		une_fois("Deux entrées", "Mauvaises charges : la foudre tombe sur les entrées.", "Lis le symbole, puis pose les deux charges.")
