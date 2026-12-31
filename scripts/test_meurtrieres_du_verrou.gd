extends SceneTree
## =============================================================================
## test_meurtrieres_du_verrou.gd — Au grand siège, on tire des tours de la porte
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_meurtrieres_du_verrou.gd
## Le Verrou (banc du grand siège). Le pilote se tient devant chaque meurtrière des salles
## des tours de la porte (Marker3D « Meurtriere* », de outils/grand_siege/forteresse.py) et vise une
## cible à 60 m au dehors : il la voit, sa flèche la touche ; la flèche d'en face le touche
## aussi. Ni son corps ni celui d'un ennemi ne passe. Le clic droit tenu, la caméra passe
## dans l'embrasure ; la longue-vue regarde par là. Code 1 si échec.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Nuit := preload("res://scripts/grand_siege/nuit.gd")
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
	print("=== Meurtrières du Verrou : on tire de chacune, à 60 m ===")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if ligne.contains("[camera]") or ligne.contains("[meurtrieres]"):
			_lignes.append(ligne))
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	Nuit.sans_perte = true
	var banc := Banc.new()
	banc.avec_image = false
	root.add_child(banc)
	var nuit: Node3D = banc.nuit
	_heros = banc.heros
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(nuit).est_prete():
			break
	nuit.set_physics_process(false)  # l'heure est arrêtée
	var combat: Node = _heros.get_node("CombatJoueur")
	combat.intouchable = true
	var rig: Node3D = _heros.camera_rig
	var longue_vue: Node = banc.find_child("LongueVue", true, false)  # le banc n'en pose pas : test_meurtrieres.gd la vérifie
	var forteresse: Node3D = banc.find_child("Forteresse", true, false)
	var reperes := forteresse.find_children("Meurtriere*", "Marker3D", true, false)
	_verifier(reperes.size() == 4, "%d meurtrières : 2 par tour de la porte, devant et de flanc" % reperes.size())
	var cible: CharacterBody3D = nuit.creer_un_soldat(Vector3(0, 0.1, -30), "un essai")
	cible.set_physics_process(false)
	cible.set_process(false)
	var espace := _heros.get_world_3d().direct_space_state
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
			and dans and camera.distance_to(_heros.global_position + Vector3.UP * 1.6 + vers * 0.9) < 0.05 and (longue_vue == null or not vue_lv.is_empty() and vue_lv["collider"] == cible)
		if ok:
			touchees += 1
		else:
			rates.append("%s (%s) : %s « %s », flèche sur %s, retour %s (l'ennemi le voit : %s), corps %s/%s, caméra %s en %s, longue-vue sur %s" % [nom,
				repere.global_position, "" if pas_bouge else "le héros a bougé,", refus, _nom(vol), _nom(retour), vu_d_en_face, _nom(corps), _nom(corps_ennemi),
				dans, camera, _nom(vue_lv)])
		root.get_node("Debug").noter("meurtrieres", "%s en %s : cible à %.0f m %s" % [nom, repere.global_position,
			LOIN, "touchée, et le héros touchable" if ok else "MANQUÉE"])
	_verifier(rates.is_empty(), "Verrou, %d sur %d : de chaque meurtrière, la cible à 60 m est vue et touchée, le héros aussi ; les corps ne passent pas %s" % [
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
	var espace := _heros.get_world_3d().direct_space_state
	var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP * 200.0, point + Vector3.DOWN * 200.0,
		Calques.DECOR, [_heros.get_rid()]))
	return point if touche.is_empty() else touche["position"]
