extends "res://scripts/test_mort_au_chateau.gd"
## Le vieux roi répond : par la vraie fenêtre, à la quête 9 et autour, partie rouverte et mort comprises.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_le_roi_parle.gd
## Il a toujours la bonne réplique (avant, pendant et après son étape, à la 11, après la 11) ; lui parler
## finit toujours l'étape, et le texte tient dans la fenêtre. Outils : test_mort_au_chateau.gd.

const ID := "09_le_roi_sans_couronne"
const AVANT := "Roland tient ces murs mieux que moi. Va, il t'attend."
const APRES := "Va. Je tiens la porte."


func _lancer() -> void:
	await _ouvrir_le_jeu()
	await _hors_de_l_etape("1", AVANT)
	await _hors_de_l_etape("8", AVANT)
	await _amener("9", "trone")
	await _son_etape("sans rien d'autre")
	await _repond(AVANT, "après son étape")
	await _rouverte()
	await _mort_puis_refaite("trone")
	await _mort_puis_refaite("toit")
	_verifier(await _finir_la_quete(ID), "la quête 9 va au bout")
	await _hors_de_l_etape("10", AVANT)
	await _hors_de_l_etape("11", APRES)
	await _hors_de_l_etape("12", APRES)
	_finir()


func _roi() -> Node3D:
	return get_nodes_in_group("pnj_amicaux").filter(func(n: Node) -> bool: return n.get("id_pnj") == "pnj_vieux_roi")[0]


# Ce qu'il dit dans la fenêtre du jeu ; son nom et la place du texte se vérifient à chaque fois.
func _lui_parler() -> String:
	var fenetre := current_scene.get_node("Dialogue")
	fenetre._ouvrir(_roi())
	for i in 3:
		await process_frame
	var texte: Label = fenetre.texte
	var dit := texte.text
	var ecran := root.get_visible_rect()
	var cadre: Rect2 = fenetre.panneau.get_global_rect()
	_verifier(fenetre.nom.text == "Aldebrand" and ecran.encloses(cadre) and cadre.encloses(texte.get_global_rect())
		and texte.get_visible_line_count() == texte.get_line_count(),
		"la fenêtre d'%s tient à l'écran, son texte en entier dedans (%d lignes, cadre %s)" % [fenetre.nom.text, texte.get_line_count(), cadre])
	fenetre.fermer()
	await _secondes(0.3)
	return dit


func _repond(voulu: String, quand: String) -> void:
	var dit := await _lui_parler()
	_verifier(dit == voulu, "%s : « %s »" % [quand, dit])


func _hors_de_l_etape(numero: String, voulu: String) -> void:
	print("\n-- Quête %s --" % numero)
	await _amener(numero)
	var avant := _etape()
	await _repond(voulu, "quête %s" % numero)
	_verifier(_etape() == avant, "l'étape « %s » n'a pas bougé" % avant)


func _son_etape(quand: String) -> void:
	_verifier(_etape() == "trone", "%s : c'est son étape (%s)" % [quand, _etape()])
	var lignes := (await _lui_parler()).split("\n", false)
	_verifier(lignes.size() == 4 and lignes[0].begins_with("Même assis") and lignes[1].begins_with("Une couronne")
		and lignes[2].begins_with("Il veille") and lignes[3].begins_with("Va. Le vent du donjon"),
		"%s : la description, puis ses trois phrases" % quand)
	_verifier(_etape() == "toit", "%s : l'étape est finie (%s)" % [quand, _etape()])


func _rouverte() -> void:
	print("\n-- Partie rouverte pendant son étape --")
	await _amener("9", "trone")
	_auto.ecrire_maintenant()
	_auto.conclure()
	change_scene_to_file(Cartes.ACCUEIL)
	await _jusqu_a(func() -> bool: return current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL, 20.0)
	_auto.fermer_carte()
	await _ouvrir_la_carte()
	await _son_etape("partie rouverte")


func _mort_puis_refaite(etape: String) -> void:
	print("\n-- Mort à l'étape « %s » --" % etape)
	await _amener("9", etape)
	await _mourir()
	_au_chateau()
	_verifier(_quete() == ID and _etape() == "thibault", "la quête 9 repart de son début (%s)" % _etape())
	await _repond(AVANT, "relevé, avant Thibault")
	_jusqu_a_l_etape("trone")
	await _secondes(0.5)
	await _son_etape("après la mort")
