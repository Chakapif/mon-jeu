extends Node3D
## =============================================================================
## poste_metier.gd — Là où un métier se fait : clic droit pour ouvrir sa fenêtre
## =============================================================================
## La base de enclume.gd et pierre_a_graver.gd. Si le décor a déjà un objet du nom écrit
## dans data/metiers.json (« decor »), le poste s'y installe sans rien ajouter. Sinon il
## pose sa propre scène, à la place écrite dans ce fichier.

const Calques := preload("res://scripts/calques.gd")
const Metiers := preload("res://scripts/metiers.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")

var metier: Node      # celui qui travaille ici
var fenetre: CanvasLayer
var action := ""      # ce que dit l'invite
var la_sienne := ""   # sa scène
var forme := Vector3.ONE
var _invite: Label3D
var _reglages: Dictionary


func _ready() -> void:
	add_to_group(ToucheFouiller.GROUPE)
	var decor := get_parent().find_child(str(_reglages["decor"]), true, false) as Node3D
	if decor != null:
		global_transform = Transform3D(Basis(Vector3.UP, decor.global_rotation.y), decor.global_position)
		var zone := Area3D.new()  # le décor a déjà sa collision
		zone.collision_layer = Calques.CLIC_PNJ
		zone.collision_mask = 0
		var boite := CollisionShape3D.new()
		boite.shape = BoxShape3D.new()
		boite.shape.size = forme
		boite.position.y = forme.y / 2.0
		zone.add_child(boite)
		add_child(zone)
	else:
		_poser_la_sienne()
	_invite = Label3D.new()
	_invite.name = "Invite"
	_invite.text = ToucheFouiller.invite(action)
	_invite.position.y = forme.y + 0.75
	_invite.pixel_size = 0.001
	_invite.fixed_size = true
	_invite.no_depth_test = true
	_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_invite.font_size = 32
	_invite.outline_size = 8
	_invite.visible = false
	add_child(_invite)
	add_child(fenetre)


func _process(_delta: float) -> void:
	var proche := a_portee()
	_invite.visible = proche and not fenetre.est_ouverte() and not metier.au_travail()
	if not proche:
		fenetre.fermer()


## Faux pour un joueur mort.
func a_portee() -> bool:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	return heros != null and get_node("/root/Joueur").personnage.est_vivant() \
		and heros.global_position.distance_to(global_position) <= float(_reglages["portee_m"])


func clic_droit() -> bool:
	if metier.au_travail():
		return false
	fenetre.ouvrir()
	return true


func _poser_la_sienne() -> void:
	position = Vector3(_reglages["place"][0], 0.0, _reglages["place"][1])
	rotation_degrees.y = float(_reglages["angle_degres"])
	var meuble := (load(la_sienne) as PackedScene).instantiate()
	add_child(meuble)
	await get_tree().physics_frame  # le décor doit exister pour trouver le sol
	var solides: Array[RID] = []
	for corps: StaticBody3D in meuble.find_children("*", "StaticBody3D", false):
		solides.append(corps.get_rid())
	var rayon := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 4.0,
		global_position + Vector3.DOWN * 6.0, Calques.DECOR, solides)
	var touche := get_world_3d().direct_space_state.intersect_ray(rayon)
	if not touche.is_empty():
		global_position = touche["position"]
