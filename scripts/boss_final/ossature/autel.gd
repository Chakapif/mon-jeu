extends StaticBody3D
## =============================================================================
## autel.gd — Un autel qu'un joueur touche : clic dessus, ou F tout près
## =============================================================================
## Scellé (éteint) jusqu'à ouvrir(). Le clic gauche ou droit bref vient de
## dialogue.gd, comme pour les arbres et les coffres. Une plateforme peut s'en
## servir tel quel :
##     autel.touche.connect(func(_joueur): autel_touche.emit(element))

signal touche(joueur: Node3D)

const Dalle := preload("res://scripts/boss_final/ossature/dalle_neant.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Calques := preload("res://scripts/calques.gd")

const GROUPE := &"autels_neant"

var couleur := Color.WHITE
var ouvert := false

var _reglages: Dictionary = ReglagesBossFinal.lire("ossature")["autel"]
var _flamme: MeshInstance3D
var _lampe: OmniLight3D


func _ready() -> void:
	add_to_group(GROUPE)
	collision_layer = Calques.DECOR
	collision_mask = 0
	var forme := CollisionShape3D.new()
	forme.shape = CylinderShape3D.new()
	forme.shape.radius = 0.8
	forme.shape.height = 1.2
	forme.position.y = 0.6
	add_child(forme)
	_creer_pierre()
	var boule := SphereMesh.new()
	boule.radius = 0.35
	boule.height = 0.7
	boule.material = Dalle._lueur(couleur, 1.0)
	_flamme = Dalle._maille(self, boule, Vector3(0.0, 1.8, 0.0))
	_flamme.visible = ouvert
	_lampe = OmniLight3D.new()
	_lampe.light_color = couleur
	_lampe.omni_range = 10.0
	_lampe.visible = ouvert
	add_child(_lampe)
	_lampe.position.y = 2.2
	var dialogue := _dialogue()
	if dialogue != null:
		dialogue.clic_dans_le_vide.connect(_sur_clic)
		dialogue.clic_gauche_bref.connect(func(_personnage: Node3D, point: Vector2) -> void: _sur_clic(point))


func ouvrir() -> void:
	ouvert = true
	_flamme.visible = true
	_lampe.visible = true


## [param joueur] le touche. Faux s'il est scellé, trop loin ou si le joueur est mort.
func toucher(joueur: Node3D) -> bool:
	if not ouvert or not OutilsJoueur.vivant(joueur) \
			or joueur.global_position.distance_to(global_position) > float(_reglages["portee"]):
		return false
	ouvert = false
	touche.emit(joueur)
	return true


# À remplacer pour montrer autre chose qu'une pierre (choix_arme.gd).
func _creer_pierre() -> void:
	var pierre := CylinderMesh.new()
	pierre.top_radius = 0.8
	pierre.bottom_radius = 1.0
	pierre.height = 1.2
	pierre.radial_segments = 8
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = couleur.darkened(0.6)
	pierre.material = matiere
	Dalle._maille(self, pierre, Vector3(0.0, 0.6, 0.0))


func _dialogue() -> Node:
	var joueur := get_tree().get_first_node_in_group("joueur")
	return joueur.get_parent().get_node_or_null("Dialogue") if joueur != null else null


func _sur_clic(point: Vector2) -> void:
	var camera := get_viewport().get_camera_3d()
	if not ouvert or camera == null or camera.is_position_behind(global_position):
		return
	var ecart := _ecart_au_clic(camera, point)
	# Entre deux autels ouverts, le clic prend celui qu'il montre.
	if ecart <= float(_reglages["rayon_clic"]) and get_tree().get_nodes_in_group(GROUPE).all(func(autre: Node3D) -> bool:
			return not autre.ouvert or autre._ecart_au_clic(camera, point) >= ecart):
		toucher(get_tree().get_first_node_in_group("joueur"))


func _ecart_au_clic(camera: Camera3D, point: Vector2) -> float:
	var milieu := global_position + Vector3.UP * 1.2
	var depart := camera.project_ray_origin(point)
	return milieu.distance_to(Geometry3D.get_closest_point_to_segment(milieu, depart, depart + camera.project_ray_normal(point) * 100.0))


func _shortcut_input(evenement: InputEvent) -> void:
	if not ouvert or not evenement.is_action_pressed("fouiller"):
		return
	var joueur := OutilsJoueur.plus_proche(get_tree().get_nodes_in_group("joueur"), global_position)
	if joueur == null:
		return
	# Entre deux autels ouverts, F prend le plus proche.
	var ecart := joueur.global_position.distance_to(global_position)
	for autre: Node3D in get_tree().get_nodes_in_group(GROUPE):
		if autre.ouvert and joueur.global_position.distance_to(autre.global_position) < ecart:
			return
	if toucher(joueur):
		get_viewport().set_input_as_handled()
