extends "res://outils/pilote_combats/commun.gd"
## =============================================================================
## 04_le_phare.gd — Quête 4, « Le phare » : le gardien, pour le pilote de l'alpha
## =============================================================================
## Le feu allumé, le gardien (squelette à la hache) se retourne et remonte : il arrive en haut,
## là où finit la rampe, derrière le héros (scripts/histoire_acte1b/phare.gd, _lever_le_gardien).
## Le héros reste sur la dalle du sommet : il ne marche pas vers lui (au bord, un pas de trop et
## c'est la chute de quinze mètres). Tourné vers lui (A, D), un clic droit pour l'engager, la
## touche 1, jusqu'à ce qu'il tombe. Les autres étapes : le pilote commun (la rampe, le feu).

var _phare: Node3D


func debut(p, etape: Dictionary) -> bool:
	if str(etape.get("id", "")) != "gardien":
		return false
	_phare = noeud_au_script(p, "histoire_acte1b/phare.gd")
	if _phare == null:
		p._noter("phare, gardien : pas de phare sur la carte, le pilote commun joue l'étape")
		return false
	# Il se retourne quand l'étape commence (phare.gd, deux fois par seconde) : 10 s au plus.
	var depuis: float = p._temps
	while not vivant(_phare.get("gardien")) and p._temps - depuis < 10.0:
		await attendre(p, 0.25)
	if not vivant(_phare.get("gardien")):
		p._noter("phare, gardien : pas levé en %d s, le pilote commun joue l'étape" % roundi(p._temps - depuis))
		return false
	var la: Vector3 = _phare.to_local(p._joueur.global_position)
	rester = la.y > float(_phare.hauteur) - 1.5
	viser(p, _phare.gardien, "le gardien du phare, levé ; héros à %.1f m de haut (sommet à %.1f)" % [la.y, float(_phare.hauteur)])
	return true


func image(p, _etape: Dictionary) -> bool:
	return frapper(p)


func fin(p, _etape: Dictionary) -> void:
	var haut := _phare.to_local(p._joueur.global_position).y if is_instance_valid(_phare) and heros_vivant(p) else -1.0
	p._noter("phare, gardien : %s ; héros à %.1f m de haut" % [chiffres(p), haut])
