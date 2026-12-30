extends Fantome
## =============================================================================
## fantome.gd (foudre) — Le fantôme de l'Élémentaire lance sa boule jaune
## =============================================================================
## La même que sur la plateforme : lente, elle suit le joueur, à parer ou à
## esquiver. Le cri et l'attente de 2,5 s viennent de la classe commune ; pendant
## ce temps il apparaît au-dessus de là où il est posé et la boule grossit.

const Elementaire := preload("res://scripts/boss_final/foudre/elementaire.gd")
const Boule := preload("res://scripts/boss_final/foudre/boule.gd")
const Formes := preload("res://scripts/boss_final/foudre/formes.gd")

signal boule_paree(joueur: Node3D)

var _corps: Node3D
var _boule: Node3D


func _ready() -> void:
	super()
	_corps = Elementaire.new(Formes.UN, 1)
	_corps.collision_layer = 0
	_corps.remove_from_group("ennemis")  # un fantôme ne se vise pas
	add_child(_corps)
	_corps.position.y = float(Formes.reglages()["fantome"]["hauteur_m"])


func _annoncer(joueur: Node3D) -> void:
	Formes.son(self, "cri", global_position)
	_corps.regarder(joueur.global_position)
	_boule = Boule.new()
	_boule.paree.connect(_sur_parade)
	_boule.touche.connect(_sur_touche)
	add_child(_boule)
	_boule.lancer(global_position + Vector3.UP * (_corps.position.y + 1.5), joueur,
		float(Formes.reglages()["attaques"]["annonce_s"]) + _trajet(joueur))
	_corps.geste(_corps.COUP, _boule.part_dans())
	get_node("/root/Debug").noter_attaque(self, "eau/fantome_foudre",
		_boule.part_dans() + float(Formes.reglages()["attaques"]["boule"]["vie_s"]) + 0.5)


# Elle part à la fin de l'annonce commune, pas avant.
func _trajet(joueur: Node3D) -> float:
	return global_position.distance_to(joueur.global_position) \
		/ float(Formes.reglages()["attaques"]["boule"]["vitesse_ms"])


func _frapper(_joueur: Node3D) -> void:
	if is_instance_valid(_boule) and not _boule.is_queued_for_deletion():
		await _boule.finie


func _effacer() -> void:
	if is_instance_valid(_boule):
		_boule.queue_free()
	_boule = null


func _sur_parade(joueur: Node3D) -> void:
	Punitions.pour(self).payer_la_parade(joueur, "eau", "fantome_foudre", self)
	boule_paree.emit(joueur)


func _sur_touche(joueur: Node3D) -> void:
	Punitions.pour(self).appliquer(joueur, "eau", "fantome_foudre", self)
