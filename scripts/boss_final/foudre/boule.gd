extends Node3D
## =============================================================================
## boule.gd — La boule de foudre, lente et dorée : la parer ou l'esquiver
## =============================================================================
## Elle grossit chez qui la lance, puis suit un joueur en tournant lentement : un
## dash de côté et elle passe, car elle le lâche après l'avoir frôlé. Bouclier
## levé, elle est parée. La plateforme décide de ce que valent parée et touche ;
## le fantôme de l'Élémentaire lance la même.

signal paree(joueur: Node3D)
signal touche(joueur: Node3D)
## Dans tous les cas, une seule fois, quand elle n'est plus là.
signal finie

const CoupDore := preload("res://scripts/coup_dore.gd")
const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Conduite := preload("res://scripts/boss_final/foudre/conduite.gd")
const ARCS := preload("res://scripts/boss_final/foudre/boule.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const RAYON_DU_CORPS := 0.4
const GRAINS := 14

var cible: Node3D
var joueurs: Array = []
## Rend vrai pour un joueur que rien ne touche (en éclair) ; facultatif.
var epargne := Callable()

var _r: Dictionary = Formes.reglages()["attaques"]["boule"]
var _charge := 0.0
var _duree_charge := 1.0
var _vie := 0.0
var _sens := Vector3.ZERO
var _suit := true
var _plus_pres := INF
var _corps: Node3D


func _init() -> void:
	top_level = true


func _ready() -> void:
	_corps = Node3D.new()
	add_child(_corps)
	var rayon := float(_r["rayon_m"])
	var jaune := Formes.couleur("jaune")
	var arcs := ShaderMaterial.new()
	arcs.shader = ARCS
	arcs.set_shader_parameter("bruit", BRUIT)
	arcs.set_shader_parameter("teinte", jaune)
	arcs.set_shader_parameter("rayon", rayon)
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * rayon * 4.0  # sa place à l'écran ; le dessin est dans boule.gdshader
	_corps.add_child(Formes.maille(carre, arcs))
	var trainee := CPUParticles3D.new()
	trainee.mesh = Formes.grain(jaune, 0.4)
	trainee.color_ramp = Gradient.new()
	trainee.color_ramp.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	trainee.amount = GRAINS
	trainee.lifetime = 0.5
	trainee.local_coords = false
	trainee.spread = 180.0
	trainee.gravity = Vector3.ZERO
	trainee.initial_velocity_max = 1.5
	add_child(trainee)
	var lampe := OmniLight3D.new()
	lampe.light_color = jaune
	lampe.omni_range = 7.0
	add_child(lampe)
	_corps.scale = Vector3.ONE * 0.1


## [param annonce_s] : le temps entre maintenant et le moment où elle peut toucher.
func lancer(depuis: Vector3, la_cible: Node3D, annonce_s: float) -> void:
	global_position = depuis
	reset_physics_interpolation()
	cible = la_cible
	var trajet := depuis.distance_to(_poitrine(cible)) / float(_r["vitesse_ms"])
	_duree_charge = maxf(annonce_s - trajet, float(_r["charge_min_s"]))
	Formes.son(self, "boule", depuis)


## Dans combien de secondes elle quitte celui qui la lance.
func part_dans() -> float:
	return maxf(_duree_charge - _charge, 0.0)


func _physics_process(delta: float) -> void:
	if cible == null:
		return
	if _charge < _duree_charge:
		_charge += delta
		_corps.scale = Vector3.ONE * clampf(_charge / _duree_charge, 0.1, 1.0)
		return
	_vie += delta
	if _vie > float(_r["vie_s"]) or not is_instance_valid(cible) or not Conduite.vivant(cible):
		_finir()
		return
	_avancer(delta)
	for joueur: Node3D in joueurs if not joueurs.is_empty() else [cible]:
		if not is_instance_valid(joueur) or epargne.is_valid() and epargne.call(joueur):
			continue
		if global_position.distance_to(_poitrine(joueur)) > float(_r["rayon_m"]) + RAYON_DU_CORPS:
			continue
		if joueur.get_node("CombatJoueur").bloque_le_coup():
			paree.emit(joueur)
		else:
			touche.emit(joueur)
			CoupDore.toucher(joueur, "boule", "Élémentaire de foudre", false)
		_finir()
		return


func _avancer(delta: float) -> void:
	var vers := _poitrine(cible) - global_position
	if _sens == Vector3.ZERO:
		_sens = vers.normalized()
	var ecart := vers.length()
	# Frôlé puis dépassé : elle continue tout droit.
	if _plus_pres < float(_r["lache_m"]) and ecart > _plus_pres + 0.3:
		_suit = false
	_plus_pres = minf(_plus_pres, ecart)
	var angle := _sens.angle_to(vers)
	if _suit and angle > 0.001:
		_sens = _sens.slerp(vers.normalized(),
			minf(deg_to_rad(float(_r["virage_deg_s"])) * delta / angle, 1.0)).normalized()
	global_position += _sens * float(_r["vitesse_ms"]) * delta


func _poitrine(joueur: Node3D) -> Vector3:
	return joueur.global_position + Vector3.UP * float(_r["hauteur_m"])


func _finir() -> void:
	if is_queued_for_deletion():
		return
	Formes.EffetsSorts.etincelle(get_parent(), global_position)
	finie.emit()
	queue_free()
