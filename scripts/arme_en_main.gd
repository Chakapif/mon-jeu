extends RefCounted
## =============================================================================
## arme_en_main.gd — Une arme se tient pareil dans toutes les mains
## =============================================================================
## Les fiches des armes (data/objets.json) disent comment les tenir :
## "rotation_degres" redresse le modèle, "tenue" donne la pose. Pour le
## héros (butin_joueur.gd) et le bûcheron (bucheron.gd).

## Le modèle de [param objet] (une fiche du catalogue), redressé pour la main.
static func modele(objet: Dictionary) -> Node3D:
	var piece := (load(str(objet["modele"])) as PackedScene).instantiate() as Node3D
	redresser(piece, objet)
	return piece


static func redresser(piece: Node3D, objet: Dictionary) -> void:
	var angles: Array = objet.get("rotation_degres", [])
	if angles.size() == 3:
		piece.rotation_degrees = Vector3(angles[0], angles[1], angles[2])


## La "tenue" de [param objet], {} pour la tenue ordinaire.
static func tenue(objet: Dictionary) -> Dictionary:
	return {} if eteinte(objet) else objet.get("tenue", {})


## Vrai pour une arme à distance là où son système est éteint.
static func eteinte(objet: Dictionary) -> bool:
	return objet.get("combat", "") == "distance" and not Catalogue.systeme_actif("armes_a_distance")
