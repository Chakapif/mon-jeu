extends RefCounted
## =============================================================================
## combats_dynamiques.gd — Des combats plus vifs : le système et ses exceptions
## =============================================================================
## Système « combats_dynamiques », carte d'essai seulement. Réglages :
## data/combats_dynamiques.json. Qui fait quoi :
##   touches_retenues.gd   une touche pressée trop tôt n'est pas perdue
##   combat_joueur.gd      le dash coupe toute attaque, les gestes se suivent
##   coup_automatique.gd   des coups simples plus serrés, aux mêmes dégâts par seconde
##   animation_chevalier.gd  un coup se fond dans le suivant
##   impact_dynamique.gd   arrêt sur image, secousse, réaction de l'ennemi
## Pendant un combat de boss, seuls restent la touche retenue et le fondu.

const SYSTEME := "combats_dynamiques"
## Les effets qui sont des esquives : leur geste garde sa durée, et les combats finaux
## les acceptent partout où ils demandent un dash.
const ESQUIVES := ["dash", "volte"]


static func actifs() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func reglages() -> Dictionary:
	return Catalogue.reglages_combats()


## Vrai pendant un combat de boss : ni arrêt sur image, ni secousse en plus. Ces
## combats se lisent au sol et ont leurs propres effets.
static func combat_de_boss(arbre: SceneTree) -> bool:
	for barre in arbre.get_nodes_in_group("barres_boss"):
		if barre.visible and barre.d_un_boss:
			return true
	# Les punitions n'existent que dans les arènes du combat final (punitions.gd).
	return arbre.get_node_count_in_group("punitions_boss_final") > 0 or arbre.get_nodes_in_group("boss_final").any(func(combat: Node) -> bool: return combat.en_cours())


## Vrai si les coups et les gestes du héros sont plus serrés, et si le dash les coupe. Pas
## contre un boss : la durée de ces combats est réglée sur l'ancien rythme. Un boss n'est à
## terre que quelques secondes : un coup rendu par le dash, ou parti un instant plus tard, et
## le dernier gros coup de l'ouverture n'y tient plus (Griffon : 166 s au lieu de 136).
static func rythme_vif(arbre: SceneTree) -> bool:
	return actifs() and not combat_de_boss(arbre)


## La part d'un coup simple plus serré que les autres (coup_automatique.gd).
static func part(degats: int, combien: float) -> int:
	return degats if combien == 1.0 else maxi(roundi(degats * combien), 1)


## [param capacite] avec un geste qui frappe plus tôt et retient moins longtemps. La Hâte
## (personnage.gd) l'a peut-être déjà pressée : « allure ».
static func presser(capacite: Dictionary, arbre: SceneTree) -> Dictionary:
	if not rythme_vif(arbre) or capacite.get("effet", "") in ESQUIVES \
			or capacite.get("geste_en_boucle", false):  # il tourne tant que son sort dure
		return capacite
	var fiche: Dictionary = reglages()["sorts"]
	var allure := float(capacite.get("allure", 1.0))
	var prevu := float(capacite.get("delai_impact", 0.0))
	var delai := minf(prevu, float(fiche["delai_impact_s"].get(capacite["id"], INF)) / allure)
	return capacite.merged({"delai_impact": delai,
		"duree_action": minf(float(capacite.get("duree_action", 0.0)), delai + float(fiche["recuperation_s"]) / allure),
		"cadence_geste": allure * (prevu / delai if delai > 0.0 else 1.0)}, true)


## Vrai si [param sort] frappe de près, avec l'arme que le héros tient.
static func en_melee(noeud: Node, sort: String) -> bool:
	if sort == "auto_attaque":
		return Catalogue.capacite_selon_arme("coup_rapide",
			noeud.get_node("/root/Joueur").personnage.equipement.obtenir("arme")).get("effet", "") == "frappe"
	return Catalogue.obtenir_capacite(sort).get("effet", "") == "frappe"
