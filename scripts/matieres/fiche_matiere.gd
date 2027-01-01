extends RefCounted
## =============================================================================
## fiche_matiere.gd — Ce qui décide du programme d'une matière, écrit en quelques mots et relu
## =============================================================================
## La carte graphique dessine avec des programmes. Deux matières de Godot aux mêmes interrupteurs partagent le même,
## quelles que soient leurs couleurs et leurs images : la liste de ces interrupteurs suffit donc à le faire fabriquer
## d'avance, sans rien charger (prechauffage_matieres.gd). Une matière à nous, elle, se dit par son fichier .gdshader,
## ou par son texte quand elle est écrite en jeu.
##     {"m": {"transparency": 1}}                 une StandardMaterial3D, seulement ce qui change de la neuve
##     {"m": {...}, "orm": true}                  une ORMMaterial3D
##     {"s": "res://scripts/eau.gdshader"}        une matière à nous
##     {"c": "shader_type spatial; ..."}          pareil, sans fichier
##     {"d": "Sprite3D", "m": {"billboard": 1}}   ce que Godot dessine avec une matière à lui : Sprite3D, Label3D

## Des nombres entiers qui ne changent pas le programme (material.h, _compute_key) : réglages lus par lui en cours de route.
const SANS_EFFET := ["render_priority", "resource_local_to_scene", "heightmap_min_layers", "heightmap_max_layers",
	"particles_anim_h_frames", "particles_anim_v_frames", "particles_anim_loop", "metallic_texture_channel",
	"ao_texture_channel", "refraction_texture_channel", "msdf_pixel_range", "msdf_outline_size"]
const DE_DESSIN := ["shaded", "transparent", "double_sided", "no_depth_test", "billboard", "fixed_size", "alpha_cut",
	"alpha_antialiasing_mode", "texture_filter"]

static var _neuves := {}  # classe -> ses valeurs de départ


# Ce que vaut chaque interrupteur sur une matière (ou un dessin) neuve.
static func _neuve(classe: String) -> Dictionary:
	if not _neuves.has(classe):
		var neuve: Object = ClassDB.instantiate(classe)
		var valeurs := {}
		for p: Dictionary in neuve.get_property_list():
			if p["type"] in [TYPE_BOOL, TYPE_INT] and p["usage"] & PROPERTY_USAGE_STORAGE and not p["name"] in SANS_EFFET:
				valeurs[String(p["name"])] = int(neuve.get(p["name"]))
		if neuve is Node:
			neuve.free()
		_neuves[classe] = valeurs
	return _neuves[classe]


## La fiche de [param matiere], ou {} si elle ne se prépare pas (particules, ciel, rien).
static func de(matiere: Material) -> Dictionary:
	if matiere is ShaderMaterial:
		var shader: Shader = matiere.shader
		if shader == null or shader.get_mode() != Shader.MODE_SPATIAL or shader.code == "":
			return {}
		var chemin := shader.resource_path
		return {"s": chemin} if chemin.begins_with("res://") and not "::" in chemin else {"c": shader.code}
	if not matiere is BaseMaterial3D:
		return {}
	var fiche := {"m": {}}
	if matiere is ORMMaterial3D:
		fiche["orm"] = true
	var neuve := _neuve("ORMMaterial3D" if matiere is ORMMaterial3D else "StandardMaterial3D")
	for nom: String in neuve:
		var valeur := int(matiere.get(nom))
		if valeur != neuve[nom]:
			fiche["m"][nom] = valeur
	return fiche


## Pour un Sprite3D ou un Label3D : Godot leur fait une matière à lui, qu'on ne peut pas lire.
static func de_dessin(dessin: GeometryInstance3D) -> Dictionary:
	var sorte := "Label3D" if dessin is Label3D else "Sprite3D" if dessin is SpriteBase3D else ""
	if sorte == "":
		return {}
	var fiche := {"d": sorte, "m": {}}
	var neuf := _neuve(sorte)
	for nom: String in DE_DESSIN:
		if neuf.has(nom) and int(dessin.get(nom)) != neuf[nom]:  # un Label3D n'a pas tout d'un Sprite3D
			fiche["m"][nom] = int(dessin.get(nom))
	return fiche


## Deux fiches de même clé : le même programme.
static func cle(fiche: Dictionary) -> String:
	return JSON.stringify(fiche, "", true)


## La matière d'après sa fiche, sans image ; null si son fichier n'existe plus.
static func refaire(fiche: Dictionary) -> Material:
	if fiche.has("s") or fiche.has("c"):
		var matiere := ShaderMaterial.new()
		if fiche.has("c"):
			matiere.shader = Shader.new()
			matiere.shader.code = fiche["c"]
		elif ResourceLoader.exists(fiche["s"]):
			matiere.shader = load(fiche["s"])
		return matiere if matiere.shader != null else null
	var neuve: BaseMaterial3D = ORMMaterial3D.new() if fiche.get("orm", false) else StandardMaterial3D.new()
	for nom: String in fiche["m"]:
		neuve.set(nom, int(fiche["m"][nom]))
	return neuve


## Un petit carré à dessiner : en nombre, c'est-à-dire par un MultiMesh (il a son propre programme), ou seul.
static func carre(fiche: Dictionary, en_nombre: bool) -> GeometryInstance3D:
	if fiche.has("d"):
		var dessin: GeometryInstance3D
		if fiche["d"] == "Label3D":
			dessin = Label3D.new()
			dessin.text = "a"
		else:
			dessin = Sprite3D.new()
			dessin.texture = PlaceholderTexture2D.new()
		dessin.pixel_size = 0.002
		for nom: String in fiche["m"]:
			dessin.set(nom, int(fiche["m"][nom]))
		return dessin
	var matiere := refaire(fiche)
	if matiere == null:
		return null
	var forme := QuadMesh.new()
	forme.size = Vector2.ONE * 0.08
	var rendu: GeometryInstance3D
	if en_nombre:
		var nombre := MultiMesh.new()
		nombre.transform_format = MultiMesh.TRANSFORM_3D
		nombre.mesh = forme
		nombre.instance_count = 1
		nombre.set_instance_transform(0, Transform3D.IDENTITY)
		rendu = MultiMeshInstance3D.new()
		rendu.multimesh = nombre
	else:
		rendu = MeshInstance3D.new()
		rendu.mesh = forme
	rendu.material_override = matiere
	return rendu
