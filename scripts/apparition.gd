extends RefCounted
## =============================================================================
## apparition.gd — Fait un ennemi de la table (pnjs.json) d'après son identifiant
## =============================================================================
##     var ennemi := Apparition.creer("elephant_guerre")
##     ennemi.position = lieu
##     carte.add_child(ennemi)
## La scène est celle de sa fiche (clé "scene"), sinon celle de tous les ennemis.
## Celui qui fait apparaître un ennemi n'a donc pas à connaître sa sorte.

const ORDINAIRE := "res://scenes/ennemi.tscn"


static func creer(id_pnj: String) -> CharacterBody3D:
	var scene: String = Catalogue.obtenir_pnj(id_pnj).get("scene", "")
	var ennemi: CharacterBody3D = (load(scene if scene != "" else ORDINAIRE) as PackedScene).instantiate()
	ennemi.id_pnj = id_pnj
	return ennemi
