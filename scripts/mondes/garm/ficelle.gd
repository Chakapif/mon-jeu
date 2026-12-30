extends RefCounted
## =============================================================================
## ficelle.gd — Une chaîne tendue qui s'enroule autour des pierres, vue de dessus
## =============================================================================
##     var ficelle := Ficelle.new(attache, [centre, centre...], rayon, longueur)
##     ficelle.tirer(bout)      à chaque image, où est le bout qu'on tire
##     ficelle.libre()          ce qui reste pour bouger, depuis la dernière pierre
##     ficelle.depart()         où la chaîne quitte cette pierre (ou l'attache)
##
## La chaîne va tout droit de l'attache au bout. Quand elle passe sur une pierre, elle s'y
## pose, du côté où la pierre était ; quand elle revient en arrière, elle s'en décolle. Rien
## n'est physique : à cette vitesse, de vrais maillons trembleraient et passeraient au travers
## (c'est pourquoi Godot n'est pas utilisé ici). Vecteurs : x, z du monde.

const POSE := 0.01     # m : de combien elle doit entrer dans une pierre pour s'y poser
const DECOLLE := 0.001 # radians

## Une pierre touchée : son rang, le sens où la chaîne tourne autour (+1 ou -1), de combien.
class Contact:
	var pierre: int
	var sens: float
	var angle := 0.0

var attache: Vector2
var pierres := {}      # rang -> centre
var rayon: float
var longueur: float
var contacts: Array[Contact] = []
var bout := Vector2.INF


func _init(ou: Vector2, centres: Array, son_rayon: float, sa_longueur: float) -> void:
	attache = ou
	rayon = son_rayon
	longueur = sa_longueur
	for i in centres.size():
		pierres[i] = centres[i]


func tirer(vers: Vector2) -> void:
	var avant := bout if bout != Vector2.INF else vers
	bout = vers
	for tour in 8:
		if not contacts.is_empty():
			_suivre(contacts.size() - 1, bout, 0.0)
			if contacts.back().angle < -DECOLLE:
				contacts.pop_back()
				continue
		var pierre := _en_travers()
		if pierre < 0:
			return
		_poser(pierre, avant - depart())


## Où la chaîne quitte la dernière pierre qu'elle touche, ou l'attache.
func depart() -> Vector2:
	var de := _cercle(contacts.size() - 1)
	return _tangente(de[0], de[1], bout, 0.0)[0]


func libre() -> float:
	return longueur - enroulee()


## La longueur déjà prise, de l'attache au dernier départ.
func enroulee() -> float:
	var total := 0.0
	var de := _cercle(-1)
	for i in contacts.size():
		var a := _cercle(i)
		var trait_ := _tangente(de[0], de[1], a[0], a[1])
		total += trait_[0].distance_to(trait_[1]) + rayon * maxf(contacts[i].angle, 0.0)
		de = a
	return total


## La pierre qu'elle touche en dernier, ou -1.
func derniere() -> int:
	return -1 if contacts.is_empty() else contacts.back().pierre


## Une pierre tombe : la chaîne claque et se retend tout droit, au plus court.
func oter(pierre: int) -> void:
	pierres.erase(pierre)
	contacts.clear()
	for tour in pierres.size():
		var gene := _en_travers()
		if gene < 0:
			return
		# Elle glisse du côté où il y a le moins à contourner.
		_poser(gene, (bout - depart()))


## Le tracé, en points tous les [param pas] mètres, et le tour déjà fait à chaque point.
func trace(pas: float) -> Array[Vector3]:
	var points: Array[Vector3] = []
	var de := _cercle(-1)
	var tours := 0.0
	for i in contacts.size():
		var a := _cercle(i)
		var trait_ := _tangente(de[0], de[1], a[0], a[1])
		_droite(points, trait_[0], trait_[1], pas, tours)
		var angle := maxf(contacts[i].angle, 0.0)
		var centre: Vector2 = a[0]
		var debut := (trait_[1] - centre).angle()
		var nombre := ceili(angle * rayon / pas)
		for k in nombre:
			var ici := centre + Vector2.from_angle(debut + contacts[i].sens * angle * k / nombre) * rayon
			points.append(Vector3(ici.x, tours + angle * k / nombre / TAU, ici.y))
		tours += angle / TAU
		de = a
	_droite(points, depart(), bout, pas, tours)
	points.append(Vector3(bout.x, tours, bout.y))
	return points


static func _droite(points: Array[Vector3], de: Vector2, a: Vector2, pas: float, tours: float) -> void:
	var nombre := maxi(ceili(de.distance_to(a) / pas), 1)
	for k in nombre:
		var ici := de.lerp(a, float(k) / nombre)
		points.append(Vector3(ici.x, tours, ici.y))


# --- La géométrie ---------------------------------------------------------------------

# Le centre du contact [param rang], et son rayon signé par le sens ; -1 : l'attache.
func _cercle(rang: int) -> Array:
	return [attache, 0.0] if rang < 0 else [pierres[contacts[rang].pierre], contacts[rang].sens * rayon]


# La droite qui touche deux cercles, dans l'ordre : [départ, arrivée]. Rayon 0 : un point.
static func _tangente(a: Vector2, rayon_a: float, b: Vector2, rayon_b: float) -> Array[Vector2]:
	var vers := b - a
	var loin := maxf(vers.length(), 0.000001)
	var sens := (vers / loin).rotated(-asin(clampf((rayon_b - rayon_a) / loin, -1.0, 1.0)))
	var gauche := Vector2(-sens.y, sens.x)
	return [a - gauche * rayon_a, b - gauche * rayon_b]


# De combien elle fait le tour du contact [param rang] avant de repartir vers ce cercle.
func _suivre(rang: int, vers: Vector2, rayon_vers: float) -> void:
	var ici := _cercle(rang)
	var centre: Vector2 = ici[0]
	var de := _cercle(rang - 1)
	var arrive := _tangente(de[0], de[1], centre, ici[1])[1] - centre
	var part := _tangente(centre, ici[1], vers, rayon_vers)[0] - centre
	var angle := (part.angle() - arrive.angle()) * contacts[rang].sens
	# Au-delà d'un tour, l'angle continue de compter.
	contacts[rang].angle += wrapf(angle - contacts[rang].angle, -PI, PI)


# La première pierre que la partie libre traverse, ou -1.
func _en_travers() -> int:
	var de := depart()
	var vers := bout - de
	var long := vers.length()
	if long < 0.000001:
		return -1
	var sens := vers / long
	var proche := -1
	var a := long
	for i: int in pierres:
		var ecart: Vector2 = pierres[i] - de
		var avance := ecart.dot(sens)
		if i != derniere() and avance > 0.0 and avance < a and absf(sens.cross(ecart)) < rayon - POSE:
			proche = i
			a = avance
	return proche


# [param avant] : d'où elle vient ; la pierre reste du côté où elle était.
func _poser(pierre: int, avant: Vector2) -> void:
	var contact := Contact.new()
	contact.pierre = pierre
	contact.sens = 1.0 if avant.cross(pierres[pierre] - depart()) > 0.0 else -1.0
	contacts.append(contact)
	var rang := contacts.size() - 1
	if rang > 0:
		var ici := _cercle(rang)
		_suivre(rang - 1, ici[0], ici[1])
	_suivre(rang, bout, 0.0)
