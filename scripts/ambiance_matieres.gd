extends RefCounted
## =============================================================================
## ambiance_matieres.gd — Sol texturé et couleurs du décor adoucies
## =============================================================================
## Appelé par ambiance.gd. Il règle les matières déjà chargées ; aucun fichier de
## modèle ne change. Ces matières sont partagées avec la carte de jeu : chaque
## valeur d'avant est notée, et rendre() les remet toutes.

const SOL := preload("res://scripts/ambiance_sol.gdshader")
const Monde := preload("res://scripts/monde/monde.gd")
## Ce qui porte des feuilles, des troncs et des rochers.
const VEGETATION := ["Decors", "DecorsForest", "ForestFar", "DecorsCollines"]

var _avant: Array = []  # [objet, propriété, valeur]
var _images := {}       # image d'origine -> image adoucie


func appliquer(carte: Node, reglages: Dictionary) -> void:
	if Monde.ouvert == "":  # un monde a ses propres matières (terrain_monde.gd)
		_texturer_le_sol(carte.get_node("Terrain/Sol/Mesh"), reglages["sol"])
		_assombrir_l_eau(carte.get_node("Terrain/Eau"), reglages["eau"])
	for nom: String in VEGETATION.filter(func(n: String) -> bool: return carte.has_node(n)):
		for matiere in _matieres(carte.get_node(nom)):
			_adoucir_l_image(matiere, reglages["vegetation"])
	var chateau := carte.get_node("Chateau")
	for matiere in _matieres(chateau) if not chateau.has_meta("matieres_finies") else []:
		if matiere.resource_name.begins_with("Stone"):
			_poser_la_pierre(matiere, reglages["pierre"])
		else:
			_changer(matiere, "albedo_color", _sobre(matiere.albedo_color, reglages["autres"]))


## Les îles fabriquent leur matière au chargement : elle est à elles seules.
func adoucir_les_iles(matiere: StandardMaterial3D, reglages: Dictionary) -> void:
	var pierre: Dictionary = reglages["iles"]
	_en_trois_faces(matiere, pierre)
	_changer(matiere, "albedo_color", _couleur(pierre["teinte"]))


## Remet tout comme avant.
func rendre() -> void:
	for i in range(_avant.size() - 1, -1, -1):
		_avant[i][0].set(_avant[i][1], _avant[i][2])
	_avant.clear()
	_images.clear()


func _changer(objet: Object, propriete: String, valeur) -> void:
	_avant.append([objet, propriete, objet.get(propriete)])
	objet.set(propriete, valeur)


static func _couleur(valeurs: Array) -> Color:
	return Color(valeurs[0], valeurs[1], valeurs[2])


# Une teinte multiplie la lumière d'une image : pas de correction d'écran.
static func _teinte(valeurs: Array) -> Vector3:
	return Vector3(valeurs[0], valeurs[1], valeurs[2])


static func _sobre(c: Color, r: Dictionary) -> Color:
	return Color.from_hsv(c.h, c.s * float(r["saturation"]), c.v * float(r["luminosite"]), c.a)


# Les matières affichées sous [param noeud], chacune une fois.
static func _matieres(noeud: Node) -> Array[BaseMaterial3D]:
	var trouvees: Array[BaseMaterial3D] = []
	var maillages: Array = noeud.find_children("*", "MeshInstance3D", true, false).map(
			func(m: MeshInstance3D) -> Mesh: return m.mesh)
	maillages.append_array(noeud.find_children("*", "MultiMeshInstance3D", true, false).map(
			func(m: MultiMeshInstance3D) -> Mesh: return m.multimesh.mesh))
	for maillage: Mesh in maillages:
		for surface in maillage.get_surface_count():
			var matiere := maillage.surface_get_material(surface) as BaseMaterial3D
			if matiere != null and not matiere in trouvees:
				trouvees.append(matiere)
	return trouvees


func _texturer_le_sol(maillage: MeshInstance3D, r: Dictionary) -> void:
	var matiere := ShaderMaterial.new()
	matiere.shader = SOL
	for nom: String in ["herbe", "terre", "roche"]:
		matiere.set_shader_parameter(nom, load(r[nom]["image"]))
		matiere.set_shader_parameter(nom + "_relief", load(r[nom]["relief"]))
		matiere.set_shader_parameter("teinte_" + nom, _teinte(r[nom]["teinte"]))
	matiere.set_shader_parameter("teinte_sable", _teinte(r["teinte_sable"]))
	matiere.set_shader_parameter("tailles",
			Vector3(r["herbe"]["taille_m"], r["terre"]["taille_m"], r["roche"]["taille_m"]))
	matiere.set_shader_parameter("relief", r["force_relief"])
	matiere.set_shader_parameter("nuances", r["nuances"])
	maillage.set_surface_override_material(0, matiere)


func _assombrir_l_eau(eau: MeshInstance3D, r: Dictionary) -> void:
	var matiere := eau.material_override.duplicate() as ShaderMaterial
	for nom: String in r:
		matiere.set_shader_parameter(nom, Color(r[nom][0], r[nom][1], r[nom][2], r[nom][3]))
	eau.material_override = matiere


# Tous les arbres partagent une image de couleurs : on en affiche une copie moins
# vive (Image.adjust_bcs, de Godot).
func _adoucir_l_image(matiere: BaseMaterial3D, r: Dictionary) -> void:
	var origine := matiere.albedo_texture
	if origine == null:
		_changer(matiere, "albedo_color", _sobre(matiere.albedo_color, r))
		return
	if not _images.has(origine):
		var image := origine.get_image()
		if image == null:
			return
		if image.is_compressed():
			image.decompress()
		image.clear_mipmaps()
		image.adjust_bcs(r["luminosite"], r["contraste"], r["saturation"])
		image.generate_mipmaps()
		_images[origine] = ImageTexture.create_from_image(image)
	_changer(matiere, "albedo_texture", _images[origine])


func _poser_la_pierre(matiere: BaseMaterial3D, r: Dictionary) -> void:
	_en_trois_faces(matiere, r)
	_changer(matiere, "albedo_color", _couleur(
			r["teinte_sombre"] if matiere.resource_name == "StoneDark" else r["teinte"]))
	_changer(matiere, "roughness", 0.95)


# Une image posée depuis le monde sur les trois faces, sans coordonnées dans le
# modèle : c'est le « triplanar » des matières de Godot.
func _en_trois_faces(matiere: BaseMaterial3D, r: Dictionary) -> void:
	_changer(matiere, "albedo_texture", load(r["image"]))
	_changer(matiere, "normal_enabled", true)
	_changer(matiere, "normal_texture", load(r["relief"]))
	_changer(matiere, "normal_scale", r["force_relief"])
	_changer(matiere, "uv1_triplanar", true)
	_changer(matiere, "uv1_world_triplanar", true)
	_changer(matiere, "uv1_scale", Vector3.ONE / float(r["taille_m"]))
