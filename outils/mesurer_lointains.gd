extends SceneTree
## Ce que coûtent les ennemis vus de très loin (ennemis_lointains.gd), carte
## d'essai : au-dessus du château et de la plaine, à 110 m, sans puis avec. « Sans » : leurs
## distances à zéro, rien ne se voit de loin, comme avant. Une vraie carte graphique :
##   godot --path . --resolution 1920x1080 --disable-vsync -s res://outils/mesurer_lointains.gd
## Écrit une ligne « MESURE » par lieu et par variante : dessins, triangles, temps d'image
## (moyenne et pire), et combien de cadres et de silhouettes.

const Cartes := preload("res://scripts/cartes.gd")
const IMAGES := 240
const HAUT_M := 110.0

var _avion: Node
var _soldat: Node


class FausseSouris extends RefCounted:
	var mouse_mode := Input.MOUSE_MODE_VISIBLE
	func warp_mouse(_ou: Vector2) -> void:
		pass


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Sauvegarde").chemin_carnet = "user://mesurer_lointains.cfg"
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready():
			break
	var carte := current_scene
	var joueur: CharacterBody3D = carte.get_node("Player")
	joueur.camera_rig.souris = FausseSouris.new()
	var facons: Node = carte.get_node("FaconsDeJouer")
	_soldat = facons.get_node("SoldatDuFutur")
	_avion = _soldat.avion
	facons.prendre("soldat")
	for i in 60:
		await physics_frame
	var emprise := AABB(carte.get_node("Chateau").get_child(0).global_position, Vector3.ZERO)
	for element: Node3D in carte.get_node("Chateau").get_children():
		emprise = emprise.expand(element.global_position)
	var chateau := emprise.get_center()
	var depart: Vector3 = joueur.global_position
	print("MESURE château en %s, départ en %s, rendu %s" % [chateau, depart, RenderingServer.get_current_rendering_method()])
	if not _avion.appeler():
		print("MESURE impossible : l'avion ne vient pas (%s)" % _avion.refus())
		quit(1)
		return
	var vrais: Dictionary = _avion._lointains.reglages.duplicate()
	var sans := vrais.duplicate()
	sans["cadres_m"] = 0.0
	sans["leger_m"] = 0.0
	# Le regard vers le plus d'ennemis : le milieu de tous les postes.
	var milieu := Vector3.ZERO
	var postes: Array = get_first_node_in_group("postes_ennemis").obtenir_postes()
	for p: Dictionary in postes:
		milieu += p["position"] / float(postes.size())
	for lieu: Array in [["château", Vector3(chateau.x, 0.0, chateau.z)], ["plaine", Vector3(depart.x, 0.0, depart.z)]]:
		var ici: Vector3 = lieu[1]
		ici.y = joueur.global_position.y + HAUT_M
		for variante: Array in [["sans", sans], ["avec", vrais]]:
			_avion._lointains.reglages = variante[1]
			await _mesurer("%s, %s" % [lieu[0], variante[0]], ici, milieu)
	_avion.couper("mesure finie")
	quit()


func _tenir(ici: Vector3, vers: Vector3) -> void:
	var pilote: RefCounted = _avion._pilote
	var sens := vers - ici
	pilote.place = ici
	pilote.cap = atan2(-sens.x, -sens.z)
	pilote.tangage = clampf(atan2(sens.y, Vector2(sens.x, sens.z).length()), -0.5, 0.2)
	pilote.roulis = 0.0
	_avion.reste = float(_avion.fiche["duree_s"])
	_avion.vie = float(_avion.fiche["riposte"]["vie"])
	_soldat._rig.rotation.y = pilote.cap
	_soldat._rig.pitch_pivot.rotation.x = pilote.tangage


func _mesurer(nom: String, ici: Vector3, vers: Vector3) -> void:
	for i in 60:
		_tenir(ici, vers)
		await process_frame
	var dessins := 0
	var triangles := 0
	var total := 0.0
	var pire := 0.0
	var avant := Time.get_ticks_usec()
	for i in IMAGES:
		_tenir(ici, vers)
		await process_frame
		var maintenant := Time.get_ticks_usec()
		var image := float(maintenant - avant) / 1000.0
		avant = maintenant
		total += image
		pire = maxf(pire, image)
		dessins += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		triangles += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var loin: Node = _avion._lointains
	print("MESURE %s : %d dessins, %d triangles, image %.2f ms (pire %.1f), %d cadres, %d silhouettes, %d ennemis suivis" % [nom,
		dessins / IMAGES, triangles / IMAGES, total / IMAGES, pire, loin.cadres.size(), loin.silhouettes, loin._postes.size()])
