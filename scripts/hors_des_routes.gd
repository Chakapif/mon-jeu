extends RefCounted
## =============================================================================
## hors_des_routes.gd — Aucun arbre ni rocher posé sur une route
## =============================================================================
## Lit les routes dans une image du sol (rouge : chemin) et dit si une chose ronde la
## déborde. Sert à la pose (nature.gd l'écarte juste au bord) et aux tests, sur n'importe
## quelle carte qui a cette image :
##
##     var routes := HorsDesRoutes.new(image, zone, seuil)      # zone : x, z, largeur, longueur (m)
##     routes.deborde(Vector2(x, z), rayon)                     # vrai : elle mord sur la route
##     routes.a_cote(Vector2(x, z), rayon, jusqu_ou, aisance)   # la place libre la plus proche

const PAS := 0.25      # m entre deux places essayées
const TOURS := 24      # directions essayées à chaque distance

var _rouge := PackedByteArray()
var _taille := Vector2i.ZERO
var _coin := Vector2.ZERO
var _point := Vector2.ONE  # m : le côté d'un point de l'image
var _seuil := 128


## [param seuil] : de 0 à 1, à partir de quand un point de l'image est une route.
func _init(image: Image, zone: Rect2, seuil: float) -> void:
	_taille = image.get_size()
	_coin = zone.position
	_point = zone.size / Vector2(_taille)
	_seuil = ceili(seuil * 255.0)
	var lue := image.duplicate() as Image
	lue.convert(Image.FORMAT_R8)
	_rouge = lue.get_data()


## Vrai si un rond de ce rayon, posé là, touche une route.
func deborde(ici: Vector2, rayon: float) -> bool:
	var debut := ((ici - Vector2.ONE * rayon - _coin) / _point).floor()
	var fin := ((ici + Vector2.ONE * rayon - _coin) / _point).floor()
	for y in range(maxi(int(debut.y), 0), mini(int(fin.y) + 1, _taille.y)):
		for x in range(maxi(int(debut.x), 0), mini(int(fin.x) + 1, _taille.x)):
			if _rouge[y * _taille.x + x] < _seuil:
				continue
			# Le point le plus proche de ce carré.
			var bas := _coin + Vector2(x, y) * _point
			if ici.distance_to(ici.clamp(bas, bas + _point)) < rayon:
				return true
	return false


## La place la plus proche où elle ne déborde plus. À égale distance, celle qui a le plus
## d'« aisance » (une place -> le vide autour, en mètres ; négatif : elle ne convient pas) :
## on continue de passer entre les troncs. Vector2.INF s'il n'y en a pas à [param jusqu_ou] mètres.
func a_cote(ici: Vector2, rayon: float, jusqu_ou: float, aisance: Callable) -> Vector2:
	for anneau in range(1, floori(jusqu_ou / PAS) + 1):
		var mieux := Vector2.INF
		var vide := -1.0
		for i in TOURS:
			var la := ici + Vector2.from_angle(TAU * i / TOURS) * anneau * PAS
			if deborde(la, rayon):
				continue
			var autour: float = aisance.call(la)
			if autour >= 0.0 and autour > vide + 0.01:
				vide = autour
				mieux = la
		if mieux != Vector2.INF:
			return mieux
	return Vector2.INF
