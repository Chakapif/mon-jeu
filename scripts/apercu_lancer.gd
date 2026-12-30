extends Node3D
## =============================================================================
## apercu_lancer.gd — Le fil et le trait d'arrivée d'un objet qu'on va lancer
## =============================================================================
## Il ne fait que montrer le chemin de objet_lance.gd. Un fil clair et fin, un trait
## gravé au bord exact de la zone, posé sur le relief, et un petit repère au centre :
## ni bleu vif, ni rouge et or, réservés aux attaques. Visible à travers le relief.

const Calques := preload("res://scripts/calques.gd")
const VISEE := preload("res://scripts/effets_lances/visee.gdshader")
const TOUR := 96           # côtés du rond
const APPUIS := 24         # points où l'on cherche vraiment le sol
const LARGE := 0.9         # le voile, à l'intérieur du trait
const REPERE := 0.22       # rayon du repère au centre
const MONTEE := 2.5        # le sol se cherche à cette hauteur au-dessus du centre...
const DESCENTE := 4.0      # ... et jusque-là au-dessous
const AU_DESSUS := 0.06

var _fil := ImmediateMesh.new()
var _rond := ArrayMesh.new()
var _matiere_fil := ShaderMaterial.new()
var _matiere_rond := ShaderMaterial.new()
var _arrivee := Vector3.ZERO
var _rayon := 0.0


func _ready() -> void:
	name = "ApercuLancer"
	top_level = true
	global_transform = Transform3D.IDENTITY  # ses points sont ceux du monde, où qu'on le pose
	# Recalculé à chaque image : l'interpolation le ferait traîner.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_matiere_fil.set_shader_parameter("fil", true)
	_matiere_rond.set_shader_parameter("large", LARGE)
	_poser(_rond, _matiere_rond)
	_poser(_fil, _matiere_fil)
	cacher()


func _poser(maille: Mesh, matiere: ShaderMaterial) -> void:
	matiere.shader = VISEE
	var forme := MeshInstance3D.new()
	forme.mesh = maille
	forme.material_override = matiere
	forme.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(forme)


func montrer(chemin: PackedVector3Array, rayon: float) -> void:
	_tracer_le_fil(chemin)
	# Le sol n'est relu que si le rond a bougé.
	if not visible or rayon != _rayon or chemin[-1].distance_to(_arrivee) > 0.02:
		_arrivee = chemin[-1]
		_rayon = rayon
		_tracer_le_rond()
	visible = true


## Ce tir ne partira pas : le fil et le rond se brisent, couleur de braise sombre, à la même place.
func refuser(refuse: bool) -> void:
	_matiere_fil.set_shader_parameter("refuse", refuse)
	_matiere_rond.set_shader_parameter("refuse", refuse)


func cacher() -> void:
	visible = false


## Où l'objet arriverait, et jusqu'où il agirait (tests).
func arrivee() -> Vector3:
	return _arrivee


func rayon() -> float:
	return _rayon


func _tracer_le_fil(chemin: PackedVector3Array) -> void:
	_fil.clear_surfaces()
	_fil.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in chemin.size():
		_fil.surface_set_normal((chemin[mini(i + 1, chemin.size() - 1)] - chemin[maxi(i - 1, 0)]).normalized())
		for cote in [-1.0, 1.0]:
			_fil.surface_set_uv(Vector2(float(i) / (chemin.size() - 1), cote))
			_fil.surface_add_vertex(chemin[i])
	_fil.surface_end()


func _tracer_le_rond() -> void:
	var espace := get_world_3d().direct_space_state
	var requete := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, Calques.DECOR)
	var exclus: Array[RID] = []
	for joueur: CollisionObject3D in get_tree().get_nodes_in_group("joueur"):
		exclus.append(joueur.get_rid())
	requete.exclude = exclus
	var centre := _hauteur(espace, requete, _arrivee, _arrivee.y)
	var hauteurs := PackedFloat32Array()
	for i in APPUIS:
		hauteurs.append(_hauteur(espace, requete, _arrivee + _dehors(float(i) / APPUIS) * _rayon, centre))
	_rond.clear_surfaces()
	_anneau(hauteurs, centre, _rayon, _rayon - LARGE)
	_anneau(hauteurs, centre, REPERE, 0.0)


func _anneau(hauteurs: PackedFloat32Array, centre: float, dehors: float, dedans: float) -> void:
	var points := PackedVector3Array()
	var places := PackedVector2Array()
	for i in TOUR + 1:
		var part := float(i) / TOUR
		# Entre deux appuis, une pente douce.
		var place := part * APPUIS
		var bord := lerpf(hauteurs[int(place) % APPUIS], hauteurs[(int(place) + 1) % APPUIS], place - int(place))
		for r: float in [dehors, dedans]:
			var point := _arrivee + _dehors(part) * r
			point.y = lerpf(centre, bord, r / _rayon) + AU_DESSUS
			points.append(point)
			places.append(Vector2(part, dehors - r))
	var donnees := []
	donnees.resize(Mesh.ARRAY_MAX)
	donnees[Mesh.ARRAY_VERTEX] = points
	donnees[Mesh.ARRAY_TEX_UV] = places
	_rond.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, donnees)


func _dehors(part: float) -> Vector3:
	return Vector3(cos(part * TAU), 0.0, sin(part * TAU))


# Hauteur du sol sous ce point, ou [param sinon] s'il n'y en a pas : au-dessus du vide,
# contre un mur, le rond reste à la hauteur du centre.
func _hauteur(espace: PhysicsDirectSpaceState3D, requete: PhysicsRayQueryParameters3D, point: Vector3, sinon: float) -> float:
	requete.from = Vector3(point.x, _arrivee.y + MONTEE, point.z)
	requete.to = Vector3(point.x, _arrivee.y - DESCENTE, point.z)
	var sol := espace.intersect_ray(requete)
	return sol.position.y if not sol.is_empty() else sinon
