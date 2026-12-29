extends RefCounted
## =============================================================================
## gardiens_realistes.gd — Quel corps porte chaque gardien des îles
## =============================================================================
## Système « gardiens_realistes », la seule carte d'essai. Éteint, ou sans entrée
## pour ce gardien, tout est comme avant. Données : data/gardiens_realistes.json.

const CHEMIN := "res://scripts/bdd/data/gardiens_realistes.json"

static var _lus := {}


static func _donnees() -> Dictionary:
	if not Catalogue.systeme_actif("gardiens_realistes"):
		return {}
	if _lus.is_empty():
		_lus = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _lus


## Son entrée dans les données, {} s'il garde son ancien corps.
static func entree(id: String) -> Dictionary:
	return _donnees().get(id, {})


## Gardien -> part de la vie que retire son coup sur cette carte. {} : celle de
## gardiens_iles.json.
static func parts_des_coups() -> Dictionary:
	return _donnees().get("degats_part", {})


## Part de la vie qu'un coup ne dépasse jamais, armure comptée. INF : pas de plafond.
static func coup_max() -> float:
	return _donnees().get("coup_max_part", INF)


## Sa fiche (pnjs.json), avec le nom, le modèle et les gestes de son nouveau corps.
static func fiche(id: String) -> Dictionary:
	var commune := Catalogue.obtenir_pnj(id)
	var neuve: Dictionary = entree(id).get("fiche", {})
	if commune.is_empty() or neuve.is_empty():
		return commune
	var fiche_entiere := commune.merged(neuve, true)
	fiche_entiere["animations"] = (commune["animations"] as Dictionary).merged(neuve["animations"], true)
	return fiche_entiere


## Ses réglages de combat (gardiens_iles.json) : seules sa taille et la durée de sa
## chute changent.
static func reglage(id: String, commun: Dictionary) -> Dictionary:
	return commun.merged(entree(id).get("corps", {}), true)
