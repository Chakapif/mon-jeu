extends SceneTree
## =============================================================================
## test_coin_essai.gd — Mannequins et panneau F1 de la carte d'essai
## =============================================================================
##   godot --headless --path . -s res://scripts/test_coin_essai.gd

const Cartes := preload("res://scripts/cartes.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")

const CHEMIN := "user://test_coin.json"
const CARNET := "user://test_coin.cfg"
const MESSAGES := "user://test_coin_messages"

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _ouvrir(chemin: String) -> Node:
	change_scene_to_file(chemin)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin:
			break
	await _images(20)
	return current_scene


func _f1() -> void:
	var touche := InputEventKey.new()
	touche.physical_keycode = KEY_F1
	touche.keycode = KEY_F1
	touche.pressed = true
	root.push_input(touche)
	await process_frame


# La carte se recharge : attend la nouvelle.
func _recharge(ancienne: Node) -> Node:
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != ancienne and current_scene.is_node_ready():
			break
	await _images(30)
	return current_scene


func _echap() -> void:
	for appui in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = KEY_ESCAPE
		touche.keycode = KEY_ESCAPE
		touche.pressed = appui
		root.push_input(touche)
	await process_frame


func _effacer() -> void:
	for fichier in [CHEMIN, CHEMIN + ".precedent", CARNET]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	if DirAccess.dir_exists_absolute(MESSAGES):
		for fichier in DirAccess.get_files_at(MESSAGES):
			DirAccess.remove_absolute(MESSAGES.path_join(fichier))
		DirAccess.remove_absolute(MESSAGES)


func _lancer() -> void:
	var joueur: Node = root.get_node("Joueur")
	var jeu := await _ouvrir(Cartes.CARTES["jeu"]["scene"])
	_verifier(jeu.find_child("PanneauF1", true, false) == null
		and jeu.find_child("Mannequins", true, false) == null, "carte de jeu : ni outils ni mannequins")

	var essai := await _ouvrir(Cartes.CARTES["essai"]["scene"])
	var panneau: Node = essai.get_node("Essais/PanneauF1")
	var corps: Node3D = essai.get_node("Player")

	print("\n-- Mannequins --")
	var mannequins := essai.get_node("Essais/Mannequins").get_children()
	_verifier(mannequins.size() == 3, "trois mannequins")
	var mannequin: Node3D = mannequins[0]
	var place := mannequin.global_position
	for i in 3:
		CoupDonne.porter(mannequin, 5000)
	await _images(10)
	_verifier(mannequin.est_vivant() and mannequin.personnage.obtenir_pv() == mannequin.pv_max,
		"il ne meurt pas")
	var chiffres: Array = essai.get_node("ChiffresDegats")._actifs
	_verifier(chiffres.size() == 1 and chiffres[0].texte == "15000", "la force des trois coups s'affiche, additionnée")
	corps.global_position = place + Vector3(0, 0.2, 2.0)
	var pv: int = joueur.personnage.obtenir_pv()
	await _images(120)
	_verifier(mannequin.global_position.distance_to(place) < 0.5 and joueur.personnage.obtenir_pv() == pv,
		"il ne bouge pas et ne frappe pas")

	print("\n-- Panneau F1 --")
	await _f1()
	_verifier(panneau.est_ouvert(), "F1 l'ouvre")
	await _f1()
	_verifier(not panneau.est_ouvert(), "F1 le referme")
	var niveau: int = joueur.personnage.obtenir_niveau()
	panneau.niveaux(1)
	panneau.niveaux(10)
	_verifier(joueur.personnage.obtenir_niveau() == niveau + 11, "+1 et +10 niveaux")
	var avant: int = joueur.inventaire.pieces
	panneau.pieces()
	_verifier(joueur.inventaire.pieces > avant, "pièces")
	for rarete in Catalogue.lister_raretes():
		var places: int = joueur.inventaire.places_prises()
		panneau.objet(rarete["id"])
		_verifier(joueur.inventaire.places_prises() == places + 1, "un objet « %s »" % rarete["nom"])
	var reputation: int = joueur.quetes.reputation()
	panneau.reputation()
	_verifier(joueur.quetes.reputation() == reputation + 1, "réputation")
	var stats: Node = corps.get_node("StatsVitales")
	panneau.invincible(true)
	pv = joueur.personnage.obtenir_pv()
	stats.blesser(50)
	_verifier(joueur.personnage.obtenir_pv() == pv, "invincible")
	panneau.invincible(false)
	stats.blesser(5)
	_verifier(joueur.personnage.obtenir_pv() == pv - 5, "puis de nouveau blessé")
	panneau.pleins()
	_verifier(joueur.personnage.obtenir_pv() == joueur.personnage.obtenir_pv_max(), "vie pleine")
	panneau.sans_attente(true)
	var combat: Node = corps.get_node("CombatJoueur")
	_verifier(combat.lancer("coup_rapide") and combat.recharge_restante("coup_rapide") == 0.0, "sorts sans attente")

	await _images(90)
	panneau.sans_attente(false)
	_verifier(combat.lancer("boule_de_feu") and combat.incante(), "avec attente, la boule de feu s'incante")
	combat.interrompre()
	await _images(90)
	panneau.sans_attente(true)
	_verifier(combat.lancer("boule_de_feu") and not combat.incante()
		and combat.recharge_restante("boule_de_feu") == 0.0, "sans attente : pas d'incantation")
	await _images(90)
	_verifier(combat.lancer("blocage"), "le bouclier se lève")
	await _images(int(Catalogue.obtenir_capacite("blocage")["duree_blocage"] * 60.0) + 30)
	_verifier(not combat.bouclier_leve() and combat.recharge_restante("blocage") == 0.0,
		"sans attente : le bouclier baissé se relève aussitôt")

	var coups := [0]
	var automatique: Node = combat.get_node("CoupAutomatique")
	var compter := func(_cible: Node, _degats: int) -> void: coups[0] += 1
	automatique.frappe.connect(compter)
	var ciblage: Node = corps.get_node("Ciblage")
	corps.cap = atan2(place.x - corps.global_position.x, place.z - corps.global_position.z)
	ciblage.attaquer(mannequin)
	await _images(120)
	ciblage.perdre()
	automatique.frappe.disconnect(compter)
	# Deux secondes : l'intervalle normal ne laisse pas passer quatre coups.
	_verifier(coups[0] >= 4, "sans attente : l'auto-attaque se rapproche (%d coups)" % coups[0])

	print("\n-- Squelettes et lieux --")
	corps.global_position = essai.get_node("SpawnPoint").global_position
	await _images(5)
	var squelette: Node3D = panneau.appeler("squelette_mage_feu")
	await _images(5)
	_verifier(squelette.is_in_group("ennemis") and squelette.id_pnj == "squelette_mage_feu"
		and squelette.global_position.distance_to(corps.global_position) < 12.0, "un squelette est appelé")
	squelette.queue_free()
	for id in ["gaspard", "lac", "depart"]:
		(panneau.find_child("Lieu_" + id, true, false) as Button).pressed.emit()
		await _images(40)
		_verifier(corps.is_on_floor() and corps.global_position.y > -3.0, "« %s » : sur le sol" % id)
	panneau.aller_au_sommet()
	await _images(40)
	_verifier(corps.global_position.y > 5.0, "sommet (hauteur %.1f m)" % corps.global_position.y)

	print("\n-- Interrupteurs --")
	# Comme en jeu : la carte relit sa partie à chaque ouverture.
	var sauvegarde: Node = root.get_node("Sauvegarde")
	sauvegarde.chemin_carnet = CARNET
	_effacer()
	await _ouvrir(Cartes.ACCUEIL)
	sauvegarde._automatique = true
	sauvegarde._autre_chemin = CHEMIN
	essai = await _ouvrir(Cartes.CARTES["essai"]["scene"])
	panneau = essai.get_node("Essais/PanneauF1")
	await _f1()
	await _echap()
	_verifier(not panneau.est_ouvert() and not paused, "Échap ferme F1 sans ouvrir le menu")
	var systemes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/systemes.json"))
	var reserves: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/systemes_reserves.json"))
	panneau._onglets.montrer(true)
	var cases: Array = panneau._onglets.noms_des_cases()
	var mal_montres := systemes.keys().filter(func(nom: String) -> bool:
		var attendu: bool = not reserves.has(nom) or "essai" in reserves[nom]
		return not nom.begins_with("_") and ("Systeme_" + nom in cases) != attendu)
	_verifier(mal_montres.is_empty(), "un interrupteur par système, sauf ceux réservés à une autre carte %s" % [mal_montres])

	var portee := func() -> float: return Catalogue.obtenir_capacite("foudre")["portee"]
	# Les deux valeurs viennent des données : les portées se règlent souvent.
	var lire := func(fichier: String) -> float:
		return JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/" + fichier)) \
				.filter(func(e: Dictionary) -> bool: return e["id"] == "foudre")[0]["portee"]
	var du_jeu: float = lire.call("capacites.json")
	var de_l_essai: float = lire.call("essai/capacites.json")
	_verifier(du_jeu != de_l_essai, "la foudre a une portée propre à l'essai")
	joueur.inventaire.gagner_pieces(321)
	joueur.personnage.gagner_niveaux(2)
	niveau = joueur.personnage.obtenir_niveau()
	essai.get_node("Player").global_position += Vector3(4, 0, 4)
	await _images(20)
	place = essai.get_node("Player").global_position
	var ancienne := essai
	panneau._onglets.demander_par_nom("Systeme_bois", false)
	panneau._onglets.appliquer()
	essai = await _recharge(ancienne)
	panneau = essai.get_node("Essais/PanneauF1")
	_verifier(essai != ancienne and not Catalogue.systeme_actif("bois"), "F1 éteint « bois » et recharge la carte")
	_verifier(joueur.inventaire.pieces == 321 and joueur.personnage.obtenir_niveau() == niveau
		and essai.get_node("Player").global_position.distance_to(place) < 1.0, "la partie en cours est gardée")
	_verifier(panneau.has_node("Annonce") and "bois" in panneau.get_node("Annonce").text, "le jeu le dit")

	var terminal: Node = root.get_children().filter(func(n: Node) -> bool: return n.has_method("envoyer"))[0]
	terminal.dossier = MESSAGES
	terminal.envoyer("/systeme")
	# Une longue réponse est suivie de la ligne « la suite » : pas forcément la dernière.
	_verifier(terminal._historique.get_children().any(func(l: Label) -> bool: return "bois : non" in l.text), "/systeme les liste")
	for faux in ["/systeme lune oui", "/systeme bois peut-etre"]:
		terminal.envoyer(faux)
	_verifier("Usage" in terminal._historique.get_children().back().text and current_scene == essai,
		"commande fausse : un message, rien ne change")
	_verifier(essai.has_node("Vagues"), "les vagues sont là")
	terminal.envoyer("/systeme vagues non")
	essai = await _recharge(essai)
	panneau = essai.get_node("Essais/PanneauF1")
	_verifier(not essai.has_node("Vagues") and not Catalogue.systeme_actif("bois"),
		"/systeme agit comme F1, le choix d'avant tient")

	panneau._onglets.montrer(true)
	panneau._onglets.demander_par_nom("Reglage_foudre_portee", false)
	panneau._onglets.appliquer()
	essai = await _recharge(essai)
	panneau = essai.get_node("Essais/PanneauF1")
	_verifier(portee.call() == du_jeu, "décocher un réglage rend la valeur du jeu")
	panneau.comme_le_jeu()
	essai = await _recharge(essai)
	panneau = essai.get_node("Essais/PanneauF1")
	_verifier(portee.call() == du_jeu and not Catalogue.systeme_actif("ciblage_tab")
		and Catalogue.systeme_actif("terminal") and Catalogue.reglage("hauteur_abandon") == 0.0,
		"« comme sur la carte de jeu », terminal gardé")
	panneau.comme_l_essai()
	essai = await _recharge(essai)
	panneau = essai.get_node("Essais/PanneauF1")
	_verifier(portee.call() == de_l_essai and Catalogue.systeme_actif("bois"), "« comme sur la carte d'essai »")

	print("\n-- Tout perdre à la mort --")
	_verifier(not sauvegarde.tout_perdu() and sauvegarde.quete_refaite(), "sur la carte d'essai, la quête est à refaire, rien n'est perdu")
	panneau.regler_systeme("tout_perdu_a_la_mort", false)
	panneau.regler_systeme("quete_refaite_a_la_mort", false)
	essai = await _recharge(essai)
	panneau = essai.get_node("Essais/PanneauF1")
	_verifier(not sauvegarde.tout_perdu() and not sauvegarde.quete_refaite() and joueur.inventaire.pieces == 321, "éteintes dans F1 : ni partie perdue, ni quête à refaire, partie gardée")

	print("\n-- Remise à zéro --")
	panneau.tout_effacer()
	_verifier(joueur.personnage.obtenir_niveau() > 1, "un premier clic ne fait que demander")
	panneau.tout_effacer()
	_verifier(joueur.personnage.obtenir_niveau() == 1 and joueur.inventaire.pieces == 0, "tout est remis à zéro")

	panneau.regler_systeme("bois", false)
	await _recharge(essai)
	await _ouvrir(Cartes.ACCUEIL)
	await _ouvrir(Cartes.CARTES["jeu"]["scene"])
	_verifier(portee.call() == du_jeu, "carte de jeu inchangée")
	await _ouvrir(Cartes.ACCUEIL)
	await _ouvrir(Cartes.CARTES["essai"]["scene"])
	_verifier(portee.call() == de_l_essai and Catalogue.systeme_actif("bois"), "retour : les choix sont oubliés")
	sauvegarde.actif = false
	_effacer()

	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
