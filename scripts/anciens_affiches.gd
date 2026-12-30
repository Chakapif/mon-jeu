extends RefCounted
## =============================================================================
## anciens_affiches.gd — Pour les tests : ce qui vient des anciens packs, à l'écran
## =============================================================================
## Regarde les nœuds d'une carte ouverte, pas les données : d'où viennent la maille, la matière
## et l'image de tout ce qui se voit. Sert à test_plus_de_cartoon.gd et à
## outils/plus_de_cartoon/tour.gd.

const DOSSIERS := ["res://assets/kaykit/", "res://assets/quaternius/", "res://assets/interface/rpg/",
	"res://assets/icones/objets/", "res://banque/quaternius/", "res://banque/polypizza/"]
## Les sorts et les talents gardent leurs dessins (game-icons.net), choisis pour eux ; certains
## sont rangés avec ceux des objets. Partout ailleurs, un objet se montre en photo.
const DESSINS := "res://assets/icones/objets/"
const SORTS := ["/BarreSorts/", "/PanneauTalents/"]
const CADRES := ["panel", "normal", "hover", "background", "fill"]


## Un « .tres » rangé là est de nous : aucun pack n'en contient.
static func ancien(chemin: String) -> bool:
	return chemin.get_extension() != "tres" and DOSSIERS.any(func(d: String) -> bool: return chemin.begins_with(d))


## Un nœud que rien ne dessine ne compte pas : « calques » à zéro (le chevalier qui prête ses
## mouvements au héros) ou caché, lui ou un parent.
static func visible(noeud: Node) -> bool:
	if noeud is VisualInstance3D:
		return noeud.is_visible_in_tree() and noeud.layers != 0
	return noeud is CanvasItem and noeud.is_visible_in_tree()


## Chemin de l'ancien fichier -> le premier nœud qui l'affiche, sous [param depart] compris.
static func chercher(depart: Node) -> Dictionary:
	var trouves := {}
	for noeud: Node in depart.find_children("*", "", true, false) + [depart]:
		if not visible(noeud):
			continue
		for chemin: String in _fichiers(noeud):
			if ancien(chemin) and not trouves.has(chemin) and not _dessin_de_sort(chemin, str(noeud.get_path())):
				trouves[chemin] = str(noeud.get_path())
	return trouves


static func _dessin_de_sort(chemin: String, ou: String) -> bool:
	return chemin.begins_with(DESSINS) and SORTS.any(func(barre: String) -> bool: return barre in ou)


static func _fichiers(noeud: Node) -> Dictionary:
	var ressources: Array = []
	if noeud is GeometryInstance3D:
		ressources.append(noeud.material_override)
		var maille: Mesh = null
		if noeud is MeshInstance3D:
			maille = noeud.mesh
			for i in noeud.get_surface_override_material_count():
				ressources.append(noeud.get_surface_override_material(i))
		elif noeud is MultiMeshInstance3D and noeud.multimesh != null:
			maille = noeud.multimesh.mesh
		if maille != null:
			ressources.append(maille)
			for i in maille.get_surface_count():
				ressources.append(maille.surface_get_material(i))
	if noeud is TextureRect or noeud is NinePatchRect or noeud is Sprite3D or noeud is Sprite2D:
		ressources.append(noeud.texture)
	elif noeud is Button:
		ressources.append(noeud.icon)
	if noeud is Control:
		for nom: String in CADRES:
			if noeud.has_theme_stylebox(nom):
				var cadre: StyleBox = noeud.get_theme_stylebox(nom)
				if cadre is StyleBoxTexture:
					ressources.append(cadre.texture)
	var chemins := {}
	for r: Variant in ressources:
		if r is BaseMaterial3D and r.albedo_texture != null:
			chemins[r.albedo_texture.resource_path.get_slice("::", 0)] = true
		elif r is ShaderMaterial and r.shader != null:
			for reglage: Dictionary in r.shader.get_shader_uniform_list():
				var valeur: Variant = r.get_shader_parameter(reglage["name"])
				if valeur is Texture2D:
					chemins[valeur.resource_path.get_slice("::", 0)] = true
		if r is Resource:
			chemins[r.resource_path.get_slice("::", 0)] = true
	return chemins
