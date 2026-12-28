extends SceneTree
## =============================================================================
## test_jeanzantest.gd — La 3e carte : la carte d'essai, plus les styles (#239)
## =============================================================================
##   godot --headless --path . -s res://scripts/test_jeanzantest.gd
## La carte, ses réglages par couches, le départ, les tenues, les cartes à choisir,
## Maëlle, Gaspard, la mort et la sauvegarde. Les coups sont dans test_pouvoirs.gd.

const Cartes := preload("res://scripts/cartes.gd")
const Butin := preload("res://scripts/butin.gd")
const Tenues := preload("res://scripts/tenues.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const CHEMIN := "user://test_jeanzantest.json"

var _echecs := 0
var _joueur: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _aller(carte: String) -> Node:
	var scene: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _images(10)
	return current_scene


func _porter(emplacement: String, cle: String) -> void:
	_joueur.inventaire.ajouter(cle)
	_joueur.equiper(emplacement, cle)
	await _images(2)


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	print("\n-- Les couches de réglages --")
	var commun := {"dash": Catalogue.obtenir_capacite("dash")["duree"]}
	_verifier(Catalogue.obtenir_quete("quete_premiers_os").is_empty(), "données communes : la quête de Jeanzantest n'existe pas")
	Catalogue.choisir_reglages("essai")
	var essai := {"dash": Catalogue.obtenir_capacite("dash")["duree"], "vitesse": Catalogue.reglage("vitesse_joueur")}
	_verifier(not Styles.actif() and not Catalogue.systeme_actif("ameliorations")
		and Catalogue.obtenir_objet("hache")["degats"] != 16, "la carte d'essai n'a ni ses styles ni sa hache")
	Catalogue.choisir_reglages("essai+jeanzantest")
	_verifier(Catalogue.obtenir_capacite("dash")["duree"] == essai["dash"] and essai["dash"] != commun["dash"]
		and Catalogue.reglage("vitesse_joueur") == essai["vitesse"] and Catalogue.systeme_actif("vagues"),
		"Jeanzantest garde les réglages de l'essai")
	_verifier(Styles.actif() and Catalogue.obtenir_objet("hache")["degats"] == 16
		and Catalogue.obtenir_classe("mj")["capacites"].is_empty(), "et met les siens par-dessus")
	_verifier(Catalogue.lister_erreurs().is_empty(), "aucune faute dans les données %s" % [Catalogue.lister_erreurs()])
	_controler_ses_regles()
	Catalogue.choisir_reglages("")

	print("\n-- La carte --")
	var carte := await _aller("jeanzantest")
	var evenement := carte.get_node_or_null("Essais/EvenementManche")
	_verifier(carte.carte == "jeanzantest" and evenement != null and carte.has_node("Essais/BossDragon")
		and carte.has_node("Essais/IlesVolantes") and carte.has_node("Vagues"),
		"le dragon, le sorcier, les îles et les vagues sont là")
	_verifier(evenement._est_manche(10) and not evenement._est_manche(9), "l'évènement du dragon est à la vague 10")
	_verifier(carte.has_node("Hud/Racine/JaugeUltime") and carte.has_node("EcranChoix")
		and carte.has_node("Player/Apparence") and carte.has_node("Player/CombatJoueur/Pouvoirs"), "les styles sont branchés")
	_verifier(carte.has_node("Essais/CoffrePersonnel") and get_nodes_in_group("batiments_ouverts").size() == 2,
		"le donjon et la tour sont ouverts, avec le coffre personnel (test_coffre_jeanzantest.gd)")
	_verifier(_joueur.inventaire.possede("hache_bucheron"), "la hache de bûcheron est dans le sac")
	var cartes: Control = carte.get_node("Hud/Racine/BarreAmeliorations")
	_verifier(carte.get_node("SuiviQuetes").panneau.position.y >= cartes.position.y + cartes.COTE, "le suivi de quête reste sous les cartes")

	await _controler_le_depart(carte)
	await _controler_les_tenues(carte)
	_controler_les_coffres()
	_controler_la_chance()
	await _controler_les_cartes(carte)
	await _controler_l_anti_clic(carte)
	await _controler_maelle(carte)
	_controler_gaspard()
	await _controler_la_sauvegarde()
	await _controler_les_barres()
	await _controler_la_mort()
	await _controler_les_autres_cartes()
	await _controler_la_recompense_due()
	await _controler_f1()
	await _controler_l_interrupteur()

	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Ce que la carte d'essai change et que Jeanzantest garde comme avant.
func _controler_ses_regles() -> void:
	print("\n-- Ses règles, quoi que fasse la carte d'essai --")
	var allumes := ["butin_a_niveau", "equipement_16", "tout_perdu_a_la_mort", "deplacer_sorts"].filter(
		func(s: String) -> bool: return Catalogue.systeme_actif(s))
	_verifier(allumes.is_empty() and Catalogue.systeme_actif("niveaux_perdus_a_la_mort")
		and Catalogue.systeme_actif("equipement_perdu_a_la_mort"), "ni butin à niveau, ni seize emplacements, ni partie effacée à la mort %s" % [allumes])
	var butin := Catalogue.reglages_butin()
	_verifier(is_equal_approx(butin["reduction_par_point_armure"], 0.02) and butin["attente_potion_s"] == 0.0
		and butin["categories"].map(func(c: Dictionary) -> String: return "%s %d" % [c["categorie"], c["poids"]])
			== ["sienne 30", "armure 20", "potion 25", "pieces 25"], "armure, potions et sortes de butin")
	var objets := {}
	for id in ["dague", "epee", "hache", "baton", "arc", "arbalete"]:
		objets[id] = Catalogue.obtenir_objet(id)["degats"]
	for id in ["bouclier_rond", "ecu", "casque", "cuirasse"]:
		objets[id] = Catalogue.obtenir_objet(id)["armure"]
	_verifier(objets == {"dague": 6, "epee": 10, "hache": 16, "baton": 10, "arc": 10, "arbalete": 14,
		"bouclier_rond": 4, "ecu": 7, "casque": 3, "cuirasse": 25}, "armes et protections %s" % [objets])
	_verifier(_joueur.personnage.effet_de_potion(Catalogue.obtenir_objet("potion_vie")) == Vector2i(400, 0)
		and _joueur.personnage.effet_de_potion(Catalogue.obtenir_objet("potion_mana")) == Vector2i(0, 600), "potions : 400 PV, 600 de mana")
	var tireur := Catalogue.obtenir_pnj("squelette_arbaletrier")
	_verifier(tireur["portee_attaque"] == 12.0 and tireur["distance_detection"] == 15.0
		and Catalogue.reglages_vagues()["part_tireurs"] == 0.0 and Catalogue.reglage("alerte_rayon_m") == 0.0,
		"tireurs à 12 m, pas dans les vagues, et pas d'entraide")
	_verifier(Catalogue.obtenir_pnj("pnj_villageoise")["rejoint"].is_empty(), "Maëlle reste à sa place")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var armes := {}
	for i in 300:
		var trouve := Butin.tirer(Catalogue.obtenir_pnj("dragon_boss")["boss"]["butin"]["objets"], rng)
		if Catalogue.obtenir_objet(trouve["id"])["emplacement"] == "arme":
			armes[trouve["id"]] = true
	_verifier(armes.size() == 2 and armes.has("epee") and armes.has("hache"), "sur le corps de Cethiel : épée ou hache %s" % [armes.keys()])


func _barre() -> Array:
	return _joueur.personnage.sorts.obtenir_barre()


func _controler_le_depart(carte: Node) -> void:
	print("\n-- Le départ --")
	var equipement: Equipement = _joueur.personnage.equipement
	# La hache de bûcheron est un outil de la carte d'essai, pas une arme.
	var sac: Array = _joueur.inventaire.vers_dictionnaire().keys().filter(
		func(c: String) -> bool: return Catalogue.obtenir_objet(c)["emplacement"] != "")
	_verifier(equipement.vers_dictionnaire() == {"arme": "dague_rouillee"} and sac.is_empty(),
		"une dague rouillée, rien d'autre")
	_verifier(_barre() == ["coup_simple", "", "", "", "", ""], "seulement le coup simple %s" % [_barre()])
	_verifier(Styles.force("dague_rouillee") < Styles.force("dague") and Styles.force("dague") < Styles.force("epee")
		and Styles.force("epee") < Styles.force("hache"), "dague rouillée < dague < épée < hache")
	_verifier(Styles.rythme("dague") < Styles.rythme("epee") and Styles.rythme("epee") < Styles.rythme("hache"),
		"la dague est rapide, la hache lente")
	_verifier(Styles.force("epee:legendaire") >= 2.9 * Styles.force("epee"), "une arme légendaire frappe trois fois plus fort")
	_verifier(not carte.get_node("Hud/Racine/JaugeUltime").visible, "pas de jauge sans tenue")
	var quete: Dictionary = Catalogue.lister_quetes()[0]
	var dix: Dictionary = Catalogue.obtenir_quete("quete_squelettes")["textes"]
	_verifier(dix["proposition"].contains("ouest") and dix["en_cours"].contains("ouest"), "elle envoie vers l'ouest, là où ils sont")
	_verifier(is_equal_approx(Catalogue.reglage("auto_attaque_intervalle_distance_s"), 1.0), "l'arc tire chaque seconde, comme à l'essai du 27/12")
	_verifier(quete["id"] == "quete_premiers_os" and quete["objectif"]["quantite"] == 3, "Maëlle demande d'abord 3 squelettes")


func _controler_les_tenues(carte: Node) -> void:
	print("\n-- Les trois styles --")
	var player: Node = carte.get_node("Player")
	var combat: Node = player.get_node("CombatJoueur")
	var vitesse: float = player.vitesse
	var mana: int = _joueur.personnage.obtenir_mana_max()
	await _porter("torse", "cuirasse")
	await _porter("arme", "epee")
	_verifier(_barre() == ["coup_simple", "", "charge", "coup_brutal", "", "geant"], "chevalier : charge, coup brutal, Géant %s" % [_barre()])
	_verifier(is_equal_approx(combat.reduction_armure(), 0.5), "la cuirasse arrête la moitié des dégâts")
	_verifier(player.vitesse == vitesse, "le chevalier n'est pas ralenti")
	_verifier(carte.get_node("Hud/Racine/JaugeUltime").visible, "la jauge apparaît")
	await _porter("arme", "hache")
	_verifier(_barre()[1] == "lancer_hache", "la hache se lance")
	_joueur.ameliorations.charger_dictionnaire({"acquises": {"armure": 1}})
	var totaux: Dictionary = load("res://scripts/fournisseur_donnees_personnage_joueur.gd").new(_joueur).obtenir_totaux()
	_verifier(is_equal_approx(60.0 * totaux["facteur_degats"], combat.pouvoirs.degats(60, Catalogue.obtenir_capacite("coup_simple")))
		and is_equal_approx(totaux["reduction"], 1.0 - 0.5 * 0.88) and not totaux.has("bonus_degats"),
		"le profil annonce les vrais dégâts et la vraie protection %s" % [totaux])
	_joueur.ameliorations.reinitialiser()
	await _porter("bouclier", "ecu")
	_verifier(_barre()[4] == "blocage", "un bouclier porté se lève (5)")
	_joueur.desequiper("bouclier")

	await _porter("torse", "cape_elfe")
	await _porter("arme", "arc")
	_verifier(Styles.style_de(_joueur.personnage.equipement) == "elfe" and _joueur.inventaire.possede("cuirasse"),
		"la cape prend la place de la cuirasse")
	_verifier(combat.reduction_armure() == 0.0, "l'elfe renonce à l'armure du torse")
	_verifier(is_equal_approx(player.vitesse, vitesse * 1.15), "l'elfe court 15 % plus vite")
	_verifier(Styles.valeur(_joueur, "nombre_sauts", 1.0) == 2.0, "double saut")
	_verifier(is_equal_approx(Styles.valeur(_joueur, "cadence_arc", 1.0), 0.87), "15 % de flèches en plus")
	_verifier(_barre() == ["tir_puissant", "", "", "", "", "pluie_fleches"], "barre de l'elfe %s" % [_barre()])
	var sans_couronne := Styles.degats(_joueur, 100, Catalogue.obtenir_capacite("tir_puissant"))
	await _porter("casque", "couronne_elfe")
	_verifier(is_equal_approx(Styles.degats(_joueur, 100, Catalogue.obtenir_capacite("tir_puissant")), sans_couronne * 1.05), "couronne : +5 % à l'arc")

	await _porter("torse", "robe_magicien")
	_verifier("boule_de_feu" not in _barre() and "foudre" not in _barre(), "robe sans bâton : aucun sort")
	await _porter("arme", "baton")
	_verifier(_barre() == ["boule_de_feu", "foudre", "", "", "", "pluie_meteores"], "le bâton donne les sorts, pas de téléportation avant le niveau 7 %s" % [_barre()])
	_verifier(_joueur.personnage.obtenir_mana_max() == roundi(mana * 1.15), "+15 % de mana")
	var sans_chapeau := Styles.degats(_joueur, 100, Catalogue.obtenir_capacite("foudre"))
	await _porter("casque", "chapeau_magicien")
	_verifier(is_equal_approx(Styles.degats(_joueur, 100, Catalogue.obtenir_capacite("foudre")), sans_chapeau * 1.05), "chapeau : +5 % de magie")
	_joueur.personnage.definir_niveau(7)
	await _images(2)
	_verifier(_barre()[2] == "teleportation", "téléportation au niveau 7")
	await _porter("arme", "epee")
	_verifier(_barre()[0] == "coup_simple", "épée en main : plus de sort, même en robe")
	_joueur.personnage.definir_niveau(1)
	_joueur.desequiper("torse")
	await _images(2)
	_verifier(_joueur.personnage.obtenir_mana_max() == mana, "la robe retirée, la mana redevient normale")

	print("\n-- L'apparence --")
	var squelette: Skeleton3D = player.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]
	for cas in [["", "Rogue_Body"], ["cuirasse", "Knight_Body"], ["cape_elfe", "Ranger_Body"], ["robe_magicien", "Mage_Body"]]:
		if cas[0] != "":
			await _porter("torse", cas[0])
		var corps := squelette.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D and n.visible and String(n.name).ends_with("_Body"))
		_verifier(corps.size() == 1 and corps[0].name == cas[1], "%s : %s" % ["sans tenue" if cas[0] == "" else cas[0], corps.map(func(n: Node) -> String: return n.name)])
	_verifier(squelette.has_node("Equipement_arme"), "l'arme reste en main")
	_joueur.desequiper("torse")
	_joueur.desequiper("casque")
	await _images(2)


# Les coffres de la carte de jeu, remplis plus souvent (choix du game designer).
func _controler_les_coffres() -> void:
	print("\n-- Les coffres --")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var comptes := {}
	var armes := {}
	for i in 20000:
		var trouve := Butin.butin_de_coffre(rng)
		var sorte: String = "legendaire" if trouve["rarete"] == Butin.LEGENDAIRE else trouve["id"]
		comptes[sorte] = int(comptes.get(sorte, 0)) + 1
		if sorte == "legendaire":
			armes[trouve["id"]] = true
	var parts := {}
	for sorte in comptes:
		parts[sorte] = comptes[sorte] / 200.0
	var potions: float = 0.0
	for sorte in parts:
		potions += parts[sorte] if not sorte in ["legendaire", Butin.LINGOT, Butin.MONNAIE] else 0.0
	_verifier(absf(parts["legendaire"] - 2.0) < 0.4 and absf(parts[Butin.LINGOT] - 28.0) < 1.5
		and absf(parts[Butin.MONNAIE] - 40.0) < 1.5 and absf(potions - 30.0) < 1.5,
		"légendaire 2 %%, lingot 28 %%, pièces 40 %%, potion 30 %% (%s)" % [parts])
	_verifier(armes.has("arc") and armes.has("baton") and armes.size() == 5, "l'arc et le bâton en font partie %s" % [armes.keys()])
	_verifier(Catalogue.reglages_coffres()["remplissage_s"] == 180, "ils se remplissent en 3 minutes")


func _controler_la_chance() -> void:
	print("\n-- Trouver sa tenue --")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	_joueur.tenue_trouvee = false
	_joueur.personnage.definir_niveau(1)
	var tombees := 0
	for i in 2000:
		tombees += 1 if not Tenues.d_un_ennemi(_joueur, rng, 100).is_empty() else 0
	_verifier(tombees > 20 and tombees < 120, "avant le niveau 5, c'est rare (%d sur 2000)" % tombees)
	_joueur.personnage.definir_niveau(5)
	var ids := {}
	var complet := true
	for i in 60:
		var butin := Tenues.d_un_ennemi(_joueur, rng, 100)
		complet = complet and not butin.is_empty() and butin["avec"].size() == 1
		ids[butin.get("id", "")] = true
	_verifier(complet and ids.size() == 3, "au niveau 5, la première est sûre, au hasard parmi trois, avec son arme %s" % [ids.keys()])
	_joueur.personnage.definir_niveau(4)
	_joueur.personnage.definir_niveau(4)
	var reste: int = _joueur.personnage.obtenir_experience_requise()
	_verifier(not Tenues.d_un_ennemi(_joueur, rng, reste).is_empty(), "le monstre qui fait passer niveau 5 la lâche déjà")
	_joueur.tenue_trouvee = true
	_joueur.personnage.definir_niveau(7)
	var entre := Tenues.chance(_joueur)
	_joueur.personnage.definir_niveau(10)
	_verifier(entre < 0.02 and Tenues.chance(_joueur) > 4.0 * entre, "presque rien entre 5 et 10, normal ensuite")
	_joueur.personnage.definir_niveau(1)
	_joueur.tenue_trouvee = false


# Répond à l'écran de choix, comme le joueur, une fois l'attente passée.
func _prendre(ecran: Node, numero: int) -> void:
	ecran._ouvert_depuis = ecran.ATTENTE_S
	ecran.choisir(numero)
	await _images(3)


func _controler_les_cartes(carte: Node) -> void:
	print("\n-- Une carte tous les 5 niveaux --")
	var ecran: Node = carte.get_node("EcranChoix")
	var ameliorations: Ameliorations = _joueur.ameliorations
	var personnage: Personnage = _joueur.personnage
	# Les niveaux donnés plus haut pour essayer ont déjà ouvert l'écran.
	while ecran.est_ouvert():
		await _prendre(ecran, 0)
	personnage.definir_niveau(1)
	ameliorations.reinitialiser()
	await _porter("torse", "robe_magicien")
	await _porter("arme", "baton")
	personnage.definir_niveau(4)
	await _images(3)
	_verifier(not ecran.est_ouvert(), "rien au niveau 4")
	personnage.definir_niveau(5)
	await _images(3)
	_verifier(ecran.est_ouvert() and paused and ecran.cartes_affichees().size() == 3, "trois cartes au niveau 5, jeu en pause")
	var etrangeres := 0
	for i in 200:
		for a in ameliorations.tirer(3):
			etrangeres += 1 if a["style"] in ["guerrier", "elfe"] or a["arme"] in ["melee", "arc"] else 0
	_verifier(etrangeres == 0, "un magicien ne voit jamais une carte de chevalier, d'elfe ou d'épée")
	var dues := ameliorations.choix_dus()
	await _prendre(ecran, 0)
	_verifier(dues == 1 and ameliorations.choix_dus() == 0 and not ecran.est_ouvert() and not paused, "une carte prise, le jeu reprend")

	ameliorations.charger_dictionnaire({"acquises": {"bouclier_magique": 1, "vie": 2, "degats_magie": 1}, "paliers_choisis": 1})
	await _images(2)
	var pv: int = Catalogue.obtenir_classe("mj")["points_de_vie"] + 4 * int(Catalogue.obtenir_classe("mj")["gain_pv_par_niveau"])
	_verifier(_barre()[3] == "bouclier_magique", "la carte donne le bouclier magique (4)")
	_verifier(personnage.obtenir_pv_max() == pv + 400, "deux cartes de vie : +400 (%d)" % personnage.obtenir_pv_max())
	await _porter("torse", "cuirasse")
	await _porter("arme", "epee")
	_verifier(_barre()[3] == "coup_brutal" and Styles.valeur(_joueur, "degats_magie", 1.0) == 1.0, "en cuirasse, les cartes de magie dorment")
	_verifier(personnage.obtenir_pv_max() == pv + 400 and ameliorations.nombre("bouclier_magique") == 1, "les cartes pour tous restent, rien n'est perdu")
	await _porter("torse", "robe_magicien")
	_verifier(_barre()[3] == "bouclier_magique", "la robe remise, elles se réveillent")

	# Choix du game designer : « Double saut » est pour tous et s'ajoute à la cape.
	ameliorations.charger_dictionnaire({"acquises": {"double_saut": 1}, "paliers_choisis": 1})
	var sauts := {}
	for tenue in ["cuirasse", "cape_elfe", "robe_magicien"]:
		await _porter("torse", tenue)
		sauts[tenue] = roundi(Styles.valeur(_joueur, "nombre_sauts", 1.0))
	_verifier(sauts == {"cuirasse": 2, "cape_elfe": 3, "robe_magicien": 2}, "carte « Double saut » : 2 sauts pour tous, 3 avec la cape %s" % [sauts])
	ameliorations.reinitialiser()
	personnage.definir_niveau(1)
	await _images(2)


func _secondes(duree: float) -> void:
	await create_timer(duree).timeout  # passe aussi pendant la pause


func _touche(code: Key, appui: bool) -> void:
	var evenement := InputEventKey.new()
	evenement.physical_keycode = code
	evenement.keycode = code
	evenement.pressed = appui
	Input.parse_input_event(evenement)
	Input.flush_buffered_events()


func _taper(code: Key) -> void:
	_touche(code, true)
	_touche(code, false)


func _clic(point: Vector2, appui: bool) -> void:
	point = root.get_final_transform() * point  # la fenêtre n'a pas la taille de l'image
	var evenement := InputEventMouseButton.new()
	evenement.button_index = MOUSE_BUTTON_LEFT
	evenement.button_mask = MOUSE_BUTTON_MASK_LEFT if appui else 0
	evenement.pressed = appui
	evenement.position = point
	evenement.global_position = point
	Input.parse_input_event(evenement)
	Input.flush_buffered_events()


# Un choix tout neuf, sans aucune carte acquise.
func _ouvrir_un_choix(ecran: Node) -> void:
	while ecran.est_ouvert():
		await _prendre(ecran, 0)
	_joueur.ameliorations.reinitialiser()
	_joueur.ameliorations.offrir_choix()
	await _images(2)


# 1 est aussi la touche d'attaque : on tape dessus sans arrêt pendant un combat.
func _controler_l_anti_clic(carte: Node) -> void:
	print("\n-- Les cartes ne se prennent pas sans les lire --")
	var ecran: Node = carte.get_node("EcranChoix")
	for cadence in [8.0, 4.0, 2.0, 1.4]:
		await _ouvrir_un_choix(ecran)
		for i in roundi(4.0 * cadence):
			_taper(KEY_1)
			await _secondes(1.0 / cadence)
		_verifier(ecran.est_ouvert() and _joueur.ameliorations.acquises().is_empty(), "%.1f appuis par seconde pendant 4 s : rien n'est pris" % cadence)
	_taper(KEY_1)
	await _secondes(0.5)
	_verifier(ecran._cartes.modulate.a < 0.7, "les cartes sont pâles tant qu'on ne peut pas choisir (%.2f)" % ecran._cartes.modulate.a)
	_taper(KEY_2)
	await _images(2)
	_verifier(ecran.est_ouvert(), "0,5 s après un appui : trop tôt, même sur une autre touche")
	await _secondes(1.1)
	_verifier(ecran._cartes.modulate.a > 0.95, "les doigts levés, elles s'éclairent (%.2f)" % ecran._cartes.modulate.a)
	var voulue: String = ecran.cartes_affichees()[1]["nom"]
	_taper(KEY_2)
	await _images(2)
	var prises: Array = _joueur.ameliorations.acquises()
	_verifier(not ecran.est_ouvert() and prises.size() == 1 and Catalogue.obtenir_amelioration(prises[0])["nom"] == voulue,
		"la touche 2 prend alors la deuxième carte %s" % [prises])

	_touche(KEY_1, true)
	await _ouvrir_un_choix(ecran)
	await _secondes(2.0)
	_verifier(ecran.est_ouvert() and ecran._cartes.modulate.a < 0.7, "touche restée enfoncée : rien n'est pris, les cartes restent pâles")
	_touche(KEY_1, false)
	await _secondes(0.3)
	_taper(KEY_1)
	await _images(2)
	_verifier(ecran.est_ouvert(), "relâchée puis réappuyée aussitôt : trop tôt")

	root.size = Vector2i(1280, 720)  # sans écran, elle est minuscule : les clics tombent à côté
	await _ouvrir_un_choix(ecran)
	var point: Vector2 = ecran._cartes.get_child(2).get_global_rect().get_center()
	await _secondes(0.6)
	_clic(point, true)
	_clic(point, false)
	await _images(2)
	_verifier(ecran.est_ouvert(), "un clic avant 1 s ne prend rien")
	_clic(point, true)
	await _secondes(0.6)
	_clic(point, false)
	await _images(2)
	_verifier(ecran.est_ouvert(), "un bouton enfoncé avant 1 s et lâché après non plus")
	voulue = ecran.cartes_affichees()[2]["nom"]
	_clic(point, true)
	_clic(point, false)
	await _images(2)
	prises = _joueur.ameliorations.acquises()
	_verifier(not ecran.est_ouvert() and prises.size() == 1 and Catalogue.obtenir_amelioration(prises[0])["nom"] == voulue,
		"après 1 s, un clic prend la carte %s" % [prises])
	_joueur.ameliorations.reinitialiser()
	await _images(2)


func _controler_maelle(carte: Node) -> void:
	print("\n-- Maëlle --")
	var ecran: Node = carte.get_node("EcranChoix")
	var quetes: GestionnaireQuetes = _joueur.quetes
	for numero in 3:
		var id := quetes.quete_du_donneur("pnj_villageoise")
		_verifier(id == ("quete_premiers_os" if numero == 0 else "quete_squelettes"), "quête %d : %s" % [numero + 1, id])
		quetes.accepter(id)
		_verifier(quetes.quete_du_donneur("pnj_villageoise") == id, "acceptée, elle en parle encore : pas d'autre quête avant la fin")
		for i in Catalogue.obtenir_quete(id)["objectif"]["quantite"]:
			quetes.noter_mort("squelette")
		var armes_avant: int = _joueur.inventaire.places_prises()
		var or_avant: int = _joueur.inventaire.pieces
		var pv_avant: int = _joueur.personnage.obtenir_pv_max()
		quetes.rendre(id, _joueur.personnage)
		_verifier(_joueur.inventaire.places_prises() > armes_avant and ecran.est_ouvert()
			and ecran.cartes_affichees().size() == 3, "une arme, puis trois récompenses au choix")
		await _prendre(ecran, numero)
		match numero:
			0:
				_verifier(_joueur.inventaire.pieces - or_avant >= Butin.prix("epee:legendaire"), "l'or paie une épée légendaire")
			1:
				_verifier(ecran.est_ouvert(), "l'amélioration ouvre trois cartes")
				await _prendre(ecran, 0)
			2:
				while ecran.est_ouvert():
					await _prendre(ecran, 0)
				var niveau_change: bool = _joueur.personnage.obtenir_pv_max() > pv_avant
				_verifier(niveau_change and _joueur.bisous == 1, "le bisou augmente la vie maximale")
	_joueur.ameliorations.reinitialiser()
	_joueur.personnage.definir_niveau(1)
	await _images(2)
	_verifier(_joueur.personnage.obtenir_pv_max() == 1150, "bisou : +15 %% exactement (%d)" % _joueur.personnage.obtenir_pv_max())


func _controler_gaspard() -> void:
	print("\n-- Gaspard --")
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var marchand := Marchand.new()
	marchand.renouveler_si_besoin(_joueur.quetes, rng)
	_verifier(marchand.stock.keys().any(func(c: String) -> bool: return c.ends_with(":legendaire")), "toujours une arme légendaire en vente")
	marchand.proposer_une_tenue(_joueur, rng)
	var tenue := func(c: String) -> bool: return Styles.style_de_la_tenue(c) != ""
	_verifier(not marchand.stock.keys().any(tenue), "aucune tenue avant le niveau 10")
	_joueur.personnage.definir_niveau(10)
	marchand.proposer_une_tenue(_joueur, rng)
	var tenues: Array = marchand.stock.keys().filter(tenue)
	_verifier(tenues.size() == 1 and Marchand.prix_achat(tenues[0]) >= 2000, "une tenue très chère au niveau 10 %s" % [tenues])
	_joueur.personnage.definir_niveau(1)
	# La vie du dragon ne suit plus l'arme : bien s'équiper raccourcit le combat.
	var player := get_first_node_in_group("joueur")
	var avant := VieSelonNiveau.vie_pour(player, 120.0)
	_joueur.personnage.equipement.equiper_objet("arme", "epee:legendaire")
	_verifier(VieSelonNiveau.vie_pour(player, 120.0) == avant, "le dragon n'a pas plus de vie face à une meilleure arme (%d)" % avant)


func _controler_la_sauvegarde() -> void:
	print("\n-- Reprendre sa partie --")
	var personnage: Personnage = _joueur.personnage
	personnage.definir_niveau(6)
	_joueur.ameliorations.charger_dictionnaire({"acquises": {"vie": 1}, "paliers_choisis": 1})
	await _porter("torse", "cape_elfe")
	await _images(2)
	var pv_max := personnage.obtenir_pv_max()
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var chemin: String = sauvegarde.chemin
	sauvegarde.chemin = CHEMIN
	for tour in 3:
		_verifier(sauvegarde.sauvegarder(Vector3.ZERO, _joueur), "partie écrite")
		_joueur.reinitialiser()
		await _images(2)
		_verifier(sauvegarde.charger(_joueur)["reussite"], "partie relue")
		await _images(3)
	_verifier(personnage.obtenir_pv_max() == pv_max and _joueur.bisous == 1 and _joueur.ameliorations.nombre("vie") == 1,
		"bisou et cartes comptés une seule fois après trois reprises (%d, attendu %d)" % [personnage.obtenir_pv_max(), pv_max])
	_verifier(Styles.style_de(personnage.equipement) == "elfe" and _barre()[5] == "pluie_fleches", "la tenue et la barre reviennent")
	_effacer_les_fichiers()
	sauvegarde.chemin = chemin


func _controler_la_mort() -> void:
	print("\n-- La mort --")
	var personnage: Personnage = _joueur.personnage
	personnage.modifier_pv(-999999)
	for i in 900:
		await process_frame
		if personnage.est_vivant() and personnage.obtenir_niveau() == 1:
			break
	await _images(10)
	_verifier(personnage.obtenir_niveau() == 1 and personnage.equipement.vers_dictionnaire() == {"arme": "dague_rouillee"},
		"retour au niveau 1, avec la dague rouillée")
	_verifier(_joueur.bisous == 0 and _joueur.ameliorations.acquises().is_empty() and not _joueur.tenue_trouvee,
		"cartes, bisou et tenue perdus")
	_verifier(personnage.obtenir_pv_max() == 1000 and personnage.obtenir_pv() == 1000, "vie normale et pleine (%d / %d)" % [personnage.obtenir_pv(), personnage.obtenir_pv_max()])
	_verifier(_barre() == ["coup_simple", "", "", "", "", ""], "barre du départ")


func _controler_les_barres() -> void:
	print("\n-- Vie et mana : rien de gratuit --")
	var personnage: Personnage = _joueur.personnage
	var regeneration := current_scene.get_node("Player/Regeneration")
	regeneration.process_mode = Node.PROCESS_MODE_DISABLED  # elle fausserait les comptes
	_joueur.ameliorations.reinitialiser()
	_joueur.bisous = 0
	_joueur.desequiper("torse")
	personnage.definir_niveau(1)
	await _images(2)
	personnage.definir_mana(300)
	for i in 3:
		await _porter("torse", "robe_magicien")
		_joueur.desequiper("torse")
		await _images(2)
	_verifier(personnage.obtenir_mana() == 300, "ôter et remettre la robe ne rend pas de mana (%d)" % personnage.obtenir_mana())
	await _porter("torse", "robe_magicien")
	_verifier(personnage.obtenir_mana() == 345, "la robe garde la barre remplie de la même part (%d / %d)" % [personnage.obtenir_mana(), personnage.obtenir_mana_max()])
	personnage.definir_pv(500)
	_joueur.ameliorations.charger_dictionnaire({"acquises": {"vie": 1}})
	await _images(2)
	_verifier(personnage.obtenir_pv() == 700, "une carte de vie donne la différence (%d)" % personnage.obtenir_pv())
	_joueur.recevoir_un_bisou()
	await _images(2)
	_verifier(personnage.obtenir_pv() == 880 and personnage.obtenir_pv_max() == 1380, "un bisou aussi (%d / %d)" % [personnage.obtenir_pv(), personnage.obtenir_pv_max()])

	var sauvegarde: Node = root.get_node("Sauvegarde")
	var chemin: String = sauvegarde.chemin
	sauvegarde.chemin = CHEMIN
	for cas in [[412, 77], [1380, 1150], [1300, 1100]]:
		personnage.definir_pv(cas[0])
		personnage.definir_mana(cas[1])
		sauvegarde.sauvegarder(Vector3.ZERO, _joueur)
		_joueur.reinitialiser()
		await _images(2)
		sauvegarde.charger(_joueur)
		_joueur.donner_le_depart()  # comme main.gd
		await _images(3)
		_verifier([personnage.obtenir_pv(), personnage.obtenir_mana()] == cas,
			"partie relue : la vie et la mana enregistrées, ni plus ni moins (%d et %d, attendu %s)" % [personnage.obtenir_pv(), personnage.obtenir_mana(), cas])
	personnage.definir_pv(0)
	sauvegarde.sauvegarder(Vector3.ZERO, _joueur)
	sauvegarde.charger(_joueur)
	await _images(3)
	_verifier(personnage.obtenir_pv() == 1380, "partie enregistrée à 0 PV : on repart en pleine forme (%d)" % personnage.obtenir_pv())
	regeneration.process_mode = Node.PROCESS_MODE_INHERIT
	_effacer_les_fichiers()
	sauvegarde.chemin = chemin


func _effacer_les_fichiers() -> void:
	for fichier in [CHEMIN, CHEMIN + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)


# Les bonus d'une partie ne suivent pas le héros sur une autre carte.
func _controler_les_autres_cartes() -> void:
	print("\n-- Et ensuite, les autres cartes --")
	for cas in [["essai", 1000], ["jeu", 100], ["jeanzantest", 1000]]:
		await _porter("torse", "robe_magicien")
		_joueur.ameliorations.charger_dictionnaire({"acquises": {"vie": 1}})
		_joueur.recevoir_un_bisou()
		await _images(3)
		await _changer_de_carte(cas[0])
		var personnage: Personnage = _joueur.personnage
		_verifier([personnage.obtenir_pv(), personnage.obtenir_pv_max(), personnage.obtenir_mana(), personnage.obtenir_mana_max()]
			== [cas[1], cas[1], 1000, 1000], "%s : vie et mana normales et pleines (%d / %d, %d / %d)" % [cas[0], personnage.obtenir_pv(),
			personnage.obtenir_pv_max(), personnage.obtenir_mana(), personnage.obtenir_mana_max()])


# Par l'accueil, comme le joueur.
func _changer_de_carte(carte: String) -> Node:
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	return await _aller(carte)


# Le jeu fermé devant l'écran de choix : la question revient à la reprise.
func _controler_la_recompense_due() -> void:
	print("\n-- Fermer le jeu devant la récompense de Maëlle --")
	var carte := await _changer_de_carte("jeanzantest")
	var quetes: GestionnaireQuetes = _joueur.quetes
	var id := quetes.quete_du_donneur("pnj_villageoise")
	quetes.accepter(id)
	for i in Catalogue.obtenir_quete(id)["objectif"]["quantite"]:
		quetes.noter_mort("squelette")
	quetes.rendre(id, _joueur.personnage)
	await _images(2)
	_verifier(carte.get_node("EcranChoix").est_ouvert(), "la question est posée")
	var sac: Dictionary = _joueur.inventaire.vers_dictionnaire()
	carte = await _fermer_et_reprendre()
	var ecran: Node = carte.get_node("EcranChoix")
	_verifier(ecran.est_ouvert() and ecran.cartes_affichees().size() == 3 and str(ecran._question.get("titre", "")).begins_with("Maëlle"),
		"à la reprise, elle est posée de nouveau")
	_verifier(_joueur.inventaire.vers_dictionnaire() == sac, "l'arme n'est pas donnée deux fois")
	var pieces: int = _joueur.inventaire.pieces
	await _prendre(ecran, 0)
	_verifier(_joueur.inventaire.pieces > pieces and not ecran.est_ouvert(), "la récompense est reçue")
	carte = await _fermer_et_reprendre()
	_verifier(not carte.get_node("EcranChoix").est_ouvert(), "une fois prise, la question ne revient plus")


func _fermer_et_reprendre() -> Node:
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var chemin: String = sauvegarde.chemin
	sauvegarde.chemin = CHEMIN
	sauvegarde.sauvegarder(Vector3.ZERO, _joueur)
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	sauvegarde.charger(_joueur)
	_effacer_les_fichiers()
	sauvegarde.chemin = chemin
	return await _aller("jeanzantest")


func _controler_f1() -> void:
	print("\n-- F1 --")
	var carte := await _changer_de_carte("jeanzantest")
	await _porter("torse", "cuirasse")
	await _porter("arme", "epee")
	var panneau: Node = carte.get_node("Essais/PanneauF1")
	for i in 2:  # il demande confirmation
		panneau.tout_effacer()
	await _images(3)
	_verifier(_joueur.personnage.equipement.vers_dictionnaire() == {"arme": "dague_rouillee"} and _barre()[0] == "coup_simple",
		"tout remettre à zéro rend la dague de départ %s" % [_joueur.personnage.equipement.vers_dictionnaire()])
	_verifier(await _objets_au_hasard(carte) > 0, "un objet au hasard peut être une tenue sur Jeanzantest")
	carte = await _changer_de_carte("essai")
	_verifier(await _objets_au_hasard(carte) == 0, "jamais sur la carte d'essai")


# Combien d'objets des styles sur 400 tirés par F1.
func _objets_au_hasard(carte: Node) -> int:
	for i in 400:
		carte.get_node("Essais/PanneauF1").objet("commun")
	var des_styles: Array = _joueur.inventaire.vers_dictionnaire().keys().filter(
		func(c: String) -> bool: return Catalogue.obtenir_objet(c).get("systeme", "") == Styles.SYSTEME)
	_joueur.reinitialiser()
	await _images(3)
	return des_styles.size()


# Essayer les styles sur la carte d'essai, puis les couper : la barre revient.
func _controler_l_interrupteur() -> void:
	print("\n-- L'interrupteur « styles » de la carte d'essai --")
	var carte := await _changer_de_carte("essai")
	var normale := _barre()
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var chemin: String = sauvegarde.chemin
	for arme in ["", "arc", "baton", "epee"]:
		if arme != "":
			await _porter("arme", arme)
		carte = await _regler_les_styles(carte, true)
		_verifier(_barre() != normale and Styles.actif(), "allumé, %s : %s" % [arme if arme != "" else "sans arme", _barre()])
		sauvegarde.chemin = CHEMIN
		sauvegarde.sauvegarder(Vector3.ZERO, _joueur)
		carte = await _regler_les_styles(carte, false)
		_verifier(_barre() == normale, "éteint : la barre normale revient %s" % [_barre()])
		# Le jeu fermé styles allumés : à la reprise, ils sont éteints.
		_joueur.reinitialiser()
		sauvegarde.charger(_joueur)
		await _images(3)
		_verifier(_barre() == normale, "partie reprise : la barre normale aussi %s" % [_barre()])
		_effacer_les_fichiers()
		sauvegarde.chemin = chemin
	# Une barre rangée par le joueur, elle, n'est pas touchée.
	_joueur.personnage.sorts.retirer_de_la_barre(0)
	var rangee := _barre()
	_joueur.relire_donnees()
	_joueur.relire_donnees()
	_verifier(_joueur.personnage.sorts.connait("coup_puissant") and _barre() == rangee, "sans y toucher, la barre du joueur reste la sienne")


func _regler_les_styles(carte: Node, allume: bool) -> Node:
	carte.get_node("Essais/PanneauF1").regler_systeme(Styles.SYSTEME, allume)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != carte:
			break
	await _images(10)
	return current_scene
