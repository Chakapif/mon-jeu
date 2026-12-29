extends Node3D
## =============================================================================
## eclairs_du_ciel.gd — Un cercle rouge au sol, puis l'éclair : à esquiver
## =============================================================================
## Contre les morceaux, un nouveau toutes les « chaque_s » secondes, qui tombe
## « annonce_s » plus tard, là où le héros va passer : c'est la phase qui le dit
## (phase.gd, ou_frapper). Les portes en appellent un à la fois, avec annoncer().
## Il ne fait que des dégâts : ni étourdissement, ni recul, ni punition. Le bouclier
## ne l'arrête pas : rouge, on esquive.
## Réglages : « eclairs_du_ciel » dans foudre.json.

signal tombe(point: Vector3, touches: int)

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Conduite := preload("res://scripts/boss_final/foudre/conduite.gd")
const Annonce := preload("res://scripts/boss_final/foudre/annonce.gd")
const HAUTEUR_DU_CIEL := 40.0

var joueurs: Array = []
## Rend vrai pour un joueur qui ne peut pas bouger : rien ne le touche.
var epargne := Callable()
## (joueur) -> {"point"} ; {} : pas maintenant, on redemande au pas suivant.
var viser := Callable()
var tombes := 0
var recus := 0

var _r: Dictionary = Formes.reglages()["eclairs_du_ciel"]
var _avant_le_prochain := float(_r["chaque_s"])
var _rang := 0
# {"reste": secondes, "point": Vector3, "rayon": mètres, "dessin": annonce.gd}
var _annonces: Array[Dictionary] = []


## Tout ce qui est annoncé disparaît, et le prochain attend son tour.
func effacer() -> void:
	for annonce in _annonces:
		annonce["dessin"].queue_free()
	_annonces.clear()
	_avant_le_prochain = float(_r["chaque_s"])


## Remet les comptes à zéro et les rend : [tombés, reçus].
func bilan() -> Array:
	var comptes := [tombes, recus]
	tombes = 0
	recus = 0
	return comptes


## Secondes avant qu'un éclair tombe sur [param point] ; INF : aucun.
func menace(point: Vector3) -> float:
	var plus_tot := INF
	for annonce in _annonces:
		if _dans(annonce, point):
			plus_tot = minf(plus_tot, annonce["reste"])
	return plus_tot


## Les zones annoncées en ce moment : des Vector4 (place, rayon). Le décor s'y tait.
func zones() -> Array[Vector4]:
	var toutes: Array[Vector4] = []
	for annonce in _annonces:
		var point: Vector3 = annonce["point"]
		toutes.append(Vector4(point.x, point.y, point.z, annonce["rayon"]))
	return toutes


func annoncer(point: Vector3, rayon := float(_r["rayon_m"])) -> void:
	var dessin := Annonce.new(rayon)
	add_child(dessin)
	dessin.global_position = point
	_annonces.append({"reste": float(_r["annonce_s"]), "point": point, "rayon": rayon, "dessin": dessin})


func _physics_process(delta: float) -> void:
	for annonce in _annonces.duplicate():
		annonce["reste"] -= delta
		if annonce["reste"] <= 0.0:
			_annonces.erase(annonce)
			_tomber(annonce)
		else:
			annonce["dessin"].avancer(1.0 - float(annonce["reste"]) / float(_r["annonce_s"]))
	_avant_le_prochain -= delta
	if _avant_le_prochain > 0.0 or not viser.is_valid():
		return
	var debout := joueurs.filter(Conduite.vivant)
	if debout.is_empty():
		return
	var place: Dictionary = viser.call(debout[_rang % debout.size()])
	if place.is_empty():
		return
	_rang += 1
	_avant_le_prochain = float(_r["chaque_s"])
	annoncer(place["point"])


func _dans(annonce: Dictionary, point: Vector3) -> bool:
	var haut: float = point.y - annonce["point"].y
	return Formes.a_plat(point, annonce["point"]) <= annonce["rayon"] \
		and haut > -1.0 and haut < float(_r["hauteur_m"])


func _tomber(annonce: Dictionary) -> void:
	annonce["dessin"].queue_free()
	var point: Vector3 = annonce["point"]
	Formes.eclair(self, point + Vector3.UP * HAUTEUR_DU_CIEL, point)
	Formes.son(self, "eclair", point)
	tombes += 1
	var touches := 0
	for joueur: Node3D in joueurs.filter(Conduite.vivant):
		if not _dans(annonce, joueur.global_position) or epargne.is_valid() and epargne.call(joueur):
			continue
		touches += 1
		_blesser(joueur)
	if touches > 0:
		recus += 1
	tombe.emit(point, touches)


# Une part de sa vie, comme les punitions, mais sans rien d'autre.
func _blesser(joueur: Node3D) -> void:
	var personnage: Personnage = get_node("/root/Joueur").personnage
	Punitions.annoncer(self, "foudre/éclair du ciel")
	joueur.get_node("CombatJoueur").stats.blesser(
		ceili(personnage.pv_max_sans_equipement() * float(_r["part_vie"])))
	Punitions.noter("foudre : éclair du ciel reçu, vie %d" % personnage.obtenir_pv())
