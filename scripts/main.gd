extends Node3D
## =========================================================================
## main.gd — Raccords entre les éléments de la scène principale
## =========================================================================
## Les enfants sont prêts avant le parent : Player et Hud existent ici.

const FournisseurJoueur := preload("res://scripts/fournisseur_donnees_personnage_joueur.gd")

func _ready() -> void:
	$Hud.definir_stats_vitales($Player/StatsVitales)
	$Hud.definir_fournisseur_donnees(FournisseurJoueur.new(get_node("/root/Joueur")))
	$Hud.sort_demande.connect($Player/CombatJoueur.lancer_case)
	$Player/CombatJoueur.recharge_change.connect($Hud.definir_recharge)
	_raccorder_minimap()


## Minimap.
func _raccorder_minimap() -> void:
	var depart := Vector2($SpawnPoint.position.x, $SpawnPoint.position.z)
	# Le centre du château : le milieu de ses éléments.
	var emprise := AABB($Chateau.get_child(0).global_position, Vector3.ZERO)
	for element in $Chateau.get_children():
		emprise = emprise.expand(element.global_position)
	var chateau := Vector2(emprise.get_center().x, emprise.get_center().z)
	$Minimap/ZoneMinimap/Cadre/Bord/Vue.configurer($Player, depart, chateau)
