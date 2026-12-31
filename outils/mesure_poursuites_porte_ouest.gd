extends SceneTree
## =============================================================================
## mesure_poursuites_porte_ouest.gd — Combien de poursuites restent collées à la porte ouest
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/mesure_poursuites_porte_ouest.gd -- [nombre] [graine]
## Carte d'essai. Le héros attend dans la cour, derrière la grande porte ouverte ; un squelette
## part d'une place tirée au hasard dehors et vient le chercher. Collé : au bout de DUREE_S, il
## n'est pas arrivé et n'a presque pas bougé pendant les dernières secondes. Écrit chaque
## poursuite collée (départ, place finale) et le total ; n'écrit aucun fichier.

const Apparition := preload("res://scripts/apparition.gd")
const DUREE_S := 8.0
const IMMOBILE_S := 2.0
const IMMOBILE_M := 0.4
const HEROS := Vector3(68.0, 0.0, -10.0)
const DEHORS := Rect2(42.0, -20.0, 12.0, 20.0)  # x, z : où l'on part

var _scene: Node
var _joueur: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _sol(point: Vector3) -> Vector3:
	var requete := PhysicsRayQueryParameters3D.create(Vector3(point.x, 100.0, point.z), Vector3(point.x, -50.0, point.z), 1)
	var exclus: Array[RID] = []
	for i in 20:
		requete.exclude = exclus
		var touche := root.world_3d.direct_space_state.intersect_ray(requete)
		if touche.is_empty():
			break
		if _scene.get_node("Terrain").is_ancestor_of(touche.collider):
			return touche.position + Vector3(0, 0.05, 0)
		exclus.append(touche.rid)
	return point


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	var nombre := int(mots[0]) if mots.size() > 0 else 130
	seed(int(mots[1]) if mots.size() > 1 else 1)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").personnage.invulnerable = true
	_scene = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_scene)
	_joueur = _scene.get_node("Player")
	for i in 30:
		await physics_frame
	var navigation: Node = _scene.get_node_or_null("NavigationEnnemis")
	var debut := Time.get_ticks_msec()
	while navigation != null and not navigation.est_prete() and Time.get_ticks_msec() - debut < 90000:
		await physics_frame
	var ennemis: Array = get_nodes_in_group("ennemis").filter(func(n: Node) -> bool: return n is CharacterBody3D)
	for autre: Node in ennemis:
		autre.process_mode = Node.PROCESS_MODE_DISABLED
	var e: CharacterBody3D = Apparition.creer("squelette_guerrier")
	e.position = Vector3(48.0, 0.0, -10.0)
	_scene.get_node("Ennemis").add_child(e)
	e.distance_detection = 10000.0
	e.distance_abandon = 0.0
	for i in 10:
		await physics_frame
	var porte: Node3D = null
	var chateau := get_first_node_in_group("chateau_cassable")
	if chateau != null and chateau.portes.has("GrandePorte"):
		porte = chateau.portes["GrandePorte"]
		if not porte.ouverte:
			porte.basculer()
	print("MESURE : %d poursuites, système chemins_ennemis %s, grande porte %s" % [nombre,
		"allumé" if Catalogue.systeme_actif("chemins_ennemis") else "éteint",
		"ouverte" if porte == null or porte.ouverte else "fermée"])
	var colles := 0
	var arrivees := 0
	for n in nombre:
		_joueur.global_position = _sol(HEROS)
		_joueur.velocity = Vector3.ZERO
		var depart := _sol(Vector3(randf_range(DEHORS.position.x, DEHORS.end.x), 0.0, randf_range(DEHORS.position.y, DEHORS.end.y)))
		e._changer_etat(e.Etat.REPOS)
		e.velocity = Vector3.ZERO
		e.global_position = depart
		e.poste = depart
		e.reset_physics_interpolation()
		e._changer_etat(e.Etat.POURSUITE)
		var places: Array[Vector3] = []
		var arrive := false
		for i in roundi(DUREE_S * 60.0):
			await physics_frame
			places.append(e.global_position)
			if Vector2(e.global_position.x - _joueur.global_position.x, e.global_position.z - _joueur.global_position.z).length() <= e.portee_attaque:
				arrive = true
				break
		if arrive:
			arrivees += 1
			continue
		var il_y_a: Vector3 = places[maxi(0, places.size() - roundi(IMMOBILE_S * 60.0))]
		if e.global_position.distance_to(il_y_a) < IMMOBILE_M:
			colles += 1
			print("   collé n° %d : parti de %s, arrêté en %s" % [n + 1, depart.snappedf(0.1), e.global_position.snappedf(0.01)])
	print("MESURE : %d collées sur %d poursuites, %d arrivées, %d encore en route" % [colles, nombre, arrivees, nombre - colles - arrivees])
	quit(0)
