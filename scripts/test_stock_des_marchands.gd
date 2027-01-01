extends "res://scripts/test_etals_pilles.gd"
## =============================================================================
## test_stock_des_marchands.gd — Ce qui est épuisé revient, et un étal rebâti est comme avant
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_stock_des_marchands.gd
## Sur la carte d'essai. Le stock ne revenait que pour une quête du catalogue rendue : en suivant
## l'histoire, jamais. Il revient quand une quête de l'histoire finit, et entre deux des dix vagues.
## Brûlé, l'étal de Gaspard garde de quoi manger et se soigner ; rebâti, il est plein, et chaque chose
## a repris son allure d'avant. Code 1 si échec.

const GASPARD := "pnj_marchand"


func _lancer() -> void:
	AReparer.duree_forcee = 0.0
	DirAccess.remove_absolute(CHEMIN)
	Horloge.imposee = -1
	await _ouvrir()
	for i in 600:
		if root.get_node_or_null("Histoire") != null:
			break
		await physics_frame
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides, aucune faute à l'écran %s" % [Catalogue.lister_erreurs()])
	_joueur.inventaire.gagner_pieces(1000000)
	_visiter()
	var plein := _nourriture()
	_verifier(plein.size() == 5 and not 0 in plein.values(), "Gaspard vend cinq nourritures %s" % plein)
	_une_quete_finit(plein)
	await _une_vague_tenue(plein)
	await _un_etal_brule(plein)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	Horloge.imposee = 0
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


func _nourriture() -> Dictionary:
	var la := {}
	var articles: Dictionary = _joueur.marchand.articles_de(GASPARD)
	for cle: String in articles:
		if Catalogue.obtenir_objet(cle).get("type", "") == "nourriture":
			la[cle] = int(articles[cle])
	return la


func _tout_acheter() -> void:
	for cle: String in _nourriture():
		_joueur.marchand.stock[cle] = 0
	_visiter()
	_verifier(_nourriture().values().all(func(n: int) -> bool: return n == 0), "tout acheté : épuisé, et revenir le voir n'y change rien")


func _une_quete_finit(plein: Dictionary) -> void:
	print("\n-- Une quête de l'histoire finit --")
	_tout_acheter()
	var boutique := current_scene.find_children("*", "CanvasLayer", true, false).filter(func(n: Node) -> bool:
		return n.has_method("_pourquoi_il_en_manque"))[0] as CanvasLayer
	var gaspard: Node3D = get_nodes_in_group("pnj_amicaux").filter(func(p: Node) -> bool: return p.id_pnj == GASPARD)[0]
	boutique.ouvrir(gaspard)
	_verifier("revient quand ta quête est finie" in boutique.message.text, "sa boutique dit quand cela revient : « %s »" % boutique.message.text)
	boutique.fermer()
	var d = root.get_node("Histoire").deroulement
	d.preparer(6)
	for i in 12:
		if int(d.quete_en_cours()["numero"]) != 6:
			break
		d.finir_etape(str(d.etape_en_cours()["id"]))
	_verifier(int(d.quete_en_cours()["numero"]) == 7, "la quête 6 est finie")
	_visiter()
	_verifier(_nourriture() == plein, "son étal est de nouveau plein %s" % _nourriture())


func _une_vague_tenue(plein: Dictionary) -> void:
	print("\n-- Entre deux des dix vagues --")
	var histoire := root.get_node("Histoire")
	histoire.deroulement.preparer(10)
	for i in 6:
		if str(histoire.deroulement.etape_en_cours()["id"]) == "premieres":
			break
		histoire.deroulement.finir_etape(str(histoire.deroulement.etape_en_cours()["id"]))
	await _secondes(1.0)
	_visiter()
	_tout_acheter()
	var vagues := root.find_children("*", "Node", true, false).filter(func(n: Node) -> bool:
		return n.get_script() != null and n.get_script().resource_path.ends_with("/dix_vagues.gd"))
	_verifier(vagues.size() == 1, "le script des dix vagues est là (%d)" % vagues.size())
	if vagues.is_empty():
		return
	vagues[0]._tenir("essai")
	_visiter()
	_verifier(_nourriture() == plein, "une vague tenue : plein %s" % _nourriture())


# Ce qu'on voit de l'étal : la matière de chaque chose, si elle se voit, et comment elle est tournée.
func _allure(corps: Node3D) -> Dictionary:
	var la := {}
	for vue: Node in corps.find_children("*", "Node3D", true, false):
		la[str(corps.get_path_to(vue))] = [vue.visible, vue.rotation.snappedf(0.001), vue.get("material_override")]
	return la


func _un_etal_brule(plein: Dictionary) -> void:
	print("\n-- Un étal brûle, puis il est rebâti --")
	for nom: String in _etals.etals:
		var etal: Node3D = _etals.etals[nom]
		var avant := _allure(etal.corps)
		etal.piller()
		if nom == "EtalPotions":
			var sauve := _nourriture()
			var articles: Dictionary = _joueur.marchand.articles_de(GASPARD)
			_verifier(int(sauve["pain"]) >= 4 and int(articles["potion_vie"]) >= 4 and int(articles["potion_mana"]) >= 4 and int(sauve["ragout"]) == 0,
				"brûlé, Gaspard a sauvé du pain et des potions, pas le reste %s" % sauve)
		etal.rebatir()
		_visiter()
		if nom == "EtalPotions":
			_verifier(_nourriture() == plein, "rebâti, son étal est plein %s" % _nourriture())
		var apres := _allure(etal.corps)
		var changees := avant.keys().filter(func(c: String) -> bool: return str(avant[c]) != str(apres.get(c)))
		_verifier(changees.is_empty(), "%s rebâti : tout a repris son allure (%d sur %d changées) %s" % [etal.fiche["nom"], changees.size(), avant.size(),
			changees.slice(0, 6).map(func(c: String) -> String: return "%s : %s -> %s" % [c, avant[c], apres.get(c)])])
	print("\n-- Brûlés, la partie fermée et rouverte, puis rebâtis --")
	var neufs := {}
	for nom: String in _etals.etals:
		neufs[nom] = _allure(_etals.etals[nom].corps)
		_etals.etals[nom].piller()
	await _quitter()
	await _ouvrir()
	await _secondes(3.0)
	_horloge.avancer(float(_etals.reglages["brule_s"]) + 1.0)
	await _secondes(1.0)
	for nom: String in _etals.etals:
		var etal: Node3D = _etals.etals[nom]
		_verifier(etal.est_pille() and etal.corps.find_children("*", "GeometryInstance3D", true, false).all(func(v: GeometryInstance3D) -> bool:
			return v.material_override != null), "%s : toujours brûlé" % etal.fiche["nom"])
		etal.rebatir()
		var apres := _allure(etal.corps)
		var changees: Array = neufs[nom].keys().filter(func(c: String) -> bool: return str(neufs[nom][c]) != str(apres.get(c)))
		_verifier(changees.is_empty() and apres.size() == neufs[nom].size(), "rebâti : comme avant (%d sur %d changées) %s" % [changees.size(), apres.size(),
			changees.slice(0, 6).map(func(c: String) -> String: return "%s : %s -> %s" % [c, neufs[nom][c], apres.get(c)])])
