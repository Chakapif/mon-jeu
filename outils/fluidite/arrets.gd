extends SceneTree
## =============================================================================
## arrets.gd — Combien de matières Godot fabrique encore après l'écran de chargement
## =============================================================================
##   godot --path . --resolution 320x180 --audio-driver Dummy -s res://outils/fluidite/arrets.gd
## Données neuves, comme au premier lancement. Chaque fabrication fige le jeu (jusqu'à une seconde sur une vieille
## carte). On les compte dans la réserve que Godot tient sur le disque, à la fin du chargement, puis après une visite
## toujours pareille : douze endroits, quatre regards chacun, une lampe portée, la longue-vue. Il faut un écran, même virtuel.

const CARTE := "res://scenes/essai.tscn"
const LIEUX := {"départ": Vector3(-20, 0, 184), "chemin": Vector3(-30, 0, 155), "champ des lances": Vector3(-36, 0, 60), "forêt": Vector3(-60, 0, 40),
	"fourche": Vector3(5, 0, 1), "porte ouest": Vector3(62, 0, -8), "cour": Vector3(88, 0, 5), "marché": Vector3(77, 0, -7), "trône": Vector3(109, 1, -3),
	"église": Vector3(38, 0, -160), "porte du nord": Vector3(-75, 0, -186), "phare et côte": Vector3(-35, 0, -33)}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(7)
	root.get_node("Sauvegarde").actif = false
	if ResourceLoader.exists("res://scripts/prechauffage_matieres.gd"):
		(load("res://scripts/prechauffage_matieres.gd") as GDScript).set("plafond_ms", 900000)  # ici, sans carte graphique, tout est lent
	Catalogue.choisir_reglages("essai")
	var debut := Time.get_ticks_msec()
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE or not current_scene.is_node_ready():
		await process_frame
	await process_frame
	while get_nodes_in_group("prechauffage").any(func(n: Node) -> bool: return n is CanvasLayer):
		await process_frame
	var depart := _compter()
	print("ARRETS chargement : %.1f s, %d matières en réserve" % [(Time.get_ticks_msec() - debut) / 1000.0, depart])
	var heros := current_scene.get_node("Player") as CharacterBody3D
	root.get_node("Joueur").personnage.immortel = true
	var pivot := heros.get_node("CameraPivot") as Node3D
	var avant := depart
	for lieu: String in LIEUX:
		heros.global_position = _sol(LIEUX[lieu]) + Vector3.UP * 0.3
		heros.velocity = Vector3.ZERO
		for i in 4:
			pivot.rotation.y = TAU * i / 4.0
			await _images(3)
		avant = _dire(lieu, avant)
	var torche := OmniLight3D.new()
	torche.omni_range = 12.0
	heros.add_child(torche)
	torche.position.y = 2.0
	for lieu: String in ["cour", "forêt", "départ"]:
		heros.global_position = _sol(LIEUX[lieu]) + Vector3.UP * 0.3
		for i in 4:
			pivot.rotation.y = TAU * i / 4.0
			await _images(2)
	avant = _dire("une lampe à la main", avant)
	for n in current_scene.find_children("*", "", true, false):
		if n.get_script() != null and (n.get_script() as Script).resource_path == "res://scripts/longue_vue.gd":
			n.ouvrir()
			for i in 4:
				await _images(3)
			print("ARRETS longue-vue ouverte : ", n.est_ouverte())
			n.fermer()
			break
	avant = _dire("longue-vue", avant)
	print("ARRETS TOTAL après le chargement : %d matières fabriquées" % (avant - depart))
	quit()


func _dire(ou: String, avant: int) -> int:
	var ici := _compter()
	print("ARRETS %s : %d" % [ou, ici - avant])
	return ici


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _sol(p: Vector3) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(p.x, 60, p.z), Vector3(p.x, -40, p.z), 1)
	var touche: Dictionary = root.find_world_3d().direct_space_state.intersect_ray(rayon)
	return touche["position"] if not touche.is_empty() else p


# Toutes les versions de toutes les matières gardées sur le disque (format de Godot 4.8 : shader_gles3.cpp, « _save_to_cache »).
# Les nouvelles sont dites : « neuve » si la matière n'avait encore jamais été dessinée, sinon la version qui manquait.
var _vues := {}


func _compter() -> int:
	var total := 0
	var neuves := 0
	var versions := {}
	var dossier := "user://shader_cache/SceneShaderGLES3/"
	for base in DirAccess.get_directories_at(dossier):
		for fichier in DirAccess.get_files_at(dossier + base):
			var f := FileAccess.open(dossier + base + "/" + fichier, FileAccess.READ)
			f.seek(8)
			var connue := _vues.has(fichier)
			if not connue:
				_vues[fichier] = {}
			for genre in f.get_32():
				for i in f.get_32():
					var version := "%d:%x" % [genre, f.get_64()]
					var taille := f.get_32()
					if taille > 0:
						f.seek(f.get_position() + 4 + taille)
						total += 1
						if not _vues[fichier].has(version):
							_vues[fichier][version] = true
							if connue:
								versions[version] = versions.get(version, 0) + 1
							else:
								neuves += 1
	if _vues.size() > 0 and (neuves > 0 or not versions.is_empty()):
		print("ARRETS   détail : %d versions de matières jamais vues ; versions qui manquaient : %s" % [neuves, versions])
	return total
