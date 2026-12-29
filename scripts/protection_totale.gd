extends RefCounted
## =============================================================================
## protection_totale.gd — Rien ne blesse le héros, et le feu le laisse passer
## =============================================================================
## Commun aux styles de Jeanzantest (pouvoirs.gd : bulle et esquive) et à l'arbre de
## talents de la carte d'essai (sorts_talents.gd : bouclier magique).
## Un mur de feu est solide (arc_de_feu.gd) : protégé, on passe. La barrière de foudre,
## elle, reste un mur.

var _joueur: CharacterBody3D
var _personnage: Personnage
var _feux: Array = []  # murs de feu qu'il traverse


func _init(joueur: CharacterBody3D, personnage: Personnage) -> void:
	_joueur = joueur
	_personnage = personnage


func commencer() -> void:
	_personnage.protege = true
	tenir()


## À rappeler à chaque image : un mur de feu peut apparaître en route.
func tenir() -> void:
	for mur in _joueur.get_tree().get_nodes_in_group("murs_de_feu"):
		if not mur in _feux:
			_joueur.add_collision_exception_with(mur)
			_feux.append(mur)


func finir() -> void:
	_personnage.protege = false
	for mur in _feux:
		if is_instance_valid(mur):
			_joueur.remove_collision_exception_with(mur)
	_feux = []
