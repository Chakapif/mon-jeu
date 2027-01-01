extends SceneTree
## =============================================================================
## photo_recolte.gd — Un arbre et un rocher photographiés après chaque coup, en une planche
## =============================================================================
##   godot --path . --resolution 1280x720 -s res://outils/photo_recolte.gd -- planche.jpg
## Carte d'essai. En haut un grand arbre, en bas un rocher : entier, puis après chaque coup qui
## n'est pas le dernier. Sert à juger de combien ils diminuent (« reste_avant_chute », bois.json
## et pierre.json). Sans interface, ennemis arrêtés. Il faut un écran (le PC, ou l'écran virtuel
## du serveur) ; rien n'est mesuré.

const Arbres := preload("res://scripts/arbres.gd")
const Cartes := preload("res://scripts/cartes.gd")
## Une bande par photo : le milieu de l'image, où se tient le sujet.
const BANDE := Vector2i(256, 720)

var _joueur: CharacterBody3D
var _camera: Camera3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var sortie := OS.get_cmdline_user_args()[0]
	var fiche: Dictionary = Cartes.CARTES["essai"]
	Catalogue.choisir_reglages(fiche["reglages"])
	for nom in ["vagues", "terminal"]:
		Catalogue.forcer_systeme(nom, false)
	root.get_node("Sauvegarde").actif = false
	change_scene_to_file(fiche["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == fiche["scene"] and i > 10:
			break
	for i in 90:
		await physics_frame
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	_joueur = current_scene.get_node("Player")
	_camera = Camera3D.new()
	current_scene.add_child(_camera)
	_camera.make_current()
	var bucheron: Node = current_scene.get_node("Bucheron")
	var arbres := current_scene.find_children("Tree*", "StaticBody3D", true, false).filter(func(arbre: StaticBody3D) -> bool:
		return arbre.has_node("Collision") and bucheron.taille_de(arbre) == "grand")
	arbres.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.length() < b.global_position.length())
	var rangs := [await _photographier(bucheron, arbres.slice(0, 6)),
		await _photographier(current_scene.get_node("Mineur"), current_scene.get_node("Essais/Rochers").get_children().slice(0, 4))]
	var planche := Image.create(BANDE.x * 5, BANDE.y * rangs.size(), false, Image.FORMAT_RGB8)
	for rang in rangs.size():
		for i in mini(rangs[rang].size(), 5):
			var photo: Image = rangs[rang][i]
			photo.convert(Image.FORMAT_RGB8)
			@warning_ignore("integer_division")
			planche.blit_rect(photo, Rect2i(Vector2i((photo.get_width() - BANDE.x) / 2, 0), BANDE), Vector2i(BANDE.x * i, BANDE.y * rang))
	planche.save_jpg(sortie, 0.9)
	print("PLANCHE ", sortie, " : ", rangs.map(func(photos: Array) -> int: return photos.size()), " photos par rang")
	quit()


# Les photos du premier de [param corps] qui se laisse travailler : entier, puis après chaque coup.
func _photographier(metier: Node, corps: Array) -> Array:
	for c: StaticBody3D in corps:
		var espace := c.get_world_3d().direct_space_state
		var face := espace.intersect_ray(PhysicsRayQueryParameters3D.create(c.global_position + Vector3(12.0, 0.8, 0.0),
			c.global_position + Vector3.UP * 0.8, Arbres.MASQUE, [_joueur.get_rid()]))
		if face.is_empty() or face.collider != c:
			continue
		_joueur.global_position = face.position + Vector3.RIGHT * 0.9 + Vector3.UP * 0.3
		_joueur.velocity = Vector3.ZERO
		for i in 40:
			await physics_frame
		# De côté, assez loin pour le voir en entier, lui au milieu de l'image.
		var haut := Arbres.hauteur(c)
		var milieu := c.global_position + Vector3.UP * haut * 0.45
		_camera.fov = 60.0
		_camera.look_at_from_position(milieu + Vector3(0.25, 0.1, 1.0).normalized() * haut * 1.5, milieu)
		var photos: Array = [await _photo()]
		if not metier.couper(c):
			continue
		var coups := 0
		while metier.coupe_en_cours() and photos.size() < int(metier._coups_prevus):
			await physics_frame
			if metier._coups > coups:
				coups = metier._coups
				for i in 30:
					await physics_frame
				photos.append(await _photo())
		metier.interrompre()
		if photos.size() == int(metier._coups_prevus):
			return photos
	return []


func _photo() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()
