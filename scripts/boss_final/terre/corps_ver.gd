extends Node3D
## =============================================================================
## corps_ver.gd — Le Ver qui sort de terre : une tête et des anneaux sur une courbe
## =============================================================================
## Rien ici ne touche au jeu : on le voit, c'est tout. La phase « sol » choisit la
## pose ; les anneaux suivent la tête le long de la courbe (Curve3D de Godot).

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")

const ANNEAUX := 9
## Secondes pour sortir et pour rentrer.
const SORTIE := 0.35
const RENTREE := 0.6

var tete: Node3D

var _anneaux: Array[Node3D] = []
var _pas := 0.0           # entre deux anneaux
var _courbe := Curve3D.new()
var _avance := 0.0        # où est la tête sur la courbe
var _geste: Tween


func _init(rayon := 2.2) -> void:
	_pas = rayon * 0.95
	tete = Formes.tete(rayon)
	add_child(tete)
	for i in ANNEAUX:
		var anneau := Formes.anneau(rayon * lerpf(1.0, 0.8, float(i) / ANNEAUX), _pas * 1.05)
		_anneaux.append(anneau)
		add_child(anneau)
	visible = false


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


## Assommé : le corps fait une arche et la tête est couchée en [param point].
func se_coucher(point: Vector3, depuis: Vector3) -> void:
	var recul := _a_plat(depuis - point) * 9.0
	_sortir([point + recul + Vector3.DOWN * 14.0, point + recul, point + recul * 0.6 + Vector3.UP * 3.2,
		point + recul * 0.25 + Vector3.UP * 2.2, point + Vector3.UP * 0.9])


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
	if _geste != null:
		_geste.kill()


func _longueur() -> float:
	return _courbe.get_baked_length()


func _avancer(distance: float) -> void:
	_avance = distance
	_poser(tete, distance)
	for i in _anneaux.size():
		_poser(_anneaux[i], distance - (i + 0.9) * _pas)


func _poser(morceau: Node3D, distance: float) -> void:
	morceau.visible = distance > 0.0
	if distance <= 0.0:
		return
	var ici := _courbe.sample_baked(distance)
	var derriere := _courbe.sample_baked(maxf(distance - 0.4, 0.0))
	var devant := (ici - derriere).normalized()
	if devant.length() < 0.5:
		devant = Vector3.UP
	var haut := Vector3.UP if absf(devant.y) < 0.95 else Vector3.BACK
	morceau.global_transform = Transform3D(Basis.looking_at(-devant, haut), ici)
