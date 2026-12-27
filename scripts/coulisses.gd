extends RefCounted
## Ce qui n'est pas encore entré en scène : ni visé, ni montré sur les cartes.
## Un nœud du groupe « en_coulisses » y met tout ce qu'il contient.

const GROUPE := "en_coulisses"


static func y_est(noeud: Node) -> bool:
	while noeud != null:
		if noeud.is_in_group(GROUPE):
			return true
		noeud = noeud.get_parent()
	return false
