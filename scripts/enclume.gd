extends Node3D
## =============================================================================
## enclume.gd — L'enclume du château : clic droit pour ouvrir la forge
## =============================================================================
## Créée par metiers.gd. Si le décor a déjà une enclume (le nom est dans
## data/metiers.json, « enclume »), elle s'y installe sans rien ajouter. Sinon elle
## pose la sienne, avec ses braises, à la place écrite dans ce fichier.

const Calques := preload("res://scripts/calques.gd")
const Metiers := preload("res://scripts/metiers.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const FenetreForge := preload("res://scripts/fenetre_forge.gd")
const LA_SIENNE := "res://scenes/essais/enclume.tscn"
const FORME := Vector3(1.3, 1.15, 0.9)

var forgeron: Node
var fenetre: FenetreForge
var _invite: Label3D
var _reglages: Dictionary


func _ready() -> void:
	name = "EnclumeDuForgeron"
	add_to_group(ToucheFouiller.GROUPE)
	_reglages = Metiers.reglages("forgeron")["enclume"]
	var decor := get_parent().find_child(str(_reglages["decor"]), true, false) as Node3D
	if decor != null:
		global_transform = Transform3D(Basis(Vector3.UP, decor.global_rotation.y), decor.global_position)
		var zone := Area3D.new()  # le décor a déjà sa collision
		zone.collision_layer = Calques.CLIC_PNJ
		zone.collision_mask = 0
		var forme := CollisionShape3D.new()
		forme.shape = BoxShape3D.new()
		forme.shape.size = FORME
		forme.position.y = FORME.y / 2.0
		zone.add_child(forme)
		add_child(zone)
		forgeron.hauteur = _dessus(decor) - global_position.y
	else:
		_poser_la_sienne()
	_invite = Label3D.new()
	_invite.name = "Invite"
	_invite.text = ToucheFouiller.invite("forger")
	_invite.position.y = 1.9
	_invite.pixel_size = 0.001
	_invite.fixed_size = true
	_invite.no_depth_test = true
	_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_invite.font_size = 32
	_invite.outline_size = 8
	_invite.visible = false
	add_child(_invite)
	fenetre = FenetreForge.new()
	fenetre.enclume = self
	fenetre.forgeron = forgeron
	add_child(fenetre)


func _process(_delta: float) -> void:
	var proche := a_portee()
	_invite.visible = proche and not fenetre.est_ouverte() and not forgeron.au_travail()
	if not proche:
		fenetre.fermer()


## Faux pour un joueur mort.
func a_portee() -> bool:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	return heros != null and get_node("/root/Joueur").personnage.est_vivant() \
		and heros.global_position.distance_to(global_position) <= float(_reglages["portee_m"])


## Pourquoi elle ne s'ouvre pas maintenant (refus.gd), "" si elle s'ouvre.
func raison_du_refus() -> String:
	return "le forgeron est au travail : attends qu'il ait fini" if forgeron.au_travail() else ""


func clic_droit() -> bool:
	if forgeron.au_travail():
		return false
	fenetre.ouvrir()
	return true


# Le point le plus haut de l'enclume du décor : le fer et les étincelles y sont posés.
func _dessus(decor: Node3D) -> float:
	var haut := -INF
	for maille: Node in decor.find_children("*", "MeshInstance3D", true, false) + [decor]:
		if maille is MeshInstance3D:
			haut = maxf(haut, (maille.global_transform * maille.get_aabb()).end.y)
	return haut if is_finite(haut) else global_position.y + forgeron.hauteur


func _poser_la_sienne() -> void:
	position = Vector3(_reglages["place"][0], 0.0, _reglages["place"][1])
	rotation_degrees.y = float(_reglages["angle_degres"])
	var enclume := (load(LA_SIENNE) as PackedScene).instantiate()
	add_child(enclume)
	await get_tree().physics_frame  # le décor doit exister pour trouver le sol
	var solides: Array[RID] = []
	for corps: StaticBody3D in enclume.find_children("*", "StaticBody3D", false):
		solides.append(corps.get_rid())
	var rayon := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 4.0,
		global_position + Vector3.DOWN * 6.0, Calques.DECOR, solides)
	var touche := get_world_3d().direct_space_state.intersect_ray(rayon)
	if not touche.is_empty():
		global_position = touche["position"]
