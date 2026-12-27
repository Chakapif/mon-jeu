extends Node
## =============================================================================
## retour_au_spawn.gd — À 0 point de vie, le joueur revient au point de départ
## =============================================================================
## Points de vie et mana repartent au maximum, aucun écran. Rien n'est perdu,
## sauf les niveaux si la carte le demande (système "niveaux_perdus_a_la_mort").
## Si la partie doit être perdue à la mort (sauvegarde.gd), c'est l'écran de fin
## (ecran_fin.gd) à la place.
##
## Enfant du nœud Player, placé APRÈS "Regeneration" : il utilise le même
## personnage qu'elle. Le point de retour est le nœud "SpawnPoint" voisin de
## Player dans la scène ; s'il n'y en a pas, la position de départ du joueur.

const EcranFin := preload("res://scripts/ecran_fin.gd")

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
	if _personnage.est_vivant() or has_node("EcranFin"):
		return
	if get_node("/root/Sauvegarde").perdre_la_partie():
		add_child(EcranFin.new())
		get_tree().paused = true
		return
	var point := _corps.get_parent().get_node_or_null("SpawnPoint") as Node3D
	_corps.global_position = point.global_position if point != null else _depart
	_corps.velocity = Vector3.ZERO
	_corps.reset_physics_interpolation()  # saut, pas glissade
	if Catalogue.systeme_actif("niveaux_perdus_a_la_mort"):
		_personnage.perdre_les_niveaux()
	_personnage.restaurer_tout()
