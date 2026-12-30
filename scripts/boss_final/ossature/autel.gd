extends StaticBody3D
## =============================================================================
## autel.gd — Un autel qu'un joueur touche : clic dessus, ou F tout près
## =============================================================================
## Scellé (éteint) jusqu'à ouvrir() : alors ses signes gravés luisent et une flamme de la
## couleur de l'élément s'élève de la vasque. Le clic gauche ou droit bref vient de
## dialogue.gd, comme pour les arbres et les coffres. Une plateforme peut s'en
## servir tel quel :
##     autel.couleur = Color("a8733a")   # la lueur
##     autel.pierre = ma_roche           # facultatif : la roche du lieu (roche.gdshader)
##     autel.touche.connect(func(_joueur): autel_touche.emit(element))
## Forme : assets/boss_final/monde/autels.glb (outils/mondes/autels.py).

signal touche(joueur: Node3D)

const Dalle := preload("res://scripts/boss_final/ossature/dalle_neant.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Calques := preload("res://scripts/calques.gd")

const Bruit := preload("res://scripts/boss_final/monde/bruit_de_monde.gd")
const COLONNE := preload("res://scripts/boss_final/monde/colonne.gdshader")
const FLAMME := preload("res://scripts/boss_final/monde/feu_follet.gdshader")
const ROCHE := preload("res://scripts/boss_final/monde/roche.gdshader")
const FORMES := "res://assets/boss_final/monde/autels.glb"

const GROUPE := &"autels_neant"

var couleur := Color.WHITE
## La matière de la pierre. Sans elle, une vieille pierre grise.
var pierre: Material
var ouvert := false

var _reglages: Dictionary = ReglagesBossFinal.lire("ossature")["autel"]
var _flamme: MeshInstance3D
var _gravure: ShaderMaterial  # la pierre de cet autel, si ses signes savent luire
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
	_flamme = Dalle._maille(self, _voile_de_flamme(), Vector3(0.0, 2.05, 0.0))
	_flamme.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flamme.visible = ouvert
	_dresser_la_colonne()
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
	if _gravure != null:
		_gravure.set_shader_parameter("gravure", Vector3(couleur.r, couleur.g, couleur.b) * 1.5)
	_flamme.visible = true
	_lampe.visible = true


## [param joueur] le touche. Faux s'il est scellé, trop loin ou si le joueur est mort.
func toucher(joueur: Node3D) -> bool:
	if not ouvert or not OutilsJoueur.vivant(joueur) \
			or joueur.global_position.distance_to(global_position) > float(_reglages["portee"]):
		if get_node("/root/Debug").une_par_seconde("autel refusé " + name):  # un pilote d'essai insiste à chaque image
			Punitions.noter("autel %s : rien, %s" % [name, "il est fermé" if not ouvert
			else "le héros est à terre" if not OutilsJoueur.vivant(joueur) else "le héros est à %.1f m (%.1f au plus)" % [
					joueur.global_position.distance_to(global_position), float(_reglages["portee"])]])
		return false
	Punitions.noter("autel %s touché" % name)
	ouvert = false
	touche.emit(joueur)
	return true


# À remplacer pour montrer autre chose qu'une pierre (choix_arme.gd).
func _creer_pierre() -> void:
	tailler("AutelCommun")


# Ouvert, il se voit de l'autre bout de l'arène. Accrochée à la flamme : elle s'éteint avec elle.
func _dresser_la_colonne() -> void:
	dresser_une_colonne(_flamme, 0.3, 0.9, 11.0, -0.85, Color(couleur.lerp(Color.WHITE, 0.35), 0.5))


## Pose la forme [param nom] d'autels.glb, dans la pierre du lieu.
func tailler(nom: String) -> void:
	var bloc := MeshInstance3D.new()
	bloc.name = "Pierre"
	bloc.mesh = forme(nom)
	var matiere := pierre.duplicate() if pierre != null else vieille_pierre()
	_gravure = matiere as ShaderMaterial
	bloc.material_override = matiere
	add_child(bloc)


static func forme(nom: String) -> Mesh:
	var tout := (load(FORMES) as PackedScene).instantiate()
	var maillage: Mesh = (tout.find_child(nom, true, false) as MeshInstance3D).mesh
	tout.free()
	return maillage


static func vieille_pierre() -> ShaderMaterial:
	var matiere := ShaderMaterial.new()
	matiere.shader = ROCHE
	matiere.set_shader_parameter("roche", preload("res://assets/matieres/roche.webp"))
	matiere.set_shader_parameter("roche_relief", preload("res://assets/matieres/roche_relief.webp"))
	matiere.set_shader_parameter("bruit", Bruit.creer())
	matiere.set_shader_parameter("taille_m", 1.7)
	matiere.set_shader_parameter("gris", 0.72)
	matiere.set_shader_parameter("creux", 0.6)
	matiere.set_shader_parameter("teinte", Vector3(0.84, 0.88, 0.94))
	return matiere


## Une colonne d'eau, de vent ou de lumière qui monte de [param bas] mètres au-dessus de
## [param parent] : on la voit de loin.
static func dresser_une_colonne(parent: Node3D, rayon_bas: float, rayon_haut: float, hauteur: float,
		bas: float, teinte: Color) -> MeshInstance3D:
	var matiere := ShaderMaterial.new()
	matiere.shader = COLONNE
	matiere.set_shader_parameter("bruit", Bruit.creer())
	matiere.set_shader_parameter("couleur", teinte)
	matiere.set_shader_parameter("hauteur_m", hauteur)
	var tour := CylinderMesh.new()
	tour.bottom_radius = rayon_bas
	tour.top_radius = rayon_haut
	tour.height = hauteur
	tour.cap_top = false
	tour.cap_bottom = false
	tour.radial_segments = 24
	tour.rings = 0
	tour.material = matiere
	var colonne := MeshInstance3D.new()
	colonne.mesh = tour
	colonne.position.y = bas + hauteur / 2.0
	colonne.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(colonne)
	return colonne


func _voile_de_flamme() -> Mesh:
	var matiere := ShaderMaterial.new()
	matiere.shader = FLAMME
	matiere.set_shader_parameter("bruit", Bruit.creer())
	matiere.set_shader_parameter("couleur", couleur)
	var voile := QuadMesh.new()
	voile.size = Vector2(1.5, 2.1)
	voile.material = matiere
	return voile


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
