extends Node
## =============================================================================
## jamais_ecrase.gd — Un grand corps posé sur le héros ne l'enfonce pas dans le sol
## =============================================================================
## Posé sur le héros par player.gd (système « decoincer »). Le corps qu'on vise sur un boss suit son
## image : quand il tombe, s'agenouille ou se pose, ce corps arrive d'un coup sur le héros, et le
## moteur les sépare en poussant le héros là où il peut, même sous le sol (Talos, 31/12). Ici, un
## corps qui se retrouve sur lui cesse de le pousser, le temps qu'ils ne se touchent plus : il en
## sort en marchant. Un ennemi qui marche (il a son masque de collision) garde ses contacts, sauf s'il
## vient de l'enfoncer : le héros revient alors où il était. Rien d'autre ne change : ni les coups, ni la place où on le frappe.

const PERSONNAGES := 2    # la couche des corps qu'on vise
const PRES_M := 25.0
const DEDANS_M := 0.15    # plus que ce qu'un pas laisse : il ne peut pas y être entré en marchant
const POUSSE_M := 0.12    # descendu d'autant en une image, sans tomber : on l'a poussé
const TOUCHE_M := 0.08    # séparés à l'instant par le moteur : ils se touchent encore
const PENTE := 0.5        # par-dessus lui : son milieu plus haut que la moitié de leur écart à plat
const EN_PLEIN_M := 0.5   # le milieu du héros est dans le corps, pas seulement son bord
const RAYON := 0.35
const HAUTEURS := [0.35, 0.85, 1.35]  # sa capsule, de bas en haut

var _heros: CharacterBody3D
var _laisses: Array[CollisionObject3D] = []
var _avant := Vector3.INF
var _au_sol := false


func _init() -> void:
	name = "JamaisEcrase"
	process_physics_priority = -100  # avant son pas


func _ready() -> void:
	_heros = get_parent() as CharacterBody3D


func _physics_process(_delta: float) -> void:
	if _heros == null:
		return
	var ici := _heros.global_position
	var pousse := _au_sol and _avant != Vector3.INF and ici.y < _avant.y - POUSSE_M and _heros.velocity.y > -1.0 \
		and Vector2(ici.x - _avant.x, ici.z - _avant.z).length() < 0.5 and not _heros.is_on_floor()
	# Descendu d'un coup sans que personne ne le touche : son sol a bougé (le dos du Ver qui rue).
	pousse = pousse and _touche_par_un_corps(ici)
	if pousse:
		_heros.global_position = _avant
		ici = _avant
	for corps in get_tree().get_nodes_in_group("ennemis"):
		if corps is CollisionObject3D and corps.collision_layer & PERSONNAGES and corps not in _laisses \
				and (pousse or corps.collision_mask == 0) and corps.global_position.distance_squared_to(ici) < PRES_M * PRES_M \
				and _enfonce(corps, ici, true) > (-RAYON if pousse else DEDANS_M):
			_laisses.append(corps)
			_heros.add_collision_exception_with(corps)
	for i in range(_laisses.size() - 1, -1, -1):
		if not is_instance_valid(_laisses[i]):
			_laisses.remove_at(i)
		elif not _laisses[i].is_inside_tree() or _enfonce(_laisses[i], ici) < -0.05:
			_heros.remove_collision_exception_with(_laisses[i])
			_laisses.remove_at(i)
	_avant = ici
	_au_sol = _heros.is_on_floor() or pousse


func _touche_par_un_corps(ici: Vector3) -> bool:
	return get_tree().get_nodes_in_group("ennemis").any(func(corps: Node) -> bool:
		return corps is CollisionObject3D and corps.collision_layer & PERSONNAGES and corps not in _laisses \
			and corps.global_position.distance_squared_to(ici) < PRES_M * PRES_M and _enfonce(corps, ici, true) > -TOUCHE_M)


# De combien le héros, en [param ici], est dans ce corps (m) ; négatif : l'écart qui les sépare. -INF si
# [param du_dessus] et que ce corps ne vient pas par-dessus lui, ni en plein sur lui : à côté, il
# l'arrête comme avant (un nœud de racines sur le dos du Ver).
func _enfonce(corps: CollisionObject3D, ici: Vector3, du_dessus := false) -> float:
	var plus := -INF
	var vers_lui := Vector3.ZERO
	for forme in corps.get_children():
		if not forme is CollisionShape3D or forme.disabled or forme.shape == null:
			continue
		var vers: Transform3D = forme.global_transform.affine_inverse()
		for haut: float in HAUTEURS:
			var dedans := RAYON - _loin_de(forme.shape, vers * (ici + Vector3.UP * haut))
			if dedans > plus:
				plus = dedans
				vers_lui = ici + Vector3.UP * haut - forme.global_position
	if du_dessus and plus < EN_PLEIN_M and vers_lui.y > -PENTE * Vector2(vers_lui.x, vers_lui.z).length():
		return -INF
	return plus


# La distance d'un point à la surface d'une forme simple, négative dedans.
static func _loin_de(forme: Shape3D, p: Vector3) -> float:
	if forme is SphereShape3D:
		return p.length() - forme.radius
	if forme is CapsuleShape3D:
		var demi: float = maxf(forme.height / 2.0 - forme.radius, 0.0)
		return (p - Vector3.UP * clampf(p.y, -demi, demi)).length() - forme.radius
	if forme is CylinderShape3D:
		return maxf(Vector2(p.x, p.z).length() - forme.radius, absf(p.y) - forme.height / 2.0)
	if forme is BoxShape3D:
		var d: Vector3 = p.abs() - forme.size / 2.0
		return maxf(d.x, maxf(d.y, d.z))
	return INF
