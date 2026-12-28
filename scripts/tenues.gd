extends RefCounted
## =============================================================================
## tenues.gd — Trouver sa tenue : cuirasse, cape d'elfe ou robe (#239)
## =============================================================================
## Une tenue peut tomber partout, mais rarement au début. Au niveau
## « garantie_niveau », la première est sûre et prise au hasard : on ne choisit pas
## son premier style. Les deux autres se font ensuite attendre jusqu'au niveau
## « libre_niveau ». Chances dans bdd/data/styles.json (« trouver »).

const Butin := preload("res://scripts/butin.gd")


## Ce que lâche un ennemi, ou {} si ce n'est pas une tenue. [param experience] :
## ce que sa mort va rapporter, pour savoir si elle fait passer le palier.
static func d_un_ennemi(joueur: Node, rng: RandomNumberGenerator, experience: int) -> Dictionary:
	if not Styles.actif():
		return {}
	if _premiere_due(joueur, experience):
		return _butin(joueur, rng, Butin.RARETE_COMMUNE)
	return _au_hasard(joueur, rng, 1.0)


## Dans un coffre ou chez Maëlle ([param source] : "coffre" ou "maelle").
static func ailleurs(joueur: Node, rng: RandomNumberGenerator, source: String) -> Dictionary:
	if not Styles.actif():
		return {}
	return _au_hasard(joueur, rng, float(Styles.reglages()["trouver"][source]))


## La chance, sur 1, qu'un ennemi en lâche une en ce moment.
static func chance(joueur: Node) -> float:
	var trouver: Dictionary = Styles.reglages()["trouver"]
	if joueur.personnage.obtenir_niveau() >= int(trouver["libre_niveau"]):
		return float(trouver["apres"])
	return float(trouver["entre"] if joueur.tenue_trouvee else trouver["avant"])


# Pas de tenue encore, et le palier est atteint (ou va l'être par cette mort).
static func _premiere_due(joueur: Node, experience: int) -> bool:
	if joueur.tenue_trouvee:
		return false
	var personnage: Personnage = joueur.personnage
	var palier := int(Styles.reglages()["trouver"]["garantie_niveau"])
	return personnage.obtenir_niveau() >= palier or (personnage.obtenir_niveau() == palier - 1 \
		and personnage.obtenir_experience() + personnage.experience_rapportee(experience) >= personnage.obtenir_experience_requise())


static func _au_hasard(joueur: Node, rng: RandomNumberGenerator, facteur: float) -> Dictionary:
	if rng.randf() >= chance(joueur) * facteur:
		return {}
	return _butin(joueur, rng, Butin.tirer_rarete(rng))


# Une tenue d'un autre style que celui qu'on porte, et une arme simple qui va avec.
static func _butin(joueur: Node, rng: RandomNumberGenerator, rarete: String) -> Dictionary:
	var id := une_autre(joueur, rng)
	var arme: String = Styles.reglages()["arme_du_style"][Styles.style_de_la_tenue(id)]
	return {"id": id, "rarete": rarete, "quantite": 1, "avec": [arme]}


## Une tenue d'un style différent de celui du moment.
static func une_autre(joueur: Node, rng: RandomNumberGenerator) -> String:
	var portee := Styles.sans_rarete(joueur.personnage.equipement.obtenir("torse"))
	var choix: Array = Styles.reglages()["tenues"].keys().filter(func(id: String) -> bool: return id != portee)
	return choix[rng.randi_range(0, choix.size() - 1)]
