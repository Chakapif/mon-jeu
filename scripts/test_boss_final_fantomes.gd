extends SceneTree
## =============================================================================
## test_boss_final_fantomes.gd — Les fantômes emportent le Sorcier, et on les voit
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_fantomes.gd
##
## Vaut pour chaque vrai fantôme présent. Un échec sur l'un d'eux : son module doit
## écrire _silhouette() (commun/fantome.gd).

const Fantomes := preload("res://scripts/boss_final/ossature/fantomes.gd")
const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const LOIN := Vector3(200.0, 0.0, 0.0)
const MILIEU := 2.2  # mètres entre le nœud d'un fantôme et le milieu de son corps
const TAILLE := Vector2(2.0, 7.0)  # mètres, le plus grand côté du corps d'un fantôme qui part
const PRES := 8.0  # mètres entre un fantôme et ce qu'on voit de lui

var _echecs := 0
var _monde: Node3D
var _joueur: CharacterBody3D
var _fantomes: Fantomes


## Comme les vrais : son corps est détaché, une attaque l'a laissé au loin, caché.
class Detache:
	extends Fantome
	var corps := MeshInstance3D.new()

	func _ready() -> void:
		super()
		corps.mesh = BoxMesh.new()
		corps.top_level = true
		corps.scale = Vector3.ONE * 3.0
		add_child(corps)
		corps.global_position = LOIN
		corps.rotation = Vector3(1.0, 1.0, 0.0)
		_effacer()

	func _effacer() -> void:
		corps.visible = false


class Complet:
	extends Detache

	func _silhouette() -> Node3D:
		return corps


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	_monter()
	await physics_frame

	print("-- Un corps détaché et caché --")
	var sans := Detache.new()
	_fantomes.add_child(sans)
	sans.se_montrer()
	_verifier(_en_vue(sans) == 0, "sans _silhouette(), on ne le voit pas : c'est le défaut corrigé")
	sans.free()
	var complet := Complet.new()
	_fantomes.add_child(complet)
	complet.se_montrer()
	_verifier(_en_vue(complet) == 1, "avec _silhouette(), son corps est revenu sur lui")
	_verifier(complet.corps.scale.is_equal_approx(Vector3.ONE * 3.0) and complet.corps.rotation.is_zero_approx(),
		"il est redressé et garde sa taille")
	complet.arreter()
	_verifier(_en_vue(complet) == 0, "arrêté, il disparaît")
	complet.free()

	await _le_cercle()
	for element: String in ReglagesBossFinal.ELEMENTS:
		await _un_fantome(element)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Le joueur regarde le Sorcier, de près ou de loin : les cinq fantômes sont à l'écran,
# et aucun n'en cache un autre.
func _le_cercle() -> void:
	print("-- En cercle autour du Sorcier --")
	var fiche: Dictionary = ReglagesBossFinal.lire("ossature")["fin"]
	var camera := Camera3D.new()
	_monde.add_child(camera)
	camera.fov = (_joueur.camera_rig.spring_arm.get_node("Camera3D") as Camera3D).fov
	var combien := ReglagesBossFinal.ELEMENTS.size()
	for distance: float in [9.0, 15.0, 25.0]:
		camera.look_at_from_position(Vector3(0.0, 3.0, distance), Vector3(0.0, 4.0, 0.0))
		await process_frame
		var a_l_ecran := true
		var ecart := INF
		var places: Array[Vector3] = []
		for rang in combien:
			var milieu := CombatFinal.MortDuSorcier.place_en_cercle(rang, combien, Vector3.FORWARD, float(fiche["cercle_m"]),
				deg_to_rad(float(fiche["cercle_penche_deg"]))) + Vector3.UP * MILIEU
			for bord: float in [-MILIEU, MILIEU]:
				a_l_ecran = a_l_ecran and camera.is_position_in_frustum(milieu + Vector3.UP * bord)
			var vu := camera.global_transform.affine_inverse() * milieu
			for autre in places:
				# À la distance du plus proche des deux : ce qui les sépare aux yeux du joueur.
				var pres := minf(-vu.z, -autre.z)
				ecart = minf(ecart, (Vector2(vu.x, vu.y) / -vu.z - Vector2(autre.x, autre.y) / -autre.z).length() * pres)
			places.append(vu)
		_verifier(a_l_ecran and ecart > 3.0,
			"vus à %d m : tous à l'écran, à %.1f m au moins l'un de l'autre pour l'œil" % [distance, ecart])
	camera.free()


func _monter() -> void:
	_monde = Node3D.new()
	root.add_child(_monde)
	current_scene = _monde
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = WorldBoundaryShape3D.new()
	sol.add_child(forme)
	_monde.add_child(sol)
	_joueur = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_joueur)
	_joueur.global_position = Vector3(0.0, 0.5, 0.0)
	_fantomes = Fantomes.new()
	_monde.add_child(_fantomes)
	_fantomes.set_physics_process(false)


func _un_fantome(element: String) -> void:
	var vrai := ResourceLoader.exists(Fantomes.CHEMIN % element)
	print("-- %s (%s) --" % [element, "vrai fantôme" if vrai else "mannequin"])
	_fantomes.ajouter(element, Vector3(10.0, 0.0, 0.0))
	var fantome := _fantomes.de(element)
	await physics_frame
	_fantomes.activer(false)  # la fin du combat commence ainsi
	_verifier(_en_vue(fantome) == 0, "caché entre deux attaques")
	fantome.se_montrer()
	_verifier(_en_vue(fantome) > 0, "le Sorcier vaincu, on le voit")
	var taille := _taille(fantome)
	_verifier(taille > TAILLE.x and taille < TAILLE.y, "son corps fait %.1f m (entre %d et %d)" % [taille, TAILLE.x, TAILLE.y])
	fantome.global_position = Vector3(-60.0, 40.0, 25.0)
	for i in 3:
		await physics_frame
	_verifier(_en_vue(fantome) > 0, "son corps le suit quand il s'envole")
	_fantomes.retirer(element)
	await physics_frame
	for images: int in [-60, 6, 20]:
		await _couper(element, images)


# Le Sorcier meurt pendant que ce fantôme attaque, [param images] images après la fin de
# l'annonce (avant, si c'est négatif) : ce qui reste de l'attaque n'éloigne pas son corps.
func _couper(element: String, images: int) -> void:
	root.get_node("Joueur").personnage.restaurer_tout()
	_fantomes.ajouter(element, Vector3(10.0, 0.0, 0.0))
	var fantome := _fantomes.de(element)
	await physics_frame
	fantome.attaquer(_joueur)
	while fantome._attente > maxf(-images / 60.0, 0.0):
		await physics_frame
	for i in images:
		await physics_frame
	_fantomes.activer(false)
	fantome.se_montrer()
	fantome.global_position = Vector3(-60.0, 40.0, 25.0)
	var toujours := true
	for i in 60:
		await physics_frame
		toujours = toujours and _en_vue(fantome) > 0
	_verifier(toujours, "coupé %s : son corps part avec lui" % (
		"pendant l'annonce" if images < 0 else "%d images après l'annonce" % images))
	_fantomes.retirer(element)
	await physics_frame


# Combien de morceaux de ce fantôme sont visibles, et bien autour de lui.
func _en_vue(fantome: Node3D) -> int:
	var vus := 0
	for maille: MeshInstance3D in fantome.find_children("*", "MeshInstance3D", true, false):
		var milieu := maille.global_transform * maille.get_aabb().get_center()
		if maille.is_visible_in_tree() and milieu.distance_to(fantome.global_position) < PRES:
			vus += 1
	return vus


# Le plus grand côté de ce qu'on voit de lui.
func _taille(fantome: Node3D) -> float:
	var boite := AABB()
	for maille: MeshInstance3D in fantome.find_children("*", "MeshInstance3D", true, false):
		if maille.is_visible_in_tree():
			var morceau := maille.global_transform * maille.get_aabb()
			boite = morceau if boite.size == Vector3.ZERO else boite.merge(morceau)
	return boite.get_longest_axis_size()
