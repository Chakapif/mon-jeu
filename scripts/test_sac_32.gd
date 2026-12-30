extends "res://scripts/test_cadeaux_de_depart.gd"
## =============================================================================
## test_sac_32.gd — Le sac de 32 cases, et le retour à un sac plus petit
## =============================================================================
##   godot --headless --path . -s res://scripts/test_sac_32.gd
## Chaque relecture ferme le jeu et le rouvre : tout repasse par le fichier.

const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const PLACES := {"jeu": 24, "essai": 32, "jeanzantest": 24}


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_coffre_sac32.cfg"
	_auto.chemin = CHEMIN
	_nettoyer()
	root.size = Vector2i(1280, 720)
	for carte: String in PLACES:
		await _tester_la_grille(carte)
	await _tester_les_fenetres()
	await _tester_de_24_a_32()
	await _tester_de_32_a_24()
	await _tester_coffre_plein()
	await _tester_sans_coffre()
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Des objets tous différents : chacun sa case, et rien ne se confond.
func _differents(combien: int) -> Array:
	var cles: Array = []
	for i in combien:
		cles.append(_epee(i + 2))
	return cles


# Telle que la relecture la rend : avec sa tendance, là où les objets en ont une.
func _epee(niveau: int) -> String:
	var cle := "epee:rare:%d" % niveau
	return Butin.avec_tendance(cle, "") if Caracteristiques.actif() else cle


func _partie(cles: Array, coffre := []) -> Dictionary:
	var sac := {}
	for cle: String in cles:
		sac[cle] = 1
	var lue := _ancienne(sac, {}, coffre)
	lue["partie"]["places_sac"] = cles.map(func(c: String) -> Dictionary: return {"cle": c, "quantite": 1})
	lue["partie"]["joueur"]["cadeaux"] = CADEAUX + ["longue_vue", "cuirasse", "cape_elfe", "robe_magicien"]
	# Objet divin, la longue-vue revient quand la partie n'en a plus : ici elle est à sa place, et
	# le sac n'a que [param cles]. joueur.gd l'écrit ainsi.
	if _joueur.has_method("tenir_la_longue_vue"):
		lue["partie"]["joueur"]["inventaire"]["longue_vue"] = 1
		lue["partie"]["joueur"]["longue_vue_a_sa_place"] = true
	return lue


## [param cases] : 24 remet la valeur commune, comme si la carte revenait à un petit sac.
func _rouvrir_avec(cases: int, partie := {}) -> void:
	if partie.is_empty():
		_auto.sauvegarder(_scene.get_node("Player").global_position, _joueur)
	else:
		_ecrire(partie)
	Catalogue.choisir_reglages("essai")
	Catalogue.ecarter("butin.json", "cases_sac", cases == 24)
	_joueur.reinitialiser()
	_auto.demarrer()
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await process_frame
	await _attendre_la_carte(false)


func _tester_la_grille(carte: String) -> void:
	print("\n-- %s --" % Cartes.CARTES[carte]["nom"])
	await _rouvrir({"version": 5, "compte": {}}, carte)
	_hud.bouton_sac.pressed.emit()
	await _images()
	var places: int = PLACES[carte]
	var grille: GridContainer = _hud.grille_objets
	_verifier(_joueur.inventaire.nombre_de_cases() == places and grille.get_child_count() == places and grille.columns * 4 == places,
		"%d cases, en %d colonnes sur 4 lignes" % [places, grille.columns])
	# Un seul exemplaire : pas de « x1 » dans le grand sac, toujours là dans un petit.
	for combien: int in [1, 3]:
		var case := grille._case({"nom": "Potion", "quantite": combien, "icone": "res://assets/icones/interface/sac.svg"}) as Control
		var ecrit: String = case.find_children("*", "Label", true, false)[0].text
		var attendu := "" if combien == 1 and places > 24 else "x%d" % combien
		_verifier(ecrit == attendu and ("x%d" % combien in case.tooltip_text) == (attendu != ""), "%d potion(s) : la case écrit « %s »" % [combien, ecrit])
		case.free()
	_hud.bouton_sac.pressed.emit()


func _tester_les_fenetres() -> void:
	print("\n-- Les fenêtres, sur la carte d'essai --")
	await _rouvrir(_partie(_differents(32)))
	_verifier(_joueur.inventaire.places_prises() == 32 and not _joueur.inventaire.ramasser("casque"), "32 objets, et le 33e est refusé")
	for vente in 6:
		_joueur.marchand.vendre(_epee(vente + 2), _joueur.inventaire)
	var coffre: Node = _scene.get_node("Essais/CoffrePersonnel").fenetre
	_scene.get_node("Essais/CoffrePersonnel").global_position = _scene.get_node("Player").global_position + Vector3(0, 0, 1.5)
	var boutique: Node = _scene.get_node("Boutique")
	var gaspard: Node = _scene.get_node("Pnjs/Gaspard")
	for taille: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1017)]:
		root.size = taille
		await _images()
		var ecran := root.get_visible_rect()
		_hud._ouvrir_panneau(_hud.panneau_sac)
		await _images()
		_verifier(_hud.panneau_sac.get_global_rect().encloses(_hud.grille_objets.get_global_rect()), "%s : la grille tient dans le sac %s" % [taille, _hud.grille_objets.size])
		_hud._fermer_tous_les_panneaux()
		coffre.ouvrir()
		await _images()
		_verifier(ecran.encloses(coffre.panneau.get_global_rect()) and coffre.grille_coffre.columns == 10 and coffre.grille_sac.columns == 6,
			"%s : le coffre garde ses dix colonnes et tient à l'écran %s" % [taille, coffre.panneau.size])
		coffre.fermer()
		boutique.ouvrir(gaspard)
		boutique.onglets.current_tab = boutique.VENDRE
		await _images()
		var cadre: Rect2 = boutique.panneau.get_global_rect()
		var dedans: Array = [boutique.grille_sac, boutique.liste_rachat].filter(func(c: Control) -> bool:
			var place := c.get_global_rect()
			return place.position.x >= cadre.position.x and place.end.x <= cadre.end.x)
		_verifier(ecran.encloses(cadre) and dedans.size() == 2 and boutique.grille_sac.get_child_count() == 32
			and boutique.grille_sac.get_global_rect().end.x <= boutique.liste_rachat.get_global_rect().position.x,
			"%s : la boutique tient à l'écran, sac et rachats côte à côte %s" % [taille, cadre.size])
		boutique.fermer()
	root.size = Vector2i(1280, 720)


func _tester_de_24_a_32() -> void:
	print("\n-- Une partie d'avant, 24 cases pleines --")
	var cles := _differents(24)
	await _rouvrir(_partie(cles))
	_verifier(_voir(_joueur.inventaire) == ", ".join(cles) and _auto.coffre.places_prises() == 0, "chaque objet est resté à sa place%s" % ("" if _joueur.inventaire.places_prises() == 24 else " : " + _voir(_joueur.inventaire)))
	_verifier(_joueur.inventaire.ramasser("casque") and _joueur.inventaire.cases()[24]["cle"] == "casque", "et huit cases de plus se remplissent")


func _tester_de_32_a_24() -> void:
	print("\n-- De 32 cases à 24, puis retour --")
	var cles := _differents(32)
	await _rouvrir_avec(24, _partie(cles))
	var sac: Inventaire = _joueur.inventaire
	_verifier(sac.nombre_de_cases() == 24 and _voir(sac) == ", ".join(cles.slice(0, 24)), "les 24 premiers n'ont pas bougé")
	_verifier(cles.slice(24).all(func(c: String) -> bool: return _auto.coffre.compter(c) == 1 and sac.compter(c) == 0),
		"les huit autres sont au coffre : %s" % _voir(_auto.coffre))
	for i in 5:
		await _images()
	var chat := get_first_node_in_group("terminal")
	var dit: Array = chat.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return "dépassait" in l.text)
	_verifier(dit.size() == 1 and "niveau 33" in dit[0].text and "coffre" in dit[0].text, "le chat le dit : « %s »" % ("" if dit.is_empty() else dit[0].text.left(120)))
	await _rouvrir_avec(24)
	_verifier(_joueur.inventaire.places_prises() == 24 and _auto.coffre.places_prises() == 8, "rouverte : rien en double, rien de perdu")
	await _rouvrir_avec(32)
	_verifier(_voir(_joueur.inventaire) == ", ".join(cles.slice(0, 24)) and _auto.coffre.places_prises() == 8, "de retour à 32 : le sac et le coffre sont tels quels")


func _tester_coffre_plein() -> void:
	print("\n-- Coffre presque plein --")
	var cles := _differents(32)
	var coffre := range(97).map(func(_i: int) -> Dictionary: return {"cle": "dague", "quantite": 1})
	await _rouvrir_avec(24, _partie(cles, coffre))
	var sac: Inventaire = _joueur.inventaire
	_verifier(_auto.coffre.places_prises() == 100 and sac.places_prises() == 29
		and cles.all(func(c: String) -> bool: return sac.compter(c) + _auto.coffre.compter(c) == 1),
		"trois au coffre, les cinq autres restent dans le sac : aucun perdu")
	_hud.bouton_sac.pressed.emit()
	await _images()
	_verifier(_hud.grille_objets.get_child_count() == 29, "et ils s'y voient")
	_verifier(_joueur.equiper("arme", sac.cases()[28]["cle"]), "et servent toujours")


func _tester_sans_coffre() -> void:
	print("\n-- La carte de jeu n'a pas de coffre --")
	var cles := _differents(32)
	await _rouvrir(_partie(cles), "jeu")
	_verifier(cles.all(func(c: String) -> bool: return _joueur.inventaire.compter(c) == 1) and _auto.coffre.places_prises() == 0,
		"les 32 objets restent dans le sac")
