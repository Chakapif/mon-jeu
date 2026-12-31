extends RefCounted
## pilote_alpha_tisseombre.gd — La façon « tisseombre » de la traversée (outils/pilote_alpha.gd, traversee=tisseombre).
## Le pilote la crée (new()), appelle preparer(pilote) après avoir vidé le sac, puis
## combattre(pilote, cible) à chaque combat. Tout le jeu de la façon est dans
## outils/facons_pilote/tisseombre.gd : l'arme sortie du sac (B, clic droit), les points placés dès
## qu'ils arrivent (N, clic sur la case), le combat aux vraies touches, puis, hors de danger,
## manger (B, clic droit sur une portion) ou attendre que la vie remonte.

const Facon := preload("res://outils/facons_pilote/tisseombre.gd")

var _f: RefCounted


func preparer(pilote) -> void:
	_f = Facon.new(pilote)
	await _f.au_depart()


func combattre(pilote, cible: Node3D) -> bool:
	if _f == null:
		_f = Facon.new(pilote)
	var tue: bool = await _f.combattre(cible, 90.0)
	if not pilote._fini_sur_mort and pilote._personnage().est_vivant() and pilote._ennemi_proche(15.0) == null:
		await _f.apres_combat()
	return tue
