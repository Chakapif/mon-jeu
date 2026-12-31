extends "res://outils/pilote_combats/commun.gd"
## =============================================================================
## 05_trois_coups_de_cloche.gd — Quête 5 : la sœur d'Isaure, pour le pilote de l'alpha
## =============================================================================
## La trappe arrachée, la sœur d'Isaure sort la dernière de la cale (scripts/histoire_acte1b/cale.gd).
## L'étape « soeur » est un choix : l'abattre à bord, ou descendre et la laisser au navire. Le
## pilote prend la première option, comme partout : il l'abat (A, D, W sur le pont jusqu'à
## portée, clic droit, 1). Les autres étapes : le pilote commun (monter à bord, la trappe).

var _cale: Node3D


func debut(p, etape: Dictionary) -> bool:
	if str(etape.get("id", "")) != "soeur":
		return false
	_cale = noeud_au_script(p, "histoire_acte1b/cale.gd")
	if _cale == null:
		p._noter("cale, sœur d'Isaure : pas de cale sur la carte, le pilote commun joue l'étape")
		return false
	var depuis: float = p._temps
	while not vivant(_cale.get("soeur")) and p._temps - depuis < 15.0:
		await attendre(p, 0.25)
	if not vivant(_cale.get("soeur")):
		p._noter("cale, sœur d'Isaure : pas debout en %d s, le pilote commun joue l'étape" % roundi(p._temps - depuis))
		return false
	var navire = _cale.navire() if _cale.has_method("navire") else null
	var a_bord: bool = navire != null and navire.get("pont") != null and navire.pont.porte(p._joueur)
	viser(p, _cale.soeur, "la sœur d'Isaure, sortie de la cale ; héros %s" % ("à bord" if a_bord else "PAS à bord"))
	return true


func image(p, _etape: Dictionary) -> bool:
	battement(p, "le combat de l'étape")
	return frapper(p)


func fin(p, _etape: Dictionary) -> void:
	p._noter("cale, sœur d'Isaure : %s" % chiffres(p))
