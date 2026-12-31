extends "res://outils/pilote_combats/commun.gd"
## =============================================================================
## 04_le_phare.gd — Quête 4, « Le phare » : le gardien, pour le pilote de l'alpha
## =============================================================================
## Le feu allumé, le gardien (squelette à la hache) se retourne et remonte : il arrive en haut,
## là où finit la rampe, derrière le héros (scripts/histoire_acte1b/phare.gd, _lever_le_gardien).
## Le héros reste sur la dalle du sommet, au milieu : il ne marche pas vers lui (au bord, un pas
## de trop et c'est la chute de quinze mètres). Il se tourne vers lui (A, D), l'engage d'un clic
## droit et tire, la touche 1, jusqu'à ce qu'il tombe. Ce qu'il lit : le phare et son gardien.

const QUETE := "04_le_phare"


func sait(cle: String) -> bool:
	return cle == QUETE + "/gardien"


func jouer(p, der, cle: String) -> String:
	var phare := noeud_au_script(p, "histoire_acte1b/phare.gd")
	if phare == null:
		return "phare : pas de phare sur la carte"
	var debut: float = p._temps
	# Il se retourne quand l'étape commence (phare.gd, deux fois par seconde) : on l'attend, 10 s au plus.
	while not vivant(phare.get("gardien")) and der.cle_de_l_etape() == cle and p._temps - debut < 10.0:
		await p._attendre(0.5)
	var gardien: Variant = phare.get("gardien")
	if not vivant(gardien):
		return "gardien : pas levé en %d s (étape %s)" % [roundi(p._temps - debut), der.cle_de_l_etape()]
	var la: Vector3 = phare.to_local(p._joueur.global_position)
	p._noter("phare, gardien : levé à %.1f m, héros à %.1f m de haut (dalle à %.1f), vie %d / %d ; il tire sans quitter la dalle" % [
		p._distance(gardien), la.y, float(phare.hauteur), vie(p), vie_max(p)])
	var tombe := await abattre(p, der, cle, gardien, 240.0)
	la = phare.to_local(p._joueur.global_position) if heros_vivant(p) else la
	var dit := "gardien %s ; %s ; héros à %.1f m de haut" % ["abattu" if tombe else "PAS abattu", chiffres(p, gardien, debut), la.y]
	p._noter("phare, gardien : " + dit)
	return dit
