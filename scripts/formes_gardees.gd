extends RefCounted
## =============================================================================
## formes_gardees.gd — Recharger une carte sans relire ses modèles
## =============================================================================
## Une mort, un /lieu ou un choix de F1 recharge la carte. Godot jetait alors tous ses modèles et
## leurs images, pour les relire et les renvoyer à la carte graphique aussitôt : plusieurs secondes.
## Tenus ici pendant le rechargement, ils sont retrouvés tels quels (cache de ResourceLoader).
## Appelé par sauvegarde.gd. Avec le système « effets_prepares », donc sur la carte d'essai.

const SYSTEME := "effets_prepares"

static var _gardees: Array[Resource] = []


## Garde les formes de [param carte] ; une forme tient ses matières, et une matière ses images.
## Celles de la fois d'avant sont lâchées. Rien n'est gardé de ce qu'un script a fabriqué.
static func garder(carte: Node) -> void:
	var vues := {}
	if carte != null and Catalogue.systeme_actif(SYSTEME):
		for dessin: Node in carte.find_children("*", "GeometryInstance3D", true, false):
			var forme: Mesh = null
			if dessin is MeshInstance3D:
				forme = dessin.mesh
			elif dessin is MultiMeshInstance3D and dessin.multimesh != null:
				forme = dessin.multimesh.mesh
			if forme != null and forme.resource_path != "":
				vues[forme] = true
	_gardees.assign(vues.keys())


static func lacher() -> void:
	_gardees.clear()
