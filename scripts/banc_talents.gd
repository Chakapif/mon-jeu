extends RefCounted
## =============================================================================
## banc_talents.gd — Pour les tests : une case de l'arbre, et un héros qui sait se battre
## =============================================================================
## La fenêtre des talents a un onglet par branche. Godot ne range une page qu'à l'image
## d'après : ici, tout de suite, pour qu'un test connaisse la place de la case.

## Les sorts qu'un héros savait avant que tout s'apprenne dans l'arbre.
const DE_BASE := ["coup_puissant", "blocage", "dash", "boule_de_feu"]


## Pour un test de combat, pas de l'arbre : [param joueur] (/root/Joueur) sait [param ids] sans
## point. À rappeler après chaque carte ouverte, les données y sont relues.
static func savoir(joueur: Node, ids := DE_BASE) -> void:
	Catalogue.arbre_talents()["depart"] = ids.duplicate()
	joueur.talents._accorder()


static func case(panneau: Control, id: String) -> Control:
	panneau.montrer(panneau._talents.talent(id)["branche"])
	ranger(panneau)
	return panneau.find_child("Talent_" + id, true, false)


## Range chaque boîte visible de [param panneau], de l'extérieur vers l'intérieur.
static func ranger(panneau: Control) -> void:
	for boite: Container in panneau.find_children("*", "Container", true, false):
		if boite.is_visible_in_tree():
			boite.notification(Container.NOTIFICATION_SORT_CHILDREN)
