extends SceneTree
## =============================================================================
## test_maillages_pleins.gd — Le décor arrête des deux côtés : le héros n'y reste jamais pris
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_maillages_pleins.gd
## Un maillage à une seule face tient le héros qui se trouve au dos d'une de ses faces : le moteur
## refuse alors tout mouvement, sans dire contre quoi. Vu au bord du village du Nord, où l'on arrive
## après la quête 11. Le vrai héros, ses vraies touches : posé là, puis venu de tout autour ; et les
## places connues du nord-ouest. Aucun maillage de la carte ne doit plus n'arrêter que
## d'un côté. Enfin le filet (decoincer.gd) : la faute remise exprès, puis le héros enfoncé dans le sol
## du labyrinthe, à la place où celui du pilote est resté onze minutes, à côté de Talos. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const BORD := Vector3(95.262, 1.490, -366.984)
const PLACES := {
	"le nord-ouest": [Vector3(-98.52, 0.28, -102.77), Vector3(-102.22, 0.82, -103.11), Vector3(-100.48, 0.68, -102.19), Vector3(-102.65, 0.75, -105.36)],
}

var _nb := 0
var _echecs := 0
var _heros: CharacterBody3D
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _lancer() -> void:
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _lignes.append(t))
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	root.get_node("Sauvegarde").actif = false
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(120)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	root.get_node("Joueur").personnage.immortel = true
	_heros = get_first_node_in_group("joueur")
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	await _au_bord_du_village()
	await _les_places_connues()
	await _le_filet()
	await _sous_le_sol()
	_verifier(_nb >= 8, "tout a été vérifié : %d" % _nb)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _poser(ou: Vector3) -> void:
	_heros.velocity = Vector3.ZERO
	_heros.global_position = ou
	_heros.reset_physics_interpolation()


# Aux touches, dans huit sens, à la marche puis en sautant : vrai dès qu'il est à plus de 1,5 m.
func _sort(ici: Vector3) -> bool:
	for saute: bool in [false, true]:
		for k in 8:
			_heros.tourner(angle_difference(_heros.cap, k * TAU / 8.0))
			Input.action_press("avancer")
			for i in 45:
				if saute and i == 3:
					Input.action_press("sauter")
				elif i == 6:
					Input.action_release("sauter")
				await physics_frame
				if _heros.global_position.distance_to(ici) > 1.5:
					break
			Input.action_release("avancer")
			Input.action_release("sauter")
			if _heros.global_position.distance_to(ici) > 1.5:
				return true
	return false


func _sol(ou: Vector3) -> Variant:
	var rayon := PhysicsRayQueryParameters3D.create(ou + Vector3.UP * 12.0, ou + Vector3.DOWN * 12.0, _heros.collision_mask, [_heros.get_rid()])
	var touche := _heros.get_world_3d().direct_space_state.intersect_ray(rayon)
	return touche["position"] if not touche.is_empty() else null


# Le pays du Nord se pose quand on s'en approche.
func _le_village_est_la() -> bool:
	_poser(BORD + Vector3(-15.0, 3.0, 2.0))
	for i in 60 * 120:
		await physics_frame
		OS.delay_msec(2)  # il se lit en tâche de fond : le temps vrai compte
		if i % 60 != 59:
			continue
		if _maillage_du_village() != null and _sol(BORD) != null:
			return true
		_poser(BORD + Vector3(-15.0, 3.0, 2.0))  # pas encore de sol : il tomberait
	return false


func _maillage_du_village() -> ConcavePolygonShape3D:
	for lieu in get_nodes_in_group("decors_de_lieu"):
		if lieu.name == "Village":
			for forme: CollisionShape3D in lieu.find_children("*", "CollisionShape3D", true, false):
				if forme.shape is ConcavePolygonShape3D:
					return forme.shape
	return null


func _au_bord_du_village() -> void:
	print("\n-- Le bord du village du Nord --")
	_verifier(await _le_village_est_la(), "le village est posé")
	_poser(BORD)
	await _images(20)
	_verifier(await _sort(_heros.global_position), "posé là où le héros du pilote restait : il en sort aux touches")
	var pris: Array = []
	var venues := 0
	for i in 40:
		for loin: float in [4.0, 9.0]:
			var de: Variant = _sol(BORD + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 40.0) * loin)
			if de == null:
				continue
			venues += 1
			_poser(de + Vector3.UP * 0.1)
			await _images(10)
			var vers := BORD - _heros.global_position
			_heros.tourner(angle_difference(_heros.cap, atan2(vers.x, vers.z)))
			Input.action_press("avancer")
			await _images(70)
			Input.action_release("avancer")
			await _images(5)
			var la := _heros.global_position
			if not await _sort(la):
				pris.append(la.snappedf(0.01))
	_verifier(venues >= 60 and pris.is_empty(), "venu de tout autour, %d fois : jamais pris %s" % [venues, pris])


func _les_places_connues() -> void:
	print("\n-- Les places connues --")
	var restes: Array = []
	for forme: CollisionShape3D in current_scene.find_children("*", "CollisionShape3D", true, false):
		if forme.shape is ConcavePolygonShape3D and not forme.shape.backface_collision and not forme.has_meta(&"une_face") and forme.get_parent().name != &"Sol":
			restes.append(str(current_scene.get_path_to(forme)))
	_verifier(restes.is_empty(), "hors du grand sol, aucun maillage de la carte n'arrête que d'un côté : %d restent %s" % [restes.size(), restes.slice(0, 5)])
	for ou: String in PLACES:
		var pris: Array = []
		for place: Vector3 in PLACES[ou]:
			_poser(place + Vector3.UP * 0.02)
			await _images(15)
			if not await _sort(_heros.global_position):
				pris.append(place)
		_verifier(pris.is_empty(), "%s : il sort de chacune des %d places %s" % [ou, PLACES[ou].size(), pris])


func _sous_le_sol_place(ou: Vector3, quoi: String) -> void:
	_poser(ou)
	await _images(60)
	var la := _heros.global_position
	_verifier(la.y > ou.y + 0.5 and await _sort(la), "%s : remonté de %.1f m, il repart" % [quoi, la.y - ou.y])


func _sous_le_sol() -> void:
	print("\n-- Enfoncé dans le sol --")
	_poser(Vector3(-30.0, 2.0, 150.0))
	await _images(60)
	await _sous_le_sol_place(_heros.global_position + Vector3.DOWN * 1.1, "sur la carte d'essai")
	var passage := PassageMonde.de(_heros)
	passage.partir(_heros, "labyrinthe")
	for i in 1800:
		await physics_frame
		if passage.nom == "labyrinthe" and not passage._en_route:
			break
	await _images(60)
	await _sous_le_sol_place(Vector3(2010.6, 10.9, -1088.1), "dans le labyrinthe")


# La faute remise exprès : le filet doit la voir, et le remettre à côté.
func _le_filet() -> void:
	print("\n-- Le filet, si cela arrive encore --")
	_verifier(await _le_village_est_la(), "le village est posé")
	var maillage := _maillage_du_village()
	maillage.backface_collision = false
	_poser(BORD)
	await _images(20)
	_lignes.clear()
	var ici := _heros.global_position
	Input.action_press("avancer")
	for i in 60 * 5:
		await physics_frame
		if _heros.global_position.distance_to(ici) > 0.3:
			break
	Input.action_release("avancer")
	_verifier(_heros.global_position.distance_to(ici) > 0.3 and _lignes.any(func(l: String) -> bool: return "coincé" in l and "remis" in l),
		"tenu dans les huit sens, il est remis à côté : %s" % [_lignes.filter(func(l: String) -> bool: return "coincé" in l).slice(0, 1)])
	maillage.backface_collision = true
