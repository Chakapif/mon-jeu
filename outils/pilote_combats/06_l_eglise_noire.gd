extends "res://outils/pilote_combats/commun.gd"
## =============================================================================
## 06_l_eglise_noire.gd — Quête 6 : la messe du prêtre, pour le pilote de l'alpha
## =============================================================================
## Sur le parvis, le prêtre (un nécromancien) dit la messe devant six morts à genoux
## (scripts/histoire_acte1b/messe.gd). Tant qu'ils prient, personne ne se vise : il faut
## s'approcher (à 6 m) ou frapper pour rompre la messe. Puis le prêtre relève ses fidèles :
## le pilote le vise lui d'abord, jusqu'à ce qu'il tombe (c'est ce qui finit l'étape) ; les
## fidèles qui restent, le pilote s'en défend ensuite de lui-même.

const QUETE := "06_l_eglise_noire"


func sait(cle: String) -> bool:
	return cle == QUETE + "/messe"


func jouer(p, der, cle: String) -> String:
	var messe := noeud_au_script(p, "histoire_acte1b/messe.gd")
	if messe == null:
		return "messe : pas de messe sur la carte"
	var debut: float = p._temps
	while not vivant(messe.get("pretre")) and der.cle_de_l_etape() == cle and p._temps - debut < 20.0:
		await p._attendre(0.5)
	var pretre: Variant = messe.get("pretre")
	if not vivant(pretre):
		return "prêtre : pas là en %d s (étape %s)" % [roundi(p._temps - debut), der.cle_de_l_etape()]
	p._noter("messe : le prêtre à %.1f m, %s, %d fidèles ; vie %d / %d ; il va à lui" % [p._distance(pretre),
		"en prière" if messe.get("en_messe") else "rompue", messe.get("fideles").size(), vie(p), vie_max(p)])
	# Tant qu'ils prient, rien ne se vise : à pied vers le prêtre, jusqu'à ce qu'elle soit rompue.
	var marche: float = p._temps
	while messe.get("en_messe") and vivant(pretre) and heros_vivant(p) and p._temps - marche < 60.0:
		await p._aller_vers(pretre, 4.5, 2.0, true)
		if p._distance(pretre) <= 4.6:
			await p._attendre(0.5)
	p._noter("messe : %s à %.1f m du prêtre, après %d s" % ["rompue" if not messe.get("en_messe") else "TOUJOURS en prière",
		p._distance(pretre), roundi(p._temps - marche)])
	var tombe := await abattre(p, der, cle, pretre, 300.0)
	var debout := 0
	for f: Variant in messe.get("fideles"):
		debout += 1 if vivant(f) else 0
	var dit := "prêtre %s ; %s ; fidèles debout : %d" % ["abattu" if tombe else "PAS abattu", chiffres(p, pretre, debut), debout]
	p._noter("messe : " + dit)
	return dit
