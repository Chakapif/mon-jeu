extends Node
## =============================================================================
## classe_jouable.gd — Ce qu'une classe fait de plus que ses fiches de capacités
## =============================================================================
## Posé sous CombatJoueur par combat_joueur.gd, retiré quand on change de classe. Une
## classe hérite de ce script et ne réécrit que ce qui la concerne (sicaire.gd).

## Sa fiche (classes_jouables.json).
var fiche := {}

var _combat: Node               # combat_joueur.gd
var _joueur: CharacterBody3D
var _personnage: Personnage


func _ready() -> void:
	_combat = get_parent()
	_joueur = _combat.get_parent()
	_personnage = get_node("/root/Joueur").personnage


## La capacité de la classe qui tient le rôle de [param id].
func traduire(id: String) -> String:
	return fiche.get("equivalents", {}).get(id, id)


## Pourquoi [param _capacite] ne part pas, écrit à l'écran ; "" si elle peut.
func refus(_capacite: Dictionary) -> String:
	return ""


## L'effet propre à la classe. Faux : il n'est pas à elle.
func appliquer(_capacite: Dictionary) -> bool:
	return false


## Les dégâts de [param _capacite] sur [param _cible], à partir de [param degats].
func force(_capacite: Dictionary, _cible: Node3D, degats: int) -> int:
	return degats


## [param _capacite] vient de toucher [param _cible].
func apres_le_coup(_capacite: Dictionary, _cible: Node3D) -> void:
	pass


## Un coup vient d'être arrêté par sa garde.
func coup_pare() -> void:
	pass


## Vrai quand elle déplace le héros elle-même ; vitesse() dit alors comment.
func deplace() -> bool:
	return false


func vitesse(_delta: float) -> Vector3:
	return Vector3.ZERO


## Étourdi, mort ou coupé : ce qui était en cours s'arrête.
func arreter() -> void:
	pass


func _rendre(montant: int) -> void:
	_combat.stats.restaurer_mana(montant)


func _regle(nom: String) -> float:
	return float(fiche["regles"][nom])


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("classe", message)
