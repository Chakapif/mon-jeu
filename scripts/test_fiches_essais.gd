extends SceneTree
## =============================================================================
## test_fiches_essais.gd — Aucun essai oublié, document à jour, passage au jeu
## =============================================================================
##   godot --headless --path . -s res://scripts/test_fiches_essais.gd

const Fiches := preload("res://scripts/fiches_essais.gd")
const Cartes := preload("res://scripts/cartes.gd")
## L'outil qui montre les fiches n'est pas lui-même un essai.
const SANS_FICHE := ["PanneauEssais", "IlesVolantes", "BossDragon", "EvenementManche", "PanneauF1"]
## Différences décrites par une seule fiche : une liste écrite par un outil.
const FICHIERS_D_UN_BLOC := ["deplacements_ennemis.json"]
const COPIE := "user://passage_au_jeu/"
## Défaut connu, à retirer de cette liste dès qu'il est corrigé.
const A_CORRIGER := []

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _ouvrir(chemin: String) -> Node:
	change_scene_to_file(chemin)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin:
			break
	for i in 10:
		await physics_frame
	return current_scene


func _lancer() -> void:
	var fiches := Fiches.lire()
	var fichiers := Array(DirAccess.get_files_at(Fiches.DOSSIER)).filter(
		func(f: String) -> bool: return f.get_extension() == "json")

	print("\n-- Fiches --")
	_verifier(fiches.size() == fichiers.size(), "toutes les fiches sont lisibles et complètes")
	for fiche in fiches:
		_verifier(fiche["etat"] in Fiches.ETATS and int(fiche["issue"]) > 0, "%s : état et issue" % fiche["id"])
		for r in fiche["reglages"]:
			var cle: String = r.get("cle", "")
			var fichier: String = Fiches.chemin(r["fichier"])
			_verifier(FileAccess.file_exists("res://" + fichier)
				and (cle == "" or (Fiches.valeur(fichier, cle, "essai") != null if fichier.ends_with(".json")
					else FileAccess.get_file_as_string("res://" + fichier).contains("var " + cle))),
				"%s : le réglage « %s » existe" % [fiche["id"], r["nom"]])

	var essai: Node = (load(Cartes.CARTES["essai"]["scene"]) as PackedScene).instantiate()
	var poses := essai.get_node("Essais").get_children().map(func(n: Node) -> String: return n.name)
	essai.free()

	print("\n-- Chemins et tests --")
	_controler_essais_poses(fiches)

	print("\n-- Rien d'oublié --")
	var noeuds := fiches.map(func(f: Dictionary) -> String: return f["noeud"])
	for nom in poses:
		_verifier(nom in SANS_FICHE or nom in noeuds, "essai posé « %s » : a une fiche" % nom)
	var systemes := fiches.map(func(f: Dictionary) -> String: return f["systeme"])
	var cles: Array = []
	for fiche in fiches:
		for r in fiche["reglages"]:
			cles.append("%s:%s" % [r["fichier"].get_file(), r.get("cle", "")])
	var essai_dossier: String = Fiches.DONNEES + Cartes.CARTES["essai"]["reglages"] + "/"
	for fichier in DirAccess.get_files_at(essai_dossier):
		var differences = JSON.parse_string(FileAccess.get_file_as_string(essai_dossier + fichier))
		if fichier == "systemes.json":
			for nom in differences:
				_verifier(nom in systemes, "système « %s » : a une fiche" % nom)
		elif fichier in FICHIERS_D_UN_BLOC:
			_verifier(cles.any(func(c): return c.begins_with(fichier + ":")), "%s : a une fiche" % fichier)
		elif differences is Dictionary:
			for cle in differences:
				_verifier("%s:%s" % [fichier, cle] in cles, "réglage « %s » : a une fiche" % cle)
		else:
			for difference in differences:
				for champ in difference:
					var cle := "%s.%s" % [difference["id"], champ]
					# Une fiche peut détailler un bloc par ses sous-clés (bloc « boss »).
					var prefixe := "%s:%s" % [fichier, cle]
					_verifier(champ == "id" or cles.any(func(c): return c == prefixe or c.begins_with(prefixe + ".")),
						"réglage « %s » : a une fiche" % cle)

	print("\n-- Rien en trop --")
	var connus: Dictionary = Fiches._json(Fiches.DONNEES + "systemes.json")
	for fiche in fiches:
		if fiche["noeud"] != "" and fiche["etat"] == "jouable":
			_verifier(fiche["noeud"] in poses, "%s : le nœud « %s » est posé" % [fiche["id"], fiche["noeud"]])
		if fiche["systeme"] != "":
			_verifier(connus.has(fiche["systeme"]), "%s : le système « %s » existe" % [fiche["id"], fiche["systeme"]])

	print("\n-- Document --")
	_verifier(FileAccess.get_file_as_string("res://CARTE_D_ESSAI.md") == Fiches.document(fiches),
		"CARTE_D_ESSAI.md est à jour (sinon : outils/generer_carte_essai.gd)")

	await _essayer_panneau(fiches)
	await _essayer_tremplin()
	await _passer_au_jeu()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _essayer_panneau(fiches: Array) -> void:
	print("\n-- Panneau --")
	var essai := await _ouvrir(Cartes.CARTES["essai"]["scene"])
	var panneau: Node = essai.get_node("Essais/PanneauEssais")
	var menu: Node = essai.get_node("MenuPause")
	var joueur: Node3D = essai.get_node("Player")
	# Chaque « lieu » a du sol sous lui.
	for fiche in fiches:
		if fiche["lieu"] is Array:
			var p := Vector3(fiche["lieu"][0], fiche["lieu"][1], fiche["lieu"][2])
			var rayon := PhysicsRayQueryParameters3D.create(p + Vector3.UP, p + Vector3.DOWN * 3.0, 1)
			_verifier(not joueur.get_world_3d().direct_space_state.intersect_ray(rayon).is_empty(),
				"%s : du sol sous le point d'arrivée" % fiche["id"])
	for code in [KEY_F2, KEY_ESCAPE]:
		var touche := InputEventKey.new()
		touche.physical_keycode = code
		touche.keycode = code
		touche.pressed = true
		root.push_input(touche)
		for i in 3:
			await process_frame
		if code == KEY_F2:
			_verifier(panneau.est_ouvert(), "F2 ouvre la liste")
	_verifier(not panneau.est_ouvert() and not menu.est_ouvert(), "Échap la ferme sans ouvrir le menu")
	var point := Vector3(10, 5, -10)
	panneau.y_aller(point)
	_verifier(joueur.global_position.distance_to(point) < 0.1, "« Y aller » déplace le joueur")


# Un essai est posé sous Essais : il ne trouve ni le joueur ni le décor par un
# chemin vers son parent (il les demande à un groupe). Et un test le charge dans
# la vraie carte d'essai.
func _controler_essais_poses(fiches: Array) -> void:
	var essai: Node = (load(Cartes.CARTES["essai"]["scene"]) as PackedScene).instantiate()
	var fautifs: Array = []
	for noeud in essai.get_node("Essais").find_children("*", "", true, false):
		var script: Script = noeud.get_script()
		if script != null and not script.resource_path in A_CORRIGER + fautifs \
				and FileAccess.get_file_as_string(script.resource_path).contains("\"../"):
			fautifs.append(script.resource_path)
	essai.free()
	_verifier(fautifs.is_empty(), "aucun essai ne cherche par un chemin vers son parent %s" % [fautifs])
	var tests := ""
	for nom in DirAccess.get_files_at("res://scripts"):
		if nom.begins_with("test_") and nom.ends_with(".gd"):
			var source := FileAccess.get_file_as_string("res://scripts/" + nom)
			if source.contains("CARTES[\"essai\"]") or source.contains("essai.tscn"):
				tests += source
	for fiche in fiches:
		if fiche["noeud"] != "" and fiche["etat"] == "jouable":
			_verifier(tests.contains(fiche["noeud"]), "%s : un test le charge dans la carte d'essai" % fiche["id"])


func _essayer_tremplin() -> void:
	print("\n-- Tremplin de la carte d'essai --")
	var tremplin: Node3D = current_scene.get_node("Essais/Tremplin")
	var joueur: Node3D = current_scene.get_node("Player")
	joueur.global_position = tremplin.global_position + Vector3.UP * 0.2
	var depart := joueur.global_position.y
	for i in 40:
		await physics_frame
	_verifier(joueur.global_position.y > depart + 2.0, "Tremplin : il projette le joueur")


# La marche à suivre des fiches, faite sur des copies : la vraie carte de jeu
# n'est pas touchée.
func _passer_au_jeu() -> void:
	print("\n-- Passer un essai dans le jeu --")
	var jeu := await _ouvrir(Cartes.CARTES["jeu"]["scene"])
	var tremplin: Node3D = (load("res://scenes/essais/tremplin.tscn") as PackedScene).instantiate()
	jeu.add_child(tremplin)
	for i in 10:
		await physics_frame
	var joueur: Node3D = jeu.get_node("Player")
	joueur.global_position = tremplin.global_position + Vector3.UP * 0.2
	var depart := joueur.global_position.y
	for i in 40:
		await physics_frame
	_verifier(joueur.global_position.y > depart + 2.0, "le tremplin posé dans la carte de jeu projette le joueur")
	tremplin.free()

	DirAccess.make_dir_recursive_absolute(COPIE)
	for fichier in DirAccess.get_files_at(Fiches.DONNEES):
		DirAccess.copy_absolute(Fiches.DONNEES + fichier, COPIE + fichier)
	var capacites: Array = JSON.parse_string(FileAccess.get_file_as_string(COPIE + "capacites.json"))
	for capacite in capacites:
		if capacite["id"] == "foudre":
			capacite["portee"] = Fiches.valeur("scripts/bdd/data/capacites.json", "foudre.portee", "essai")
	var sortie := FileAccess.open(COPIE + "capacites.json", FileAccess.WRITE)
	sortie.store_string(JSON.stringify(capacites))
	sortie.close()
	Catalogue.dossier = COPIE
	Catalogue.recharger()
	_verifier(Catalogue.obtenir_capacite("foudre")["portee"] == Fiches.valeur("scripts/bdd/data/capacites.json", "foudre.portee", "essai"),
		"une valeur d'essai recopiée dans le commun vaut pour le jeu")
	Catalogue.dossier = ""
	Catalogue.recharger()
	for fichier in DirAccess.get_files_at(COPIE):
		DirAccess.remove_absolute(COPIE + fichier)
	DirAccess.remove_absolute(COPIE)
