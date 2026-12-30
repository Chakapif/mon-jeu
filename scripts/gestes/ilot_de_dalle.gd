extends AnimatableBody3D
## =============================================================================
## ilot_de_dalle.gd — Un groupe de morceaux détaché de sa dalle, qui flotte d'un bloc
## =============================================================================
## Créé et avancé par dalle_en_morceaux.gd. Il se balance lentement, chacun à son rythme, et
## s'enfonce en penchant un peu sous le poids de celui qui y marche ; il remonte ensuite, et ne
## tombe jamais tout seul. Le reste est du Godot ordinaire : un AnimatableBody3D porte les
## CharacterBody3D posés dessus.
##
## Son repère est celui de la dalle au repos : ce qu'on lui donne en enfant bouge avec lui.

## [param corps] vient de se poser dessus. [param fort] : la vitesse donnée à l'îlot, en m/s.
signal foule(corps: Node3D, fort: float)

const DEFAUTS := {
	"derive_m": 0.3,           # de chaque côté
	"hauteur_m": 0.15,         # vers le haut, puis vers le bas
	"penche_deg": 1.2,
	"periode_s": [6.0, 9.0],
	"depart_s": 2.5,           # pour prendre son balancement
	"ecart_min_m": 0.15,       # ce qui reste au moins entre deux morceaux de sol
	"surface_m2": 15.0,        # un îlot de cette taille, sous un poids de 1 (le héros)...
	"enfonce_m": 0.18,         # ... s'enfonce de tant
	"penche_poids_deg": 1.8,   # ... et penche de tant, le poids au bord
	"enfonce_max_m": 0.7,
	"penche_max_deg": 5.0,     # tout compris
	"raideur": 3.5,            # plus grand : il répond plus vite
	"amorti": 0.5,             # à 1, il revient sans osciller
	"choc_m_s": 0.35           # la vitesse que lui donne le héros en y tombant
}

## Ses morceaux, et leur surface en m².
var numeros: PackedInt32Array
var surface := 0.0

var _dalle: Node3D
var _reglages: Dictionary
var _centre := Vector3.ZERO
var _rayon := 1.0
var _sens := 0.0                  # la direction de son balancement
var _rythmes: Array[float] = []   # ce que chaque mouvement parcourt, en radians par seconde
var _departs: Array[float] = []
var _derive := 0.0
var _temps := 0.0
var _part := 0.0                  # de 0 à 1 : il a pris son balancement
var _repris := 0.0                # de 0 à 1 : il a oublié la place où il a commencé
var _ancien_decale := Vector3.ZERO
var _ancien_tour := Vector3.ZERO  # axe × angle, comme tous les « tours » d'ici
var _enfonce := 0.0
var _enfonce_v := 0.0
var _penche := Vector3.ZERO
var _penche_v := Vector3.ZERO
var _sur_lui := {}                # corps -> true


## [param ancien] : l'îlot dont il se détache, s'il y en a un ; il part de la même place.
func _init(dalle: Node3D, groupe: PackedInt32Array, reglages: Dictionary, ancien: AnimatableBody3D = null) -> void:
	_dalle = dalle
	_reglages = DEFAUTS.merged(reglages, true)
	sync_to_physics = false  # la dalle le fait avancer avant les corps, à chaque pas
	collision_layer = dalle.collision_layer
	collision_mask = 0
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash([groupe[0], groupe.size()])
	_sens = hasard.randf() * TAU
	for mouvement in 5:
		_rythmes.append(TAU / hasard.randf_range(_reglages["periode_s"][0], _reglages["periode_s"][1]))
		_departs.append(hasard.randf() * TAU)
	if ancien != null:
		transform = ancien.transform
	rester(groupe)


func _ready() -> void:
	reset_physics_interpolation()


## Il n'a plus que ces morceaux. Il ne saute pas : il glisse vers son nouvel équilibre.
func rester(groupe: PackedInt32Array) -> void:
	if groupe.size() == numeros.size():
		return
	numeros = groupe
	var mesures: Array = _dalle.mesurer(groupe)
	_centre = mesures[0]
	surface = mesures[1]
	_rayon = maxf(mesures[2], 0.5)
	# Son voisin peut venir vers lui d'autant : chacun n'a que la moitié de l'écart.
	var libre: float = _dalle.ecart_autour(groupe, 2.0 * float(_reglages["derive_m"]) + float(_reglages["ecart_min_m"]))
	_derive = clampf((libre - float(_reglages["ecart_min_m"])) / 2.0, 0.0, float(_reglages["derive_m"]))
	var tour := transform.basis.get_rotation_quaternion()
	_ancien_tour = tour.get_axis() * tour.get_angle() - _balance_tour() - _penche
	_ancien_decale = transform * _centre - _centre - _balance() + Vector3.UP * _enfonce
	_repris = 0.0


## [param dessus] : ceux qui pèsent sur lui, [[corps, sa place, son poids], ...].
func avancer(delta: float, dessus: Array) -> void:
	_temps += delta
	var depart: float = maxf(_reglages["depart_s"], 0.01)
	_part = minf(_part + delta / depart, 1.0)
	_repris = minf(_repris + delta / depart, 1.0)
	_peser(delta, dessus)
	var reste := 1.0 - smoothstep(0.0, 1.0, _repris)
	var tour := (_balance_tour() + _ancien_tour * reste + _penche).limit_length(deg_to_rad(_reglages["penche_max_deg"]))
	var decale := _balance() + _ancien_decale * reste + Vector3.DOWN * _enfonce
	transform = Transform3D(_base(tour), _centre + decale) * Transform3D(Basis.IDENTITY, -_centre)


func porte_deja(corps: Node3D) -> bool:
	return _sur_lui.has(corps)


# Un ressort : le poids l'enfonce, le bord où l'on marche descend un peu plus.
func _peser(delta: float, dessus: Array) -> void:
	var petit := sqrt(float(_reglages["surface_m2"]) / maxf(surface, 1.0))
	var creux := 0.0
	var tour := Vector3.ZERO
	var presents := {}
	for charge: Array in dessus:
		var poids: float = charge[2]
		var bras: Vector3 = ((charge[1] - _centre) * Vector3(1, 0, 1) / _rayon).limit_length(1.0)
		creux += poids * petit * float(_reglages["enfonce_m"])
		tour += Vector3.UP.cross(bras) * poids * petit * deg_to_rad(_reglages["penche_poids_deg"])
		presents[charge[0]] = true
		if not _sur_lui.has(charge[0]):
			var fort := minf(poids * petit, 6.0) * float(_reglages["choc_m_s"])
			_enfonce_v += fort
			foule.emit(charge[0], fort)
	_sur_lui = presents
	creux = minf(creux, _reglages["enfonce_max_m"])
	tour = tour.limit_length(deg_to_rad(_reglages["penche_max_deg"]))
	var raideur: float = _reglages["raideur"]
	var frein := 2.0 * float(_reglages["amorti"]) * raideur
	_enfonce_v += (raideur * raideur * (creux - _enfonce) - frein * _enfonce_v) * delta
	_enfonce += _enfonce_v * delta
	if _enfonce > 1.5 * float(_reglages["enfonce_max_m"]):
		_enfonce = 1.5 * float(_reglages["enfonce_max_m"])
		_enfonce_v = 0.0
	_penche_v += (raideur * raideur * (tour - _penche) - frein * _penche_v) * delta
	_penche += _penche_v * delta


func _onde(mouvement: int) -> float:
	return sin(_temps * _rythmes[mouvement] + _departs[mouvement]) * smoothstep(0.0, 1.0, _part)


# Le long de « _sens » surtout, un peu en travers ; jamais plus loin que « _derive ».
func _balance() -> Vector3:
	var a_plat := Vector3(_onde(0) * 0.85, 0.0, _onde(1) * 0.52) * _derive
	return a_plat.rotated(Vector3.UP, _sens) + Vector3.UP * _onde(2) * float(_reglages["hauteur_m"])


func _balance_tour() -> Vector3:
	return Vector3(_onde(3), 0.0, _onde(4)) * deg_to_rad(_reglages["penche_deg"]) * 0.7


static func _base(tour: Vector3) -> Basis:
	return Basis(tour.normalized(), tour.length()) if tour.length() > 0.00001 else Basis.IDENTITY
