extends "res://scripts/histoire/en_chemin.gd"
## =============================================================================
## oeuf_et_dragon.gd — L'œuf de Vorndrak, du lac au feu, puis le dragon à monter
## =============================================================================
## Étapes « oeuf » (quête 15, faite quand il éclot) et « dragon » (quête 16, faite en selle). L'œuf
## et le dragon sont ceux du jeu (oeuf_de_la_carte.gd). Ici, ce qui les empêche de manquer :
##   pas d'œuf, pas de dragon   l'œuf est dans son nid, au sommet des îles (oeuf_de_la_carte.gd) ; sans
##                              nid posé, il est de nouveau au lac (« oeuf_ou »), à prendre ;
##   l'œuf porté                le feu ;
##   il couve, il grandit       l'objectif dit d'attendre ;
##   le dragon est grand        le repère est sur lui.
## « dit_quand » : le temps où ses phrases du début sont vraies (« porte », « grand »).
## « consignes » de la fiche : « nid », « lac », « feu », « couve », « petit ». Le temps que la fiche n'a pas
## est l'étape elle-même.

const Nuit := preload("res://scripts/histoire/acte4/nuit_des_esprits.gd")


func deja(quoi: String) -> bool:
	match quoi:
		"oeuf":
			return _temps() in ["petit", "grand"]
		"dragon":
			return get_tree().get_nodes_in_group("dragon_allie").any(func(d: Node) -> bool: return d.get("en_selle") == true)
	return super.deja(quoi)


func _temps() -> String:
	return str(get_node("/root/Joueur").dragon.get("etape", ""))


func _dire_une_fois() -> void:
	if _temps() == str(_regle.get("dit_quand", _temps())):
		super()


func _suivre() -> void:
	var gardien := get_tree().get_first_node_in_group("oeuf_de_la_carte")
	if gardien == null or not gardien._pret:
		return
	match _temps():
		"":
			# Il attend dans son nid : le gardien de l'œuf l'y pose, et cette quête l'ouvre (« se_prend_des »).
			if gardien.a_un_nid() and (not is_instance_valid(gardien.oeuf) or gardien._au_nid):
				consigne("nid")
				if is_instance_valid(gardien.oeuf):
					montrer(gardien.oeuf.global_position)
				return
			if not is_instance_valid(gardien.oeuf) or not is_instance_valid(gardien._prise):  # pas un œuf qu'on ne pourrait pas prendre
				gardien.laisser(vecteur(_regle["oeuf_ou"]))
				noter("étape %s : ni œuf ni dragon, l'œuf est au lac, en %s" % [id_etape, gardien.oeuf.global_position.snappedf(0.1)])
			consigne("lac")
			montrer(gardien.oeuf.global_position)
		"porte":
			consigne("feu")
			montrer(gardien._feu_le_plus_proche().global_position)
		"couve":
			consigne("couve")
			if is_instance_valid(gardien.oeuf):
				montrer(gardien.oeuf.global_position)
		"petit", "grand":
			consigne(_temps())
			if is_instance_valid(gardien.dragon):
				montrer(gardien.dragon.global_position)


# Le combat final commencé avant qu'il ne soit monté : les esprits vaincus sont retenus quand même.
func _sur_ligne(texte: String) -> void:
	if id_quete.begins_with("16_"):
		Nuit.retenir(deroulement.memoire(), texte)
