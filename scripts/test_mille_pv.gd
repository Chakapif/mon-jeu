extends SceneTree
## =============================================================================
## test_mille_pv.gd — Vie et mana par niveau sur la carte d'essai
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mille_pv.gd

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
	_tester_degats()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _tester_barres() -> void:
	root.size = Vector2i(1280, 720)
	var scene: Node = load("res://scenes/essai.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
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


# Sur la carte d'essai déjà ouverte : ce que chaque capacité inflige vraiment.
func _tester_degats() -> void:
	print("\n-- Dégâts par niveau --")
	var joueur: CharacterBody3D = current_scene.get_node("Player")
	var combat: Node = joueur.get_node("CombatJoueur")
	var perso: Personnage = root.get_node("Joueur").personnage
	var cible: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	cible.id_pnj = "squelette_guerrier"
	current_scene.add_child(cible)
	cible.set_physics_process(false)
	cible.global_position = joueur.global_position + joueur.devant() * 1.5
	cible.personnage.definir_pv_max(100000)
	for niveau in [1, 2, 10, 60, 1]:
		if niveau == 1:
			perso.perdre_les_niveaux()  # au dernier tour : comme après la mort
		else:
			perso.gagner_niveaux(niveau - perso.obtenir_niveau())
		# L'arme ajoute ses dégâts au budget de 30 par seconde (regle_degats.gd).
		var facteur: float = 1.0 + 0.1 * (niveau - 1) + int(combat.bonus_degats) / 30.0
		var fautes := []
		var vus := 0
		for id in Catalogue.obtenir_classe(Personnage.CLASSE_PAR_DEFAUT)["capacites"]:
			var capacite := Catalogue.obtenir_capacite(id)
			if not capacite.has("degats"):
				continue
			vus += 1
			var attendu := roundi(int(capacite["degats"]) * facteur)
			combat._en_cours = capacite
			combat._cible = cible
			combat._cible_designee = true
			cible.personnage.restaurer_tout()
			get_nodes_in_group("projectiles_joueur").map(func(p): p.free())
			combat._appliquer_effet()
			var inflige: int = cible.personnage.obtenir_pv_max() - cible.personnage.obtenir_pv()
			var tirs := get_nodes_in_group("projectiles_joueur")
			if not tirs.is_empty():
				inflige = tirs[0].degats
				if capacite.has("degats_explosion") and tirs[0].degats_explosion \
						!= roundi(int(capacite["degats_explosion"]) * facteur):
					fautes.append([id, "explosion", tirs[0].degats_explosion])
			if inflige != attendu:
				fautes.append([id, inflige, attendu])
		_verifier(vus >= 4 and fautes.is_empty(), "niveau %d : %d capacités, fautes %s" % [niveau, vus, fautes])
