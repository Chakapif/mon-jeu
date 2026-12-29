extends SkeletonModifier3D
## =============================================================================
## vol_naturel.gd — Ce qui rend vivant le vol du dragon (système « vol_naturel »)
## =============================================================================
## Pour l'œil seulement : le trajet, le corps à frapper et les attaques ne bougent pas.
##  - il penche dans les virages, d'autant plus qu'il va vite et tourne court ;
##  - ses battements ne sont jamais réguliers : plus vifs quand il monte ou vire, plus
##    lents quand il descend, sans jamais s'arrêter ;
##  - à chaque battement son corps monte et descend à l'inverse des ailes ;
##  - la tête regarde où il va et reste presque droite, la queue suit avec retard.
## C'est un SkeletonModifier3D de Godot : il passe après l'animation, sans la changer.

const COU := ["Spine.005", "Spine.006", "Spine.007", "Spine.008", "Spine.009", "SkullControl"]
const QUEUE := ["Tail.001", "Tail.002", "Tail.003", "Tail.004", "Tail.005", "Tail.006", "Tail.007"]
const BOUT_D_AILE := "Finger1.L.003"
const GRAVITE := 9.8
const PAS_S := 1.0 / 60.0
const SOUVENIRS := 90
const ALLURE_MIN := 0.95     # plus lent, l'aile semble s'arrêter en haut et en bas (test_dragon_vol.gd)

## Réglages, remplis par dragon.gd.
var corps: Node3D            # le corps à frapper : on lit sa pose, on ne la change pas
var modele: Node3D           # ce qu'on voit
var animation: AnimationPlayer
var battements: Array = []   # les gestes où il bat des ailes
var penche_max := deg_to_rad(42.0)
var regard_s := 0.45         # la tête regarde où il sera dans ce temps
var retard_s := 0.075        # d'un os de la queue au suivant

var roulis := 0.0            # ce qu'on ajoute à l'inclinaison du corps
var _repos: Transform3D
var _place := Vector3.INF
var _vitesse := Vector3.ZERO
var _cap := 0.0
var _taux := 0.0
var _caps := PackedFloat32Array()
var _pentes := PackedFloat32Array()
var _reste := 0.0
var _temps := 0.0
var _aile_moyenne := 0.0
var _os_cou := PackedInt32Array()
var _os_queue := PackedInt32Array()
var _os_aile := -1
var _hasard := FastNoiseLite.new()


func preparer(squelette: Skeleton3D) -> void:
	_repos = modele.transform
	for nom: String in COU:
		_os_cou.append(squelette.find_bone(nom))
	for nom: String in QUEUE:
		_os_queue.append(squelette.find_bone(nom))
	_os_aile = squelette.find_bone(BOUT_D_AILE)
	_hasard.frequency = 1.0
	_hasard.seed = 11
	squelette.add_child(self)


## À chaque image, une fois le corps placé.
func avancer(delta: float) -> void:
	if delta <= 0.0:
		return
	_temps += delta
	var pose := corps.global_transform.orthonormalized()
	var devant := pose.basis.z
	var cap := atan2(devant.x, devant.z)
	if not _place.is_finite() or _place.distance_to(pose.origin) > 20.0:  # il vient d'être déplacé d'un coup
		_place = pose.origin
		_cap = cap
		_caps.clear()
		_pentes.clear()
	var doux := 1.0 - exp(-delta * 3.5)
	_vitesse = _vitesse.lerp((pose.origin - _place) / delta, doux)
	_taux = lerpf(_taux, clampf(wrapf(cap - _cap, -PI, PI) / delta, -4.0, 4.0), doux)
	_place = pose.origin
	_cap = cap
	_se_souvenir(delta, cap, asin(clampf(devant.y, -1.0, 1.0)))
	var vole := battements.has(animation.current_animation)
	# Comme un oiseau : l'inclinaison qui équilibre le virage, un peu forcée.
	var voulu := clampf(-atan(_taux * maxf(_plat(_vitesse), 8.0) / GRAVITE) * 1.4, -penche_max, penche_max) if vole else 0.0
	voulu += deg_to_rad(4.0) * _hasard.get_noise_1d(_temps * 0.31) if vole else 0.0
	var deja := asin(clampf(pose.basis.x.y, -1.0, 1.0))
	roulis = lerpf(roulis, voulu - deja if vole else 0.0, 1.0 - exp(-delta * 2.2))
	animation.speed_scale = _allure(delta) if vole else 1.0
	modele.transform = Transform3D(Basis(Vector3.BACK, roulis), Vector3.UP * (_souleve() if vole else 0.0)) * _repos


# Jamais deux battements pareils : une dérive lente, une vive, l'effort de la montée.
func _allure(delta: float) -> float:
	var effort := clampf(_vitesse.y * 0.06, -0.3, 0.5) + 0.35 * absf(roulis)
	var voulue := 1.0 + 0.3 * _hasard.get_noise_1d(_temps * 0.17) + 0.22 * _hasard.get_noise_1d(100.0 + _temps * 0.9) + effort
	return lerpf(animation.speed_scale, clampf(voulue, ALLURE_MIN, 1.6), 1.0 - exp(-delta * 4.0))


# Les ailes descendent, le corps monte.
func _souleve() -> float:
	var squelette := get_skeleton()
	if _os_aile < 0 or squelette == null:
		return 0.0
	var aile: Vector3 = corps.global_transform.affine_inverse() * (squelette.global_transform * squelette.get_bone_global_pose(_os_aile).origin)
	_aile_moyenne = lerpf(_aile_moyenne, aile.y, 0.01)
	return clampf((_aile_moyenne - aile.y) * 0.08, -0.9, 0.9)


func _se_souvenir(delta: float, cap: float, pente: float) -> void:
	_reste += delta
	while _reste >= PAS_S:
		_reste -= PAS_S
		var avant := _caps[0] if not _caps.is_empty() else cap
		_caps.insert(0, avant + wrapf(cap - avant, -PI, PI))
		_pentes.insert(0, pente)
	if _caps.size() > SOUVENIRS:
		_caps.resize(SOUVENIRS)
		_pentes.resize(SOUVENIRS)


func _souvenir(liste: PackedFloat32Array, il_y_a_s: float) -> float:
	return liste[clampi(roundi(il_y_a_s / PAS_S), 0, liste.size() - 1)] if not liste.is_empty() else 0.0


func _process_modification_with_delta(_delta: float) -> void:
	if animation == null or _caps.is_empty():
		return
	var squelette := get_skeleton()
	# Les axes du dragon, vus de son squelette.
	var vers := (squelette.global_basis.inverse() * modele.get_parent_node_3d().global_basis).orthonormalized()
	var part := 1.0 if battements.has(animation.current_animation) else 0.35
	var vire := clampf(_taux * regard_s / _os_cou.size(), -0.16, 0.16) * part
	var droit := -0.6 * (roulis + asin(clampf(corps.global_basis.orthonormalized().x.y, -1.0, 1.0))) / _os_cou.size()
	for i in _os_cou.size():
		var tete := i == _os_cou.size() - 1
		_tourner(squelette, _os_cou[i], Basis(vers.y, vire) * Basis(vers.z, droit * part)
			* Basis(vers.x, deg_to_rad(2.0) * _hasard.get_noise_1d(300.0 + _temps * 0.6) * (2.0 if tete else 1.0)))
	for i in _os_queue.size():
		var cap := _souvenir(_caps, retard_s * (i + 1)) - _souvenir(_caps, retard_s * i)
		var pente := _souvenir(_pentes, retard_s * (i + 1)) - _souvenir(_pentes, retard_s * i)
		var ondule := deg_to_rad(2.6) * sin(_temps * 1.7 - i * 0.75) + deg_to_rad(2.0) * _hasard.get_noise_1d(500.0 + _temps * 0.5)
		_tourner(squelette, _os_queue[i], Basis(vers.y, clampf(cap, -0.24, 0.24) * part + ondule)
			* Basis(vers.x, clampf(-pente, -0.18, 0.18) * part + deg_to_rad(1.4) * sin(_temps * 2.3 - i * 0.6)))


static func _tourner(squelette: Skeleton3D, os: int, rotation_voulue: Basis) -> void:
	if os < 0:
		return
	var pose := squelette.get_bone_global_pose(os)
	squelette.set_bone_global_pose(os, Transform3D(rotation_voulue * pose.basis, pose.origin))


static func _plat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()
