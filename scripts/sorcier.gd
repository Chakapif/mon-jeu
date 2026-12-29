extends Node3D
## Sorcier de mise en scène : il sort d'un portail, parle, incante et repart.
## Il n'a ni corps physique ni points de vie et n'est dans aucun groupe : on ne
## peut ni le cibler ni le blesser. Le nœud regarde son axe +Z.
## La scène est décrite par qui l'appelle : marcher(), incanter().

const EffetsSorts := preload("res://scripts/effets_sorts.gd")

static var chemin_modele := "res://assets/quaternius/sorcier/sorcier.glb"

const ROI := "res://scripts/sorcier_roi.gd"

@export var taille := 3.4

var _animations: AnimationPlayer
var _lumiere: OmniLight3D


## Le sorcier de la carte ouverte : celui-ci, ou le roi déchu (sorcier_roi.gd). Demandé à
## chaque fois : rien ne reste en passant d'une carte à l'autre. [param lieu] : « lac » ou
## « iles », pour la taille du roi.
static func creer(lieu := "lac") -> Node3D:
	if not Catalogue.systeme_actif("roi_dechu"):
		return new()
	var roi: Node3D = (load(ROI) as GDScript).new()
	roi.lieu = lieu
	return roi


func _ready() -> void:
	if ResourceLoader.exists(chemin_modele):
		var scene := load(chemin_modele) as PackedScene
		if scene != null:
			_poser_modele(scene.instantiate())
	else:
		push_warning("sorcier.gd : modèle absent : %s" % chemin_modele)
	_lumiere = OmniLight3D.new()
	_lumiere.light_color = Color(0.6, 0.75, 1.0)
	_lumiere.omni_range = 14.0
	_lumiere.light_energy = 0.0
	_lumiere.position = Vector3(0.0, taille + 0.3, 0.3)
	add_child(_lumiere)
	jouer("Idle_Weapon")


## Joue une animation du modèle, retrouvée par la fin de son nom.
func jouer(nom: String) -> void:
	if _animations == null:
		return
	for complet in _animations.get_animation_list():
		if complet == nom or complet.ends_with("|" + nom):
			if nom in ["Walk", "Idle", "Idle_Weapon"]:
				_animations.get_animation(complet).loop_mode = Animation.LOOP_LINEAR
			_animations.play(complet, 0.25)
			return


## Marche jusqu'à [param point], tourné vers là où il va.
func marcher(point: Vector3, duree: float) -> Tween:
	if global_position.distance_to(point) > 0.1:
		rotation.y = atan2(point.x - global_position.x, point.z - global_position.z)
	jouer("Walk")
	var animation := create_tween()
	animation.tween_property(self, "global_position", point, duree)
	animation.tween_callback(jouer.bind("Idle_Weapon"))
	return animation


## Se tourne vers [param direction].
func regarder(direction: Vector3) -> void:
	rotation.y = atan2(direction.x, direction.z)


## Le geste d'invocation, arrêté bras levés jusqu'au prochain jouer().
func tenir_le_geste() -> void:
	incanter()
	if _animations == null or _animations.current_animation == "":
		return
	var geste := _animations.current_animation
	var moitie := _animations.current_animation_length / 2.0
	await get_tree().create_timer(moitie, false).timeout
	if _animations.current_animation == geste:
		_animations.pause()


## Commence ce geste et s'arrête net à [param part] de sa durée.
func figer(nom: String, part: float) -> void:
	jouer(nom)
	if _animations == null or _animations.current_animation == "":
		return
	var geste := _animations.current_animation
	await get_tree().create_timer(_animations.current_animation_length * part, false).timeout
	if _animations.current_animation == geste:
		_animations.pause()


func incanter() -> void:
	jouer("Spell1")
	# L'éclair part de son bâton levé vers le ciel.
	var main_levee := global_position + Vector3.UP * (taille + 0.4)
	EffetsSorts.eclair(get_parent(), main_levee, main_levee + Vector3(randf_range(-3, 3), 25.0, randf_range(-3, 3)))
	var animation := create_tween()
	animation.tween_property(_lumiere, "light_energy", 6.0, 0.6)
	animation.tween_interval(1.2)
	animation.tween_property(_lumiere, "light_energy", 0.0, 0.8)


func _poser_modele(modele: Node) -> void:
	add_child(modele)
	var lecteurs := modele.find_children("*", "AnimationPlayer", true, false)
	if not lecteurs.is_empty():
		_animations = lecteurs[0]
	# Mis à la taille voulue d'après sa boîte, les pieds au sol.
	var boite := AABB()
	for maille in modele.find_children("*", "MeshInstance3D", true, false):
		var locale: AABB = global_transform.affine_inverse() * maille.global_transform * maille.get_aabb()
		boite = locale if boite.size == Vector3.ZERO else boite.merge(locale)
	if boite.size.y > 0.01 and modele is Node3D:
		var facteur := taille / boite.size.y
		modele.scale *= facteur
		modele.position.y = -boite.position.y * facteur
