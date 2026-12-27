extends SceneTree
## =============================================================================
## test_mille_pv.gd — Vie et mana par niveau sur la carte d'essai
## =============================================================================
##   godot --headless --path . -s res://scripts/test_mille_pv.gd

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _maximums(p: Personnage) -> Array:
	return [p.obtenir_pv(), p.obtenir_pv_max(), p.obtenir_mana(), p.obtenir_mana_max()]


func _plein(attendu: int) -> Array:
	return [attendu, attendu, attendu, attendu]


func _au_niveau(niveau: int) -> Personnage:
	var p := Personnage.depuis_classe("Héros", Personnage.CLASSE_PAR_DEFAUT)
	p.gagner_niveaux(niveau - 1)
	p.restaurer_tout()
	return p


func _lancer() -> void:
	print("\n-- Carte de jeu --")
	var jeu := _au_niveau(10)
	_verifier(jeu.obtenir_pv_max() == 100 and jeu.obtenir_mana_max() == 1000,
		"inchangée : %d / %d" % [jeu.obtenir_pv_max(), jeu.obtenir_mana_max()])
	# Partie commencée sur l'essai avant ce changement : niveau 5, 100 PV.
	var ancienne: Dictionary = _au_niveau(5).vers_dictionnaire()
	ancienne.erase("gains_de_classe")
	ancienne.merge({"points_de_vie": 40, "mana": 15, "mana_max": 3000, "mana_de_classe": 3000}, true)

	Catalogue.choisir_reglages("essai")
	print("\n-- Carte d'essai --")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	for cas in [[1, 1000], [2, 1100], [10, 1900], [60, 6900]]:
		var p := _au_niveau(cas[0])
		_verifier(_maximums(p) == _plein(cas[1]), "niveau %d : %s" % [cas[0], _maximums(p)])
		var relu := _au_niveau(1)
		relu.charger_dictionnaire(p.vers_dictionnaire())
		relu.charger_dictionnaire(relu.vers_dictionnaire())
		_verifier(_maximums(relu) == _plein(cas[1]), "niveau %d relu deux fois : sans doublon" % cas[0])
	var vieux := _au_niveau(1)
	vieux.charger_dictionnaire(ancienne)
	_verifier(vieux.obtenir_niveau() == 5 and vieux.obtenir_pv_max() == 1400 and vieux.obtenir_pv() == 1400
		and vieux.obtenir_mana_max() == 1400,
		"sauvegarde ancienne au niveau 5 : %s" % [_maximums(vieux)])
	var mort := _au_niveau(10)
	mort.perdre_les_niveaux()
	mort.restaurer_tout()
	_verifier(mort.obtenir_niveau() == 1 and _maximums(mort) == _plein(1000),
		"mort au niveau 10 : %s" % [_maximums(mort)])
	var essai: Dictionary = _au_niveau(10).vers_dictionnaire()

	Catalogue.choisir_reglages("")
	var retour := Personnage.depuis_classe("Héros", Personnage.CLASSE_PAR_DEFAUT)
	retour.charger_dictionnaire(essai)
	_verifier(retour.obtenir_pv_max() == 100 and retour.obtenir_mana_max() == 1000,
		"rien ne passe sur la carte de jeu : %s" % [_maximums(retour)])

	await _tester_barres()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _tester_barres() -> void:
	root.size = Vector2i(1280, 720)
	var scene: Node = load("res://scenes/essai.tscn").instantiate()
	root.add_child(scene)
	for i in 20:
		await physics_frame
	var perso: Personnage = root.get_node("Joueur").personnage
	perso.gagner_niveaux(59)
	perso.restaurer_tout()
	await process_frame
	for nom in ["PV", "Mana"]:
		var barre: Control = scene.get_node("Hud/Racine/ZoneVitales/Barre" + nom)
		var texte: Label = barre.get_node("Etiquette" + nom)
		var largeur := texte.get_theme_font("font").get_string_size(texte.text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, texte.get_theme_font_size("font_size")).x
		_verifier(texte.text == "6900 / 6900" and largeur < barre.size.x,
			"barre %s : « %s », %.0f px sur %.0f" % [nom, texte.text, largeur, barre.size.x])
