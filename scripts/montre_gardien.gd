extends "res://scripts/pnj.gd"
## =============================================================================
## montre_gardien.gd — Un gardien des îles, à regarder seulement (montrer.gd)
## =============================================================================
## Sa fiche, son modèle et sa taille sont lus où gardien_realiste.gd les lit.

const Realistes := preload("res://scripts/gardiens_realistes.gd")


func _lire_la_fiche() -> Dictionary:
	var sienne := Realistes.fiche(id_pnj)
	var corps: Dictionary = Realistes.entree(id_pnj).get("corps", {})
	return sienne.merged({"taille_m": corps["taille"]}, true) if corps.has("taille") else sienne


func _clips_en_plus() -> Array:
	return [donnees["animations"].get("tourne", "")].filter(func(clip: String) -> bool: return clip != "")


func _boucles_en_plus() -> Array:
	return _clips_en_plus()
