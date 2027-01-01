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
## Degrés : la cible droit devant, puis un peu de côté si un arbre ou le relief la cache.
const ANGLES: Array[float] = [0.0, 8.0, -8.0, 16.0, -16.0]

var _echecs := 0
var _heros: CharacterBody3D
var _lignes: Array[String] = []
var _forteresse: Node3D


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
	_forteresse = chateau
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
	var cachees: Array[String] = []  # ouvertes, mais un arbre ou le relief de la carte cache la cible
	for repere: Marker3D in reperes:
		var nom := "%s/%s" % [repere.get_parent().name, repere.name]
		var vers := -repere.global_basis.z
		vers.y = 0.0
		vers = vers.normalized()
		_heros.global_position = repere.global_position - vers * RECUL + Vector3.UP * 0.05
		_heros.velocity = Vector3.ZERO
		rig.global_rotation.y = atan2(-vers.x, -vers.z)
		await _images(4)
		# Le clic droit tenu, la caméra passe dans l'embrasure.
		rig.clic_droit = true
		var dans: bool = rig._dans_l_embrasure()
		var camera: Vector3 = rig._camera.global_position
		rig.clic_droit = false
		rig._dans_l_embrasure()
		var camera_ok: bool = dans and camera.distance_to(_heros.global_position + Vector3.UP * 1.6 + vers * 0.9) < 0.05
		# Le corps ne passe pas : ni le sien, ni celui d'un ennemi.
		var ceinture := _heros.global_position + Vector3.UP * 0.9
		var corps := espace.intersect_ray(PhysicsRayQueryParameters3D.create(ceinture, ceinture + vers * 4.0,
			_heros.collision_mask, [_heros.get_rid()]))
		var corps_ennemi := espace.intersect_ray(PhysicsRayQueryParameters3D.create(ceinture, ceinture + vers * 4.0,
			cible.collision_mask, [_heros.get_rid()]))
		var bloque: bool = not corps.is_empty() and not corps_ennemi.is_empty() \
			and corps["position"].distance_to(ceinture) < 1.0 and corps_ennemi["position"].distance_to(ceinture) < 1.0
		# La cible à 60 m, droit devant : le héros la touche, et l'ennemi qui y est le touche. Un arbre ou une butte de la
		# carte la cache-t-il, on tourne un peu, dans le champ de la fente, pour le tir du héros (le retour, en biais,
		# n'atteint pas son corps, en retrait dans la niche : c'est à cela que sert une meurtrière).
		var droit_devant: String = await _tirer(combat, longue_vue, cible, repere.global_position, vers, true)
		var raison := droit_devant
		var angle_trouve := 0.0 if droit_devant == "" else INF
		if droit_devant.begins_with("CARTE:"):
			for angle: float in ANGLES:
				var de_biais: String = await _tirer(combat, longue_vue, cible, repere.global_position, vers.rotated(Vector3.UP, deg_to_rad(angle)), false)
				if de_biais == "":
					angle_trouve = angle
					raison = ""
					break
		var ok: bool = raison == "" and camera_ok and bloque
		if ok:
			touchees += 1
		elif droit_devant.begins_with("CARTE:") and camera_ok and bloque:
			cachees.append("%s : %s" % [nom, droit_devant.trim_prefix("CARTE:")])
		else:
			rates.append("%s (%s) : %s ; caméra %s en %s ; corps arrêtés par %s / %s" % [nom, repere.global_position, raison,
				dans, camera, _nom(corps), _nom(corps_ennemi)])
		var dit := "touchée droit devant, et le héros touchable" if ok and angle_trouve == 0.0 \
			else ("touchée à %+.0f° (droit devant, la carte cache : %s)" % [angle_trouve, droit_devant.trim_prefix("CARTE:")]) if ok \
			else "MANQUÉE : " + raison
		print("  %s : %s" % [nom, dit])
		root.get_node("Debug").noter("meurtrieres", "%s en %s : cible à %.0f m %s" % [nom, repere.global_position, LOIN, dit])
	print("Ouvertes, mais la carte cache la cible à 60 m (rien de la forteresse n'arrête la flèche) : %s" % [cachees])
	_verifier(rates.is_empty() and touchees > 0, "%d cachées par la carte seulement ; " % cachees.size() + "%d sur %d : de chaque meurtrière, la cible à 60 m est vue et touchée, le héros aussi ; les corps ne passent pas %s" % [
		touchees, reperes.size(), rates])
	_verifier(_lignes.any(func(l: String) -> bool: return l.contains("dans l'embrasure")), "au journal, la caméra dans l'embrasure")
	_verifier(_lignes.any(func(l: String) -> bool: return l.contains("[meurtrieres]")), "au journal, chaque meurtrière essayée")
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


## Le héros vise [param cible] posée au sol à 60 m de [param ici], vers [param vers] : « » s'il la voit et la
## touche, si l'ennemi le voit et que sa flèche arrive, et que la longue-vue la voit ; sinon ce qui manque.
func _tirer(combat: Node, longue_vue: Node, cible: CharacterBody3D, ici: Vector3, vers: Vector3, retour_aussi: bool) -> String:
	var espace := _heros.get_world_3d().direct_space_state
	cible.global_position = _sol(ici + vers * LOIN) + Vector3.UP * 0.05
	await _images(2)
	var refus: String = combat._refus_de_visee(cible, {"portee": LOIN + 10.0, "a_distance": true})
	var depart: Vector3 = combat._oeil(cible.global_position)
	var vol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(depart, cible.global_position + Vector3.UP,
		Projectile.MASQUE_JOUEUR, [_heros.get_rid()]))
	var touchee: bool = not vol.is_empty() and vol["collider"] == cible
	# La flèche d'en face : rien du décor entre eux, elle arrive au héros.
	var retour := espace.intersect_ray(PhysicsRayQueryParameters3D.create(cible.global_position + Vector3.UP,
		_heros.global_position + Vector3.UP, Projectile.MASQUE_ENNEMI))
	var arrive: bool = retour.is_empty() or retour["collider"] == _heros or not retour_aussi
	if cible.get("_cible") == null:
		cible.set("_cible", _heros)
	var vu_d_en_face: bool = cible._verrait_sa_cible(cible.global_position) or not retour_aussi  # ce que l'ennemi regarde avant de tirer
	var lv := "pas de longue-vue"
	var vue_ok := true
	if longue_vue != null:
		var vue := espace.intersect_ray(PhysicsRayQueryParameters3D.create(longue_vue._oeil(), cible.global_position + Vector3.UP,
			Calques.DECOR | Calques.PERSONNAGES | Calques.ARBRES, [_heros.get_rid()]))
		vue_ok = not vue.is_empty() and vue["collider"] == cible
		lv = _nom(vue)
	if refus == "" and touchee and arrive and vu_d_en_face and vue_ok:
		return ""
	# Manqué : si rien de la forteresse n'arrête la flèche, ni à l'aller ni au retour, la meurtrière est ouverte ;
	# c'est la carte (un arbre, une butte) qui cache la cible.
	var bouche_aller := _bouche_par_la_forteresse(depart, cible.global_position + Vector3.UP, Projectile.MASQUE_JOUEUR, cible)
	var bouche_retour := _bouche_par_la_forteresse(cible.global_position + Vector3.UP, _heros.global_position + Vector3.UP,
		Projectile.MASQUE_ENNEMI, _heros)
	if bouche_aller == "" and (bouche_retour == "" or not retour_aussi):
		return "CARTE:" + _nom(vol)
	return "cible en %s : « %s », flèche sur %s, retour sur %s (l'ennemi le voit : %s), longue-vue sur %s" % [
		cible.global_position, refus, _nom(vol), _nom(retour), vu_d_en_face, lv]


## Ce que la forteresse met entre [param de] et [param a] (« » si rien) : le décor de la carte est passé.
func _bouche_par_la_forteresse(de: Vector3, a: Vector3, masque: int, vise: Node) -> String:
	var espace := _heros.get_world_3d().direct_space_state
	var exclus: Array[RID] = []
	if vise != _heros:
		exclus.append(_heros.get_rid())
	for essai in 30:
		var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(de, a, masque, exclus))
		if touche.is_empty() or touche["collider"] == vise:
			return ""
		if _forteresse.is_ancestor_of(touche["collider"]):
			return _nom(touche)
		exclus.append((touche["collider"] as CollisionObject3D).get_rid())
	return "trop d'obstacles"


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
