extends Node3D
## =============================================================================
## attaques.gd — Ce que lance l'Élémentaire, toujours annoncé 2,5 s avant
## =============================================================================
##   ligne         un trait rouge au sol, puis l'éclair : sortir du trait (dash)
##   boule         jaune : la parer change la charge, l'esquiver la garde
##   grand_eclair  une ombre au sol sous le joueur, puis l'éclair (majeure)
##   cases         une case sur deux s'allume (arene.gd fait la décharge)
## Ce script dit qui est touché ; la plateforme décide de la punition.

signal touche(joueur: Node3D, esprit: String, erreur: String)
signal paree(joueur: Node3D)

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const EffetsDanger := preload("res://scripts/effets_danger.gd")
const Boule := preload("res://scripts/boss_final/foudre/boule.gd")
const HAUTEUR_DU_CIEL := 40.0

var joueurs: Array = []
var arene: Node3D
## Rend vrai pour un joueur que rien ne touche.
var epargne := Callable()
## Secondes depuis la dernière attaque jaune : le bouclier a besoin de repos.
var depuis_jaune := INF

var _r: Dictionary = Formes.reglages()["attaques"]
var _parite := 0
# {"reste": secondes, "dessin": Node3D, "dans": point -> bool, "montrer": Callable,
#  "esprit", "erreur"}
var _annonces: Array[Dictionary] = []


## Lance [param nom] depuis [param source] vers [param cible]. Faux si cette
## attaque ne sert à rien maintenant (joueur perché : le socle s'en charge).
func lancer(nom: String, source: Node3D, cible: Node3D) -> bool:
	if not is_instance_valid(cible):
		return false
	var perche := arene.to_local(cible.global_position).y > 2.0
	match nom:
		"cases":
			if perche:
				return false
			_parite = 1 - _parite
			arene.allumer(arene.damier(_parite))
		"ligne":
			if perche:
				return false
			_ligne(source.global_position, cible)
		"grand_eclair":
			_grand_eclair(cible.global_position)
		"boule":
			boule(source.global_position + Vector3.UP * 2.0, cible)
		_:
			push_warning("attaques.gd : attaque inconnue « %s »" % nom)
			return false
	return true


## Tout ce qui est annoncé ou en vol disparaît.
func effacer() -> void:
	for annonce in _annonces:
		annonce["dessin"].queue_free()
	_annonces.clear()
	effacer_les_boules()


func effacer_les_boules() -> void:
	for enfant in get_children():
		if enfant is Boule:
			enfant.queue_free()


func boule(depuis: Vector3, cible: Node3D) -> void:
	var nouvelle := Boule.new()
	nouvelle.joueurs = joueurs
	nouvelle.epargne = epargne
	nouvelle.paree.connect(paree.emit)
	nouvelle.touche.connect(func(joueur: Node3D) -> void: touche.emit(joueur, "eau", "boule"))
	nouvelle.finie.connect(func() -> void: depuis_jaune = 0.0)
	add_child(nouvelle)
	nouvelle.lancer(depuis, cible, float(_r["annonce_s"]))


## Secondes avant qu'un coup annoncé tombe sur [param point] ; INF : aucun.
func menace(point: Vector3) -> float:
	var plus_tot := INF
	for annonce in _annonces:
		if annonce["dans"].call(point):
			plus_tot = minf(plus_tot, annonce["reste"])
	return plus_tot


func _physics_process(delta: float) -> void:
	depuis_jaune += delta
	for annonce in _annonces.duplicate():
		annonce["reste"] -= delta
		if annonce["reste"] <= 0.0 and annonce in _annonces:
			_annonces.erase(annonce)
			_frapper(annonce)


func _frapper(annonce: Dictionary) -> void:
	annonce["dessin"].queue_free()
	annonce["montrer"].call()
	for joueur: Node3D in joueurs:
		if is_instance_valid(joueur) and not (epargne.is_valid() and epargne.call(joueur)) \
				and annonce["dans"].call(joueur.global_position):
			touche.emit(joueur, annonce["esprit"], annonce["erreur"])


func _annoncer(dessin: Node3D, dans: Callable, montrer: Callable, esprit: String, erreur: String) -> void:
	_annonces.append({"reste": float(_r["annonce_s"]), "dessin": dessin, "dans": dans,
		"montrer": montrer, "esprit": esprit, "erreur": erreur})


func _ligne(source: Vector3, cible: Node3D) -> void:
	var r: Dictionary = _r["ligne"]
	var depart := Vector3(source.x, arene.global_position.y, source.z)
	var vers := cible.global_position - depart
	vers.y = 0.0
	vers = vers.normalized() if vers.length() > 0.1 else Vector3.BACK
	var bout := depart + vers * float(r["longueur_m"])
	var demi := float(r["demi_largeur_m"])
	var ancre := _ancre(depart)
	EffetsDanger.couloir(ancre, vers, float(r["longueur_m"]), demi, Formes.couleur("rouge", 0.45))
	var dans := func(point: Vector3) -> bool:
		var au_sol := Vector3(point.x, depart.y, point.z)
		return au_sol.distance_to(Geometry3D.get_closest_point_to_segment(au_sol, depart, bout)) <= demi \
			and point.y - depart.y < float(r["hauteur_m"])
	var montrer := func() -> void:
		for hauteur: float in [0.4, 1.0]:
			Formes.eclair(self, depart + Vector3.UP * hauteur, bout + Vector3.UP * hauteur)
		Formes.son(self, "eclair", depart)
	_annoncer(ancre, dans, montrer, "eau", "eclair")


func _grand_eclair(centre: Vector3) -> void:
	var rayon := float(_r["grand_eclair"]["rayon_m"])
	var ancre := _ancre(centre)
	EffetsDanger.disque(ancre, rayon, Color(0.02, 0.0, 0.06, 0.8))
	var dans := func(point: Vector3) -> bool:
		return Formes.a_plat(point, centre) <= rayon
	var montrer := func() -> void:
		for i in 3:
			var bord := Vector3(rayon * 0.6, 0, 0).rotated(Vector3.UP, i * TAU / 3.0)
			Formes.eclair(self, centre + Vector3.UP * HAUTEUR_DU_CIEL, centre + bord)
		Formes.son(self, "tonnerre", centre)
	_annoncer(ancre, dans, montrer, "foudre", "grand_eclair")


func _ancre(point: Vector3) -> Node3D:
	var ancre := Node3D.new()
	ancre.top_level = true
	add_child(ancre)
	ancre.global_position = point
	return ancre
