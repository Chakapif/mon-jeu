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
	get_node("/root/Joueur").quetes.change.connect($Hud.rafraichir_journal)
