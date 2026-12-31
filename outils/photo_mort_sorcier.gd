extends SceneTree
## =============================================================================
## photo_mort_sorcier.gd — La mort du Sorcier en images, une par seconde, du début à la fin
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_mort_sorcier.gd -- dossier
## La scène de mort_du_sorcier.gd, seule, comme test_boss_final_mort.gd la joue : les cinq
## esprits posés, le Sorcier à 10 m. Une photo de face chaque seconde, « mort-00.jpg »…,
## jusqu'à l'écran blanc, et toutes ensemble dans « mort.jpg », quatre par ligne. Avant elle,
## « epee.jpg » : lui et son épée, de près.
## N'écrit que ces fichiers.

const Mort := preload("res://scripts/boss_final/ossature/mort_du_sorcier.gd")
const SorcierSimple := preload("res://scripts/boss_final/ossature/sorcier_simple.gd")
const Fantomes := preload("res://scripts/boss_final/ossature/fantomes.gd")
const TAILLE := Vector2i(1280, 720)


class FauxCombat extends Node3D:
	class Muet extends RefCounted:
		var voix := self
		func dire(_esprit: String, _quand: String, _combien: int) -> void:
			pass
	class Regles extends RefCounted:
		var poses: Array = ReglagesBossFinal.ELEMENTS.duplicate()
	var _tour := 1
	var sorcier: SorcierCombat
	var regles := Regles.new()
	var punitions := Muet.new()
	var fantomes := Fantomes.new()
	var joueurs: Array = []

	func _vivants() -> Array:
		return []

	func _attendre(secondes: float) -> void:
		await get_tree().create_timer(secondes, false).timeout


var _dossier := "photos"
var _camera: Camera3D
var _fini := false
var _images: Array[Image] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	var monde := _lieu()
	var combat := FauxCombat.new()
	monde.add_child(combat)
	combat.fantomes.mannequins = true
	combat.add_child(combat.fantomes)
	for element: String in combat.regles.poses:
		combat.fantomes.ajouter(element, Vector3(8.0, 2.0, 0.0))
	combat.sorcier = SorcierSimple.new()
	combat.add_child(combat.sorcier)
	combat.sorcier.personnage.definir_pv_max(1000)
	combat.sorcier.personnage.definir_pv(10)
	combat.sorcier.elements = combat.regles.poses
	combat.sorcier.grandir(10.0)
	await _attendre(1.0)
	_camera.look_at_from_position(Vector3(2.5, 5.5, 8.5), Vector3(0.0, 4.5, 0.0))
	await _attendre(0.1)
	var image := (await _photo("epee"))
	_images.erase(image)
	_camera.look_at_from_position(Vector3(1.5, 3.5, 15.0), Vector3(0.0, 3.8, 0.0))
	var scene := Mort.new(combat)
	combat.add_child(scene)
	var jouer := func() -> void:
		await scene.jouer()
		_fini = true
	jouer.call()
	var n := 0
	while not _fini and n < 20:
		await _photo("mort-%02d" % n)
		n += 1
		await _attendre(1.0)
	await _photo("mort-%02d" % n)
	_planche()
	quit()


# Le Néant : un ciel presque noir, une lumière froide d'en haut, un sol de pierre sombre.
func _lieu() -> Node3D:
	var monde := Node3D.new()
	root.add_child(monde)
	current_scene = monde
	var ciel := Environment.new()
	ciel.background_mode = Environment.BG_COLOR
	ciel.background_color = Color(0.05, 0.045, 0.085)
	ciel.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ciel.ambient_light_color = Color(0.32, 0.34, 0.46)
	ciel.ambient_light_energy = 0.6
	ciel.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var fond := WorldEnvironment.new()
	fond.environment = ciel
	monde.add_child(fond)
	var lune := DirectionalLight3D.new()
	lune.light_color = Color(0.7, 0.75, 0.95)
	lune.light_energy = 0.7
	lune.shadow_enabled = true
	lune.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	monde.add_child(lune)
	var dalle := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2(60.0, 60.0)
	var pierre := StandardMaterial3D.new()
	pierre.albedo_color = Color(0.16, 0.15, 0.17)
	pierre.roughness = 0.9
	plan.material = pierre
	dalle.mesh = plan
	monde.add_child(dalle)
	# Comme le joueur : devant lui, le regard vers -z (mort_du_sorcier.gd, _regard).
	_camera = Camera3D.new()
	_camera.fov = 60.0
	monde.add_child(_camera)
	_camera.make_current()
	return monde


func _photo(nom: String) -> Image:
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var image := root.get_texture().get_image()
	var erreur := image.save_jpg(chemin, 0.85)
	_images.append(image)
	return image
	print("%s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await process_frame


func _planche() -> void:
	var case := TAILLE / 2
	var lignes := ceili(_images.size() / 4.0)
	var planche := Image.create(case.x * 4, case.y * lignes, false, Image.FORMAT_RGB8)
	for i in _images.size():
		var petite := _images[i]
		petite.convert(Image.FORMAT_RGB8)
		petite.resize(case.x, case.y)
		planche.blit_rect(petite, Rect2i(Vector2i.ZERO, case), Vector2i(i % 4 * case.x, i / 4 * case.y))
	var chemin := _dossier.path_join("mort.jpg")
	print("%s : %s" % [chemin, "ok" if planche.save_jpg(chemin, 0.85) == OK else "erreur"])
