extends "res://scripts/histoire/en_chemin.gd"
## =============================================================================
## rune_de_melusine.gd — Quête 8 : graver une rune, avec toujours de quoi la payer
## =============================================================================
## L'enchantement est celui du jeu (enchantements.gd) : une pièce portée, une pièce du sac sacrifiée, de
## l'argent. Près d'elle, ce qui manque est donné : une pièce simple (« piece »), l'argent de la rune la
## moins chère. Aussi souvent qu'il le faut tant que rien n'est gravé, même dans un sac plein (il déborde
## d'une pièce, comme quand on se déséquipe) : l'étape a toujours une issue. Les prix ne changent pas.

const Enchantements := preload("res://scripts/enchantements.gd")
const Butin := preload("res://scripts/butin.gd")
const ENCORE_S := 20.0  # entre deux fois où ce qui manque est rendu


func _rendre_ce_qui_manque() -> void:
	if _rendu_dans > 0.0 or not sur_place():
		return
	var joueur := get_node("/root/Joueur")
	var portees: Array = Catalogue.lister_emplacements().map(func(e: Dictionary) -> String:
		return joueur.personnage.equipement.a_lui(str(e["id"]))).filter(func(cle: String) -> bool:
		return not Enchantements.choix(cle, 1).is_empty())  # les mêmes que dans sa fenêtre
	var pieces: int = (1 if portees.is_empty() else 0) + 1 - Enchantements.a_sacrifier(joueur).size()
	var simple := _piece_a_donner(joueur)
	var rendu := false
	if pieces > 0:
		rendu = true
		joueur.inventaire.ajouter(simple, pieces)
		get_node("/root/Debug").noter_objet("rendu", simple, pieces, "étape %s" % id_etape)
		noter("rendu : %s ×%d (%s)" % [simple, pieces, id_etape])
	var prix: Array = portees.map(func(cle: String) -> int: return Enchantements.prix(cle))
	var manque: int = (int(prix.min()) if not prix.is_empty() else Enchantements.prix(simple)) - int(joueur.inventaire.pieces)
	if manque > 0:
		joueur.inventaire.gagner_pieces(manque)
		noter("rendu : %d pièces, le prix de la rune la moins chère (%s)" % [manque, id_etape])
		rendu = true
	if rendu:
		_rendu_dans = ENCORE_S
		get_node("/root/Sauvegarde").demander_sauvegarde()
		dire(_regle.get("dit_besoin", []))


# À son niveau, ou juste en dessous : la même qu'une pièce qu'il protège serait protégée aussi, et ne
# se sacrifierait pas.
func _piece_a_donner(joueur: Node) -> String:
	for niveau: int in range(joueur.personnage.obtenir_niveau(), 0, -1):
		var cle := Butin.cle(str(_regle["piece"]), "commun", niveau)
		if not joueur.inventaire.est_protege(cle):
			return cle
	return Butin.cle(str(_regle["piece"]), "commun", joueur.personnage.obtenir_niveau())
