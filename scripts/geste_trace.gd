extends RefCounted
## =============================================================================
## geste_trace.gd — Le geste du graveur : refaire la rune de mémoire
## =============================================================================
## La rune s'allume trait par trait, puis s'éteint. On la refait d'un trait de souris,
## en passant par les mêmes points dans le même ordre. Un point de travers est une
## faute ; lever la main est permis, mais le temps court.
##
## Neuf points : 0 au centre, 1 à 8 autour, dans le sens des aiguilles, 1 en haut. Une
## rune est toujours la même : à force, on la connaît. Ni affichage ni touche ici :
## panneau_trace.gd dessine, graveur.gd transmet. Réglages : data/metiers.json, « trace ».

signal grave(note: String)
signal point_passe(juste: bool)

const POINTS := 9

var rune: Array = []       # les points à suivre
var passes := 0            # combien sont faits
var fautes := 0
var notes: Array[String] = []
var montres := 0           # points déjà allumés pendant la leçon
var mauvais := -1          # le dernier point de travers, tant qu'on est dessus

var _reglages: Dictionary
var _temps := 0.0
var _pause := 0.0
var _main := Vector2.INF   # la souris, INF : la main est levée


func _init(reglages: Dictionary, quelle: Array) -> void:
	_reglages = reglages
	rune = quelle.map(func(p: float) -> int: return int(p))


## La place d'un point, dans un cercle de rayon 1, le haut vers les y négatifs.
static func place(point: int) -> Vector2:
	return Vector2.ZERO if point == 0 else Vector2.UP.rotated((point - 1) * TAU / 8.0)


func en_lecon() -> bool:
	return notes.is_empty() and montres <= rune.size()


func en_pause() -> bool:
	return _pause > 0.0


func fini() -> bool:
	return not notes.is_empty() and _pause <= 0.0


## La part du temps qu'il reste pour tracer, de 1 à 0.
func reste() -> float:
	return 1.0 if en_lecon() else clampf(1.0 - _temps / float(_reglages["temps_max_s"]), 0.0, 1.0)


## Où est la main, -1 si elle est levée : pour dessiner le trait qui la suit.
func main() -> Vector2:
	return _main


func lever() -> void:
	_main = Vector2.INF
	mauvais = -1


## La souris passe par là, le clic tenu. Un geste rapide saute des images : tout le
## chemin depuis la dernière place compte.
func glisser(ou: Vector2) -> void:
	if en_lecon() or not notes.is_empty():
		return
	var depuis := ou if _main == Vector2.INF else _main
	_main = ou
	var pas := maxi(ceili(depuis.distance_to(ou) / (_rayon() * 0.5)), 1)
	for i in range(1, pas + 1):
		_passer(depuis.lerp(ou, float(i) / pas))
		if not notes.is_empty():
			return


func avancer(delta: float) -> void:
	if _pause > 0.0:
		_pause -= delta
		return
	if not notes.is_empty():
		return
	_temps += delta
	if en_lecon():
		# Un temps de plus à la fin : on voit la rune entière avant qu'elle s'éteigne.
		if _temps >= float(_reglages["trait_s"]) * (2.0 if montres == rune.size() else 1.0):
			_temps = 0.0
			montres += 1
	elif _temps >= float(_reglages["temps_max_s"]):
		_noter("ratee")


func _rayon() -> float:
	return float(_reglages["rayon_point"])


func _passer(ou: Vector2) -> void:
	if ou.distance_to(place(rune[passes])) <= _rayon():
		passes += 1
		mauvais = -1
		point_passe.emit(true)
		if passes == rune.size():
			_noter("parfaite" if fautes == 0 else "bonne" if fautes <= int(_reglages["fautes_max"]) else "ratee")
		return
	for point in POINTS:
		if ou.distance_to(place(point)) > _rayon():
			continue
		# Rester sur le point qu'on vient de faire n'est pas une faute.
		if point != mauvais and not (passes > 0 and point == rune[passes - 1]):
			mauvais = point
			fautes += 1
			point_passe.emit(false)
		return
	mauvais = -1


func _noter(note: String) -> void:
	notes.append(note)
	_pause = float(_reglages["pause_s"])
	grave.emit(note)
