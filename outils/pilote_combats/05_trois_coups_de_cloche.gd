extends "res://outils/pilote_combats/commun.gd"
## =============================================================================
## 05_trois_coups_de_cloche.gd — Quête 5 : la sœur d'Isaure, pour le pilote de l'alpha
## =============================================================================
## La trappe arrachée, la sœur d'Isaure sort la dernière de la cale (scripts/histoire_acte1b/cale.gd).
## L'étape « soeur » est un choix : l'abattre à bord, ou descendre et la laisser au navire. Le
## pilote prend la première option, comme partout : il l'abat. Il la vise (A, D), l'engage d'un
## clic droit, tire (1), et marche à portée s'il le faut, sur le pont. Ce qu'il lit : la cale et sa
## sœur. Les autres morts du pont qui le frappent, le pilote s'en défend de lui-même.

const QUETE := "05_trois_coups_de_cloche"


func sait(cle: String) -> bool:
	return cle == QUETE + "/soeur"


func jouer(p, der, cle: String) -> String:
	var cale := noeud_au_script(p, "histoire_acte1b/cale.gd")
	if cale == null:
		return "cale : pas de cale sur la carte"
	var debut: float = p._temps
	while not vivant(cale.get("soeur")) and der.cle_de_l_etape() == cle and p._temps - debut < 15.0:
		await p._attendre(0.5)
	var soeur: Variant = cale.get("soeur")
	if not vivant(soeur):
		return "sœur d'Isaure : pas debout en %d s (étape %s)" % [roundi(p._temps - debut), der.cle_de_l_etape()]
	var navire = cale.navire() if cale.has_method("navire") else null
	var a_bord: bool = navire != null and navire.get("pont") != null and navire.pont.porte(p._joueur)
	p._noter("cale, sœur d'Isaure : debout à %.1f m, héros %s, vie %d / %d ; il l'abat" % [p._distance(soeur),
		"à bord" if a_bord else "PAS à bord", vie(p), vie_max(p)])
	var tombee := await abattre(p, der, cle, soeur, 240.0)
	var dit := "sœur d'Isaure %s ; %s" % ["abattue" if tombee else "PAS abattue", chiffres(p, soeur, debut)]
	p._noter("cale, sœur d'Isaure : " + dit)
	return dit
