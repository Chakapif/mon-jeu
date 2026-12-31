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
			_rompue_dite = false
			_pretre = null
			_fuit = false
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
		_pretre = cible
		p._noter("messe : rompue, héros à %.1f m du prêtre, %s" % [distance(p, cible) if vivant(cible) else -1.0, _vie_de(cible)])
	if not vivant(_pretre):
		lacher(p)
		return false
	return _a_distance(p)


# --- Après la messe : de loin ---------------------------------------------------------
# Les fidèles se lèvent tout autour (six, au bond et au gros coup) : au milieu d'eux, il meurt
# en dix secondes. Comme un joueur à l'arbalète : qui arrive à moins de FUIS_M, il lui tourne le
# dos et court (W : il va plus vite qu'eux, à reculons non) jusqu'à LOIN_M ; de là, il se
# retourne et tire, le prêtre s'il est à portée, sinon le plus proche.

const FUIS_M := 4.5
const LOIN_M := 9.0

var _pretre: Node3D = null
var _fuit := false


func _a_distance(p) -> bool:
	var pres: Node3D = ennemi_menacant(p, 30.0, true)
	var d := distance(p, pres) if pres != null else 999.0
	if d < FUIS_M or (_fuit and d < LOIN_M):
		if not _fuit:
			_fuit = true
			_compter("court, trop près")
		var ici: Vector3 = p._joueur.global_position
		var dos := Vector3.ZERO
		for e: Node in p.get_nodes_in_group(&"ennemis"):
			if vivant(e) and distance(p, e as Node3D) < LOIN_M:
				var ecart: Vector3 = ici - (e as Node3D).global_position
				ecart.y = 0.0
				dos += ecart.normalized() / maxf(ecart.length(), 0.5)
		if dos.length() < 0.01:
			dos = ici - pres.global_position
		dos.y = 0.0
		tenir(p, KEY_Q, false)
		tenir(p, KEY_E, false)
		var tourne: bool = p._orienter(dos)
		tenir(p, KEY_W, tourne or _angle_dos(p, dos) < 0.9)
		return true
	_fuit = false
	var vise: Node3D = _pretre if distance(p, _pretre) <= portee(p) + 2.0 or pres == null else pres
	if vise != cible:
		viser(p, vise, "après la messe, %s" % ("le prêtre" if vise == _pretre else "le plus proche"))
	frapper(p)
	return true


func _angle_dos(p, vers: Vector3) -> float:
	var cap: float = float(p._joueur.get("cap"))
	return absf(angle_difference(cap, atan2(vers.x, vers.z)))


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
