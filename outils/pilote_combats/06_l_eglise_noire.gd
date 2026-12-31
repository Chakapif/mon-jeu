extends "res://outils/pilote_combats/commun.gd"
## =============================================================================
## 06_l_eglise_noire.gd — Quête 6 : la messe du prêtre, pour le pilote de l'alpha
## =============================================================================
## Sur le parvis, le prêtre (un nécromancien) dit la messe devant six morts à genoux
## (scripts/histoire_acte1b/messe.gd). Tant qu'ils prient, personne ne se vise : il marche
## vers le prêtre (W, A, D) jusqu'à la rompre (à 6 m). Puis il vise le prêtre d'abord, jusqu'à
## ce qu'il tombe : c'est ce qui finit l'étape « messe ». À l'étape « registre », les fidèles
## encore debout à moins de 25 m : un par un, le plus proche d'abord ; puis le pilote commun
## va lire le registre.

const AUTOUR_M := 25.0

var _messe: Node3D
var _rompue_dite := false


func debut(p, etape: Dictionary) -> bool:
	_messe = noeud_au_script(p, "histoire_acte1b/messe.gd")
	if _messe == null:
		return false
	match str(etape.get("id", "")):
		"messe":
			var depuis: float = p._temps
			while not vivant(_messe.get("pretre")) and p._temps - depuis < 20.0:
				await attendre(p, 0.25)
			if not vivant(_messe.get("pretre")):
				p._noter("messe : le prêtre n'est pas là en %d s, le pilote commun joue l'étape" % roundi(p._temps - depuis))
				return false
			viser(p, _messe.pretre, "le prêtre, %s, %d fidèles" % ["en prière" if _messe.get("en_messe") else "messe rompue",
				_messe.get("fideles").size()])
			return true
		"registre":
			# Les fidèles debout : un par un, avant d'aller lire. Puis le pilote commun (le registre).
			var depuis: float = p._temps
			var abattus := 0
			while heros_vivant(p) and p._temps - depuis < 300.0:
				var f := _fidele_proche(p)
				if f == null:
					break
				viser(p, f, "un fidèle encore debout, avant le registre")
				while frapper(p) and p._temps - depuis < 300.0:
					await p.physics_frame
				p._noter("messe, fidèle : %s" % chiffres(p))
				abattus += 0 if vivant(f) else 1
			lacher(p)
			p._noter("messe : %d fidèle(s) abattus avant le registre, en %d s ; le pilote commun va lire" % [abattus, roundi(p._temps - depuis)])
			return false
	return false


func image(p, _etape: Dictionary) -> bool:
	battement(p, "le combat de l'étape")
	if is_instance_valid(_messe) and _messe.get("en_messe") and vivant(cible):
		# Rien ne se vise pendant la messe : marcher à lui, jusqu'à 4 m.
		var vers: Vector3 = cible.global_position - p._joueur.global_position
		p._orienter(vers)
		tenir(p, KEY_W, Vector2(vers.x, vers.z).length() > 4.0)
		return true
	if not _rompue_dite and is_instance_valid(_messe):
		_rompue_dite = true
		p._noter("messe : rompue, héros à %.1f m du prêtre, %s" % [distance(p, cible) if vivant(cible) else -1.0, _vie_de(cible)])
	return frapper(p)


func fin(p, _etape: Dictionary) -> void:
	var debout := 0
	if is_instance_valid(_messe):
		for f: Variant in _messe.get("fideles"):
			debout += 1 if vivant(f) else 0
	p._noter("messe, prêtre : %s ; fidèles debout : %d" % [chiffres(p), debout])


func _fidele_proche(p) -> Node3D:
	var meilleur: Node3D = null
	for f: Variant in _messe.get("fideles"):
		if vivant(f) and distance(p, f) < AUTOUR_M and (meilleur == null or distance(p, f) < distance(p, meilleur)):
			meilleur = f
	return meilleur
