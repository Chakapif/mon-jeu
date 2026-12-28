extends Node3D
## =============================================================================
## meteorites.gd — Qui fait tomber les météorites, et où
## =============================================================================
## Système « meteorites » (data/systemes.json), réglages dans
## data/meteorites.json : chaque carte peut avoir les siens.
##  - « toutes_les_s » : une météorite de temps en temps, près d'un joueur mais
##    « a_l_ecart » du départ et du château ; 0 = jamais. Aucune pendant une vague
##    ou un combat de boss.
##  - /meteorite : une tout de suite, à quelques pas ; /meteorite ici : sur soi.
##  - pour un autre système : nœud du groupe "meteorites", faire_tomber(point).

const Meteorite := preload("res://scripts/meteorite.gd")
const Calques := preload("res://scripts/calques.gd")
const Commandes := "res://scripts/commandes_terminal.gd"
const PENTE_MAX := 0.85  # hauteur de la normale du sol : en dessous, trop penché

var tirage := RandomNumberGenerator.new()

var _attente := 0.0


func _ready() -> void:
	set_physics_process(false)
	if not Catalogue.systeme_actif("meteorites"):
		return
	add_to_group("meteorites")
	tirage.randomize()
	# Le terminal de test est un autre système : sans lui, rien à déclarer.
	if ResourceLoader.exists(Commandes):
		(load(Commandes) as GDScript).ajouter("meteorite",
				"fait tomber une météorite près de toi (ici : sur toi)", commande)
	_attente = float(_reglage("toutes_les_s"))
	set_physics_process(_attente > 0.0)


## Une météorite sur ce point du sol. Renvoie la chute (meteorite.gd).
func faire_tomber(centre: Vector3, options := {}) -> Node3D:
	return Meteorite.lancer(self, centre, options)


## Un point de sol dégagé, entre deux distances de [param autour] ; null si rien.
func point_libre(autour: Vector3, de: float, a: float) -> Variant:
	for essai in 40:
		var point = sol_degage(autour + Vector3.FORWARD.rotated(Vector3.UP, tirage.randf() * TAU)
				* tirage.randf_range(de, a))
		if point != null:
			return point
	return null


## Le sol sous ce point, s'il est au sec, presque plat, à ciel ouvert et sans obstacle.
func sol_degage(point: Vector3) -> Variant:
	var espace := get_world_3d().direct_space_state
	var joueurs: Array[RID] = []
	for joueur: CollisionObject3D in get_tree().get_nodes_in_group("joueur"):
		joueurs.append(joueur.get_rid())
	var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
			point + Vector3.UP * 60.0, point + Vector3.DOWN * 20.0, Calques.DECOR, joueurs))
	if sol.is_empty() or sol["normal"].y < PENTE_MAX or absf(sol["position"].y - point.y) > 4.0 \
			or sol["position"].y < float(_reglage("niveau_eau")):
		return null
	var forme := CylinderShape3D.new()
	forme.radius = float(_reglage("rayon_m")) * 0.6
	forme.height = 2.0
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = forme
	requete.transform.origin = sol["position"] + Vector3.UP * 2.6  # au-dessus du relief
	requete.collision_mask = Calques.OBSTACLES
	requete.exclude = joueurs
	return sol["position"] if espace.intersect_shape(requete, 1).is_empty() else null


## Vrai si ce point est assez loin des endroits à laisser tranquilles.
func a_l_ecart(point: Vector3) -> bool:
	for lieu in _reglage("a_l_ecart"):
		if Vector2(point.x - float(lieu["x"]), point.z - float(lieu["z"])).length() < float(lieu["rayon"]):
			return false
	return true


func commande(arguments: PackedStringArray) -> String:
	var joueur := _un_joueur()
	if joueur == null:
		return "Personne sur la carte."
	var ici := not arguments.is_empty() and arguments[0].to_lower() == "ici"
	var point = sol_degage(joueur.global_position) if ici else _pres_de(joueur)
	if point == null:
		get_node("/root/Debug").noter("météorites", "demandée, mais aucun sol dégagé autour du joueur")
		return "Pas de place pour une météorite : va sur un terrain dégagé."
	faire_tomber(point)
	return "Une météorite tombe !"


func _physics_process(delta: float) -> void:
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = float(_reglage("toutes_les_s"))
	var joueur := _un_joueur()
	if joueur == null or not a_l_ecart(joueur.global_position) or _combat_en_cours():
		return
	var point = _pres_de(joueur)
	if point != null and a_l_ecart(point):
		faire_tomber(point)


func _pres_de(joueur: Node3D) -> Variant:
	return point_libre(joueur.global_position, float(_reglage("distance_min_m")), float(_reglage("distance_max_m")))


func _combat_en_cours() -> bool:
	return get_tree().get_nodes_in_group("vagues").any(func(v: Node) -> bool: return v.en_cours()) \
			or get_tree().get_nodes_in_group("boss").any(
				func(b: Node) -> bool: return b.has_method("en_combat") and b.en_combat())


# Un joueur debout, au hasard s'il y en a plusieurs.
func _un_joueur() -> Node3D:
	var debout := get_tree().get_nodes_in_group("joueur").filter(func(j: Node) -> bool:
		var combat := j.get_node_or_null("CombatJoueur")
		return combat == null or combat.est_vivant())
	return debout[tirage.randi() % debout.size()] if not debout.is_empty() else null


func _reglage(cle: String) -> Variant:
	return Catalogue.reglages_meteorites()[cle]
