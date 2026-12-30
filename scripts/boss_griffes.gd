extends Node
## Les coups de griffe du boss : son auto-attaque, entre deux grosses attaques.
## Au contact et devant lui ; aussi sur un joueur étourdi pendant qu'il prend
## son souffle, sans rien changer au rythme de celui-ci. Enfant du boss.

signal a_griffe(degats: int)

const AutoAttaque := preload("res://scripts/auto_attaque.gd")
const EffetsDragons := preload("res://scripts/effets_dragons/effets_dragons.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const CHEMIN := "res://scripts/bdd/data/boss_griffes.json"

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
var _attente := 0.0
var _etait_etourdi := false
var _main := 0  # alterne les gestes


func _physics_process(delta: float) -> void:
	_attente = maxf(_attente - delta, 0.0)
	var boss := get_parent()
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	if joueur == null or not boss.en_combat() or boss.duel != null:  # griffes_annoncees.gd
		return
	var etourdi: bool = Etourdissement.est_etourdi(joueur)
	if etourdi and not _etait_etourdi:
		# Au moins un coup pendant l'étourdissement.
		_attente = minf(_attente, float(reglages["reaction_etourdi_s"]))
	_etait_etourdi = etourdi
	var phase: String = boss.Phase.keys()[boss.phase]
	var libre: bool = phase in reglages["phases"]
	if _attente > 0.0 or not (libre or etourdi and phase in reglages["phases_etourdi"]) \
			or not a_portee(joueur.global_position, etourdi):
		return
	var combat := joueur.get_node_or_null("CombatJoueur")
	if combat == null or not combat.est_vivant():
		return
	_attente = AutoAttaque.intervalle()
	# Hors des gestes libres, l'annonce du souffle reste bien visible.
	if libre:
		_montrer(boss)
	EffetsDragons.griffer(boss, joueur.global_position, 1.0 if _main % 2 == 0 else -1.0)
	get_node("/root/Debug").annoncer_attaque(boss, "griffe")
	a_griffe.emit(AutoAttaque.frapper(joueur, boss.rarete_de_reference(), -1.0, boss.force,
		"griffes de %s" % boss.personnage.obtenir_nom()))


## Devant lui et près du bord de son corps ; un joueur étourdi n'a pas besoin
## d'être devant.
func a_portee(point: Vector3, etourdi := false) -> bool:
	var boss := get_parent()
	if boss.distance_bord(point) > float(reglages["portee_m"]) \
			or absf(point.y - boss.global_position.y) > boss.hauteur_visee:
		return false
	var vers: Vector3 = (point - boss.global_position) * Vector3(1, 0, 1)
	return etourdi or vers.length() < 0.1 \
			or rad_to_deg(boss.avant().angle_to(vers)) <= float(reglages["angle_deg"]) / 2.0


# Le geste de griffe, puis celui d'avant.
func _montrer(boss: Node) -> void:
	var lecteur: AnimationPlayer = boss.lecteur
	var gestes: Array = reglages["gestes"].filter(func(g): return lecteur != null and lecteur.has_animation(g))
	if gestes.is_empty():
		return
	var avant := lecteur.assigned_animation
	lecteur.play(gestes[_main % gestes.size()], 0.15)
	_main += 1
	if lecteur.has_animation(avant) and not avant in gestes:
		lecteur.queue(avant)
