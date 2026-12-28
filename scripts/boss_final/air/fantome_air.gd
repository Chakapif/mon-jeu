extends Fantome
## =============================================================================
## fantome_air.gd — Le fantôme du Griffon, avec le Sorcier : le piqué
## =============================================================================
## La seule attaque apprise sur sa plateforme, reconnaissable : son cri, l'ombre
## qui suit le joueur, rouge quand elle se fixe, et il traverse le sol. Il ne se
## plante jamais : pas d'ouverture dans le Néant.

const Corps := preload("res://scripts/boss_final/air/corps_griffon.gd")
const Coups := preload("res://scripts/boss_final/air/coups.gd")
const Frappe := preload("res://scripts/boss_final/air/frappe.gd")
const Calques := preload("res://scripts/calques.gd")

## Il touche le sol ; [param touches] : les joueurs pris dessous.
signal tombe(touches: Array)

var _fiche: Dictionary
var _corps: Corps
var _ombre: Frappe
var _haut := Vector3.ZERO


func _ready() -> void:
	super()
	var reglages := ReglagesBossFinal.lire("air")
	_fiche = reglages["fantome"]
	_corps = Corps.new(reglages["griffon"])
	_corps.devenir_fantome(Color(reglages["griffon"]["couleur_fantome"]))
	_corps.top_level = true
	add_child(_corps)


func _annoncer(joueur: Node3D) -> void:
	Coups.son(self, ReglagesBossFinal.lire("air")["sons"]["cri_pique"])
	var duree := annonce_s if annonce_s > 0.0 else float(ReglagesBossFinal.lire("commun")["fantome"]["annonce_s"])
	_ombre = Frappe.new()
	_ombre.top_level = true
	_ombre.preparer(joueur, {"annonce_s": duree, "verrou_s": _fiche["verrou_s"], "rayon_m": _fiche["rayon_m"]})
	_ombre.viseur = _sol_sous
	_ombre.touchables = func() -> Array:
		return get_tree().get_nodes_in_group("joueur").filter(Coups.vivant)
	_ombre.coloree.connect(func(_f: Node3D) -> void:
		_haut = _corps.global_position
		_corps.poser("chute", 0.12))
	_ombre.abattue.connect(_sur_impact)
	add_child(_ombre)
	_corps.poser("fleche", 0.1)
	_corps.global_position = joueur.global_position + Vector3.UP * float(_fiche["altitude_m"])
	_corps.reset_physics_interpolation()


# L'impact est celui de l'ombre ; ici, le temps qu'il disparaisse dans le sol.
func _frapper(_joueur: Node3D) -> void:
	await get_tree().create_timer(float(_fiche["sortie_s"]), false, true).timeout


func _effacer() -> void:
	if is_instance_valid(_ombre):
		_ombre.queue_free()
	_ombre = null


# Moins de la moitié du vrai : à cinq autour du Sorcier, ses ailes cacheraient les autres.
func _silhouette() -> Node3D:
	_corps.poser("vol", 0.2)
	_corps.scale = Vector3.ONE * 0.42
	return _corps


func _physics_process(delta: float) -> void:
	if en_attaque():
		_voler(delta)
	super(delta)


func _voler(delta: float) -> void:
	if not is_instance_valid(_ombre) or _ombre.is_queued_for_deletion():
		_corps.global_position += Vector3.DOWN * 40.0 * delta  # il traverse le sol
		return
	if _ombre.est_coloree:
		var part := 1.0 - _ombre.restant / float(_fiche["verrou_s"])
		_corps.global_position = _haut.lerp(_ombre.global_position, clampf(part * part, 0.0, 1.0))
	elif is_instance_valid(cible):
		var but := cible.global_position + Vector3.UP * float(_fiche["altitude_m"])
		_corps.global_position = _corps.global_position.lerp(but, 1.0 - exp(-4.0 * delta))


func _sur_impact(_frappe: Node3D, touches: Array) -> void:
	for joueur: Node3D in touches:
		# Les coups du Néant sont à l'esprit de l'eau, comme ceux des autres fantômes.
		Punitions.pour(self).appliquer(joueur, "eau", "fantome_griffon", self)
	tombe.emit(touches)


# Le sol du Néant, quel qu'il soit : le premier décor sous ses pieds.
func _sol_sous(joueur: Node3D) -> Vector3:
	var exclus: Array[RID] = []
	for autre: CollisionObject3D in get_tree().get_nodes_in_group("joueur"):
		exclus.append(autre.get_rid())
	var touche := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		joueur.global_position + Vector3.UP, joueur.global_position + Vector3.DOWN * 12.0, Calques.DECOR, exclus))
	return touche["position"] if not touche.is_empty() else joueur.global_position
