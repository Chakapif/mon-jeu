extends RefCounted
## =============================================================================
## force_des_sorts.gd — La force d'un sort, en % de l'attaque automatique du héros
## =============================================================================
## Système « sorts_en_pourcentage », réservé à la carte d'essai. Un seul tableau à régler :
## data/force_des_sorts.json. joueur.gd (capacite()) passe chaque fiche par appliquer() :
## elle en ressort avec la base de dégâts que donne son pourcentage. Le reste du jeu lit
## « degats » comme avant, sans savoir d'où il vient. L'attaque se lit à un seul endroit :
## Joueur.attaque_automatique().

const CHEMIN := "res://scripts/bdd/data/force_des_sorts.json"
const SYSTEME := "sorts_en_pourcentage"
## Les armes de la colonne « baton ».
const BATONS := ["baton", "baton_neant"]

static var _table := {}


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func table() -> Dictionary:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _table


## La colonne de l'arme tenue. [param tire] : elle tire (joueur.gd).
static func colonne(cle_arme: String, tire: bool) -> String:
	if tire:
		return "distance"
	return "baton" if cle_arme.get_slice(":", 0) in BATONS else "contact"


## La même, pour qui ne connaît que la clé de l'arme.
static func colonne_de(cle_arme: String) -> String:
	return colonne(cle_arme, Catalogue.capacite_selon_arme("coup_rapide", cle_arme).get("id", "") == "tir_rapide")


## Le coup automatique de cette colonne, au niveau 1 et sans arme.
static func attaque(ou: String) -> float:
	return float(table()["attaque"][ou])


## Combien de ces coups en valent un là où ils ne sont pas serrés (« combats_dynamiques »
## éteint) : ils partent moins souvent, donc plus forts.
static func coup_entier(ou: String) -> float:
	return 1.0 if Catalogue.systeme_actif("combats_dynamiques") else 1.0 / serre(ou)


## Part de l'intervalle de reglages.json entre deux coups automatiques.
static func serre(ou: String) -> float:
	return float(Catalogue.reglages_combats()["coup_simple"]["part_distance" if ou == "distance" else "part_epee"])


## Le pourcentage écrit pour ce sort, dans cette colonne ; 0 : il n'en a pas.
static func pour_cent(id: String, ou: String) -> float:
	var ligne: Dictionary = table().get(id, {})
	return float(ligne.get(ou, ligne.get("contact", 0.0) if ou == "baton" else 0.0))


## [param fiche] (capacites.json) telle que ce système la veut : les dégâts de son pourcentage
## de [param base], celle du coup automatique (joueur.gd), et ce que dit « fiche ». Elle-même
## si le sort n'a pas de pourcentage.
## Un coup au rythme de l'arme (« part_arme », catalogue.gd) garde sa part : le même
## pourcentage d'une attaque plus faible et plus rapide, ou plus forte et plus lente.
static func appliquer(fiche: Dictionary, base: float, ou: String) -> Dictionary:
	if fiche.is_empty() or not actif():
		return fiche
	var part := pour_cent(fiche["id"], ou)
	if part <= 0.0:
		return fiche
	var forte := fiche.merged(table()[fiche["id"]].get("fiche", {}), true)
	for champ in ["degats", "degats_explosion"]:
		if fiche.has(champ):
			forte[champ] = roundi(part * base * float(fiche.get("part_arme", 1.0)) / 100.0)
	return forte
