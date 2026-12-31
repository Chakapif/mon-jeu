extends RefCounted
## =============================================================================
## murs_dans_la_partie.gd — Les morceaux d'un mur du château, relus d'une partie
## =============================================================================
## Sauvegarde.chateau garde, par pan, les coups de ses deux moitiés. Un pan dont la tour ou
## un bout de mur est abîmé en garde sept, de gauche à droite (mur_cassable.gd, etat()).
## sauvegarde.gd relit les pans à deux nombres ; ceci, ceux à sept.

const MORCEAUX := 7


## Ajoute à [param bons] les pans de [param murs] dont les sept nombres sont lisibles.
static func lire_les_morceaux(murs, bons: Dictionary) -> void:
	for nom in murs if murs is Dictionary else {}:
		var coups = murs[nom]
		if coups is Array and coups.size() == MORCEAUX and coups.all(_est_un_nombre_de_coups):
			bons[nom] = coups.map(func(n: float) -> int: return int(n))


static func _est_un_nombre_de_coups(valeur) -> bool:
	return valeur is float and valeur >= 0.0 and valeur < 1000.0
