extends SceneTree
## =============================================================================
## test_meurtrieres.gd — On tire de chaque meurtrière, et l'on peut y être touché
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_meurtrieres.gd
## Forteresse du Nord, carte d'essai. Le pilote se tient devant chaque meurtrière
## (Marker3D « Meurtriere* », posés par outils/chateau_nord/forteresse.py) et vise une
## cible à 60 m au dehors : il la voit, sa flèche la touche ; la flèche d'en face le touche
## aussi. Ni son corps ni celui d'un ennemi ne passe. Le clic droit tenu, la caméra passe
## dans l'embrasure ; la longue-vue regarde par là. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Calques := preload("res://scripts/calques.gd")
const Projectile := preload("res://scripts/projectile.gd")
const LOIN := 60.0  # m : la cible, au dehors
const RECUL := 0.5  # m : le héros, devant l'ébrasement

var _echecs := 0
var _heros: CharacterBody3D
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print("[OK]    " if condition else "[ECHEC] ", texte)
	_echecs += int(not condition)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _lancer() -> void:
	print("=== Meurtrières : on tire de chacune, à 60 m ===")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if ligne.contains("[camera]") or ligne.contains("[meurtrieres]"):
			_lignes.append(ligne))
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"]:
			break
	await _images(30)
	_heros = current_scene.get_node("Player")
	var combat: Node = _heros.get_node("CombatJoueur")
	combat.intouchable = true
	var rig: Node3D = _heros.camera_rig
	var longue_vue: Node = current_scene.get_node_or_null("LongueVue")
	var chateau: Node3D = current_scene.get_node("Chateau")
	var reperes := chateau.find_children("Meurtriere*", "Marker3D", true, false)
	_verifier(reperes.size() == 25, "%d meurtrières : 2 par tour carrée (7), 3 à la grande porte, 2 par tour d'angle (4)" % reperes.size())
	var cible := Apparition.creer("squelette_guerrier")
	cible.set_meta("poste_bulle", true)
	current_scene.add_child(cible)
	cible.set_physics_process(false)
	cible.set_process(false)
	var espace := (current_scene as Node3D).get_world_3d().direct_space_state
	var rates: Array[String] = []
	var touchees := 0
	for repere: Marker3D in reperes:
		var nom := "%s/%s" % [repere.get_parent().name, repere.name]
		var vers := -repere.global_basis.z
		vers.y = 0.0
		vers = vers.normalized()
		_heros.global_position = repere.global_position - vers * RECUL + Vector3.UP * 0.05
		_heros.velocity = Vector3.ZERO
		rig.global_rotation.y = atan2(-vers.x, -vers.z)
		var pied := _sol(repere.global_position + vers * LOIN)
		cible.global_position = pied + Vector3.UP * 0.05
		await _images(4)
		var pas_bouge := _heros.global_position.distance_to(repere.global_position - vers * RECUL) < 0.3
		# On voit, et la flèche touche.
		var refus: String = combat._refus_de_visee(cible, {"portee": LOIN + 10.0, "a_distance": true})
		var depart: Vector3 = combat._oeil(cible.global_position)
		var vol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(depart, cible.global_position + Vector3.UP,
			Projectile.MASQUE_JOUEUR, [_heros.get_rid()]))
		var touchee: bool = not vol.is_empty() and vol["collider"] == cible
		# La flèche d'en face, elle, arrive jusqu'au héros (rien du décor entre eux).
		var retour := espace.intersect_ray(PhysicsRayQueryParameters3D.create(cible.global_position + Vector3.UP,
			_heros.global_position + Vector3.UP, Projectile.MASQUE_ENNEMI))
		# Le corps ne passe pas : ni le sien, ni celui d'un ennemi.
		var ceinture := _heros.global_position + Vector3.UP * 0.9
		var corps := espace.intersect_ray(PhysicsRayQueryParameters3D.create(ceinture, ceinture + vers * 4.0,
			_heros.collision_mask, [_heros.get_rid()]))
		var corps_ennemi := espace.intersect_ray(PhysicsRayQueryParameters3D.create(ceinture, ceinture + vers * 4.0,
			cible.collision_mask, [_heros.get_rid()]))
		# Le clic droit tenu, la caméra passe dans l'embrasure ; la longue-vue y regarde aussi.
		rig.clic_droit = true
		var dans: bool = rig._dans_l_embrasure()
		var camera: Vector3 = rig._camera.global_position
		rig.clic_droit = false
		rig._dans_l_embrasure()
		var oeil_lv: Vector3 = longue_vue._oeil() if longue_vue != null else Vector3.ZERO
		var vue_lv := espace.intersect_ray(PhysicsRayQueryParameters3D.create(oeil_lv, cible.global_position + Vector3.UP,
			Calques.DECOR | Calques.PERSONNAGES | Calques.ARBRES, [_heros.get_rid()]))
		if cible.get("_joueur") == null:
			cible.set("_joueur", _heros)
		var vu_d_en_face: bool = cible._verrait_joueur(cible.global_position)  # ce que l'ennemi regarde avant de tirer
		var ok: bool = pas_bouge and refus == "" and touchee and retour.is_empty() and vu_d_en_face and not corps.is_empty() and not corps_ennemi.is_empty() \
			and dans and camera.distance_to(_heros.global_position + Vector3.UP * 1.6 + vers * 0.9) < 0.05 and not vue_lv.is_empty() and vue_lv["collider"] == cible
		if ok:
			touchees += 1
		else:
			rates.append("%s (%s) : %s « %s », flèche sur %s, retour %s (l'ennemi le voit : %s), corps %s/%s, caméra %s en %s, longue-vue sur %s" % [nom,
				repere.global_position, "" if pas_bouge else "le héros a bougé,", refus, _nom(vol), _nom(retour), vu_d_en_face, _nom(corps), _nom(corps_ennemi),
				dans, camera, _nom(vue_lv)])
		root.get_node("Debug").noter("meurtrieres", "%s en %s : cible à %.0f m %s" % [nom, repere.global_position,
			LOIN, "touchée, et le héros touchable" if ok else "MANQUÉE"])
	_verifier(rates.is_empty(), "%d sur %d : de chaque meurtrière, la cible à 60 m est vue et touchée, le héros aussi ; les corps ne passent pas %s" % [
		touchees, reperes.size(), rates])
	_verifier(_lignes.any(func(l: String) -> bool: return l.contains("dans l'embrasure")), "au journal, la caméra dans l'embrasure")
	_verifier(_lignes.any(func(l: String) -> bool: return l.contains("[meurtrieres]")), "au journal, chaque meurtrière essayée")
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _nom(touche: Dictionary) -> String:
	if touche.is_empty():
		return "rien"
	var corps := touche["collider"] as CollisionObject3D
	var forme: Node = corps.shape_owner_get_owner(corps.shape_find_owner(touche["shape"])) as Node if corps != null else null
	return "%s/%s en %s" % [touche["collider"].name, forme.name if forme != null else "?", touche["position"]]


func _sol(point: Vector3) -> Vector3:
	var espace := (current_scene as Node3D).get_world_3d().direct_space_state
	var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP * 200.0, point + Vector3.DOWN * 200.0,
		Calques.DECOR, [_heros.get_rid()]))
	return point if touche.is_empty() else touche["position"]
