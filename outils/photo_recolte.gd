extends SceneTree
## =============================================================================
## photo_recolte.gd — Un arbre et un rocher aux tailles qu'ils prennent coup après coup, en une planche
## =============================================================================
##   godot --path . --resolution 1280x720 -s res://outils/photo_recolte.gd -- planche.jpg
## En haut un grand arbre, en bas un rocher : entier, puis tel que le jeu le montre après chaque
## coup qui n'est pas le dernier (« coups » et « reste_avant_chute » de bois.json et pierre.json).
## Un bonhomme gris de 1,8 m donne l'échelle, là où se tient le héros. Sert à juger de combien ils
## diminuent. La carte n'est pas chargée : les modèles seuls, d'une seule couleur (leurs matières
## sont posées par la carte). Il faut un écran (le PC, ou l'écran virtuel du serveur) ; rien n'est
## mesuré.

const Bucheron := preload("res://scripts/bucheron.gd")
const DOSSIER := "res://assets/nature/"
## Le réglage, le modèle, sa hauteur en mètres une fois posé, l'écart entre deux, sa couleur.
const SUJETS := [["bois", "pin_vieux", 12.0, 9.0, Color(0.2, 0.3, 0.18)], ["pierre", "bloc_a", 3.5, 9.0, Color(0.55, 0.55, 0.55)]]


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var sortie := OS.get_cmdline_user_args()[0]
	var monde := Node3D.new()
	root.add_child(monde)
	var ciel := WorldEnvironment.new()
	ciel.environment = Environment.new()
	ciel.environment.background_mode = Environment.BG_COLOR
	ciel.environment.background_color = Color(0.62, 0.72, 0.82)
	ciel.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ciel.environment.ambient_light_color = Color(0.75, 0.78, 0.8)
	ciel.environment.ambient_light_energy = 0.6
	monde.add_child(ciel)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	monde.add_child(soleil)
	var camera := Camera3D.new()
	monde.add_child(camera)
	camera.make_current()
	var planche := Image.create(1280, 720 * SUJETS.size(), false, Image.FORMAT_RGB8)
	for rang in SUJETS.size():
		var rangee := Node3D.new()
		monde.add_child(rangee)
		var tailles := _ranger(rangee, SUJETS[rang])
		var haut: float = SUJETS[rang][2]
		var large: float = SUJETS[rang][3] * 4.0
		camera.fov = 40.0
		camera.look_at_from_position(Vector3(0.0, haut * 0.55, maxf(large * 0.95, haut * 1.8)), Vector3(0.0, haut * 0.45, 0.0))
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		var photo := root.get_texture().get_image()
		photo.convert(Image.FORMAT_RGB8)
		planche.blit_rect(photo, Rect2i(0, 0, 1280, 720), Vector2i(0, 720 * rang))
		print("PHOTO ", SUJETS[rang][1], " : ", tailles)
		rangee.visible = false  # le rang suivant se photographie seul
	planche.save_jpg(sortie, 0.9)
	print("PLANCHE ", sortie)
	quit()


# Le modèle posé autant de fois qu'il reçoit de coups avant le dernier, plus une : chaque fois à
# la taille que le jeu lui donne alors. Rend ces tailles.
func _ranger(monde: Node3D, sujet: Array) -> Array:
	var reglages: Dictionary = Bucheron.lire_reglages(sujet[0])
	var coups := int(reglages["coups"])
	var sol := MeshInstance3D.new()
	sol.mesh = PlaneMesh.new()
	(sol.mesh as PlaneMesh).size = Vector2(120.0, 60.0)
	var herbe := StandardMaterial3D.new()
	herbe.albedo_color = Color(0.36, 0.42, 0.27)
	sol.material_override = herbe
	monde.add_child(sol)
	var couleur := StandardMaterial3D.new()
	couleur.albedo_color = sujet[4]
	var tailles: Array = []
	for i in coups:
		var part := lerpf(1.0, float(reglages["reste_avant_chute"]), float(i) / maxi(coups - 1, 1))
		tailles.append(snappedf(part, 0.01))
		var pied := Vector3((i - (coups - 1) / 2.0) * float(sujet[3]), 0.0, 0.0)
		var modele := (load(DOSSIER + sujet[1] + ".glb") as PackedScene).instantiate() as Node3D
		var socle := Node3D.new()
		monde.add_child(socle)
		socle.add_child(modele)
		# Entier, il mesure ce que dit le sujet, le pied au sol.
		var boite := _boite(modele)
		for dessin: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
			dessin.material_override = couleur
		modele.scale = Vector3.ONE * float(sujet[2]) / boite.size.y
		modele.position = -Vector3(boite.get_center().x, boite.position.y, boite.get_center().z) * modele.scale.x
		# Le héros se tient du côté des x qui montent. L'arbre rapetisse autour de son pied, le
		# rocher vers le pied de la face frappée.
		var demi := boite.size.x * modele.scale.x / 2.0
		var face := pied + Vector3(demi if sujet[0] == "pierre" else 0.0, 0.0, 0.0)
		socle.position = face
		modele.position += pied - face
		socle.scale = Vector3.ONE * part
		var heros := MeshInstance3D.new()
		heros.mesh = CapsuleMesh.new()
		(heros.mesh as CapsuleMesh).height = 1.8
		(heros.mesh as CapsuleMesh).radius = 0.3
		heros.position = pied + Vector3((demi if sujet[0] == "pierre" else 0.35) + 1.0, 0.9, 0.0)
		monde.add_child(heros)
	return tailles


# La boîte de tous les maillages du modèle, dans son repère.
func _boite(modele: Node3D) -> AABB:
	var boite := AABB()
	var premiere := true
	for dessin: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		var la := modele.global_transform.affine_inverse() * dessin.global_transform * dessin.mesh.get_aabb()
		boite = la if premiere else boite.merge(la)
		premiere = false
	return boite
