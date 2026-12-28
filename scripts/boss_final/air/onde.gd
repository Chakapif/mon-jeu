extends Node3D
## =============================================================================
## onde.gd — L'onde de choc de la rafale : où elle est, qui elle atteint
## =============================================================================
## Un front rond part du Griffon et avance à « vitesse_m_s ». Un mur des Ruines
## l'arrête ; derrière lui, le calme. Les abris sont calculés dès l'annonce, un
## rayon par secteur : ce que montre onde_dessin.gd est ce qui protège, exactement.
## Enfant des îlots : quand ils tournent, elle tourne avec eux.
##   preparer()  les abris se voient      partir()   l'onde s'en va
##   avancer()   qui vient d'être pris    annuler()  plus rien

const Dessin := preload("res://scripts/boss_final/air/onde_dessin.gd")
const SECTEURS := 180
const LOIN := 1000.0  # aucun mur
const HAUTEUR_DU_RAYON := 1.0
## Derrière la face du mur, où se tenir.
const RECUL := 1.7
## Un coin de mur ne suffit pas pour s'y cacher.
const LARGEUR_UTILE := 1.8

var vitesse := 14.0
var portee := 34.0
## Distance du front au centre.
var rayon := 0.0
var en_route := false
## Par secteur : à quelle distance un mur l'arrête (LOIN : jamais).
var arrets := PackedFloat32Array()

var _distances := {}  # joueur -> sa distance au centre, à l'image d'avant
var _dessin: Dessin


func _ready() -> void:
	_dessin = Dessin.new()
	_dessin.onde = self
	add_child(_dessin)
	annuler()


## Cherche ce que chaque mur de [param ruines] protège. [param joueurs] : ils
## n'arrêtent pas le vent.
func preparer(ruines: Node3D, joueurs: Array) -> void:
	var exclus: Array[RID] = []
	for joueur: CollisionObject3D in joueurs:
		exclus.append(joueur.get_rid())
	arrets.fill(LOIN)
	var espace := get_world_3d().direct_space_state
	for i in SECTEURS:
		var de := to_global(Vector3.UP * HAUTEUR_DU_RAYON)
		var vers := to_global(direction(i) * portee + Vector3.UP * HAUTEUR_DU_RAYON)
		var choc := espace.intersect_ray(PhysicsRayQueryParameters3D.create(de, vers, 1, exclus))
		if not choc.is_empty() and ruines.is_ancestor_of(choc["collider"]):
			arrets[i] = distance(choc["position"])
	_dessin.montrer_les_abris(ruines)


func partir() -> void:
	rayon = 0.0
	en_route = true
	_distances.clear()
	_dessin.partir()


func annuler() -> void:
	en_route = false
	rayon = 0.0
	arrets.resize(SECTEURS)
	arrets.fill(LOIN)
	_dessin.cacher()


## Le front avance. Renvoie ceux de [param joueurs] qu'il vient d'atteindre, sans
## mur devant eux. Il ne passe qu'une fois sur chacun.
func avancer(delta: float, joueurs: Array) -> Array:
	var avant := rayon
	rayon += vitesse * delta
	var pris := []
	for joueur: Node3D in joueurs:
		var ici := distance(joueur.global_position)
		if _distances.get(joueur, ici) >= avant and ici < rayon and not abrite(joueur.global_position):
			pris.append(joueur)
		_distances[joueur] = ici
	if rayon >= portee:
		en_route = false
		_dessin.finir()
	return pris


## Vrai s'il y a un mur entre le Griffon et ce point.
func abrite(point: Vector3) -> bool:
	return arrets[secteur(point)] < distance(point)


## Derrière le mur le plus proche de [param point] (dans le monde).
func place_abritee(point: Vector3) -> Vector3:
	var meilleure := point
	var courte := INF
	for abri: Dictionary in abris():
		if abri["largeur"] < LARGEUR_UTILE:
			continue
		var place := to_global(abri["direction"] * (abri["arret"] + RECUL))
		if place.distance_to(point) < courte:
			courte = place.distance_to(point)
			meilleure = place
	return meilleure


## Un par mur : « direction » de son milieu, « arret » et « largeur » en mètres.
func abris() -> Array[Dictionary]:
	var liste: Array[Dictionary] = []
	var debut := -1
	for i in SECTEURS + 1:
		var mur := i < SECTEURS and arrets[i] < LOIN
		# Deux murs côte à côte ne sont pas à la même distance.
		var coupe := mur and debut >= 0 and absf(arrets[i] - arrets[i - 1]) > 1.0
		if debut >= 0 and (not mur or coupe):
			var milieu := (debut + i - 1) / 2.0
			var arret := arrets[roundi(milieu)]
			liste.append({"direction": direction(milieu), "arret": arret,
				"largeur": (i - debut) * TAU / SECTEURS * (arret + RECUL)})
			debut = -1
		if mur and debut < 0:
			debut = i
	return liste


func direction(rang: float) -> Vector3:
	var angle := TAU * (rang + 0.5) / SECTEURS
	return Vector3(cos(angle), 0.0, sin(angle))


func secteur(point: Vector3) -> int:
	var p := to_local(point)
	return posmod(floori(atan2(p.z, p.x) / TAU * SECTEURS), SECTEURS)


func distance(point: Vector3) -> float:
	var p := to_local(point)
	return Vector2(p.x, p.z).length()
