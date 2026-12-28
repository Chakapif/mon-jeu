extends "res://scripts/boss_final/terre/cible_ver.gd"
## =============================================================================
## petit_ver.gd — Un petit du Ver, sorti de la peau de son dos
## =============================================================================
## Il rampe vers nous, contourne, plonge dans la peau et ressort plus près. Avant de
## mordre, il se dresse et jaunit. Il ne marche pas : sa place est comptée le long du
## dos (« distance ») et en travers (« ecart »), donc il en suit tous les mouvements.
## petits_vers.gd le conduit.

enum Pose { RAMPE, PLONGE, DRESSE, MORD }

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const Fondu := preload("res://scripts/fondu_arbres.gd")
const RAYON := 0.55
const SORTIE_S := 0.4
const MORD_S := 0.25
## Éjecté : il tombe jusque-là, sous le dos, puis disparaît dans le sable.
const CHUTE_M := 5.0

var pose := Pose.RAMPE
var distance := 0.0
var ecart := 0.0
var recharge := 0.0
## Secondes depuis le début de cette pose.
var depuis := 0.0
## Il tient pendant cette ruade ; sinon, elle l'emporte.
var accroche := false

var _corps: Node3D
var _anneaux: Array = []
var _jaune: StandardMaterial3D
var _temps := randf() * TAU
var _sorti := 0.0          # 0 : dans la peau, 1 : dehors
var _dresse := 0.0
var _elan := Vector3.ZERO  # éjecté : sa vitesse
var _tombe_de := 0.0


func _init() -> void:
	super("Petit ver", 1, RAYON)  # un coup le tue
	hauteur_visee = 1.1
	_corps = Formes.petit_ver(RAYON)
	_anneaux = _corps.get_children()
	Fondu.effacer_aussi(_corps, float(Formes.reglages()["ver"]["opacite_devant"]))
	_jaune = StandardMaterial3D.new()
	_jaune.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_jaune.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_jaune.albedo_color = Color(Formes.couleur("parer"), 0.0)
	for morceau: MeshInstance3D in _corps.find_children("*", "MeshInstance3D", true, false):
		morceau.material_overlay = _jaune
	add_child(_corps)
	touchable = true


func passer(suivant: Pose) -> void:
	pose = suivant
	depuis = 0.0
	if est_vivant():
		touchable = suivant != Pose.PLONGE


## Sur le dos, à cet endroit : [param repere] (celui de la phase) a son +Z vers la tête
## du grand Ver. [param vers] : le sens où il regarde, 1 vers la tête, -1 vers la queue.
## [param pret] : de 0 à 1, à quel point il est prêt à mordre.
func placer(repere: Transform3D, vers: float, pret: float, delta: float) -> void:
	_temps += delta * (9.0 if pose == Pose.RAMPE else 3.0)
	depuis += delta
	transform = repere
	_corps.rotation.y = lerp_angle(_corps.rotation.y, 0.0 if vers > 0.0 else PI, minf(delta * 10.0, 1.0))
	_sorti = move_toward(_sorti, 0.0 if pose == Pose.PLONGE else 1.0, delta / SORTIE_S)
	_corps.position = Vector3(0.0, -1.6 * (1.0 - _sorti), 0.0)
	_dresse = lerpf(_dresse, 1.0 if pose == Pose.DRESSE else 0.0, minf(delta * 9.0, 1.0))
	if pose == Pose.MORD:  # il se jette en avant
		_corps.position += _corps.basis.z * 1.2 * sin(minf(depuis / MORD_S, 1.0) * PI)
	_jaune.albedo_color.a = 0.6 * pret
	# Il ondule en rampant ; dressé, il ne bouge plus.
	for i in _anneaux.size():
		_anneaux[i].position.x = sin(_temps - i * 0.7) * 0.22 * (0.3 + 0.15 * i) * (1.0 - _dresse)
		_anneaux[i].position.y = RAYON * 0.7 + _dresse * maxf(1.3 - i * 0.4, 0.0)
		_anneaux[i].position.z = -i * RAYON * lerpf(0.85, 0.55, _dresse)


## Une ruade l'emporte par-dessus bord.
func jeter(elan: Vector3) -> void:
	if not est_vivant():
		return
	super.mourir()
	_elan = elan
	_tombe_de = position.y


func voler(delta: float) -> void:
	if _elan == Vector3.ZERO:
		return
	_elan += Vector3.DOWN * 18.0 * delta
	position += _elan * delta
	_corps.rotation += Vector3(9.0, 4.0, 0.0) * delta
	if position.y < _tombe_de - CHUTE_M:
		queue_free()


func mourir() -> void:
	if not est_vivant():
		return
	super()
	var fin := create_tween()
	fin.tween_property(_corps, "scale", Vector3(1.3, 0.05, 1.3), 0.3).set_ease(Tween.EASE_OUT)
	fin.tween_callback(queue_free)
