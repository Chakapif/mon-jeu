extends SceneTree
## =============================================================================
## test_meteores.gd — La salve de météorites du dragon Cethiel
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_meteores.gd
## Le boss est posé sur une plate-forme en l'air (sol plat et sec).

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
	Catalogue.forcer_systeme("coups_plafonnes", false)  # la règle d'origine ; plafonnés : test_dragons_un_coup.gd
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("duel_dragons", false)  # Cethiel seule ; à deux : test_duel_dragons.gd
	var ancienne := current_scene.get_instance_id()
	reload_current_scene()
	while current_scene == null or current_scene.get_instance_id() == ancienne:
		await process_frame
	await _images(5)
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

	await _zones_et_delais()
	await _joueur_immobile()
	await _joueur_qui_sort()
	await _grille()
	await _mort_au_milieu()
	await _frequence()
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
	var zones: Array = _salve.zones.duplicate()
	_verifier(zones.size() == 5 and _salve.get_children().filter(
			func(n: Node) -> bool: return str(n.name).begins_with("ZoneMeteore")).size() == 5, "cinq zones dessinées")
	_verifier(zones[0].distance_to(_joueur.global_position) < 0.5, "la première sous le joueur")
	var justes := true
	for i in zones.size():
		justes = justes and zones[i].distance_to(zones[0]) <= 10.1
		for k in i:
			justes = justes and zones[i].distance_to(zones[k]) >= 2.9
	_verifier(justes, "à 10 m au plus, jamais l'une sur l'autre")
	_place = ARENE + Vector3(-40.0, 0.1, 40.0)  # à l'écart : on ne fait que mesurer
	_joueur.global_position = _place
	var temps := 0.0
	var impacts: Array[float] = []
	var vus := 0
	var autres := false
	while _salve.en_cours() and temps < 8.0:
		if _salve._impacts > vus:
			vus = _salve._impacts
			impacts.append(temps)
		autres = autres or not _boss.phase in [_boss.Phase.PAUSE, _boss.Phase.METEORES]
		_boss._physics_process(1.0 / 60.0)
		await physics_frame
		temps += 1.0 / 60.0
	_verifier(impacts.size() >= 4 and absf(impacts[0] - 5.0) < 0.1, "premier impact à 5 s (%s)" % [impacts])
	_verifier(impacts.size() >= 4 and absf(impacts[1] - impacts[0] - 0.3) < 0.05, "puis toutes les 0,3 s")
	_verifier(not autres, "aucune autre attaque pendant la salve")
	_verifier(_morts == 0, "hors des zones : vivant")


func _joueur_immobile() -> void:
	await _annoncer()
	var avant := _morts
	await _attendre(5.2)
	_verifier(_morts == avant + 1, "immobile : tué")


func _joueur_qui_sort() -> void:
	await _annoncer()
	await _attendre(1.0)
	var avant := _morts
	_joueur.global_position += Vector3(30.0, 0.0, 0.0)
	await _attendre(5.5)
	_verifier(_morts == avant and not _salve.en_cours(), "sorti des zones : sauvé, salve terminée")


# Tout autour des zones : on ne meurt nulle part en dehors du dessin.
func _grille() -> void:
	await _annoncer()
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
	await _attendre(4.5)  # la première météorite tombe déjà
	_combat.tuer()
	await _images(3)
	_verifier(not _salve.en_cours() and _salve.zones.is_empty() and _salve.get_child_count() == 0,
			"mort au milieu : plus de zones ni de météorites")


func _frequence() -> void:
	await _remettre()
	_salve._attaques = 0
	var pris := []
	for i in 4:
		pris.append(_salve.prendre_la_place())
	_verifier(pris == [false, false, false, true], "une attaque sur quatre %s" % [pris])
	_salve.annuler()


func _terrain_et_feu() -> void:
	await _remettre()
	_verifier(_salve._sec(_joueur.global_position, _joueur), "le sol sec est reconnu")
	_verifier(not _salve._sec(ARENE + Vector3(200.0, 0.0, 0.0), _joueur), "hors sol : refusé")
	var libres: Array[Vector3] = [_joueur.global_position]
	_verifier(_salve.issue(_joueur.global_position, libres), "une zone seule : on peut sortir")
	var feu := FauxDragon.new()
	feu.arcs = [FauxArc.new()]
	feu.add_to_group("dragon_attaques")
	for dragon in get_nodes_in_group("dragon_attaques"):
		dragon.remove_from_group("dragon_attaques")
	_scene.add_child(feu)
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
	await _attendre(0.5)
	_boss.etat = _boss.Etat.ATTAQUE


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
