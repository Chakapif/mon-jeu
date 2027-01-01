extends SceneTree
## =============================================================================
## test_images_integrees.gd — Aucun modèle ne garde ses images à l'intérieur
## =============================================================================
## Une image intégrée au modèle (« embedded_image_handling=3 ») porte un chemin. Lue dans un fil avec le
## rendu « compatibilité », elle peut arrêter le jeu entier pour toujours : le fil principal la détruit en
## tenant le verrou de la file du rendu et attend celui du cache ; le fil de lecture tient le cache et attend
## la file. Vu deux fois à l'ouverture d'une partie (01/01/2027). Défaut de Godot, pas réparé en 4.8 :
## https://github.com/godotengine/godot/issues/125988. À la place, les images vont à côté du modèle (=1).
## 1. aucun « .import » du dépôt ne le demande ; 2. aucun modèle des listes lues en tâche de fond, ni aucun
## maillage déjà fait (.res) du dépôt, n'en a.
##   godot --headless --path . -s res://scripts/test_images_integrees.gd

const LISTES := ["res://scripts/chargements/ouverture/", "res://scripts/chargements/lieux/"]
const INTERDIT := "gltf/embedded_image_handling=3"
const MODELES := ["glb", "gltf", "fbx", "blend", "obj"]
## Ceux-là n'ont pas de « .import » : on les ouvre, qu'ils soient dans une liste ou non.
const DEJA_FAITS := ["res", "mesh"]

var _echecs := 0
var _imports := 0
var _faits: Array[String] = []


func _initialize() -> void:
	print("\n-- Les réglages d'import --")
	var fautifs: Array[String] = []
	_fouiller("res://", fautifs)
	for chemin in fautifs:
		print("  images intégrées : ", chemin)
	_verifier(_imports > 100, "%d réglages de modèles lus" % _imports)
	_verifier(fautifs.is_empty(), "aucun modèle importé avec ses images à l'intérieur (%s)" % INTERDIT)

	print("\n-- Les modèles lus en tâche de fond --")
	var modeles := {}
	for chemin in _faits:
		modeles[chemin] = true
	for dossier: String in LISTES:
		for fichier in DirAccess.get_files_at(dossier):
			var lu = JSON.parse_string(FileAccess.get_file_as_string(dossier + fichier)) if fichier.ends_with(".json") else null
			if lu is Dictionary and lu.get("fichiers") is Array:
				for chemin in lu["fichiers"]:
					if String(chemin).get_extension().to_lower() in MODELES and ResourceLoader.exists(String(chemin)):
						modeles[String(chemin)] = true
	var integrees := 0
	for chemin: String in modeles:
		for image in _images_integrees(load(chemin)):
			integrees += 1
			print("  %s garde %s" % [chemin, image])
	_verifier(modeles.size() > 50, "%d modèles et maillages regardés" % modeles.size())
	_verifier(integrees == 0, "aucun ne porte une image intégrée")

	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _fouiller(dossier: String, fautifs: Array[String]) -> void:
	for fichier in DirAccess.get_files_at(dossier):
		if fichier.ends_with(".import") and fichier.trim_suffix(".import").get_extension().to_lower() in MODELES:
			_imports += 1
			if FileAccess.get_file_as_string(dossier.path_join(fichier)).contains(INTERDIT):
				fautifs.append(dossier.path_join(fichier))
		elif fichier.get_extension().to_lower() in DEJA_FAITS:
			_faits.append(dossier.path_join(fichier))
	for sous in DirAccess.get_directories_at(dossier):
		if not sous.begins_with("."):
			_fouiller(dossier.path_join(sous), fautifs)


# Les images que [param lue] porte en elle : celles des matières de ses maillages.
func _images_integrees(lue: Resource) -> Array[String]:
	var maillages: Array[Mesh] = []
	if lue is Mesh:
		maillages.append(lue)
	elif lue is PackedScene:
		var etat := (lue as PackedScene).get_state()
		for n in etat.get_node_count():
			for p in etat.get_node_property_count(n):
				var valeur = etat.get_node_property_value(n, p)
				if valeur is Mesh:
					maillages.append(valeur)
	var vues: Array[String] = []
	for maillage in maillages:
		for s in maillage.get_surface_count():
			var matiere := maillage.surface_get_material(s)
			if matiere == null:
				continue
			for propriete in matiere.get_property_list():
				var texture = matiere.get(propriete["name"]) if propriete["type"] == TYPE_OBJECT else null
				if texture is ImageTexture and (texture as ImageTexture).resource_path.contains("::") \
						and not vues.has((texture as ImageTexture).resource_path):
					vues.append((texture as ImageTexture).resource_path)
	return vues
