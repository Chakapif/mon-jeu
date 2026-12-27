extends RefCounted
## La touche F sert à plusieurs choses à la fois : fouiller les corps
## (butin_joueur.gd), ouvrir son coffre, ramasser ce qu'on a jeté. Qui s'en sert
## agit dans _shortcut_input, puis appelle absorber() dans _unhandled_key_input.
## Tous ont alors déjà agi, et butin_joueur.gd ne passe qu'après : sans corps à
## portée, il ne dit plus « Trop loin pour fouiller ».


static func absorber(depuis: Node) -> void:
	var butin := butin_joueur(depuis)
	if butin == null or not butin._corps_marques().any(butin.a_portee):
		depuis.get_viewport().set_input_as_handled()


## Créé par main.gd à côté du joueur, ou null.
static func butin_joueur(depuis: Node) -> Node:
	var joueur := depuis.get_tree().get_first_node_in_group("joueur")
	return joueur.get_parent().get_node_or_null("ButinJoueur") if joueur != null else null
