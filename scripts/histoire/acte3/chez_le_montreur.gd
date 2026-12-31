extends "res://scripts/histoire/en_chemin.gd"
## =============================================================================
## chez_le_montreur.gd — Quête 13 : Aldric fait venir Vorndrak dans l'arène
## =============================================================================
## Étape « montreur » de 13_la_dame_du_lac.json, finie par sa « trace » : un geste demandé à Vorndrak.
## La fenêtre et l'arène sont celles du jeu (galerie/). Ici, un seul but à la fois :
##   il n'est pas là   reparler à Aldric ; sa fenêtre s'ouvre sur « onglet » ;
##   il est là         « consignes » « arene », et le repère est sur lui.
## Le héros parti loin, l'arène se vide : le premier but revient.

const ARENE := "Galerie"  # galerie/arene.gd


func _suivre() -> void:
	var arene := get_tree().current_scene.get_node_or_null(ARENE)
	if arene == null or arene.exposition == null:
		return
	var expo: Node = arene.exposition
	var montre: bool = expo.rang >= 0 and expo.rang < expo.sujets.size() and not expo.etals.is_empty() \
		and str(expo.sujets[expo.rang]["id"]).begins_with(str(_regle["sujet"]))
	if montre:
		consigne("arene")
		montrer(expo.etals[0].global_position)
	else:
		consigne("")
		montrer(vecteur(etape["lieu"]))
		arene.fenetre.ouvrir_sur(str(_regle["onglet"]))
