extends Node3D
## =============================================================================
## voute.gd — Les pierres de la voûte qui tombent quand le roi ébranle la salle
## =============================================================================
## Une à une, là où se trouve le héros, un peu en avant s'il court. Chacune s'annonce au sol
## (choc.gd, « gerbe ») et se voit tomber. Pendant ce temps, le roi ne frappe pas.
##     voute.s_ebranler(regles["ebranler"], heros)

signal finie

const CHOC := preload("res://scenes/effets_zone/choc.tscn")
const LueurDAnnonce := preload("res://scripts/lieux/lueur_d_annonce.gd")

## Fonction (dessous: Callable, part: float) qui blesse les héros pris dessous.
var blesser: Callable
var salle_m := 9.0
var tombees := 0
var lueur := {}  # voir lueur_d_annonce.gd

var _reglage: Dictionary
var _heros: Node3D
var _a_tomber := 0
var _prochaine := 0.0
var _pierres: Array[Dictionary] = []  # centre, reste, effet


func s_ebranler(reglage: Dictionary, heros: Node3D) -> void:
	_reglage = reglage
	_heros = heros
	_a_tomber = int(reglage["pierres"])
	_prochaine = 0.0


func en_cours() -> bool:
	return _a_tomber > 0 or not _pierres.is_empty()


## Vrai si une pierre annoncée va tomber là.
func touche(point: Vector3) -> bool:
	return _pierres.any(func(p: Dictionary) -> bool: return _dessous(point, p["centre"]))


## Secondes avant la première qui tombe, INF s'il n'y en a pas.
func tombe_dans() -> float:
	return INF if _pierres.is_empty() else float(_pierres[0]["reste"])


func annuler() -> void:
	_a_tomber = 0
	for pierre in _pierres:
		if is_instance_valid(pierre["effet"]):
			pierre["effet"].annuler()
		if is_instance_valid(pierre["lueur"]):
			pierre["lueur"].finir()
	_pierres.clear()


func _physics_process(delta: float) -> void:
	if not en_cours():
		return
	_prochaine -= delta
	if _a_tomber > 0 and _prochaine <= 0.0:
		if not is_instance_valid(_heros):
			_a_tomber = 0
		else:
			_annoncer_une_pierre()
	var annonce: float = _reglage["annonce_s"]
	for pierre in _pierres:
		pierre["reste"] -= delta
		pierre["effet"].suivre(clampf(1.0 - pierre["reste"] / annonce, 0.0, 1.0))
		pierre["lueur"].suivre(1.0 - pierre["reste"] / annonce)
	while not _pierres.is_empty() and float(_pierres[0]["reste"]) <= 0.0:
		var tombee: Dictionary = _pierres.pop_front()
		tombees += 1
		tombee["effet"].frapper()
		tombee["lueur"].finir()
		get_node("/root/Sons").jouer("rocher_casse", tombee["centre"])
		blesser.call(_dessous.bind(tombee["centre"]), float(_reglage["degats_part"]))
	if not en_cours():
		finie.emit()


func _annoncer_une_pierre() -> void:
	_a_tomber -= 1
	_prochaine = _reglage["espace_s"]
	var ou := to_local(_heros.global_position + _heros.velocity * float(_reglage["devance_s"]))
	ou.y = 0.0
	ou = ou.limit_length(salle_m - 1.0)
	var effet: Node3D = CHOC.instantiate()
	effet.boss = "pierre"
	effet.geste = "esquiver"
	effet.forme = "gerbe"
	effet.tombe_de = Vector3.UP  # de la voûte : tout droit
	effet.relief = effet.relief_du_monde(self)
	add_child(effet)
	var centre := to_global(ou)
	var rond: Array = effet.rond(float(_reglage["rayon_m"]))
	effet.annoncer(Transform3D(Basis.IDENTITY, centre), rond[0], rond[1], centre)
	_pierres.append({"centre": centre, "reste": float(_reglage["annonce_s"]), "effet": effet,
		"lueur": LueurDAnnonce.poser(self, [centre], float(_reglage["rayon_m"]), lueur, false)})


func _dessous(point: Vector3, centre: Vector3) -> bool:
	var ecart := point - centre
	return absf(ecart.y) < 2.5 and Vector2(ecart.x, ecart.z).length() <= float(_reglage["rayon_m"])
