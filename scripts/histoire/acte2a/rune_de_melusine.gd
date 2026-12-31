extends "res://scripts/histoire/en_chemin.gd"
## =============================================================================
## rune_de_melusine.gd — Quête 8 : graver une rune, avec toujours de quoi la payer
## =============================================================================
## L'enchantement est celui du jeu (enchantements.gd) : une pièce portée, une pièce du sac sacrifiée, de
## l'argent. Près d'elle, ce qui manque est donné : une pièce simple (« piece »), l'argent du moins cher.

const Enchantements := preload("res://scripts/enchantements.gd")
const Butin := preload("res://scripts/butin.gd")


func _rendre_ce_qui_manque() -> void:
	if _rendu_dans > 0.0 or not sur_place():
		return
	var joueur := get_node("/root/Joueur")
	var portees: Array = Catalogue.lister_emplacements().map(func(e: Dictionary) -> String:
		return joueur.personnage.equipement.a_lui(str(e["id"]))).filter(func(cle: String) -> bool:
		return cle != "" and Butin.a_un_niveau(cle))
	var pieces: int = (1 if portees.is_empty() else 0) + 1 - Enchantements.a_sacrifier(joueur).size()
	var simple := Butin.cle(str(_regle["piece"]), "commun", joueur.personnage.obtenir_niveau())
	var rendu := false
	if pieces > 0:
		rendu = mettre_au_sac({simple: pieces}, "rendu")
	var prix: Array = portees.map(func(cle: String) -> int: return Enchantements.prix(cle))
	var manque: int = (int(prix.min()) if not prix.is_empty() else Enchantements.prix(simple)) - int(joueur.inventaire.pieces)
	if manque > 0:
		joueur.inventaire.gagner_pieces(manque)
		noter("rendu : %d pièces, le prix de la rune la moins chère (%s)" % [manque, id_etape])
		rendu = true
	if rendu:
		_rendu_dans = RENDU_S
		dire(_regle.get("dit_besoin", []))
