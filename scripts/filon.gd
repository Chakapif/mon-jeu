extends StaticBody3D
## =============================================================================
## filon.gd — Un filon de cristal : la roche, ses cristaux, sa fissure
## =============================================================================
## Une scène à poser où l'on veut (scenes/essais/filon.tscn) : tout ce qui est dans le
## groupe « filons » se récolte (prospecteur.gd). Il ne décide rien : il montre la
## fissure, perd ses cristaux, vole en éclats, puis revient quand le héros est loin.

const Calques := preload("res://scripts/calques.gd")
const FISSURE := preload("res://scripts/filon_fissure.gdshader")
const CHOC := preload("res://scenes/effets/meteorite_choc.tscn")
const GROUPE := &"filons"
const LOIN := 12.0        # m : il ne repousse pas sous les yeux du héros
const ECLATS := 9
const LUEUR := Color(0.6, 0.86, 1.0)
const COUPS_MAX := 6      # filon_fissure.gdshader
const RAYON_DU_CHOC := 4.0  # celui pour lequel meteorite_choc.tscn est faite

var pret := true

var _attente := 0.0
var _peinture: ShaderMaterial
var _eclats: Array[MeshInstance3D] = []
var _boite: AABB

@onready var roche := find_child("roche", true, false) as MeshInstance3D
@onready var cristaux := find_child("cristaux", true, false) as MeshInstance3D
@onready var _forme := CollisionShape3D.new()


func _ready() -> void:
	add_to_group(GROUPE)
	collision_layer = Calques.DECOR
	collision_mask = 0
	_forme.name = "Collision"
	_forme.shape = roche.mesh.create_convex_shape(true, true)
	add_child(_forme)
	_forme.global_transform = roche.global_transform
	_boite = _forme.transform * roche.mesh.get_aabb()
	_peinture = ShaderMaterial.new()
	_peinture.shader = FISSURE
	set_process(false)


func hauteur() -> float:
	return _boite.end.y


func centre() -> Vector3:
	return global_position + Vector3.UP * hauteur() * 0.5


## La moitié de sa largeur, vue dans la direction [param droite].
func demi_largeur(droite: Vector3) -> float:
	var ici := global_basis.inverse() * droite
	return absf(ici.x) * _boite.size.x / 2.0 + absf(ici.z) * _boite.size.z / 2.0


## Du bord de la roche à ce point, à plat.
func distance_bord(point: Vector3) -> float:
	var vers := centre() - point
	vers.y = 0.0
	return vers.length() - demi_largeur(vers.normalized())


## La fissure passe par [param coups] (places dans le monde) ; [param lueur] à 0 éteint la
## pointe. [param ouverture] : de 0 à 1, jusqu'à ce que la roche éclate.
func fissurer(coups: PackedVector3Array, pointe: Vector3, lueur: float, ouverture := 0.0, serre := 0.12) -> void:
	roche.material_overlay = _peinture
	var places := coups.duplicate()
	places.resize(COUPS_MAX)
	_peinture.set_shader_parameter("coups", places)
	_peinture.set_shader_parameter("nombre", mini(coups.size(), COUPS_MAX))
	_peinture.set_shader_parameter("pointe", pointe)
	_peinture.set_shader_parameter("lueur", lueur)
	_peinture.set_shader_parameter("serre", serre)
	_peinture.set_shader_parameter("ouverture", ouverture)


func eteindre() -> void:
	roche.material_overlay = null


## Récolté : plus de cristaux jusqu'à son retour, dans [param secondes].
func epuiser(secondes: float) -> void:
	pret = false
	cristaux.visible = false
	_attente = secondes
	set_process(true)


## La roche vole en morceaux ; ils restent au sol jusqu'à son retour.
func eclater(rayon: float) -> void:
	eteindre()
	roche.visible = false
	_forme.disabled = true
	var choc := CHOC.instantiate() as Node3D
	choc.get_node("Pierres").mesh = roche.mesh
	choc.scale = Vector3.ONE * rayon / RAYON_DU_CHOC
	add_child(choc)
	choc.get_node("Feu").free()  # de la roche et du cristal : rien ne brûle
	for gerbe: CPUParticles3D in choc.find_children("*", "CPUParticles3D"):
		gerbe.emitting = true
	var eclair := choc.get_node("Eclair") as OmniLight3D
	eclair.light_color = LUEUR
	eclair.create_tween().tween_property(eclair, "light_energy", 0.0, 0.8)
	choc.create_tween().tween_callback(choc.queue_free).set_delay(5.0)
	for i in ECLATS:
		_lancer_un_eclat(i, rayon)


func _lancer_un_eclat(i: int, rayon: float) -> void:
	var eclat := MeshInstance3D.new()
	eclat.mesh = roche.mesh
	eclat.scale = Vector3.ONE * randf_range(0.13, 0.32) * roche.global_basis.x.length()
	add_child(eclat)
	_eclats.append(eclat)
	var vers := Vector3.FORWARD.rotated(Vector3.UP, TAU * (i + randf() * 0.6) / ECLATS)
	var arrivee := vers * rayon * randf_range(0.2, 0.75)
	var monde := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		to_global(arrivee) + Vector3.UP * 4.0, to_global(arrivee) + Vector3.DOWN * 6.0, Calques.DECOR))
	if not monde.is_empty():
		arrivee = to_local(monde["position"])
	arrivee.y -= eclat.scale.x * 0.35  # un peu enfoncé
	var depart := Vector3(0.0, hauteur() * 0.5, 0.0) + vers * 0.4
	var sommet := randf_range(1.2, 3.0)
	var tour := Vector3(randf(), randf(), randf()).normalized()
	var vol := eclat.create_tween()
	vol.tween_method(func(t: float) -> void:
		eclat.position = depart.lerp(arrivee, t) + Vector3.UP * sommet * 4.0 * t * (1.0 - t)
		eclat.basis = Basis(tour, t * 7.0).scaled(eclat.basis.get_scale()), 0.0, 1.0, randf_range(0.55, 0.85))


func _process(delta: float) -> void:
	_attente -= delta
	if _attente > 0.0:
		return
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros == null or heros.global_position.distance_to(global_position) > LOIN:
		revenir()


func revenir() -> void:
	pret = true
	eteindre()
	roche.visible = true
	cristaux.visible = true
	_forme.disabled = false
	for eclat in _eclats:
		eclat.queue_free()
	_eclats.clear()
	set_process(false)
