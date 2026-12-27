extends SceneTree
## =============================================================================
## test_meteores.gd — La salve de météorites du dragon Cethiel
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_meteores.gd
## Le boss est posé sur une plate-forme en l'air (sol plat et sec).

const PRAIRIE := Vector3(30.0, 0.0, -20.0)
const ARENE := Vector3(-180.0, 60.0, -180.0)

var _echecs := 0
var _morts := 0  # la mort est suivie d'un retour immédiat : on la compte
var _scene: Node
var _boss: Node3D
var _salve: Node
var _joueur: CharacterBody3D
var _combat: Node
var _perso: Personnage
var _place := ARENE + Vector3(0.0, 0.1, 20.0)


class FauxDragon extends Node:
	var arcs: Array = []
	var _horloge := 0.0


class FauxArc extends RefCounted:
	var entier := INF  # heure où le mur est entièrement allumé


	func libre() -> bool:
		return false


	func menace(point: Vector3, _temps: float, _marge: float) -> bool:
		# Un anneau de feu fermé, à 7 m du joueur.
		return Vector2(point.x + 180.0, point.z + 160.0).length() >= 7.0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Météorites ===")
	for carte in ["jeu", "essai"]:
		var chemin: String = load("res://scripts/cartes.gd").CARTES[carte]["scene"]
		change_scene_to_file(chemin)
		while current_scene == null or current_scene.scene_file_path != chemin:
			await process_frame
		await _images(5)
		_verifier(Catalogue.systeme_actif("meteores_boss") == (carte == "essai"),
				"carte %s : météorites %s" % [carte, "allumées" if carte == "essai" else "éteintes"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	_scene = current_scene
	_perso = root.get_node("Joueur").personnage
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_perso.pv_change.connect(func(pv: int, _max: int) -> void: _morts += int(pv <= 0))
	_plateforme()
	var essai: Node = load("res://scenes/essais/boss_dragon.tscn").instantiate()
	essai.name = "BossDeTest"
	_scene.add_child(essai)
	await _images(5)
	_boss = essai.get_node("BossDragon")
	_boss.set_physics_process(false)
	_boss.circuit = PackedVector3Array()
	_salve = _boss.get_node("SalveMeteores")
	_boss._joueur = _joueur

	await _zones_et_delais()
	await _joueur_immobile()
	await _joueur_qui_sort()
	await _grille()
	await _mort_au_milieu()
	await _frequence()
	await _apres_le_mur()
	await _sur_sa_route()
	await _dragonnets()
	await _terrain_et_feu()

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _zones_et_delais() -> void:
	await _remettre()
	_verifier(_salve.lancer() and _boss.phase == _boss.Phase.METEORES, "le boss s'arrête pour cracher")
	var depart := _boss.global_position
	var boules := 0
	while _salve.etape == _salve.Etape.CRACHAT:
		boules = maxi(boules, _salve._craches)
		await physics_frame
	_verifier(boules >= 4 and _salve.etape == _salve.Etape.ANNONCE, "cinq boules crachées, puis l'annonce")
	_verifier(depart.distance_to(_boss.global_position) < 0.1, "immobile pendant le crachat")
	var temps := [0.0]
	var autres := false
	var places: Array[Vector3] = []
	var apparues: Array[float] = []
	var impacts: Array[float] = []
	var noter := func(_type: String, _touche: bool) -> void: impacts.append(temps[0])
	_boss.attaque_jugee.connect(noter)
	_perso.invulnerable = true
	_combat.stats.invincible = true  # on ne fait que mesurer
	while _salve.en_cours() and temps[0] < 8.0:
		if _salve.zones.size() > places.size():
			places = _salve.zones.duplicate()
			apparues.append(temps[0])
			if places.size() == 5:
				_verifier(_salve.get_children().filter(func(n: Node) -> bool:
						return str(n.name).begins_with("ZoneMeteore")).size() == 5, "cinq zones dessinées")
		autres = autres or not _boss.phase in [_boss.Phase.PAUSE, _boss.Phase.METEORES]
		_boss._physics_process(1.0 / 60.0)
		await physics_frame
		temps[0] += 1.0 / 60.0
	_boss.attaque_jugee.disconnect(noter)
	_combat.stats.invincible = false
	_perso.invulnerable = false
	_verifier(places.size() == 5 and places[0].distance_to(_joueur.global_position) < 0.5,
			"cinq zones, la première sous le joueur immobile")
	var justes := places.size() == 5 and impacts.size() == 5
	for k in places.size():
		justes = justes and places[k].distance_to(_joueur.global_position) <= 10.1
		for l in k:
			justes = justes and places[k].distance_to(places[l]) >= 1.4
	_verifier(justes, "à 10 m au plus, jamais l'une sur l'autre")
	var annonce := float(_salve._reglages["annonce"])
	for k in impacts.size():
		justes = justes and absf(impacts[k] - apparues[k] - annonce) < 0.1 \
				and absf(apparues[k] - k * float(_salve._reglages["intervalle"])) < 0.1
	_verifier(justes, "chacune explose %.1f s après être apparue (%s)" % [annonce, impacts])
	_verifier(not autres, "aucune autre attaque pendant la salve")


func _joueur_immobile() -> void:
	await _annoncer()
	var avant := _morts
	await _attendre(float(_salve._reglages["annonce"]) + 0.2)
	_verifier(_morts == avant + 1, "immobile : tué")


func _joueur_qui_sort() -> void:
	await _annoncer()
	# Toutes les zones sont là : il en sort.
	await _attendre(5 * float(_salve._reglages["intervalle"]) - 0.4)
	var avant := _morts
	_joueur.global_position += Vector3(30.0, 0.0, 0.0)
	await _attendre(5.5)
	_verifier(_morts == avant and not _salve.en_cours(), "sorti des zones : sauvé, salve terminée")


# Tout autour des zones : on ne meurt nulle part en dehors du dessin.
func _grille() -> void:
	await _annoncer()
	while _salve.zones.size() < 5 and _salve.en_cours():
		await physics_frame
	var fautes := 0
	var mortels := 0
	for x in range(-60, 61):
		for z in range(-60, 61):
			var point: Vector3 = _salve.zones[0] + Vector3(x * 0.25, 0.0, z * 0.25)
			for i in _salve.zones.size():
				if _salve.dans_la_zone(i, point):
					mortels += 1
					if Vector2(point.x - _salve.zones[i].x, point.z - _salve.zones[i].z).length() > 3.0:
						fautes += 1
	_verifier(mortels > 0 and fautes == 0, "zéro mort en dehors des zones dessinées")
	_salve.annuler()


func _mort_au_milieu() -> void:
	await _annoncer()
	await _attendre(float(_salve._reglages["annonce"]) - 0.5)  # la première météorite tombe déjà
	_combat.tuer()
	await _images(3)
	_verifier(not _salve.en_cours() and _salve.zones.is_empty() and _salve.get_child_count() == 0,
			"mort au milieu : plus de zones ni de météorites")


func _frequence() -> void:
	await _remettre()
	_salve._attaques = 0
	_salve._depuis_mur = INF
	_salve._depuis_salve = INF
	var pris := []
	for i in 4:
		pris.append(_salve.prendre_la_place())
	_verifier(pris == [false, false, false, true], "une attaque sur quatre %s" % [pris])
	_salve.annuler()


# Le mur du dragon volant s'allume : la salve part aussitôt, une fois par « repos_s ».
func _apres_le_mur() -> void:
	await _remettre()
	var dragon := _faux_dragon()
	var mur: FauxArc = dragon.arcs[0]
	mur.entier = 10.0
	_salve._depuis_salve = INF
	_salve._dernier_mur = 0.0
	dragon._horloge = 9.9
	_boss.temps = 3.0
	await _images(3)
	_verifier(_salve.prendre_la_place() == false, "mur annoncé, pas encore allumé : pas de salve")
	dragon._horloge = 10.0
	await _images(3)
	_verifier(_boss.temps <= 0.0 and _salve.prendre_la_place() and _salve.en_cours(),
			"mur allumé : la salve part tout de suite")
	_salve.annuler()
	mur.entier = 14.0
	dragon._horloge = 14.0
	await _images(3)
	_verifier(not _salve.prendre_la_place(), "le mur suivant arrive trop tôt : elle souffle")
	dragon.free()


# Il court tout droit : les zones paraissent devant lui, pas sous ses pieds.
func _sur_sa_route() -> void:
	await _remettre()
	for i in 90:
		_joueur.global_position += Vector3(0.0, 0.0, -5.0 / 60.0)
		_boss._course.suivre(_joueur.global_position, 1.0 / 60.0)
	_salve.lancer()
	while _salve.zones.is_empty() and _salve.en_cours():
		await physics_frame
	var devant: Vector3 = _salve.zones[0] - _joueur.global_position
	var voulu := 5.0 * float(_salve._reglages["annonce"])
	_verifier(absf(-devant.z - voulu) < 1.0 and absf(devant.x) < 0.5,
			"visée où il sera : %.1f m devant (%.1f attendus)" % [-devant.z, voulu])
	_salve.annuler()


func _dragonnets() -> void:
	await _annoncer()
	_combat.stats.invincible = true
	_boss.traque = true
	while _salve.en_cours():
		await physics_frame
	var petits := get_nodes_in_group("dragonnets")
	_verifier(petits.size() == int(_salve._reglages["dragonnets"]["par_salve"]),
			"les météorites laissent %d dragonnets" % petits.size())
	var petit: Node3D = petits[0]
	var taille := _hauteur(petit)
	_verifier(taille > 0.8 and taille < 2.5, "taille d'un petit dragon : %.1f m" % taille)
	# Sur le vrai terrain : l'arène du test n'est pas sur la carte des chemins.
	petit.global_position = _au_sol(PRAIRIE)
	_joueur.global_position = _au_sol(PRAIRIE + Vector3(0.0, 0.0, 8.0))
	var coups := [0]
	petit.coup_donne.connect(func() -> void: coups[0] += 1)
	await _attendre(4.0)
	_verifier(petit.est_vivant() and coups[0] > 0, "il vole jusqu'au joueur et mord (%d coups, à %.1f m, état %s)" % [
			coups[0], petit.global_position.distance_to(_joueur.global_position), petit.Etat.keys()[petit.etat]])
	_joueur.global_position = petit.global_position + Vector3(0.0, 0.0, 2.0)
	_verifier(not _joueur.test_move(_joueur.global_transform, Vector3(0.0, 0.0, -4.0)) \
			or _joueur.move_and_collide(Vector3(0.0, 0.0, -4.0), true).get_collider() != petit, "il ne retient pas le joueur")
	petit.subir_degats(100000)
	_verifier(not petit.est_vivant() and petit.butin.is_empty(), "il meurt, sans butin")
	_boss.etat = _boss.Etat.REPOS
	await _images(3)
	_verifier(get_nodes_in_group("dragonnets").all(func(d: Node) -> bool: return not d.est_vivant()),
			"le boss calmé ou mort, les autres tombent")
	await _attendre(3.5)
	_verifier(get_nodes_in_group("dragonnets").is_empty(), "leurs corps disparaissent")
	_combat.stats.invincible = false


func _hauteur(noeud: Node3D) -> float:
	var boite := AABB()
	for maille: MeshInstance3D in noeud.modele_racine.find_children("*", "MeshInstance3D", true, false):
		var ici: AABB = maille.global_transform * maille.get_aabb()
		boite = ici if boite.size == Vector3.ZERO else boite.merge(ici)
	return boite.size.y


func _faux_dragon() -> FauxDragon:
	var feu := FauxDragon.new()
	feu.arcs = [FauxArc.new()]
	for dragon in get_nodes_in_group("dragon_attaques"):
		dragon.remove_from_group("dragon_attaques")
	feu.add_to_group("dragon_attaques")
	_scene.add_child(feu)
	return feu


func _terrain_et_feu() -> void:
	await _remettre()
	_verifier(_salve._sec(_joueur.global_position, _joueur), "le sol sec est reconnu")
	_verifier(not _salve._sec(ARENE + Vector3(200.0, 0.0, 0.0), _joueur), "hors sol : refusé")
	var libres: Array[Vector3] = [_joueur.global_position]
	_verifier(_salve.issue(_joueur.global_position, libres), "une zone seule : on peut sortir")
	var feu := _faux_dragon()
	var cercle: Array[Vector3] = [_joueur.global_position]
	for i in 8:
		cercle.append(_joueur.global_position + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0) * 5.0)
	_verifier(not _salve.issue(_joueur.global_position, cercle), "enfermé par les zones et le feu : refusé")
	feu.free()


# Une salve jusqu'à l'apparition des zones.
func _annoncer() -> void:
	await _remettre()
	_salve.lancer()
	while _salve.etape == _salve.Etape.CRACHAT:
		await physics_frame


func _remettre() -> void:
	# Après une mort, la remise à neuf attend l'écran noir.
	var retour := get_first_node_in_group("retour_au_spawn")
	while retour != null and retour.en_cours():
		await physics_frame
	_salve.annuler()
	_boss.global_position = ARENE
	_boss.etat = _boss.Etat.ATTAQUE
	_boss.phase = _boss.Phase.PAUSE
	_boss.traque = true  # même loin, il ne lâche pas le combat
	_perso.restaurer_tout()
	_place = ARENE + Vector3(0.0, 0.1, 20.0)
	_joueur.global_position = _place
	_boss._course = _boss.CourseJoueur.new()
	_boss._course.suivre(_place, 1.0 / 60.0)
	await _attendre(0.5)
	_boss.etat = _boss.Etat.ATTAQUE


func _au_sol(point: Vector3) -> Vector3:
	var touche := root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			point + Vector3.UP * 20.0, point + Vector3.DOWN * 20.0, 1, [_joueur.get_rid()]))
	return touche.get("position", point) + Vector3.UP * 0.1


func _plateforme() -> void:
	var corps := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var forme := BoxShape3D.new()
	forme.size = Vector3(120.0, 1.0, 120.0)
	collision.shape = forme
	corps.add_child(collision)
	corps.position = ARENE + Vector3(0.0, -0.5, 0.0)
	_scene.add_child(corps)


func _attendre(secondes: float) -> void:
	await _images(int(secondes * 60.0))


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
