extends SceneTree
## =============================================================================
## photos.gd — Les sept choses de la route des quêtes 7 à 9, dans la vraie carte d'essai
## =============================================================================
##   godot --path . --resolution 1280x720 --fixed-fps 30 -s res://outils/quetes_c2/photos.gd -- <planche.jpg>
## Une photo par étape neuve (la bête d'Aldric, la tombe du géant, Mélusine, l'arche froide vers
## Gnipa, le vieux roi sur son trône, le souffle du toit du donjon, le rocher de la grande colline),
## réunies en une planche 3 × 3 (640 × 360 chacune). Il faut un écran (réel ou virtuel).
## Chaque photo, ou ce qui manque, a sa ligne à la sortie : « PHOTO nom » ou « [ECHEC] … ».
## Sur le serveur : essai commande --memoire 10G --duree 2400 --rapporte planche.jpg -- godot … -- planche.jpg

const Cartes := preload("res://scripts/cartes.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const CASE := Vector2i(640, 360)

var _sortie := ""
var _cam: Camera3D
var _heros: CharacterBody3D
var _histoire: Node
var _photos: Array[Image] = []
var _noms: Array[String] = []
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var demandes := OS.get_cmdline_user_args()
	_sortie = demandes[0] if not demandes.is_empty() else "/tmp/planche.jpg"
	root.disable_3d = true  # rien n'est dessiné entre deux photos : sans carte graphique, une image coûte des secondes
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and root.get_node_or_null("Histoire") != null:
			break
	await _images(30)
	_histoire = root.get_node_or_null("Histoire")
	_heros = get_first_node_in_group("joueur") as CharacterBody3D
	if _histoire == null or _heros == null:
		_echec("ni carte d'essai ni histoire")
		quit(1)
		return
	_heros.get_node("CombatJoueur").intouchable = true
	root.get_node("Joueur").personnage.immortel = true
	for calque: CanvasLayer in current_scene.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	current_scene.add_child(_cam)
	await _elephant()
	await _tombe()
	await _melusine()
	await _arche_de_gnipa()
	await _trone()
	await _toit()
	await _rocher()
	_reunir()
	print("PHOTOS FINIES : %d, %d échec(s)" % [_photos.size(), _echecs])
	quit(1 if _echecs > 0 else 0)


# --- Les sujets ---------------------------------------------------------------------------

func _elephant() -> void:
	var betes := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.get("donnees") is Dictionary and str(e.donnees.get("id", "")) == "elephant_guerre")
	if betes.is_empty():
		_echec("la bête d'Aldric n'est pas sur la carte")
		return
	var bete: Node3D = betes[0]
	_poser(bete.global_position + Vector3(30.0, 0.0, 30.0))
	await _images(10)
	bete.set_physics_process(false)
	await _photo("1_bete_d_aldric", bete.global_position + Vector3(9.0, 4.0, 9.0), bete.global_position + Vector3.UP * 2.0)


func _tombe() -> void:
	var tombe := LieuVivant.trouver(self, "tombe_du_geant")
	if tombe == null:
		_echec("la tombe du géant n'est pas sur la carte")
		return
	_poser(tombe.to_global(Vector3(0.0, 0.0, 40.0)))
	await _images(20)
	await _photo("2_tombe_du_geant", tombe.to_global(Vector3(0.0, 5.0, 30.0)), tombe.to_global(Vector3(0.0, 4.0, 0.0)))


func _melusine() -> void:
	var melusine := current_scene.get_node_or_null("Essais/Enchanteresse/Melusine") as Node3D
	if melusine == null:
		_echec("Mélusine n'est pas sur la carte")
		return
	_poser(melusine.global_position + Vector3(0.0, 0.0, 12.0))
	await _images(10)
	var devant := melusine.global_transform.basis.z.normalized()
	await _photo("3_la_rune_de_melusine", melusine.global_position + devant * 3.5 + Vector3.UP * 1.8, melusine.global_position + Vector3.UP * 1.3)


func _arche_de_gnipa() -> void:
	var d = _histoire.deroulement
	d.preparer(8)
	for i in 10:
		if str(d.etape_en_cours().get("id", "")) == "gnipa" or d.etape_en_cours().is_empty():
			break
		d.finir_etape()
	_poser(Vector3(-140.0, 0.0, 10.0))  # devant les ruines : l'étape pose ses ruines et son arche
	await _images(30)
	var ruines := current_scene.get_node_or_null("RuinesSousLaNeige") as Node3D
	var arche: Node3D = null
	if ruines != null:
		arche = ruines.get_node_or_null("ArcheDeGnipa") as Node3D
	if arche == null:
		_echec("l'arche froide n'est pas devant les ruines (%s)" % d.cle_de_l_etape())
		return
	await _photo("4_arche_vers_gnipa", ruines.to_global(Vector3(3.0, 3.0, 24.0)), arche.global_position + Vector3.UP * 2.5)
	d.finir_etape()  # la suite n'est pas photographiée


func _trone() -> void:
	var trones := current_scene.find_children("Trone", "StaticBody3D", true, false).filter(func(n: Node) -> bool: return n.get_node_or_null("Devant") != null)
	if trones.is_empty():
		_echec("le trône n'est pas dans la grande salle")
		return
	var trone: Node3D = trones[0]
	var devant: Node3D = trone.get_node("Devant")
	# Du milieu du donjon, c'est-à-dire de la salle, vers le trône.
	var milieu := (current_scene.get_node("Chateau/Donjon") as Node3D).global_position
	var oeil := Vector3(milieu.x, devant.global_position.y + 1.0, milieu.z)
	OutilsJoueur.poser(_heros, Transform3D(Basis.IDENTITY, Vector3(milieu.x, devant.global_position.y - 0.7, milieu.z)))
	await _images(20)
	await _photo("5_le_vieux_roi", oeil, devant.global_position + Vector3.UP * 0.3)


func _toit() -> void:
	var tremplin := current_scene.get_node_or_null("Chateau/Donjon/DonjonOuvert/Haut/Tremplin") as Node3D
	if tremplin == null:
		_echec("pas de tremplin sur le toit du donjon")
		return
	var donjon := current_scene.get_node("Chateau/Donjon") as Node3D
	var dehors := Vector3(tremplin.global_position.x - donjon.global_position.x, 0.0, tremplin.global_position.z - donjon.global_position.z)
	dehors = dehors.normalized() if dehors.length() > 0.1 else Vector3.RIGHT
	OutilsJoueur.poser(_heros, Transform3D(Basis.IDENTITY, tremplin.global_position + Vector3(0.0, 0.5, 0.0) - dehors * 2.0))
	await _images(20)
	await _photo("6_le_souffle_du_toit", tremplin.global_position + dehors * 9.0 + Vector3.UP * 6.0, tremplin.global_position + Vector3.UP * 0.5)


func _rocher() -> void:
	var colline := Vector3(-78.0, 0.0, -10.0)
	var le_plus_pres: Node3D = null
	for r: Node3D in get_nodes_in_group("rochers_roulants"):
		if le_plus_pres == null or r.global_position.distance_to(colline) < le_plus_pres.global_position.distance_to(colline):
			le_plus_pres = r
	_poser(colline + Vector3(10.0, 0.0, 10.0))
	await _images(20)
	var vise := le_plus_pres.global_position if le_plus_pres != null else _au_sol(colline)
	if le_plus_pres == null:
		_echec("le rocher de la grande colline n'est pas trouvé : la photo vise sa place")
	await _photo("7_le_rocher_de_la_colline", vise + Vector3(7.0, 4.0, 8.0), vise + Vector3.UP * 0.5)


# --- Outils -------------------------------------------------------------------------------

func _images(n: int) -> void:
	for i in n:
		await process_frame


func _au_sol(lieu: Vector3) -> Vector3:
	var y: Variant = PlaceDeCombat.terrain(current_scene, Vector3(lieu.x, 60.0, lieu.z))
	return Vector3(lieu.x, 0.0 if y == null else float(y), lieu.z)


func _poser(lieu: Vector3) -> void:
	OutilsJoueur.poser(_heros, Transform3D(Basis.IDENTITY, _au_sol(lieu) + Vector3.UP * 0.3))


func _photo(nom: String, oeil: Vector3, but: Vector3) -> void:
	for calque: CanvasLayer in current_scene.find_children("*", "CanvasLayer", true, false) + root.find_children("*", "CanvasLayer", true, false):
		calque.visible = false  # l'écran de l'histoire vient après l'ouverture
	_cam.make_current()
	_cam.fov = 60.0
	_cam.look_at_from_position(oeil, but)
	root.disable_3d = false
	await _images(3)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	root.disable_3d = true
	image.resize(CASE.x, CASE.y, Image.INTERPOLATE_BILINEAR)
	_photos.append(image)
	_noms.append(nom)
	print("PHOTO ", nom)


func _echec(quoi: String) -> void:
	_echecs += 1
	print("[ECHEC] ", quoi)


func _reunir() -> void:
	var planche := Image.create_empty(CASE.x * 3, CASE.y * 3, false, Image.FORMAT_RGB8)
	for i in _photos.size():
		var image := _photos[i]
		image.convert(Image.FORMAT_RGB8)
		planche.blit_rect(image, Rect2i(Vector2i.ZERO, CASE), Vector2i((i % 3) * CASE.x, int(i / 3.0) * CASE.y))
	planche.save_jpg(_sortie, 0.85)
	print("PLANCHE ", _sortie, " : ", ", ".join(_noms))
