extends CharacterBody3D
## =============================================================================
## cible.gd — Ce qu'on vise et frappe ici : l'Élémentaire, entier ou en morceaux
## =============================================================================
## Même contrat que les ennemis du jeu (groupe « ennemis », voir dragon_cible.gd),
## sans leur table : tout vient de foudre.json. Aucun butin ni expérience.

## La vie demandée par le coup, même si le plancher en arrête une partie.
signal blesse(degats: int)
## Un coup arrive alors que rien ne peut le toucher.
signal coup_dans_le_vide

enum Etat { REPOS, POURSUITE, ATTAQUE, TOUCHE, MORT, RETOUR }

var personnage: Personnage
var etat := Etat.ATTAQUE
var donnees := {"famille": ""}
var niveaux_donnes := 0
var experience_donnee := 0
var butin := {}
var rayon_corps := 0.0
var hauteur_visee := 2.0
## Le corps, pour les fissures de l'examen des dégâts.
var apparence: Node3D
var touchable := false
## La vie ne descend pas sous ce nombre.
var plancher := 0
## La fonction qui termine son combat comme s'il était gagné, pour /kill. Posée par le combat.
var fin_gagnee := Callable()


func _init(nom: String, pv: int) -> void:
	personnage = Personnage.new(nom, 1, pv, 0)
	# Avant l'entrée dans la scène : d'autres scripts lisent le groupe à ce moment.
	add_to_group("ennemis")
	add_to_group("hors_carte")
	collision_layer = 2
	collision_mask = 0


func est_vivant() -> bool:
	return etat != Etat.MORT


func hors_d_atteinte() -> bool:
	return not touchable


func subir_degats(montant: int) -> void:
	if not est_vivant() or montant <= 0:
		return
	if not touchable:
		coup_dans_le_vide.emit()
		return
	personnage.modifier_pv(-mini(montant, personnage.obtenir_pv() - plancher))
	blesse.emit(montant)


func au_plancher() -> bool:
	return personnage.obtenir_pv() <= plancher


func distance_bord(point: Vector3) -> float:
	return Vector2(global_position.x - point.x, global_position.z - point.z).length() - rayon_corps


func oublier_joueur() -> void:
	pass


func signaler_butin(_a_portee: bool) -> void:
	pass
