extends SceneTree
## =============================================================================
## photo_nid.gd — Le nid de l'œuf au sommet des îles, en images, sur la carte d'essai
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/nid/photo_nid.gd -- dossier [moulage_d_origine.glb]
## Six vues, chacune avant puis après, et une planche (dossier/planche.jpg) : du sol sous l'île,
## de l'île d'avant, en arrivant sur l'île du sommet, de près, penché sur la cuvette, et tout le
## sommet vu d'en haut.
## « Avant » : le moulage d'origine posé tel quel à la même place, si son fichier est donné (il
## n'est pas dans le dépôt) ; sinon l'île nue. « Après » : le nid du jeu et son œuf. Le héros est
## debout au pied, pour l'échelle.
## Écrit aussi où sont le tremplin, le portail noir et son coffre, et ce qui pousse au sommet :
## ce qu'il faut pour choisir « decale_m » (data/oeuf_dragon.json).

const PlaceDuPortail := preload("res://scripts/boss_final/ossature/place_du_portail.gd")
const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1280, 720)
const DESSINEES := 4
const YEUX_M := 1.7

var _dossier := "photos_nid"
var _scene: Node
var _joueur: CharacterBody3D
var _camera: Camera3D
var _iles: Node3D
var _nid: Node3D
var _gardien: Node3D
var _brut: Node3D
var _photos: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	RenderingServer.render_loop_enabled = false
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("orage_des_iles", false)  # la foudre n'a pas fermé les îles : ni nuages ni éclairs
	Catalogue.forcer_systeme("gardiens_iles", false)
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	var p: Personnage = root.get_node("Joueur").personnage
	p.immortel = true
	p.invulnerable = true
	await _attendre(2.0)
	_iles = get_first_node_in_group("iles_volantes")
	_gardien = get_first_node_in_group("oeuf_de_la_carte")
	if _iles == null or _gardien == null:
		print("ECHEC : pas d'îles volantes ou pas d'œuf sur la carte d'essai")
		quit(1)
		return
	_iles.faire_surgir()
	for i in 3600:
		_nid = get_first_node_in_group("nid_de_l_oeuf")
		if _iles.presentes and _nid != null and _nid.pret:
			break
		await physics_frame
	# Elles surgissent sous la carte : l'évènement du lac les monte à leur place, d'un coup.
	_scene.get_node("Essais/EvenementManche")._presenter("iles", true)
	for i in 600:
		if is_instance_valid(_gardien.oeuf) and _gardien.oeuf.global_position.distance_to(_nid.oeuf_ou()) < 0.01:
			break
		await physics_frame
	if _nid == null or not _nid.pret or not is_instance_valid(_gardien.oeuf):
		print("ECHEC : le nid ou son œuf ne sont pas posés (îles là : %s)" % _iles.presentes)
		quit(1)
		return
	_dire_le_sommet()
	for calque: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	_camera = Camera3D.new()
	_camera.far = 900.0
	_scene.add_child(_camera)
	_camera.make_current()
	var pied: Vector3 = _nid.global_position + Vector3(_nid.rayon() + 0.8, 0.0, 0.6)
	_joueur.global_position = pied + Vector3.UP * 0.2
	_joueur.reset_physics_interpolation()
	await _attendre(1.0)
	if mots.size() > 1:
		_poser_le_moulage(mots[1])
	var sommet: int = _iles.positions.size() - 1
	var centre_nid: Vector3 = _nid.global_position
	var d_avant: Vector3 = _iles.to_global(_iles.centre(sommet - 1))
	var arrivee: Vector3 = _iles.to_global(_iles.trajets[-1][2])
	var vers_arrivee := ((arrivee - centre_nid) * Vector3(1, 0, 1)).normalized()
	var cote := vers_arrivee.cross(Vector3.UP)
	# [nom, où est la caméra, ce qu'elle regarde, ouverture]
	var vues := [
		["1-du-sol", Vector3(centre_nid.x + 70.0, 3.0, centre_nid.z + 75.0), centre_nid + Vector3.UP * 1.0, 40.0],
		["2-de-l-ile-d-avant", d_avant + Vector3.UP * YEUX_M, centre_nid + Vector3.UP * 1.0, 40.0],
		["3-en-arrivant", arrivee + Vector3.UP * YEUX_M, centre_nid + Vector3.UP * 1.0, 60.0],
		["4-de-pres", centre_nid + vers_arrivee * 6.5 + cote * 5.5 + Vector3.UP * 2.1, centre_nid + Vector3.UP * 0.9, 60.0],
		["5-la-cuvette", centre_nid + vers_arrivee * 2.6 - cote * 2.2 + Vector3.UP * 3.6, _nid.oeuf_ou(), 60.0],
		["6-le-sommet-d-en-haut", _iles.to_global(_iles.centre(sommet)) + Vector3(0.5, 30.0, 6.0), _iles.to_global(_iles.centre(sommet)), 60.0],
	]
	for vue: Array in vues:
		for apres: bool in [false, true]:
			_nid.visible = apres
			_gardien.oeuf.visible = apres
			if _brut != null:
				_brut.visible = not apres
			_camera.fov = vue[3]
			_camera.global_position = vue[1]
			_camera.look_at(vue[2])
			await _photographier("%s-%s" % [vue[0], "apres" if apres else "avant"])
	_planche()
	quit()


# Le tremplin, le portail noir, son coffre, l'arrivée du passage et ce qui pousse : depuis le milieu de l'île.
func _dire_le_sommet() -> void:
	var sommet: int = _iles.positions.size() - 1
	var milieu: Vector3 = _iles.centre(sommet)
	var portail := PlaceDuPortail.trouver(_iles)
	var coffre := PlaceDuPortail.du_coffre(_iles, portail)
	print("sommet : milieu %s, rayon %.1f m ; nid en %s, pied de %.1f m de rayon ; œuf en %s" % [
		milieu.snappedf(0.1), _iles.positions[sommet].w, _nid.global_position.snappedf(0.1), _nid.rayon(), _nid.oeuf_ou().snappedf(0.01)])
	for chose: Array in [["tremplin", _iles._point_tremplin()], ["portail noir", _iles.to_local(portail.origin)],
			["coffre du portail", _iles.to_local(coffre.origin)], ["arrivée du passage", _iles.trajets[-1][2]]]:
		var ou: Vector3 = chose[1]
		print("sommet : %s à %.1f m du milieu (%.1f, %.1f), à %.1f m du milieu du nid" % [chose[0],
			(ou - milieu).length(), ou.x - milieu.x, ou.z - milieu.z, ou.distance_to(_iles.to_local(_nid.global_position))])
	var pres := INF
	var pousses: Array[String] = []
	for nom: String in _iles.plantations:
		for place: Transform3D in _iles.plantations[nom]:
			if absf(place.origin.y - milieu.y) < 5.0:
				pres = minf(pres, place.origin.distance_to(_iles.to_local(_nid.global_position)))
				pousses.append("%s (%.1f, %.1f)" % [nom, place.origin.x - milieu.x, place.origin.z - milieu.z])
	print("sommet : ce qui pousse le plus près du milieu du nid est à %.1f m" % pres)
	print("sommet : ce qui y pousse, depuis le milieu : %s" % ", ".join(pousses))
	print("sommet : les îles sont à %.1f m de haut (leur nœud en y %.1f)" % [_iles.to_global(milieu).y, _iles.global_position.y])


# Le moulage d'origine, posé tel quel : son milieu sur celui du nid, son socle sur l'herbe.
func _poser_le_moulage(chemin: String) -> void:
	var document := GLTFDocument.new()
	var etat := GLTFState.new()
	var erreur := document.append_from_file(chemin, etat)
	if erreur != OK:
		print("le moulage d'origine ne se lit pas (%s, erreur %d) : « avant » sera l'île nue" % [chemin, erreur])
		return
	_brut = document.generate_scene(etat)
	_scene.add_child(_brut)
	var boite := AABB()
	var premiere := true
	var triangles := 0
	for maille: MeshInstance3D in _brut.find_children("*", "MeshInstance3D", true, false):
		var la: AABB = maille.global_transform * maille.get_aabb()
		boite = la if premiere else boite.merge(la)
		premiere = false
		for surface in maille.mesh.get_surface_count():
			triangles += maille.mesh.surface_get_array_index_len(surface) / 3
	var milieu := boite.get_center()
	_brut.global_position += Vector3(_nid.global_position.x - milieu.x, _nid.global_position.y - boite.position.y, _nid.global_position.z - milieu.z)
	print("moulage d'origine : %d triangles, %.2f x %.2f x %.2f m, posé tel quel" % [triangles, boite.size.x, boite.size.y, boite.size.z])


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _photographier(nom: String) -> void:
	_camera.reset_physics_interpolation()
	RenderingServer.render_loop_enabled = true
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	print("%s : %s, %d triangles dessinés" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur,
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	if erreur == OK:
		_photos.append(chemin)
	RenderingServer.render_loop_enabled = false


# Une rangée par vue : avant à gauche, après à droite, à moitié de leur taille.
func _planche() -> void:
	var moitie := TAILLE / 2
	@warning_ignore("integer_division")
	var planche := Image.create(moitie.x * 2, moitie.y * ((_photos.size() + 1) / 2), false, Image.FORMAT_RGB8)
	for i in _photos.size():
		var photo := Image.load_from_file(_photos[i])
		photo.convert(Image.FORMAT_RGB8)
		photo.resize(moitie.x, moitie.y, Image.INTERPOLATE_LANCZOS)
		@warning_ignore("integer_division")
		planche.blit_rect(photo, Rect2i(Vector2i.ZERO, moitie), Vector2i(i % 2 * moitie.x, i / 2 * moitie.y))
	var chemin := _dossier.path_join("planche.jpg")
	print("%s : %s" % [chemin, "ok" if planche.save_jpg(chemin, 0.9) == OK else "erreur"])
