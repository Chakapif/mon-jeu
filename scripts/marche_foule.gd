extends RefCounted
## =============================================================================
## marche_foule.gd — La route d'un squelette vers la porte du château
## =============================================================================
## Posé sur un ennemi (ennemi.gd, « marche ») par vagues_chateau.gd. Il marche avec
## son paquet, voit le héros de près ou quand on le frappe, le poursuit, et reprend sa
## route quand il le perd. Un « têtu » (briseur, Brute) va droit à la porte. Un chasseur
## (éléphant, infernal) cherche le héros partout dehors, et s'arrête avant la porte s'il est dans la cour.
## Réglages : assauts.json, clé « marche ».

const Assaut := preload("res://scripts/assaut.gd")
const MARGE_POUR_LACHER := 10.0  # il ne perd jamais de vue ce qu'il vient de voir
const ATTEINT_M := 1.8  # à cette distance d'un point, il passe au suivant
const LARGE_M := 4.0    # un chasseur tourne trop lentement pour s'arrêter pile
const AU_MUR_M := 0.4   # sa place au pied d'un mur, il la prend vraiment
## Plus haut que cela, il est sur un rebord. Pas moins : au pied du donjon, la carte des
## chemins, donc sa place, passe déjà à 1,5 m du sol.
const ETAGE_M := 2.0

## Points de passage, jusqu'au but dans la cour.
var points: PackedVector3Array
var tetu := false
var chasseur := false
## Sa place dans la largeur de la route, de -1 à 1.
var decalage := 0.0
## Le paquet reste groupé : moins de 1 en tête, plus de 1 en queue.
var cadence := 1.0
## Sa vitesse quand il poursuit le héros (m/s).
var course := 7.0
## Sa vitesse en marche, celle de la foule si 0.
var pas_a_lui := 0.0
## Ce qui l'éloigne d'un voisin trop proche, à plat (m/s).
var ecart := Vector3.ZERO
## Secondes passées en marche sans avancer d'un mètre.
var coince := 0.0

var _ennemi: CharacterBody3D
var _porte := 0          # rang du premier point de la porte
var _rang := 0
var _poursuit := false
var _rancune := 0.0
var _meilleur := INF
var _mur := Vector3.INF  # ce qu'il frappe une fois arrivé, INF : rien de précis


## [param points] : la route, [param porte] : rang du premier point de la porte.
func _init(ennemi: CharacterBody3D, points_: PackedVector3Array, porte: int, tetu_: bool, decalage_: float) -> void:
	_ennemi = ennemi
	points = points_
	_porte = porte
	tetu = tetu_
	decalage = decalage_


static func reglages() -> Dictionary:
	return Assaut.reglages()["marche"]


## Vrai s'il suit sa route, faux s'il s'occupe du héros. [param heros] : null quand il
## est mort ou hors d'atteinte. À appeler une fois par image.
func doit_marcher(heros: Node3D, delta: float) -> bool:
	_rancune = maxf(_rancune - delta, 0.0)
	var suivait := _poursuit
	if heros == null:
		_poursuit = false
	elif chasseur:
		# Une charge peut l'avoir emmené dans la cour : il s'y bat.
		_poursuit = not Assaut.dans_la_cour(heros.global_position) or Assaut.dans_la_cour(_ennemi.global_position)
	else:
		var distance := _a_plat(_ennemi.global_position, heros.global_position)
		var vue := float(reglages()["repere_tetu_m" if tetu else "repere_m"]) * Styles.vue_des_ennemis()
		if distance <= vue:
			_poursuit = true
		elif tetu:
			_poursuit = _rancune > 0.0
		elif _rancune <= 0.0 and distance > maxf(float(reglages()["lache_m"]), vue + MARGE_POUR_LACHER):
			_poursuit = false
	if _poursuit:
		coince = 0.0
		return false
	if suivait:
		reprendre_au_plus_pres()
	_avancer_dans_la_route()
	_compter_l_arret(delta)
	return true


## Un coup reçu : il se retourne contre le héros, même de loin.
func frappe() -> void:
	_poursuit = true
	_rancune = float(reglages()["rancune_s"])


## Le héros est mort : il reprend sa route.
func oublier() -> void:
	if _poursuit:
		_poursuit = false
		reprendre_au_plus_pres()
	_rancune = 0.0


func en_poursuite() -> bool:
	return _poursuit


## Là où il va maintenant : le prochain point, à sa place dans la largeur de la route.
func but() -> Vector3:
	var ou := points[_rang]
	if _rang == points.size() - 1:
		return ou
	var sens := points[_rang + 1] - points[maxi(_rang - 1, 0)]
	sens.y = 0.0
	var large := float(reglages()["largeur_porte" if _rang >= _porte else "largeur"])
	return ou + sens.normalized().cross(Vector3.UP) * decalage * large / 2.0


## Ce qui lui reste à marcher, en mètres.
func restant() -> float:
	var total := _a_plat(_ennemi.global_position, points[_rang])
	for i in range(_rang + 1, points.size()):
		total += _a_plat(points[i - 1], points[i])
	return total


## Devant la porte, on se serre pour passer.
func a_la_porte() -> bool:
	return _rang >= _porte


## Passé la porte, il est dans la cour.
func dedans() -> bool:
	return not chasseur and _rang >= points.size() - 1


func arrive() -> bool:
	return _rang >= points.size() - 1 and _a_plat(_ennemi.global_position, points[-1]) <= _assez_pres() \
			and absf(_ennemi.global_position.y - points[-1].y) <= ETAGE_M


## Sa place au pied d'un mur et le point du mur qu'il frappe (siege_du_donjon.gd).
func viser(place: Vector3, mur: Vector3) -> void:
	points = points.duplicate()  # la route est celle de tout son groupe
	points[-1] = place
	_mur = mur
	_meilleur = INF
	coince = 0.0


## Où il regarde, une fois arrivé.
func regard() -> Vector3:
	var vers := (points[-1] if _mur == Vector3.INF else _mur) - _ennemi.global_position
	vers.y = 0.0
	return vers if vers.length() > 0.1 else Vector3.FORWARD


func allure() -> float:
	if dedans():
		return float(reglages()["allure_dedans"])
	return (pas_a_lui if pas_a_lui > 0.0 else float(reglages()["allure"])) * cadence


## Il repart du bout de route le plus proche, toujours vers l'avant.
func reprendre_au_plus_pres() -> void:
	var ici := _ennemi.global_position
	var plus_pres := INF
	for i in range(1, points.size()):
		var sur := Geometry3D.get_closest_point_to_segment(ici, points[i - 1], points[i])
		var distance := _a_plat(ici, sur)
		if distance < plus_pres:
			plus_pres = distance
			_rang = i
	_meilleur = INF
	coince = 0.0


## Coincé ou tombé : il réapparaît au point suivant de sa route.
func sauter_un_point() -> Vector3:
	var ou := points[_rang]
	_rang = mini(_rang + 1, points.size() - 1)
	_meilleur = INF
	coince = 0.0
	return ou


func _avancer_dans_la_route() -> void:
	while _rang < points.size() - 1:
		var vers := points[_rang] - _ennemi.global_position
		vers.y = 0.0
		var ensuite := points[_rang + 1] - points[_rang]
		ensuite.y = 0.0
		# Dépassé, à côté du point : il ne revient pas en arrière pour le toucher.
		var passe := vers.dot(ensuite) < 0.0 and vers.length() < float(reglages()["largeur"])
		if vers.length() > ATTEINT_M + absf(decalage) * float(reglages()["largeur"]) / 2.0 and not passe:
			return
		if _rang >= _porte and vers.length() > ATTEINT_M:  # la porte se passe pour de vrai
			return
		_rang += 1
		_meilleur = INF


func _assez_pres() -> float:
	if _mur != Vector3.INF:
		return AU_MUR_M + _ennemi.rayon_corps * 0.5  # un gros ne peut pas s'en approcher autant
	return LARGE_M if chasseur else ATTEINT_M


func _compter_l_arret(delta: float) -> void:
	var reste := restant()
	if arrive() or reste < _meilleur - 1.0:
		_meilleur = reste
		coince = 0.0
	else:
		coince += delta


static func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
