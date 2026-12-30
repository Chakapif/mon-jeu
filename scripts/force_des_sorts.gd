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

static var _table := {}


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func table() -> Dictionary:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _table


## Le pourcentage écrit pour ce sort, avec une arme qui tire ou non ; 0 : il n'en a pas.
static func pour_cent(id: String, tire: bool) -> float:
	var ligne: Dictionary = table().get(id, {})
	return float(ligne.get("distance" if tire else "contact", 0.0))


## [param fiche] (capacites.json) avec les dégâts de son pourcentage. [param base_automatique] :
## celle de l'arme en main (joueur.gd). Elle-même si le sort n'a pas de pourcentage.
## Un coup au rythme de l'arme (« part_arme », catalogue.gd) garde sa part : le même
## pourcentage d'une attaque plus faible et plus rapide, ou plus forte et plus lente.
static func appliquer(fiche: Dictionary, base_automatique: int, tire: bool) -> Dictionary:
	if fiche.is_empty() or not actif():
		return fiche
	var part := pour_cent(fiche["id"], tire)
	if part <= 0.0:
		return fiche
	var forte := fiche.duplicate()
	for champ in ["degats", "degats_explosion"]:
		if fiche.has(champ):
			forte[champ] = roundi(part * base_automatique * float(fiche.get("part_arme", 1.0)) / 100.0)
	return forte
