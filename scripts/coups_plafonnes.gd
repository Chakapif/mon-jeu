extends RefCounted
## =============================================================================
## coups_plafonnes.gd — Les attaques des dragons qui tuaient d'un coup ne tuent plus
## =============================================================================
## Système « coups_plafonnes », réservé à la carte d'essai. Le souffle, la charge et les
## météorites de Cethiel (boss.gd), le piqué, le mur de feu et les flammes du dragon volant
## (dragon_attaques.gd) prennent une part de la vie du héros au lieu de toute sa vie :
## « majeure » ou « mineure », les mêmes parts que contre le boss final (commun.json).
## Quelle attaque coûte quoi : bdd/data/coups_plafonnes.json.

const SYSTEME := "coups_plafonnes"
const CHEMIN := "res://scripts/bdd/data/coups_plafonnes.json"

static var _lus := {}


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func reglages() -> Dictionary:
	if _lus.is_empty():
		_lus = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _lus


## Part de sa vie que le héros perd, quels que soient le niveau et l'armure.
static func part(attaque: String) -> float:
	var prix: String = reglages()["attaques"].get(attaque, "majeure")
	return float(ReglagesBossFinal.lire("commun")["punitions"][prix]["part_vie"])


## Le coup tombe sur [param joueur]. [param imparable] : le bouclier n'y peut rien. Vrai
## s'il a perdu de la vie.
static func frapper(joueur: Node, attaque: String, nom: String, imparable := false) -> bool:
	var combat: Node = joueur.get_node("CombatJoueur")
	var avant: int = combat.stats.pv_courants
	if not imparable:
		combat.recevoir_part_de_vie(part(attaque), nom)
	elif not combat.intouchable:
		combat.derniere_attaque = nom
		combat.stats.blesser(roundi(combat.stats.pv_max * part(attaque)))
	return combat.stats.pv_courants < avant


## Un feu qui dure : il coûte en y entrant, puis toutes les « repete_s » à qui y reste.
## [param passages] : la mémoire de l'appelant, attaque -> {"vu", "paye"} ; [param heure] :
## son horloge, en secondes.
static func nouveau_passage(passages: Dictionary, attaque: String, heure: float) -> bool:
	var passage: Dictionary = passages.get(attaque, {"vu": -1000.0, "paye": -1000.0})
	var entre: bool = heure - passage["vu"] > float(reglages()["passage_s"])
	passage["vu"] = heure
	passages[attaque] = passage
	if not entre and heure - passage["paye"] < float(reglages()["repete_s"]):
		return false
	passage["paye"] = heure
	return true
