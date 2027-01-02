extends Node3D
## =============================================================================
## place.gd — Un modèle à sa place dans la rangée : son socle, lui, et ce qui arrête le héros
## =============================================================================
## Le milieu de sa façade est à l'origine ; il s'étend vers le nord (-Z). Trois états : rien, sa version de loin
## (s'il en a une), lui en entier. Le chargement se fait en tâche de fond par Godot (ResourceLoader), le jeu ne
## s'arrête pas. Ce qui bloque vient tout fait du paquet (corps.res).

signal montre(place: Node3D)

const Classement := preload("res://scripts/carte_chateaux/classement.gd")
const Calques := preload("res://scripts/calques.gd")
const PIERRE := Color("#6f6a62")
const BORD_DU_SOCLE := 0.5  # m, autour de l'objet

var fiche: Dictionary
var largeur := 0.0      # m, le long de la rangée, socle compris
var profondeur := 0.0   # m
var socle := 0.0        # m de haut
var en_entier := false  # ce qui est demandé
var erreur := ""

var _demande := ""      # le chemin en cours de chargement
var _demande_a := 0
var _montre := ""       # le chemin à l'écran
var _modele: Node3D


func _init(sa_fiche: Dictionary, hauteur_du_socle: float) -> void:
	fiche = sa_fiche
	name = "Place_" + str(fiche["id"])
	var boite := _boite()
	socle = hauteur_du_socle if fiche["sorte"] == "objet" else 0.0
	var bord := BORD_DU_SOCLE * 2.0 if socle > 0.0 else 0.0
	largeur = boite.size.x + bord
	profondeur = boite.size.z + bord
	if socle > 0.0:
		_poser_le_socle()
	set_process(false)


# La place que prend le modèle une fois à sa taille et tourné, dans son propre repère.
func _boite() -> AABB:
	return Transform3D(_tour()) * AABB(fiche["bas"] * float(fiche["echelle"]), fiche["taille"])


func _tour() -> Basis:
	return Basis(Vector3.UP, deg_to_rad(float(fiche.get("tour_deg", 0.0))))


## Le centre de ce qu'on regarde, dans le monde.
func milieu() -> Vector3:
	return global_position + Vector3(0.0, socle + fiche["taille"].y / 2.0, -profondeur / 2.0)


## Demande le modèle en entier, ou seulement sa version de loin.
func demander(entier: bool) -> void:
	en_entier = entier
	var id := str(fiche["id"])
	var voulu: String = Classement.chemin(id) if entier else Classement.chemin(id + "-loin") if fiche["loin"] else ""
	if _demande == voulu and voulu != "" or _demande == "" and _montre == voulu:
		return
	if voulu == "":
		_demande = ""
		_retirer()
		return
	_demande = voulu
	_demande_a = Time.get_ticks_msec()
	if ResourceLoader.load_threaded_request(voulu) != OK:
		_rater()
		return
	set_process(true)


## Vrai si le modèle entier est à l'écran.
func prete() -> bool:
	return _modele != null and _montre == Classement.chemin(str(fiche["id"]))


func _process(_delta: float) -> void:
	if _demande == "":
		set_process(false)
		return
	match ResourceLoader.load_threaded_get_status(_demande):
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		ResourceLoader.THREAD_LOAD_LOADED:
			_poser(ResourceLoader.load_threaded_get(_demande) as PackedScene)
		_:
			_rater()


func _rater() -> void:
	erreur = "ne se charge pas : " + _demande
	_demande = ""
	set_process(false)
	get_node("/root/Debug").noter("chateaux", "%s %s" % [fiche["nom"], erreur])
	montre.emit(self)


func _poser(scene: PackedScene) -> void:
	var chemin := _demande
	_demande = ""
	set_process(false)
	_retirer()
	if scene == null:
		_demande = chemin
		_rater()
		return
	var echelle := float(fiche["echelle"])
	var boite := _boite()
	_modele = Node3D.new()
	_modele.name = "Modele"
	# Son milieu sur la ligne, sa façade au bord, son pied sur le socle.
	_modele.position = Vector3(-boite.get_center().x, socle - boite.position.y, -boite.end.z - (BORD_DU_SOCLE if socle > 0.0 else 0.0))
	_modele.basis = _tour()
	var lui := scene.instantiate() as Node3D
	lui.scale *= echelle
	_modele.add_child(lui)
	_montre = chemin
	var entier := prete()
	if entier:
		_poser_le_corps(chemin.get_base_dir().path_join("corps.res"), echelle)
	add_child(_modele)
	if entier:
		get_node("/root/Debug").noter("chateaux", "%s en place en %d ms : %d triangles, %.1f Mo d'images, %.1f m de haut" % [
			fiche["nom"], Time.get_ticks_msec() - _demande_a, fiche["triangles"], fiche["images_mo"], fiche["taille"].y])
	montre.emit(self)


# Les points sont agrandis, pas le nœud : Godot n'aime pas un corps mis à l'échelle.
func _poser_le_corps(chemin: String, echelle: float) -> void:
	var lu := load(chemin) as ConcavePolygonShape3D if ResourceLoader.exists(chemin) else null
	if lu == null:
		return
	var forme := ConcavePolygonShape3D.new()
	forme.backface_collision = true
	forme.set_faces(Transform3D(Basis.from_scale(Vector3.ONE * echelle)) * lu.get_faces())
	_ajouter_un_corps(_modele, forme, Vector3.ZERO)


func _poser_le_socle() -> void:
	var taille := Vector3(largeur, socle, profondeur)
	var milieu_du_socle := Vector3(0.0, socle / 2.0, -profondeur / 2.0)
	var bloc := MeshInstance3D.new()
	bloc.name = "Socle"
	bloc.mesh = BoxMesh.new()
	(bloc.mesh as BoxMesh).size = taille
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = PIERRE
	matiere.roughness = 0.95
	bloc.material_override = matiere
	bloc.position = milieu_du_socle
	add_child(bloc)
	var forme := BoxShape3D.new()
	forme.size = taille
	_ajouter_un_corps(self, forme, milieu_du_socle)


static func _ajouter_un_corps(ou: Node3D, forme: Shape3D, place: Vector3) -> void:
	var corps := StaticBody3D.new()
	corps.collision_layer = Calques.DECOR
	corps.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = forme
	corps.position = place
	corps.add_child(collision)
	ou.add_child(corps)


func _retirer() -> void:
	_montre = ""
	if _modele != null:
		_modele.queue_free()
		_modele = null


func _exit_tree() -> void:
	# Un chargement laissé en route serait signalé par Godot en quittant.
	if _demande != "" and ResourceLoader.load_threaded_get_status(_demande) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		ResourceLoader.load_threaded_get(_demande)
		_demande = ""
