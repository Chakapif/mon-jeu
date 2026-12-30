extends Node3D
## =============================================================================
## corps_ver.gd — Le Ver qui sort de terre : une tête et des anneaux sur une courbe
## =============================================================================
## Rien ici ne touche au jeu : on le voit, c'est tout. La phase « sol » choisit la
## pose ; les anneaux suivent la tête le long de la courbe (Curve3D de Godot).

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const SigneEtourdi := preload("res://scripts/signe_etourdi.gd")
const Fondu := preload("res://scripts/fondu_arbres.gd")

const ANNEAUX := 9
## Le dernier anneau, par rapport au premier.
const BOUT := 0.8
## Secondes pour sortir et pour rentrer.
const SORTIE := 0.35
const RENTREE := 0.6
## Assommé, il titube : son corps roule de tant de degrés, d'un côté puis de l'autre.
const TITUBE_DEG := 7.0
## Entre la caméra et le héros, il s'efface d'un seul tenant en 1 / EFFACE seconde.
const EFFACE := 4.0

var tete: Node3D

var _anneaux: Array[Node3D] = []
var _pas := 0.0           # entre deux anneaux
var _fourreau := Skeleton3D.new()  # la peau sous les anneaux, un os chacun
var _courbe := Curve3D.new()
var _avance := 0.0        # où est la tête sur la courbe
var _geste: Tween
var _titube := -1.0       # secondes depuis qu'il est assommé ; négatif : il ne l'est pas
var _couches := {}        # morceau -> sa pose, sans le roulis
var _pluie: CPUParticles3D  # le sable qui retombe de son dos
var _rayon := 0.0
var _efface := 0.0        # de 0, entier, à 1, invisible


func _init(rayon := 2.2) -> void:
	_rayon = rayon
	_pas = rayon * 0.95
	tete = Formes.tete(rayon)
	add_child(tete)
	for i in ANNEAUX:
		var anneau := Formes.anneau(rayon * lerpf(1.0, BOUT, float(i) / ANNEAUX), _pas * 1.05)
		_anneaux.append(anneau)
		add_child(anneau)
	_coudre_le_fourreau()
	_pluie = Formes.sable_qui_retombe(rayon * 1.3)
	add_child(_pluie)
	visible = false


func _coudre_le_fourreau() -> void:
	for i in ANNEAUX:
		_fourreau.add_bone("anneau_%d" % i)
		_fourreau.set_bone_rest(i, Transform3D(Basis.IDENTITY, Vector3.FORWARD * i * _pas))
	var peau := Formes.maille(Formes.Chairs.fourreau(_rayon, _pas, ANNEAUX, BOUT), Formes.Chairs.matiere("ecailles"))
	peau.skin = _fourreau.create_skin_from_rest_transforms()
	_fourreau.add_child(peau)
	peau.skeleton = NodePath("..")
	add_child(_fourreau)


## Où est la tête, dans le monde.
func position_tete() -> Vector3:
	return tete.global_position


## Il écoute : la tête seule dépasse, tournée vers [param vers].
func ecouter(point: Vector3, vers: Vector3) -> void:
	var devant := _a_plat(vers - point)
	_sortir([point + Vector3.DOWN * 14.0, point + Vector3.DOWN * 0.5,
		point + Vector3.UP * 1.6 + devant * 0.8])


## Il jaillit tout droit et retombe dans son trou.
func jaillir(point: Vector3) -> void:
	_sortir([point + Vector3.DOWN * 16.0, point, point + Vector3.UP * 7.0,
		point + Vector3(2.5, 9.0, 0.0)])
	_geste.tween_interval(0.25)
	_rentrer_ensuite()


## Il sort droit, la gueule en [param gueule], se ravale pendant [param hoquet] s, puis se
## détend d'un coup.
func recracher(point: Vector3, gueule: Vector3, hoquet: float, detente: float) -> void:
	_sortir([point + Vector3.DOWN * 16.0, point, point.lerp(gueule, 0.6), gueule])
	var tendu := _longueur()
	_geste.tween_method(_avancer, tendu, tendu * 0.88, hoquet).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_geste.tween_method(_avancer, tendu * 0.88, tendu, detente)
	_geste.tween_interval(0.4)
	_rentrer_ensuite()


## Assommé pour [param duree] s : le corps fait une arche et la tête est couchée en
## [param point]. Du sable tombe de sa gueule, au souffle court ; quand plus rien ne tombe,
## il va se reprendre.
func se_coucher(point: Vector3, depuis: Vector3, duree: float) -> void:
	var recul := _a_plat(depuis - point) * 9.0
	_sortir([point + recul + Vector3.DOWN * 14.0, point + recul, point + recul * 0.6 + Vector3.UP * 3.2,
		point + recul * 0.25 + Vector3.UP * 2.2, point + Vector3.UP * 0.9])
	_titube = 0.0
	_pluie.global_position = point + recul * 0.3 + Vector3.UP * 3.0
	_pluie.reset_physics_interpolation()
	_pluie.emitting = true
	if SigneEtourdi.actif():  # son corps titube déjà : le signe n'ajoute que ce qui tombe
		SigneEtourdi.montrer(self, duree, {"matiere": "sable", "ampleur": 3.0, "modele": null, "squelette": null,
			"bouche": func() -> Vector3: return tete.to_global(Vector3(0.0, 0.0, 1.5)),
			"avant": func() -> Vector3: return tete.global_basis.z.normalized()})


func rentrer() -> void:
	if not visible:
		return
	_arreter_le_geste()
	_geste = create_tween()
	_rentrer_ensuite()


func cacher() -> void:
	_arreter_le_geste()
	visible = false


func _a_plat(vers: Vector3) -> Vector3:
	vers.y = 0.0
	return vers.normalized() if vers.length() > 0.1 else Vector3.BACK


# Son corps est creux : la caméra dedans, on n'en verrait que les anneaux, l'un derrière
# l'autre. Dès qu'il coupe le trajet de la caméra au héros, il s'efface tout entier. Un bout
# qui est derrière le héros ne coupe rien : on peut s'en approcher jusqu'à le toucher.
func _process(delta: float) -> void:
	if not visible and _efface == 0.0:
		return
	var voulu := 0.0
	var camera := get_viewport().get_camera_3d()
	if visible and camera != null:
		var ici := camera.global_position
		var bras := camera.get_parent() as SpringArm3D
		var heros := bras.global_position if bras != null else ici
		for morceau: Node3D in [tete] + _anneaux:
			if morceau.visible:
				var centre := morceau.global_position
				var proche := Geometry3D.get_closest_point_to_segment(centre, ici, heros)
				var bord := _rayon * (1.0 if bras != null and proche.is_equal_approx(heros) else 1.12)
				voulu = maxf(voulu, 1.0 - smoothstep(bord - _rayon * 0.2, bord, proche.distance_to(centre)))
	var avant := _efface
	_efface = move_toward(_efface, voulu, EFFACE * delta)
	if _efface != avant:
		Fondu.effacer_en_entier(self, _efface)
		_pluie.color.a = 1.0 - _efface  # sinon son sable tomberait de rien, devant nos yeux


# Le roulis, des anneaux jusqu'à la tête : il ne touche pas aux places, seulement aux poses.
func _physics_process(delta: float) -> void:
	if _titube < 0.0:
		return
	_titube += delta
	var force := deg_to_rad(TITUBE_DEG) * smoothstep(SORTIE, SORTIE + 0.4, _titube)
	for morceau: Node3D in _couches:
		var rang := _anneaux.find(morceau) + 1
		morceau.global_transform = _couches[morceau].rotated_local(Vector3.BACK, force * sin(_titube * 2.3 - rang * 0.45)) \
			.rotated_local(Vector3.UP, force * 0.7 * sin(_titube * 1.5) * (1.0 if rang == 0 else 0.0))


func _sortir(points: Array) -> void:
	_arreter_le_geste()
	_courbe = Curve3D.new()
	for i in points.size():
		# Une courbe douce : les poignées suivent les points voisins.
		var pente: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]) * 0.18
		_courbe.add_point(points[i], -pente, pente)
	visible = true
	_avancer(_longueur() * 0.35)
	_geste = create_tween()
	_geste.tween_method(_avancer, _avance, _longueur(), SORTIE).set_ease(Tween.EASE_OUT)


func _rentrer_ensuite() -> void:
	_geste.tween_method(_avancer, _longueur(), _longueur() * 0.2, RENTREE).set_ease(Tween.EASE_IN)
	_geste.tween_callback(func() -> void: visible = false)


func _arreter_le_geste() -> void:
	_titube = -1.0
	_pluie.emitting = false
	SigneEtourdi.finir(self)
	if _geste != null:
		_geste.kill()


func _longueur() -> float:
	return _courbe.get_baked_length()


func _avancer(distance: float) -> void:
	_avance = distance
	_poser(tete, distance)
	for i in _anneaux.size():
		_poser(_anneaux[i], distance - (i + 0.9) * _pas)
	_tendre_le_fourreau()


# Chaque os va sur son anneau. Il se tourne au plus court depuis celui d'avant : la peau plie
# sans se tordre, même là où les anneaux changent de haut.
func _tendre_le_fourreau() -> void:
	var chez_lui := _fourreau.global_transform.affine_inverse()
	var tour := Basis.IDENTITY
	for i in _anneaux.size():
		var distance := maxf(_avance - (i + 0.9) * _pas, 0.0)
		tour = (Basis(Quaternion(tour.z, _cap_a(distance))) * tour).orthonormalized()
		_fourreau.set_bone_global_pose(i, chez_lui * Transform3D(tour, _courbe.sample_baked(distance)))


# Où va le corps, à cette distance le long de la courbe.
func _cap_a(distance: float) -> Vector3:
	var cap := (_courbe.sample_baked(distance) - _courbe.sample_baked(maxf(distance - 0.4, 0.0))).normalized()
	return cap if cap.length() > 0.5 else Vector3.UP


func _poser(morceau: Node3D, distance: float) -> void:
	morceau.visible = distance > 0.0
	if distance <= 0.0:
		return
	var ici := _courbe.sample_baked(distance)
	var devant := _cap_a(distance)
	var haut := Vector3.UP if absf(devant.y) < 0.95 else Vector3.BACK
	morceau.global_transform = Transform3D(Basis.looking_at(-devant, haut), ici)
	_couches[morceau] = morceau.global_transform
