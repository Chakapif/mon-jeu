extends Node
## =============================================================================
## retour_au_spawn.gd — À 0 point de vie, le joueur revient au point de départ
## =============================================================================
## Points de vie et mana repartent au maximum, rien n'est perdu, aucun écran.
##
## Enfant du nœud Player, placé APRÈS "Regeneration" : il utilise le même
## personnage qu'elle. Le point de retour est le nœud "SpawnPoint" voisin de
## Player dans la scène ; s'il n'y en a pas, la position de départ du joueur.

@onready var _corps: CharacterBody3D = get_parent()
@onready var _personnage: Personnage = $"../Regeneration".personnage

var _depart: Vector3


func _ready() -> void:
	_depart = _corps.global_position
	_personnage.pv_change.connect(_sur_pv_change)


func _sur_pv_change(pv: int, _pv_max: int) -> void:
	if pv <= 0:
		# Différé : les autres abonnés (l'interface) reçoivent d'abord le 0,
		# puis les nouvelles valeurs, et non l'inverse.
		_reapparaitre.call_deferred()


func _reapparaitre() -> void:
	if _personnage.est_vivant():
		return
	var point := _corps.get_parent().get_node_or_null("SpawnPoint") as Node3D
	_corps.global_position = point.global_position if point != null else _depart
	_corps.velocity = Vector3.ZERO
	_corps.reset_physics_interpolation()  # saut, pas glissade
	_personnage.restaurer_tout()
