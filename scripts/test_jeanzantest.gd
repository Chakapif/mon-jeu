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
const Vagues := preload("res://scripts/vagues.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const CHEMIN := "user://test_jeanzantest.json"
## Le Géant grandit et rapetisse en 0,35 s (ultimes.gd), la caméra avec lui.
const CROISSANCE := 0.5
## Une partie écrite par le code du 28/12/2026 (a467a3cf), avant le lever de bouclier
## réservé au chevalier : un elfe de niveau 12 l'avait encore en case 5.
const ANCIENNE_PARTIE := '{"compte": {}, "partie": {"joueur": {"ameliorations": {"acquises": {"cadence_arc": 1, "degats_arc": 1, "double_saut": 1, "duree_fleches": 1, "vie": 1}, "offerts": 0, "paliers_choisis": 2}, "barre_objets": ["", "", "", "", "", ""], "cadeaux": [], "inventaire": {"dague_rouillee": 1, "potion_vie": 7}, "marchand": {"cycle": 0, "rachats": [{"cle": "arc:epique", "prix": 440, "quantite": 1}], "stock": {"hache:legendaire": 1, "epee": 1, "dague:rare": 1, "potion_vie": 3}, "tenue_proposee": true}, "personnage": {"classe": "mj", "equipement": {"arme": "arbalete:rare", "bouclier": "ecu:peu_commun", "casque": "couronne_elfe:rare", "torse": "cape_elfe"}, "experience": 345, "gains_de_classe": true, "mana": 2100, "mana_de_classe": 1000, "mana_max": 2100, "niveau": 12, "nom": "Héros", "points_de_vie": 2645, "points_de_vie_max": 2645, "sorts": {"barre": ["tir_rapide", "tir_puissant", "", "", "blocage", "pluie_fleches"], "connus": ["tir_rapide", "tir_puissant", "blocage", "pluie_fleches"]}}, "pieces": 4321, "quetes": {}, "style": {"barre": true, "bisous": 1, "depart_donne": true, "recompenses_dues": 0, "tenue_trouvee": true}, "vague": 0}, "position": {"x": 1.0, "y": 0.0, "z": 2.0}}, "version": 5}'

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
	var experience_de_l_essai: int = Catalogue.obtenir_pnj("squelette_guerrier")["experience_donnee"]
	var sorts_de_l_essai := _degats_et_recharge(["boule_de_feu", "foudre"])
	Catalogue.choisir_reglages("essai+jeanzantest")
	_verifier(Catalogue.obtenir_capacite("dash")["duree"] == essai["dash"] and essai["dash"] != commun["dash"]
		and Catalogue.reglage("vitesse_joueur") == essai["vitesse"] and Catalogue.systeme_actif("vagues"),
		"Jeanzantest garde les réglages de l'essai")
	_verifier(experience_de_l_essai != 50 and Catalogue.obtenir_pnj("squelette_guerrier")["experience_donnee"] == 50, "l'expérience divisée par deux ici seulement (essai : %d)" % experience_de_l_essai)
	_verifier(Styles.actif() and Catalogue.obtenir_objet("hache")["degats"] == 16
		and Catalogue.obtenir_classe("mj")["capacites"].is_empty(), "et met les siens par-dessus")
	_verifier(Catalogue.lister_erreurs().is_empty(), "aucune faute dans les données %s" % [Catalogue.lister_erreurs()])
	_verifier(sorts_de_l_essai == {"boule_de_feu": [_degats_de_l_essai("boule_de_feu"), 7.2], "foudre": [_degats_de_l_essai("foudre"), 7.6]}
		and _degats_et_recharge(["boule_de_feu", "foudre"]) == {"boule_de_feu": [80, 0.6], "foudre": [330, 2.0]},
		"le magicien : une boule de 80 par seconde, touche gardée, foudre 330 en 2 s ; l'essai garde %s" % [sorts_de_l_essai])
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
	var coffre: Vector3 = carte.get_node("Essais/CoffrePersonnel").position
	_verifier(coffre.is_equal_approx(Vector3(109.7, 0.97, 0.0)) and Catalogue.reglage("camera_regard_haut_deg") == 20.0
		and Catalogue.reglage("decor_efface_s") == 0.0 and Catalogue.reglage("camera_meurtriere_m") == 0.0, "le coffre et la caméra restent comme avant (coffre : %s)" % coffre)
	_verifier(Catalogue.reglage("mana_payee_est_un_combat") == 1.0, "lancer un sort coupe le repos, comme avant")
	_verifier(not carte.has_node("Player/BoutonSpecial") and get_nodes_in_group("exploits").is_empty(),
		"ni bouton du moment, ni titres de Sauron")
	_verifier(_joueur.inventaire.vers_dictionnaire() == {"longue_vue": 1}, "le sac contient seulement la longue_vue au départ, sans hache de bûcheron (test_sans_hache.gd)")
	_verifier(Catalogue.reglage("tremplin_donjon_hauteur_m") == 12.0, "le tremplin du donjon à sa hauteur d'avant")
	_verifier(carte.has_node("Essais/Canon") and carte.has_node("Essais/Ambiance/Dome"), "le canon et le dôme sont là")
	var ciel: ShaderMaterial = carte.get_node("WorldEnvironment").environment.sky.sky_material
	_verifier(ciel.get_shader_parameter("etoiles").resource_path.ends_with("/etoiles.webp")
		and ciel.get_shader_parameter("etoiles_rondes") != true, "son ciel garde ses étoiles d'avant")
	_verifier(carte.get_node("WorldEnvironment").environment.reflected_light_source == Environment.REFLECTION_SOURCE_DISABLED
		and ciel.get_shader_parameter("reflets") != true, "son métal reste comme avant, sans reflets")
	_verifier(carte.get_node("Terrain/Eau").material_override.get_shader_parameter("part_du_ciel") != 0.0, "son eau aussi")
	_verifier(carte.get_node("Essais/Ambiance").carte_des_ombres == 0, "ses ombres restent aussi fines qu'avant")
	_verifier(carte.get_node("Essais/Canon").position.is_equal_approx(Vector3(68.69, 18.5, 11.36)),
		"le canon est resté à sa place : ici, les ennemis ne montent pas à la tour")
	_verifier(not carte.has_node("Essais/Rochers"), "pas les gros rochers de la carte d'essai")
	_verifier(not "construire" in carte.get_node("Essais/PanneauF1").find_child("Touches", true, false).text,
		"F1 ne parle pas de construire")
	var monstres: Dictionary = carte.get_node("Essais/IlesVolantes/Gardiens").reglages["monstres"]
	var parts: Dictionary = Styles.reglages()["gardiens_degats_part"]
	_verifier(monstres.keys().all(func(id: String) -> bool: return monstres[id]["degats_part"] == parts.get(id)),
		"chaque gardien frappe comme styles.json le dit %s" % [parts])
	var cartes: Control = carte.get_node("Hud/Racine/BarreAmeliorations")
	_verifier(carte.get_node("SuiviQuetes").panneau.position.y >= cartes.position.y + (cartes.size.y if cartes.cases(0).size() + cartes.cases(1).size() > 0 else 0.0), "le suivi de quête reste sous les cartes")

	await _controler_le_depart(carte)
	await _controler_les_tenues(carte)
	await _controler_le_canon(carte)
	_controler_les_coffres()
	_controler_la_chance()
	_controler_les_potions()
	await _controler_les_cartes(carte)
	await _controler_le_bouclier(carte)
	await _controler_les_raretes()
	await _controler_les_coiffes(carte)
	await _controler_les_infobulles(carte)
	await _controler_les_accessoires(carte)
	await _controler_l_anti_clic(carte)
	await _controler_maelle(carte)
	_controler_gaspard()
	await _controler_la_sauvegarde()
	await _controler_une_ancienne_partie()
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
	var allumes := ["butin_a_niveau", "equipement_16", "deplacer_sorts", "regle_degats", "vie_en_secondes", "une_seule_fenetre",
		"lieu_feux", "lieu_tumulus", "horloge_du_monde", "etals_pilles", "murs_arretent_les_coups", "dragonnets", "lit_et_coffre", "meubles_maison",
		"traverser_personnages", "attaque_1_zone", "pique", "nage", "textes_clic_droit", "boss_final", "roi_dechu",
		"bois", "vieux_poulpe", "pierre", "outils_qualite", "gestes_realistes", "construction", "trois_marchands", "tout_vendre", "boutique_a_onglets", "boutons_cadres",
		"esquive_parfaite", "mise_a_mort",
		"degats_de_chute", "hors_carte", "controles", "mise_a_terre", "heros_rodeur", "heros_realiste", "planeur", "arbre_talents",
		"essai_garm", "histoire", "epave", "pont_des_sabres", "lieu_village_abandonne", "metiers",
		"marche_vers_le_nord", "paysage", "navire_fantome", "mana_a_niveau", "muraille", "pays_du_nord", "lieu_tombe_du_geant", "lieu_champs_des_morts",
		"gare", "nourriture", "barres_en_haut", "orage_des_iles", "sons_provisoires", "sacs_a_vendre", "clic_ce_qui_est_vise",
		"lieu_orages",
		"meteorites", "lieu_sorcier", "lieu_eglise_noire", "portails_de_pierre", "chemins_ennemis", "chemins_des_iles", "elephants_guerre", "gobelin_voleur", "numeros_d_objets", "tours_du_dome", "tours_du_nord", "camera_dos_au_mur",
		"actions_essai", "orage_electrique", "a_d_tournent", "chat_lisible", "retour_sur", "maquette", "potions_en_plus", "deux_qualites", "objets_a_lancer", "deplacements_fins",
		"petites_fenetres", "equipement_de_reference", "recompenses_des_vagues", "caracteristiques", "maitre_d_armes", "murs_cassables", "necromancien", "chateau_cassable", "etoiles_rondes", "reflets_du_ciel", "ombres_legeres", "ombres_au_loin", "maison_realiste", "canon_realiste", "maison_attaquee", "loup_compagnon", "ton_fantome", "corps_au_sol", "lit_de_repos", "oeuf_dragon"].filter(
		func(s: String) -> bool: return Catalogue.systeme_actif(s))
	_verifier(allumes.is_empty() and Catalogue.systeme_actif("tout_perdu_a_la_mort")
		and Catalogue.systeme_actif("coffre_perdu_a_la_mort"), "ce qu'elle garde éteint : butin à niveau, seize emplacements, règle des dégâts, foule qu'on traverse, attaque 1 en zone, piqué... %s" % [allumes])
	_verifier(["ciel_spatial", "lumiere_spatiale", "matieres_sobres", "dome_magique"].all(
		func(s: String) -> bool: return Catalogue.systeme_actif(s)), "l'ambiance spatiale et le dôme de la carte d'essai")
	var butin := Catalogue.reglages_butin()
	_verifier(is_equal_approx(butin["reduction_par_point_armure"], 0.02) and butin["attente_potion_s"] == 0.0
		and butin["categories"].map(func(c: Dictionary) -> String: return "%s %d" % [c["categorie"], c["poids"]])
			== ["armure 65", "potion 7", "pieces 33"], "armure, potions et sortes de butin")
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
	_verifier(Catalogue.obtenir_pnj("pnj_villageoise")["rejoint"].is_empty(), "Luthien reste à sa place")
	_verifier(["vie_par_vague", "degats_par_vague"].all(func(nom: String) -> bool: return Vagues.renfort(nom, 30) == 1.0),
		"les vagues ne deviennent pas plus fortes : c'est le niveau du héros qui compte")
	var gaspard := Catalogue.reglages_marchand()
	_verifier(gaspard["taille_stock"] == 8 and gaspard["raretes_par_reputation"].is_empty() and gaspard["legendaires"].is_empty()
		and Catalogue.reglages_coffres()["liste_legendaire"] == "legendaires" and not Catalogue.reglages_coffres()["jamais_deux_sans_equipement"],
		"Gaspard sans légendaire, et rien d'obligé dans les coffres")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var armes := {}
	for i in 300:
		var trouve := Butin.du_boss(Catalogue.obtenir_pnj("dragon_boss")["boss"]["butin"], rng)
		if Catalogue.obtenir_objet(trouve["id"])["emplacement"] == "arme":
			armes[trouve["id"]] = true
	_verifier(armes.size() == 5 and armes.has_all(["epee", "hache", "arc", "arbalete", "baton"]), "sur le corps de Cethiel : une arme de chaque classe, jamais une dague %s" % [armes.keys()])
	_verifier(Catalogue.reglage("iles_fermees_tuent") == 0.0, "la foudre des îles fermées ne tue pas")
	_verifier(["foudre", "tir_puissant", "coup_puissant"].all(func(id: String) -> bool:
		var fiche := Catalogue.obtenir_capacite(id)
		return fiche.get("recul", 0.0) == 0.0 and fiche.get("etourdit_s", 0.0) == 0.0 and not fiche.get("interrompt", false)),
		"foudre et tirs ne repoussent ni n'étourdissent")
	_verifier(["cape_elfe", "robe_magicien"].all(func(id: String) -> bool:
		var tenue := Catalogue.obtenir_objet(id)
		return tenue["armure"] == 0 and tenue["valeur"] == 2400 and tenue["systeme"] == Styles.SYSTEME),
		"la cape et la robe sont celles des styles, pas celles de l'arbre de talents")
	_verifier(not ["elephant_chemin_commun", "elephant_demolit"].any(func(x: String) -> bool: return Catalogue.systeme_actif(x)),
		"ses éléphants gardent leur route et ne couchent pas les arbres")


func _barre() -> Array:
	return _joueur.personnage.sorts.obtenir_barre()


# Ce qu'écrit la carte d'essai, lu dans son fichier : jalcim règle ces chiffres.
func _degats_de_l_essai(id: String) -> int:
	var fiches: Array = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/essai/capacites.json"))
	return int(fiches.filter(func(c: Dictionary) -> bool: return c["id"] == id)[0]["degats"])


func _degats_et_recharge(ids: Array) -> Dictionary:
	var lus := {}
	for id in ids:
		lus[id] = [Catalogue.obtenir_capacite(id)["degats"], Catalogue.obtenir_capacite(id)["delai_recharge"]]
	return lus


# À ce niveau, sans que l'écran des cartes s'ouvre et mette le jeu en pause.
func _au_niveau(niveau: int) -> void:
	_joueur.ameliorations.charger_dictionnaire({"paliers_choisis": niveau / 5})
	_joueur.personnage.definir_niveau(niveau)
	await _images(2)


# [param cle] portée, "" : rien à cet emplacement.
func _mettre(emplacement: String, cle: String) -> void:
	if cle == "":
		_joueur.desequiper(emplacement)
		await _images(2)
	else:
		await _porter(emplacement, cle)


func _controler_le_depart(carte: Node) -> void:
	print("\n-- Le départ --")
	var equipement: Equipement = _joueur.personnage.equipement
	# La hache de bûcheron est un outil de la carte d'essai, pas une arme.
	var sac: Array = _joueur.inventaire.vers_dictionnaire().keys().filter(
		func(c: String) -> bool: return Catalogue.obtenir_objet(c)["emplacement"] != "" and c != "longue_vue")
	_verifier(equipement.vers_dictionnaire() == {"arme": "dague_rouillee"} and sac.is_empty()
		and _joueur.inventaire.compter("longue_vue") == 1,
		"une dague rouillée, la longue-vue, rien d'autre")
	_verifier(_barre() == ["coup_simple", "coup_brutal", "", "", "", ""], "sans tenue, les deux sorts de la dague %s" % [_barre()])
	_verifier(Styles.force("dague_rouillee") < Styles.force("dague") and Styles.force("dague") < Styles.force("epee")
		and Styles.force("epee") < Styles.force("hache"), "dague rouillée < dague < épée < hache")
	_verifier(Styles.rythme("dague") < Styles.rythme("epee") and Styles.rythme("epee") < Styles.rythme("hache"),
		"la dague est rapide, la hache lente")
	_verifier(Styles.force("epee:legendaire") >= 2.9 * Styles.force("epee"), "une arme légendaire frappe trois fois plus fort")
	var jauge := carte.get_node("Hud/Racine/JaugeUltime")
	_verifier(jauge.visible and jauge._points.visible and not jauge._barre.visible, "les points des quatre coups, pas encore la jauge du coup ultime")
	var quete: Dictionary = Catalogue.lister_quetes()[0]
	_verifier(Catalogue.obtenir_quete("quete_squelettes").is_empty() and Catalogue.obtenir_quete("quete_vagues")["repetable"],
		"les vagues remplacent les dix squelettes")
	_verifier(is_equal_approx(Catalogue.obtenir_capacite("tir_puissant")["delai_recharge"], 1.0), "l'arc tire chaque seconde, comme à l'essai du 27/12")
	_verifier(quete["id"] == "quete_vagues" and Catalogue.obtenir_quete("quete_premiers_os").is_empty(), "Luthien propose tout de suite la vague 1, plus de trois squelettes")


func _controler_les_tenues(carte: Node) -> void:
	print("\n-- Les trois styles --")
	var player: Node = carte.get_node("Player")
	var combat: Node = player.get_node("CombatJoueur")
	var vitesse: float = player.vitesse
	var mana: int = _joueur.personnage.obtenir_mana_max()
	await _porter("torse", "cuirasse")
	await _porter("arme", "epee")
	_verifier(_barre() == ["coup_simple", "coup_brutal", "charge", "lancer_hache", "parade", ""], "au niveau 1, déjà cinq sorts ; le détail est dans test_sorts.gd %s" % [_barre()])
	_verifier(is_equal_approx(combat.reduction_armure(), 0.27), "la cuirasse blanche arrête 27 % des coups")
	_verifier(player.vitesse == vitesse, "le chevalier n'est pas ralenti")
	await _porter("arme", "hache")
	_joueur.ameliorations.charger_dictionnaire({"acquises": {"armure": 1}})
	var totaux: Dictionary = load("res://scripts/fournisseur_donnees_personnage_joueur.gd").new(_joueur).obtenir_totaux()
	_verifier(is_equal_approx(60.0 * totaux["facteur_degats"], combat.pouvoirs.degats(60, Catalogue.obtenir_capacite("coup_simple")))
		and is_equal_approx(totaux["reduction"], 1.0 - 0.73 * 0.92) and not totaux.has("bonus_degats"),
		"le profil annonce les vrais dégâts et la vraie protection %s" % [totaux])
	_joueur.ameliorations.reinitialiser()

	await _porter("torse", "cape_elfe")
	await _porter("arme", "arc")
	_verifier(Styles.style_de(_joueur.personnage.equipement) == "elfe" and _joueur.inventaire.possede("cuirasse"),
		"la cape prend la place de la cuirasse")
	_verifier(combat.reduction_armure() == 0.0, "l'elfe renonce à l'armure du torse")
	_verifier(is_equal_approx(player.vitesse, vitesse * 1.15), "l'elfe court 15 % plus vite")
	_verifier(Styles.valeur(_joueur, "nombre_sauts", 1.0) == 2.0, "double saut")
	_verifier(Styles.valeur(_joueur, "cadence_arc", 1.0) == 1.0, "la flèche dorée remplace les 15 % de flèches en plus")
	_verifier(_barre()[0] == "tir_puissant", "l'arc donne le tir puissant")
	var sans_couronne := Styles.degats(_joueur, 100, Catalogue.obtenir_capacite("tir_puissant"))
	await _porter("casque", "couronne_elfe")
	_verifier(is_equal_approx(Styles.degats(_joueur, 100, Catalogue.obtenir_capacite("tir_puissant")), sans_couronne * 1.05), "couronne : +5 % à l'arc")

	await _porter("torse", "robe_magicien")
	_verifier("boule_de_feu" not in _barre() and "baiser_dragon" not in _barre(), "robe sans bâton : aucun sort")
	await _porter("arme", "baton")
	_verifier(_barre()[0] == "boule_de_feu", "le bâton donne la boule de feu")
	_verifier(_joueur.personnage.obtenir_mana_max() == roundi(mana * 1.15), "+15 % de mana")
	var sans_chapeau := Styles.degats(_joueur, 100, Catalogue.obtenir_capacite("baiser_dragon"))
	await _porter("casque", "chapeau_magicien")
	_verifier(is_equal_approx(Styles.degats(_joueur, 100, Catalogue.obtenir_capacite("baiser_dragon")), sans_chapeau * 1.05), "chapeau : +5 % de magie")
	_joueur.personnage.definir_niveau(4)
	await _images(2)
	_verifier(_barre() == ["boule_de_feu", "baiser_dragon", "teleportation", "rocher_de_feu", "bouclier_magique", ""], "au niveau 4, tout sauf le coup ultime %s" % [_barre()])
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
# Le Géant éloigne la caméra, le canon aussi : chacun ne rend que ce qu'il a pris.
func _controler_le_canon(carte: Node) -> void:
	print("\n-- Le Géant dans le canon --")
	var canon := carte.get_node("Essais/Canon")
	var heros: CharacterBody3D = carte.get_node("Player")
	var ultimes: Node = heros.get_node("CombatJoueur/Pouvoirs").ultimes
	var bras: SpringArm3D = heros.camera_rig.spring_arm
	var place := heros.global_position
	var recul := bras.spring_length
	canon._joueur = heros
	heros.global_position = canon._place_libre()
	heros.velocity = Vector3.ZERO
	await _images(10)
	ultimes.commencer(Catalogue.obtenir_capacite("geant"))
	await _secondes(CROISSANCE)
	canon.entrer()
	_verifier(canon.occupe and ultimes.en_cours() == "geant" and bras.spring_length > recul, "le Géant entre dans le canon")
	ultimes.arreter()
	await _secondes(CROISSANCE)
	canon.sortir()
	_verifier(is_equal_approx(bras.spring_length, recul), "fini dedans, la caméra revient à sa place (%.1f m, avant %.1f)" % [bras.spring_length, recul])
	# Sorti pendant qu'il rapetisse encore : elle finit son chemin dehors.
	ultimes.commencer(Catalogue.obtenir_capacite("geant"))
	await _secondes(CROISSANCE)
	canon.entrer()
	ultimes.arreter()
	await _images(2)
	canon.sortir()
	var en_route := bras.spring_length
	await _secondes(CROISSANCE)
	_verifier(en_route > recul and is_equal_approx(bras.spring_length, recul),
		"sorti en plein mouvement, elle revient aussi (%.1f m, puis %.1f, avant %.1f)" % [en_route, bras.spring_length, recul])
	heros.global_position = place
	await _images(5)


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
	_verifier(armes.has_all(["epee", "hache", "dague", "arc", "arbalete", "baton"]) and armes.size() == Butin.lignes("legendaires").size(),
		"les six armes en font partie, et tout ce que dit la liste %s" % [armes.keys()])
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
	_verifier(tombees > 20 and tombees < 120, "avant le niveau 4, c'est rare (%d sur 2000)" % tombees)
	_joueur.personnage.definir_niveau(4)
	var ids := {}
	var complet := true
	for i in 60:
		var butin := Tenues.d_un_ennemi(_joueur, rng, 100)
		complet = complet and not butin.is_empty() and butin["avec"].size() == 1
		ids[butin.get("id", "")] = true
	_verifier(complet and ids.size() == 3, "au niveau 4, la première est sûre, au hasard parmi trois, avec son arme %s" % [ids.keys()])
	_joueur.personnage.definir_niveau(3)
	var reste: int = _joueur.personnage.obtenir_experience_requise()
	_verifier(not Tenues.d_un_ennemi(_joueur, rng, reste).is_empty(), "le squelette qui fait passer du 3 au 4 la lâche déjà")
	_joueur.tenue_trouvee = true
	_joueur.personnage.definir_niveau(7)
	var entre := Tenues.chance(_joueur)
	_joueur.personnage.definir_niveau(10)
	_verifier(entre < 0.02 and Tenues.chance(_joueur) > 4.0 * entre, "presque rien entre 4 et 10, normal ensuite")
	_joueur.personnage.definir_niveau(1)
	_joueur.tenue_trouvee = false


# Répond à l'écran de choix, comme le joueur, une fois l'attente passée.
func _prendre(ecran: Node, numero: int) -> void:
	ecran._ouvert_depuis = ecran.ATTENTE_S
	ecran.choisir(numero)
	await _images(3)


func _controler_les_cartes(carte: Node) -> void:
	print("\n-- Une carte à chaque niveau --")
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
	ecran.ouvrir_un_choix()
	_verifier(not ecran.est_ouvert(), "rien au niveau 1")
	personnage.gagner_niveaux(1)
	await _images(3)
	_verifier(not ecran.est_ouvert() and not paused, "au niveau 2, le jeu continue : la carte attend la touche R")
	ecran.ouvrir_un_choix()
	_verifier(ecran.est_ouvert() and paused and ecran.cartes_affichees().size() == 3, "trois cartes, jeu en pause")
	var dues := ameliorations.choix_dus()
	await _prendre(ecran, 0)
	_verifier(dues == 1 and ameliorations.choix_dus() == 0 and not ecran.est_ouvert() and not paused, "une carte prise, le jeu reprend")

	personnage.definir_niveau(5)
	ameliorations.charger_dictionnaire({"acquises": {"vie": 2, "degats_magie": 1}, "paliers_choisis": 1})
	await _images(2)
	var pv: int = Catalogue.obtenir_classe("mj")["points_de_vie"] + 4 * int(Catalogue.obtenir_classe("mj")["gain_pv_par_niveau"])
	_verifier(personnage.obtenir_pv_max() == pv + 300, "deux cartes de vie : +300 (%d)" % personnage.obtenir_pv_max())
	await _porter("torse", "cuirasse")
	await _porter("arme", "epee")
	_verifier(Styles.valeur(_joueur, "degats_magie", 1.0) == 1.0, "l'épée en main, les cartes de magie dorment")
	_verifier(personnage.obtenir_pv_max() == pv + 300 and ameliorations.nombre("degats_magie") == 1, "les cartes pour tous restent, rien n'est perdu")
	await _porter("arme", "baton")
	_verifier(is_equal_approx(Styles.valeur(_joueur, "degats_magie", 1.0), 1.16), "le bâton repris, elles se réveillent")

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


func _controler_le_bouclier(carte: Node) -> void:
	print("\n-- Le lever de bouclier : le chevalier seulement, dès le niveau 1 --")
	var combat: Node = carte.get_node("Player/CombatJoueur")
	var blocage := Catalogue.obtenir_capacite("blocage")
	_verifier(blocage["duree_blocage"] == 4.0 and blocage["delai_recharge"] == 36.0, "4 s levé, 40 s entre deux levées")
	await _porter("arme", "epee")
	await _porter("bouclier", "ecu")
	var cases := {}
	for cas in [["cuirasse", 1], ["cuirasse", 8], ["cape_elfe", 8], ["robe_magicien", 8], ["", 8]]:
		await _au_niveau(cas[1])
		await _mettre("torse", cas[0])
		cases["%s %d" % cas] = _barre().find("blocage")
	_verifier(cases == {"cuirasse 1": 4, "cuirasse 8": 4, "cape_elfe 8": -1, "robe_magicien 8": -1, " 8": -1}, "touche 5, avec la cuirasse seulement %s" % [cases])
	await _porter("torse", "cuirasse")
	_verifier(combat.lancer_case(4) and combat.bouclier_leve(), "il le lève")
	await _porter("torse", "cape_elfe")
	_verifier(not combat.bouclier_leve() and combat.recharge_restante("blocage") > 30.0,
		"la cuirasse ôtée, il se baisse et la recharge court (%.0f s)" % combat.recharge_restante("blocage"))
	await _porter("torse", "cuirasse")
	_verifier(not combat.lancer_case(4), "la remettre ne le rend pas prêt")
	combat._recharges.clear()
	_verifier(combat.lancer_case(4), "prêt de nouveau")
	await _mettre("bouclier", "")
	_verifier(not combat.bouclier_leve(), "le bouclier ôté en pleine garde : elle finit")
	combat._recharges.clear()
	# Une arme à deux mains l'envoie dans le dos : il passe devant le temps de la garde.
	await _porter("arme", "arbalete")
	await _porter("bouclier", "ecu")
	var squelette: Skeleton3D = carte.get_node("Player/Knight").find_children("*", "Skeleton3D", true, false)[0]
	var au_dos := squelette.get_node("Equipement_bouclier") as BoneAttachment3D
	combat.lancer_case(4)
	var garde := squelette.get_node_or_null("BouclierDeGarde") as BoneAttachment3D
	var devant: String = "" if garde == null else garde.bone_name + " " + garde.get_child(0).scene_file_path.get_file()
	_verifier(au_dos.bone_name == "chest" and not au_dos.visible and devant == "handslot.l shield_badge.gltf", "à l'arbalète, l'écu quitte le dos pour la main (%s)" % devant)
	combat._baisser_le_bouclier()
	await _images(1)
	_verifier(au_dos.visible and not squelette.has_node("BouclierDeGarde"), "la garde finie, il retourne dans le dos")
	combat._recharges.clear()
	await _tout_ranger()


# Comme en arrivant : niveau 1, sans carte, en robe avec un bâton.
func _tout_ranger() -> void:
	_joueur.personnage.definir_niveau(1)
	_joueur.ameliorations.reinitialiser()
	for emplacement in ["bouclier", "casque"]:
		_joueur.desequiper(emplacement)
	await _porter("torse", "robe_magicien")
	await _porter("arme", "baton")


# Un squelette sur quinze (7 / 105) ; les coffres ont leur propre contrôle.
func _controler_les_potions() -> void:
	print("\n-- Les potions --")
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var potions := 0
	for i in 30000:
		var trouve := Butin.butin_de(Catalogue.obtenir_pnj("squelette_arbaletrier"), rng)
		potions += 1 if trouve["id"] in ["potion_vie", "potion_mana"] else 0
	_verifier(potions > 1860 and potions < 2160, "une potion pour 15 squelettes (%.1f %%)" % (potions / 300.0))


func _controler_les_raretes() -> void:
	print("\n-- La couleur de la couronne et du chapeau --")
	for cas in [["cape_elfe", "arc", "couronne_elfe", "tir_puissant"], ["robe_magicien", "baton", "chapeau_magicien", "baiser_dragon"]]:
		await _porter("torse", cas[0])
		await _porter("arme", cas[1])
		await _mettre("casque", "")
		var capacite := Catalogue.obtenir_capacite(cas[3])
		var nu := Styles.degats(_joueur, 1000, capacite)
		var facteurs: Array = []
		for rarete in Catalogue.lister_raretes():
			await _porter("casque", Butin.cle(cas[2], rarete["id"]))
			facteurs.append("%.4f" % (Styles.degats(_joueur, 1000, capacite) / nu))
		_verifier(facteurs == ["1.0500", "1.0600", "1.0800", "1.1100", "1.1500"], "%s, de commun à légendaire : %s" % [cas[2], facteurs])
		_verifier(Styles.description(Catalogue.obtenir_objet(cas[2] + ":rare")).contains("8 % ")
			and Styles.description(Catalogue.obtenir_objet(cas[2])).contains("5 % "), "« %s »" % Styles.description(Catalogue.obtenir_objet(cas[2] + ":rare")))
	var tenues := ["cape_elfe", "cape_elfe:legendaire", "robe_magicien", "robe_magicien:legendaire"].map(func(cle: String) -> Dictionary: return Styles.bonus_de(cle))
	_verifier(tenues == [{"nombre_sauts": [1.0, 1.0], "vitesse": [1.15, 0]}, {"nombre_sauts": [1.0, 1.0], "vitesse": [1.25, 0]},
		{"mana_max": [1.15, 0], "incantation": [0.85, 0]}, {"mana_max": [1.25, 0], "incantation": [0.75, 0]}], "la couleur de la cape et de la robe compte, sauf pour le double saut %s" % [tenues])
	_verifier(Styles.nombre(4.0) == "4" and Styles.nombre(2.5) == "2,5" and Styles.nombre(2.175) == "2,2", "les nombres s'écrivent 4 et 2,5")
	await _tout_ranger()


func _controler_les_coiffes(carte: Node) -> void:
	print("\n-- Le casque et le chapeau se voient avec toutes les tenues --")
	var squelette: Skeleton3D = carte.get_node("Player/Knight").find_children("*", "Skeleton3D", true, false)[0]
	var morceaux := {"casque": ["Knight_Helmet", "Knight_HelmetVisor"], "chapeau_magicien": ["Mage_Hat"], "couronne_elfe": ["Couronne"], "": []}
	for tenue in ["", "cuirasse", "cape_elfe", "robe_magicien"]:
		await _mettre("torse", tenue)
		var fautes := []
		for coiffe in ["casque", "casque:rare", "chapeau_magicien", "couronne_elfe", ""]:
			await _mettre("casque", coiffe)
			var vus := ["Knight_Helmet", "Knight_HelmetVisor", "Mage_Hat", "Couronne"].filter(
				func(nom: String) -> bool: return squelette.get_node(nom).visible)
			if vus != morceaux[Styles.sans_rarete(coiffe)]:
				fautes.append("%s : %s" % [coiffe, vus])
			if squelette.get_node("Oreilles").visible != (tenue == "cape_elfe" and not coiffe.begins_with("casque")):
				fautes.append("%s : oreilles" % coiffe)
		_verifier(fautes.is_empty(), "%s : chaque coiffe, et elle seule %s" % [tenue if tenue != "" else "sans tenue", fautes])
	await _tout_ranger()


# Le texte de la vraie case, tel que la souris l'ouvre.
func _infobulle(carte: Node, id: String) -> String:
	return carte.get_node("Hud").emplacements_sorts[_barre().find(id)]._get_tooltip(Vector2.ZERO)


func _controler_les_infobulles(carte: Node) -> void:
	print("\n-- Ce que dit chaque sort au survol --")
	var pouvoirs: Node = carte.get_node("Player/CombatJoueur").pouvoirs
	var sorts := ["coup_simple", "coup_brutal", "charge", "lancer_hache", "boule_de_feu", "baiser_dragon", "teleportation", "bouclier_magique",
		"blocage", "tir_rapide", "tir_puissant", "geant", "pluie_fleches", "pluie_meteores", "fleche_explosive", "bond", "pique", "esquive", "rocher_de_feu"]
	await _au_niveau(10)
	await _porter("bouclier", "ecu")
	var lus := {}
	var ecarts := []
	for cas in [["", "arbalete"], ["cuirasse", "hache"], ["cape_elfe", "arc"], ["robe_magicien", "baton"]]:
		await _mettre("torse", cas[0])
		await _porter("arme", cas[1])
		for id in _barre():
			if id != "" and not lus.has(id):
				lus[id] = _infobulle(carte, id).split("\n")
		for id in sorts:
			var capacite := Catalogue.obtenir_capacite(id)
			if not is_equal_approx(Styles.recharge(_joueur, capacite), pouvoirs.adapter(capacite)["delai_recharge"]):
				ecarts.append("%s, %s" % [id, cas])
	_verifier(ecarts.is_empty(), "la recharge écrite est la vraie, pour tous les sorts et les 4 tenues %s" % [ecarts])
	var muets := sorts.filter(func(id: String) -> bool:
		return not lus.has(id) or lus[id][0] != Catalogue.obtenir_capacite(id)["nom"] or not lus[id][1].ends_with(".") or "{" in "".join(lus[id]))
	_verifier(muets.is_empty(), "un nom, puis une phrase pour chacun ; muets : %s" % [muets])
	var tir: PackedStringArray = lus["tir_puissant"]
	_verifier(tir[1] == "Garde la touche enfoncée pour tirer sans arrêt. Une flèche qui traverse 4 ennemis." and tir[2].begins_with("Dégâts : ")
		and tir[3] == "Coût : 4 mana" and tir[4] == "Recharge : 1 s", "tir puissant : %s" % [tir])
	_verifier("Coût : gratuit" in lus["tir_rapide"] and lus["tir_rapide"][1] != tir[1], "tir rapide : %s" % [lus["tir_rapide"]])
	_verifier("Recharge : 40 s" in lus["blocage"] and "4 s" in lus["blocage"][1], "bouclier : %s" % [lus["blocage"]])
	_verifier("14 m" in lus["charge"][1] and "15 m" in lus["teleportation"][1] and "4 m" in lus["fleche_explosive"][1] and "10 m" in lus["bond"][1], "les distances sont dites")
	_verifier(" à " in lus["pique"][2] and lus["pique"][2].begins_with("Dégâts : "), "le piqué dit ses dégâts de bas et de haut : %s" % [lus["pique"]])
	var opacites: Array = [carte.get_node("Hud/Racine"), carte.get_node("Boutique").panneau, carte.get_node("Essais/CoffrePersonnel").fenetre.panneau].map(
		func(c: Control) -> float: return c.get_theme_stylebox("panel", "TooltipPanel").bg_color.a)
	_verifier(opacites.min() >= 0.9, "les info-bulles ont un fond presque opaque : touches, sac, boutique et coffre %s" % [opacites])
	var bulle: Control = carte.get_node("Hud").emplacements_sorts[0]._make_custom_tooltip("Boule de feu\nExplose.\nRecharge : 2 s")
	var morceaux: Array = [] if bulle == null else bulle.get_children()
	_verifier(morceaux.size() == 2 and morceaux[0].text == "Boule de feu" and morceaux[1].text == "Explose.\nRecharge : 2 s"
		and morceaux[0].get_theme_font_size("font_size") > morceaux[1].get_theme_font_size("font_size"), "le nom du sort en grand, le reste dessous")
	if bulle != null:
		bulle.free()
	for id in ["geant", "pluie_fleches", "pluie_meteores"]:
		var texte := "\n".join(lus[id])
		var pret: String = lus[id][-1]
		_verifier(pret == "Prêt quand la jauge est pleine"
			and not "Coût" in texte and not "Recharge" in texte, "%s : %s" % [id, pret])

	var fournisseur: RefCounted = load("res://scripts/fournisseur_donnees_personnage_joueur.gd").new(_joueur)
	var cuirasse: String = "\n".join(fournisseur._effets(Catalogue.obtenir_objet("cuirasse")))
	_verifier("Arrête 27 % des coups" in cuirasse and "plus de la moitié de ta vie" in cuirasse and "sauf le mur de feu" in cuirasse and "+50 %" in cuirasse, "cuirasse : %s" % cuirasse)
	for id in ["ecu", "bouclier_rond:rare"]:
		_verifier("Chevalier, niveau 1 : la touche 5 protège 4 s au lieu de 2 s" in "\n".join(fournisseur._effets(Catalogue.obtenir_objet(id))), "%s : %s" % [id, fournisseur._effets(Catalogue.obtenir_objet(id))])
	await _tout_ranger()


# Le livre du magicien et l'anneau elfique, à la place du bouclier.
func _controler_les_accessoires(carte: Node) -> void:
	print("\n-- Le livre du magicien et l'anneau elfique --")
	var personnage: Personnage = _joueur.personnage
	var pouvoirs: Node = carte.get_node("Player/CombatJoueur").pouvoirs
	var fournisseur: RefCounted = load("res://scripts/fournisseur_donnees_personnage_joueur.gd").new(_joueur)
	await _au_niveau(8)
	var gagnee := [0]
	personnage.experience_gagnee.connect(func(montant: int) -> void: gagnee[0] += montant)
	var fautes := []
	for cas in [["", "epee", 115, 0.85], ["cuirasse", "epee", 115, 0.85], ["cape_elfe", "arc", 115, 0.8], ["robe_magicien", "baton", 120, 0.85]]:
		await _mettre("torse", cas[0])
		await _porter("arme", cas[1])
		await _porter("bouclier", "livre_magicien")
		gagnee[0] = 0
		personnage.ajouter_experience(100)
		var gros: int = gagnee[0]
		for i in 20:
			personnage.ajouter_experience(5)
		var livre: String = "\n".join(fournisseur._effets(Catalogue.obtenir_objet("livre_magicien")))
		if gros != cas[2] or absi(gagnee[0] - 2 * cas[2]) > 1 or not livre.begins_with("+%d %% d'expérience" % (cas[2] - 100)):
			fautes.append("%s, livre : %d puis %d, « %s »" % [cas[0], gros, gagnee[0], livre])
		var avec_livre: Array = _barre()
		await _porter("bouclier", "anneau_elfique")
		var anneau: String = "\n".join(fournisseur._effets(Catalogue.obtenir_objet("anneau_elfique")))
		gagnee[0] = 0
		personnage.ajouter_experience(100)
		pouvoirs._vider_la_jauge()
		pouvoirs._remplir(0.4)
		var jauge: float = pouvoirs.jauge
		if gagnee[0] != 100 or not is_equal_approx(jauge, 0.4 / cas[3]) or not "en %d %%" % roundi(100 - 100 * cas[3]) in anneau:
			fautes.append("%s, anneau : %d, jauge %.3f, « %s »" % [cas[0], gagnee[0], jauge, anneau])
		if "blocage" in avec_livre or "blocage" in _barre():
			fautes.append("%s : la touche 5 ne lève pas un livre ni un anneau" % cas[0])
		if not _joueur.inventaire.possede("livre_magicien") or personnage.equipement.obtenir("bouclier") != "anneau_elfique":
			fautes.append("%s : l'anneau prend la place du livre" % cas[0])
		_joueur.desequiper("bouclier")
		personnage.definir_niveau(8)
	_verifier(fautes.is_empty(), "le bon taux pour chaque tenue, sans tenue, et sur les petits gains %s" % [fautes])

	await _porter("torse", "robe_magicien")
	await _porter("bouclier", "livre_magicien")
	await _porter("torse", "cuirasse")
	_verifier(personnage.experience_rapportee(100) == 115, "la robe ôtée, le livre redescend à 15 %")
	await _porter("torse", "robe_magicien")
	_verifier(personnage.experience_rapportee(100) == 120, "remise, il remonte à 20 %")
	var taux := {}
	for cas in [["livre_magicien", "cuirasse"], ["livre_magicien", "robe_magicien"], ["anneau_elfique", "cuirasse"], ["anneau_elfique", "cape_elfe"]]:
		await _porter("torse", cas[1])
		var lus := []
		for rarete in Catalogue.lister_raretes():
			var cle := Butin.cle(cas[0], rarete["id"])
			await _porter("bouclier", cle)
			pouvoirs._vider_la_jauge()
			pouvoirs._remplir(0.1)
			var donne := roundi(personnage.experience_rapportee(1000) / 10.0 - 100.0) if cas[0] == "livre_magicien" else roundi(100.0 - 10.0 / pouvoirs.jauge)
			lus.append(donne if "%d %% d" % donne in fournisseur._effets(Catalogue.obtenir_objet(cle))[0] else -1)
		taux["%s, %s" % cas] = lus
	_verifier(taux.values() == [[15, 17, 19, 22, 25], [20, 22, 24, 27, 30], [15, 17, 19, 22, 25], [20, 22, 24, 27, 30]],
		"du blanc à l'orange, et l'info-bulle dit pareil %s" % [taux])
	await _porter("torse", "robe_magicien")
	await _porter("bouclier", "livre_magicien")
	var progression: Node = carte.get_node("Player/Progression")
	for cas in [["squelette_guerrier", 60], ["gardien_ogre", 72]]:
		gagnee[0] = 0
		var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
		ennemi.id_pnj = cas[0]
		ennemi.position = Vector3(-110.0, 0.5, 60.0)
		carte.add_child(ennemi)
		await _images(2)
		progression._observer(ennemi)
		ennemi.personnage.modifier_pv(-999999)
		await _images(1)
		_verifier(gagnee[0] == cas[1], "%s abattu avec le livre et la robe : %d" % [cas[0], gagnee[0]])
		ennemi.queue_free()
	gagnee[0] = 0
	var quetes := GestionnaireQuetes.new()
	quetes.accepter("quete_vagues")
	quetes.avancer("quete_vagues")
	quetes.rendre("quete_vagues", personnage)
	_verifier(gagnee[0] == 60, "une quête aussi (%d)" % gagnee[0])
	await _au_niveau(10)

	var squelette: Skeleton3D = carte.get_node("Player/Knight").find_children("*", "Skeleton3D", true, false)[0]
	var places := []
	for cas in [["livre_magicien", "baton"], ["livre_magicien", "arc"], ["anneau_elfique", "baton"]]:
		await _porter("arme", cas[1])
		await _porter("bouclier", cas[0])
		var attache := squelette.get_node_or_null("Equipement_bouclier") as BoneAttachment3D
		places.append("" if attache == null else attache.bone_name)
	_verifier(places == ["handslot.l", "chest", ""], "livre en main gauche, au dos avec un arc ; l'anneau ne se voit pas %s" % [places])
	var icones := {}
	for objet in Catalogue.filtrer_objets(func(o: Dictionary) -> bool: return Butin._existe({"objet": o["id"]})):
		if objet["icone"].get_file() in ["grimoire.svg", "anneau.svg"]:
			icones[objet["id"]] = ResourceLoader.exists(objet["icone"])
	_verifier(icones == {"livre_magicien": true, "anneau_elfique": true}, "chacun son image %s" % [icones])

	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var trouves := {}
	for i in 6000:
		for trouve in [Butin.butin_de(Catalogue.obtenir_pnj("squelette_guerrier"), rng), Butin.tirer(Catalogue.reglages_marchand()["stock"], rng)]:
			if trouve["id"] in ["livre_magicien", "anneau_elfique"]:
				trouves[trouve["rarete"]] = int(trouves.get(trouve["rarete"], 0)) + 1
	var tires: float = trouves.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	_verifier(Catalogue.lister_raretes().all(func(r: Dictionary) -> bool:
		return absf(100.0 * int(trouves.get(r["id"], 0)) / maxf(tires, 1.0) - r["chance"]) < 4.0 and (r["chance"] == 0 or trouves.has(r["id"]))),
		"on les trouve, avec les chances habituelles %s" % [trouves])
	var commandes: Node = carte.find_child("CommandesStyles", true, false)
	var portes := {}
	for style in ["guerrier", "elfe", "mage"]:
		commandes.style(PackedStringArray([style, "rare"]))
		await _images(2)
		portes[style] = personnage.equipement.obtenir("bouclier")
	_verifier(portes == {"guerrier": "ecu:rare", "elfe": "anneau_elfique:rare", "mage": "livre_magicien:rare"}, "/style les donne %s" % [portes])
	var tapees := {"epic": "epique", "épic": "epique", "Épique": "epique", "violet": "epique", "bleu": "rare", "vert": "peu_commun", "orange": "legendaire", "légendaire": "legendaire", "peu_commun": "peu_commun"}
	var mises := {}
	for mot: String in tapees:
		load("res://scripts/commandes_terminal.gd").executer("/style guerrier " + mot)
		mises[mot] = personnage.equipement.obtenir("bouclier").get_slice(":", 1)
	_verifier(mises == tapees, "/style comprend les couleurs et « epic » %s" % [mises])
	load("res://scripts/commandes_terminal.gd").executer("/style mage blanc")
	_verifier(personnage.equipement.obtenir("bouclier") == "livre_magicien", "/style mage blanc : tout en blanc (%s)" % personnage.equipement.obtenir("bouclier"))
	var refus: String = commandes.style(PackedStringArray(["mage", "rose"]))
	_verifier("violet" in refus and personnage.equipement.obtenir("bouclier") == "livre_magicien", "une couleur inconnue : « %s »" % refus)
	commandes.style(PackedStringArray(["mage", "rare"]))
	carte.get_node("Hud")._peupler_profil()
	await _images(2)
	var lignes: Array = carte.get_node("Hud").fenetre_equipement.cartes["bouclier"].find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	_verifier(lignes.slice(0, 2) == ["Main gauche", "Livre du magicien"], "le profil dit « Main gauche » %s" % [lignes])
	var jauge_vue := carte.get_node("Hud/Racine/JaugeUltime") as Control
	var hud: Node = carte.get_node("Hud")
	var vues := [jauge_vue.visible]
	for panneau: Control in [hud.panneau_profil, hud.panneau_sac, hud.panneau_journal, carte.get_node("Boutique").panneau, carte.get_node("Essais/CoffrePersonnel").fenetre.panneau]:
		panneau.visible = true
		await _images(1)
		vues.append(jauge_vue.visible)
		panneau.visible = false
	await _images(1)
	vues.append(jauge_vue.visible)
	_verifier(vues == [true, false, false, false, false, false, true], "la jauge du coup ultime se cache derrière un panneau ouvert %s" % [vues])
	await _tout_ranger()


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
	print("\n-- Luthien --")
	var ecran: Node = carte.get_node("EcranChoix")
	var quetes: GestionnaireQuetes = _joueur.quetes
	for numero in 3:
		var id := quetes.quete_du_donneur("pnj_villageoise")
		_verifier(id == "quete_vagues", "quête %d : %s" % [numero + 1, id])
		quetes.accepter(id)
		_verifier(quetes.quete_du_donneur("pnj_villageoise") == id, "acceptée, elle en parle encore : pas d'autre quête avant la fin")
		# La vague est vraiment lancée : la dire repoussée, puis la retirer.
		quetes.avancer(id)
		carte.get_node("Vagues").arreter()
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
				_verifier(_joueur.ameliorations.choix_dus() > 0 and ecran.titre().begins_with("Encore %d carte" % _joueur.ameliorations.choix_dus()), "celles des niveaux gagnés attendent : %s" % ecran.titre())
				ecran.refermer()
				await _images(2)
				_verifier(not ecran.est_ouvert() and not paused, "refermé, le jeu reprend")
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
	var fautes := []
	var nombres := {}
	var vus := {}
	var potions := 0
	for i in 400:
		marchand.cycle = -1
		marchand.renouveler_si_besoin(_joueur.quetes, rng)
		var pieces := _equipement_en_vente(marchand)
		nombres[pieces.size()] = true
		for cle: String in pieces:
			vus[cle] = true
			if Butin.objet_possede(cle)["rarete"] != "peu_commun" or marchand.stock[cle] != 1 \
					or Butin.monnaie(Marchand.prix_achat(cle)) != {"or": 1, "argent": 0, "cuivre": 0}:
				fautes.append(cle)
		potions += marchand.stock.get("potion_vie", 0) + marchand.stock.get("potion_mana", 0)
	_verifier(fautes.is_empty() and nombres.size() == 2 and nombres.has(2) and nombres.has(3) and vus.size() == 13,
		"2 ou 3 objets verts différents à 1 or, parmi %d, et rien d'autre à porter %s %s" % [vus.size(), nombres.keys(), fautes.slice(0, 5)])
	_verifier(absf(potions / 400.0 - 7.0) < 0.7 and Marchand.prix_achat("potion_vie") == 150 and Marchand.prix_achat("potion_mana") == 150,
		"autant de potions qu'avant, au même prix (%.1f par stock)" % (potions / 400.0))
	_verifier(not marchand.stock.has("hache_bucheron"), "pas de hache de bûcheron")
	var rachats := []
	for objet in Catalogue.lister_objets():
		for rarete in Catalogue.lister_raretes():
			var cle := Butin.cle(objet["id"], rarete["id"])
			if Marchand.prix_rachat(cle) != clampi(floori(Butin.prix(cle) * 0.4), 0, maxi(Butin.prix(cle) - 1, 0)):
				rachats.append(cle)
	_verifier(rachats.is_empty() and Marchand.prix_rachat("epee:peu_commun") == 200, "ce qu'il donne pour un objet vendu ne change pas %s" % [rachats])
	marchand.proposer_une_tenue(_joueur, rng)
	var tenue := func(c: String) -> bool: return Styles.style_de_la_tenue(c) != ""
	_verifier(not marchand.stock.keys().any(tenue), "aucune tenue avant le niveau 10")
	_joueur.personnage.definir_niveau(10)
	marchand.proposer_une_tenue(_joueur, rng)
	var tenues: Array = marchand.stock.keys().filter(tenue)
	_verifier(tenues.size() == 1 and Marchand.prix_achat(tenues[0]) >= 2000, "une tenue très chère au niveau 10 %s" % [tenues])
	_controler_les_reventes(marchand, rng)
	_joueur.personnage.definir_niveau(1)
	# La vie du dragon ne suit plus l'arme : bien s'équiper raccourcit le combat.
	var player := get_first_node_in_group("joueur")
	var avant := VieSelonNiveau.vie_pour(player, 120.0, "")
	_joueur.personnage.equipement.equiper_objet("arme", "epee:legendaire")
	_verifier(VieSelonNiveau.vie_pour(player, 120.0, "") == avant, "le dragon n'a pas plus de vie face à une meilleure arme (%d)" % avant)


# Acheter puis revendre coûte toujours, tenues comprises.
func _controler_les_reventes(marchand: Marchand, rng: RandomNumberGenerator) -> void:
	var gains := []
	var essayes := {}
	for i in 200:
		marchand.cycle = -1
		marchand.renouveler_si_besoin(_joueur.quetes, rng)
		marchand.proposer_une_tenue(_joueur, rng)
		for cle: String in marchand.stock.keys():
			var bourse := Inventaire.new()
			bourse.pieces = 100000
			essayes[cle] = true
			if marchand.acheter(cle, bourse) != "":
				gains.append(cle + " refusé")
				continue
			# Un outil unique ne se revend pas : rien à gagner.
			marchand.vendre(cle, bourse)
			if bourse.pieces >= 100000:
				gains.append(cle)
	_verifier(gains.is_empty() and essayes.keys().any(func(c: String) -> bool: return Styles.style_de_la_tenue(c) != ""),
		"acheter puis revendre ne rapporte jamais, %d articles essayés %s" % [essayes.size(), gains.slice(0, 5)])


func _equipement_en_vente(marchand: Marchand) -> Array:
	return marchand.stock.keys().filter(func(cle: String) -> bool:
		return str(Catalogue.obtenir_objet(cle).get("emplacement", "")) != "" and Styles.style_de_la_tenue(cle) == "")


func _controler_la_sauvegarde() -> void:
	print("\n-- Reprendre sa partie --")
	var personnage: Personnage = _joueur.personnage
	personnage.definir_niveau(6)
	_joueur.ameliorations.charger_dictionnaire({"acquises": {"vie": 1}, "paliers_choisis": 1})
	await _porter("torse", "cape_elfe")
	await _porter("bouclier", "livre_magicien:epique")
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
	_verifier(Styles.style_de(personnage.equipement) == "elfe" and _barre()[2] == "bond", "la tenue et la barre reviennent")
	_verifier(personnage.equipement.obtenir("bouclier") == "livre_magicien:epique" and personnage.experience_rapportee(100) == 122,
		"le livre aussi, compté une seule fois (+%d %%)" % (personnage.experience_rapportee(100) - 100))
	_effacer_les_fichiers()
	sauvegarde.chemin = chemin


func _controler_une_ancienne_partie() -> void:
	print("\n-- Reprendre une partie d'avant le 28/12 --")
	var avant: Dictionary = _joueur.vers_dictionnaire()
	var personnage: Personnage = _joueur.personnage
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var chemin: String = sauvegarde.chemin
	sauvegarde.chemin = CHEMIN
	FileAccess.open(CHEMIN, FileAccess.WRITE).store_string(ANCIENNE_PARTIE)
	for tour in 2:  # relue, puis écrite par le code d'aujourd'hui et relue encore
		_verifier(sauvegarde.charger(_joueur)["reussite"], "relue")
		await _images(3)
		_verifier([personnage.obtenir_niveau(), personnage.obtenir_experience(), personnage.obtenir_pv(), personnage.obtenir_pv_max(),
			personnage.obtenir_mana(), _joueur.inventaire.pieces, _joueur.bisous] == [12, 345, 2588, 2588, 2100, 4321, 1],
			"niveau, expérience, vie (la carte de vie vaut 150 au lieu de 200), mana, or et bisou %s" % [[personnage.obtenir_pv(), personnage.obtenir_pv_max()]])
		_verifier(personnage.equipement.vers_dictionnaire() == {"arme": "arbalete:rare", "bouclier": "ecu:peu_commun", "casque": "couronne_elfe:rare", "torse": "cape_elfe"}
			and _joueur.inventaire.vers_dictionnaire() == {"dague_rouillee": 1, "potion_vie": 7}, "tout l'équipement et le sac")
		_verifier(["vie", "degats_arc", "cadence_arc", "double_saut", "duree_fleches"].all(func(id: String) -> bool: return _joueur.ameliorations.nombre(id) == 1)
			and _joueur.ameliorations.acquises().size() == 5 and _joueur.ameliorations.choix_dus() == 0, "les 5 cartes, sans choix en plus")
		_verifier(_barre() == ["tir_rapide", "fleche_explosive", "bond", "pique", "esquive", "pluie_fleches"], "les six sorts de l'elfe : l'écu ne se lève plus %s" % [_barre()])
		sauvegarde.sauvegarder(Vector3.ZERO, _joueur)
	# Gaspard avait un légendaire : sa liste est refaite à la première visite, une seule fois.
	var stocks := []
	for tour in 2:
		current_scene.get_node("Boutique").ouvrir(current_scene.get_node("Pnjs/Gaspard"))
		stocks.append(_joueur.marchand.stock.duplicate())
		current_scene.get_node("Boutique").fermer()
		_verifier(_equipement_en_vente(_joueur.marchand).all(func(cle: String) -> bool: return cle.ends_with(":peu_commun"))
			and _equipement_en_vente(_joueur.marchand).size() in [2, 3], "Gaspard n'a plus que du vert %s" % [stocks[-1]])
		_verifier(_joueur.marchand.rachats.size() == 1 and _joueur.marchand.rachats[0]["cle"] == "arc:epique", "ce qu'on lui a vendu y est toujours")
		sauvegarde.sauvegarder(Vector3.ZERO, _joueur)
		sauvegarde.charger(_joueur)
	_verifier(stocks[0] == stocks[1], "la visite suivante garde sa liste")
	_effacer_les_fichiers()
	sauvegarde.chemin = chemin
	_joueur.charger_dictionnaire(avant)
	await _images(3)


func _controler_la_mort() -> void:
	print("\n-- La mort --")
	var personnage: Personnage = _joueur.personnage
	var ancienne := current_scene
	personnage.modifier_pv(-999999)
	for i in 1800:
		await process_frame
		if current_scene == null:
			continue  # entre les deux cartes : l'ancienne est déjà rendue
		if current_scene == ancienne:
			_passer_l_ecran_de_fin()
		elif current_scene != null and current_scene.is_node_ready():
			break
	await _images(10)
	_verifier(current_scene != ancienne, "la carte se recharge (test_partie_neuve.gd pour le reste)")
	_verifier(personnage.obtenir_niveau() == 1 and personnage.equipement.vers_dictionnaire() == {"arme": "dague_rouillee"},
		"retour au niveau 1, avec la dague rouillée")
	_verifier(_joueur.bisous == 0 and _joueur.ameliorations.acquises().is_empty() and not _joueur.tenue_trouvee,
		"cartes, bisou et tenue perdus")
	_verifier(personnage.obtenir_pv_max() == 1000 and personnage.obtenir_pv() == 1000, "vie normale et pleine (%d / %d)" % [personnage.obtenir_pv(), personnage.obtenir_pv_max()])
	_verifier(_barre() == ["coup_simple", "coup_brutal", "", "", "", ""], "barre du départ")
	_verifier(personnage.experience_rapportee(100) == 100, "le livre perdu ne compte plus")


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
	_verifier(personnage.obtenir_pv() == 650, "une carte de vie donne la différence (%d)" % personnage.obtenir_pv())
	_joueur.recevoir_un_bisou()
	await _images(2)
	_verifier(personnage.obtenir_pv() == 823 and personnage.obtenir_pv_max() == 1323, "un bisou aussi (%d / %d)" % [personnage.obtenir_pv(), personnage.obtenir_pv_max()])

	var sauvegarde: Node = root.get_node("Sauvegarde")
	var chemin: String = sauvegarde.chemin
	sauvegarde.chemin = CHEMIN
	for cas in [[412, 77], [1323, 1150], [1300, 1100]]:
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
	_verifier(personnage.obtenir_pv() == 1323, "partie enregistrée à 0 PV : on repart en pleine forme (%d)" % personnage.obtenir_pv())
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
		if cas[0] == "essai":
			_controler_l_essai_au_survol()
			_verifier(current_scene.get_node("Essais/Rochers").get_child_count() > 0, "essai : ses gros rochers sont là")
		_verifier([personnage.obtenir_pv(), personnage.obtenir_pv_max(), personnage.obtenir_mana(), personnage.obtenir_mana_max()]
			== [cas[1], cas[1], 1000, 1000], "%s : vie et mana normales et pleines (%d / %d, %d / %d)" % [cas[0], personnage.obtenir_pv(),
			personnage.obtenir_pv_max(), personnage.obtenir_mana(), personnage.obtenir_mana_max()])
	await _controler_les_iles_fermees()


# La foudre qui ferme les îles tue sur la carte d'essai. Ici, comme avant : seul un tir
# de canon qui s'y pose est ramené au canon.
func _controler_les_iles_fermees() -> void:
	var iles: Node3D = current_scene.get_node("Essais/IlesVolantes")
	iles.faire_surgir()
	for i in 1200:
		if iles.presentes:
			break
		await physics_frame
	var evenement := current_scene.get_node("Essais/EvenementManche")
	evenement._presenter("iles", true)
	await _images(5)
	evenement._fermer_le_chemin()
	await _images(3)
	var barriere := get_first_node_in_group("barriere_des_iles")
	var heros: CharacterBody3D = current_scene.get_node("Player")
	var vol: Node3D = heros.get_node("VolPlane")
	var depart := heros.global_position
	for au_canon: bool in [false, true]:
		heros.global_position = iles.centre(iles.positions.size() - 1) + Vector3.UP * 1.5
		heros.velocity = Vector3.ZERO
		vol.point_de_depart = depart
		vol._derniere_position = heros.global_position
		vol._au_canon = au_canon
		vol._iles_defendues = true
		vol._chute_surveillee = true
		for i in 300:  # le temps de se poser, même sur une machine chargée
			if not vol._chute_surveillee:
				break
			await physics_frame
		await _images(60)
		var ramene := heros.global_position.distance_to(depart) < 3.0
		_verifier(not vol._chute_surveillee and ramene == au_canon and _joueur.personnage.obtenir_pv() == _joueur.personnage.obtenir_pv_max(),
			"posé sur les îles fermées, %s : vivant, %s" % ["depuis le canon" if au_canon else "depuis un tremplin", "ramené au canon" if ramene else "resté en %s" % heros.global_position.snappedf(0.1)])
	barriere.ouvrir(true)


# Sur la carte d'essai, les info-bulles : la part de l'attaque et les dégâts, sans rien des styles.
func _controler_l_essai_au_survol() -> void:
	var lues: Array = _barre().filter(func(id: String) -> bool: return id != "").map(func(id: String) -> String: return _infobulle(current_scene, id))
	var fournisseur: RefCounted = load("res://scripts/fournisseur_donnees_personnage_joueur.gd").new(_joueur)
	var vaut := func(id: String) -> String: return fournisseur._en_part_de_l_attaque(
		_joueur.degats_du_sort(int(_joueur.capacite(id)["degats"]), _joueur.capacite(id), _joueur.personnage.bonus_de_degats()), 1)
	var boule: String = vaut.call("boule_de_feu")
	# Les sorts de départ de l'arbre de talents.
	var attendues := ["Coup puissant\nDégâts : %s" % vaut.call("coup_puissant"), "Lever de bouclier", "Dash",
		"Boule de feu\nDégâts : %s\nExplosion : %s" % [boule, boule]]
	_verifier(lues == attendues and "de ton attaque" in boule, "essai : les info-bulles disent la part de l'attaque %s" % [lues])
	_verifier(fournisseur._effets(Catalogue.obtenir_objet("cuirasse")) == ["Armure 30"] and fournisseur._effets(Catalogue.obtenir_objet("ecu")) == ["Armure 38"],
		"ni celles de la cuirasse et du bouclier")
	_verifier(current_scene.get_node("Hud/Racine").theme == null and current_scene.get_node("Hud").emplacements_sorts[0]._make_custom_tooltip("Dash") == null,
		"ni leur allure")


# Par l'accueil, comme le joueur.
func _changer_de_carte(carte: String) -> Node:
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	return await _aller(carte)


# Le jeu fermé devant l'écran de choix : la question revient à la reprise.
func _controler_la_recompense_due() -> void:
	print("\n-- Fermer le jeu devant la récompense de Luthien --")
	var carte := await _changer_de_carte("jeanzantest")
	var quetes: GestionnaireQuetes = _joueur.quetes
	var id := quetes.quete_du_donneur("pnj_villageoise")
	quetes.accepter(id)
	quetes.avancer(id)  # la vague est lancée : la dire repoussée, puis la retirer
	carte.get_node("Vagues").arreter()
	quetes.rendre(id, _joueur.personnage)
	await _images(2)
	_verifier(carte.get_node("EcranChoix").est_ouvert(), "la question est posée")
	var sac: Dictionary = _joueur.inventaire.vers_dictionnaire()
	_verifier(sac.size() == 2 and sac.has("longue_vue"), "l'arme est déjà dans le sac, avec la longue-vue %s" % [sac])
	carte = await _fermer_et_reprendre()
	var ecran: Node = carte.get_node("EcranChoix")
	_verifier(ecran.est_ouvert() and ecran.cartes_affichees().size() == 3 and str(ecran._question.get("titre", "")).begins_with("Luthien"),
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


# Couper les styles dans F1 : leurs sorts quittent la barre. La carte d'essai n'a pas ce bouton.
func _controler_l_interrupteur() -> void:
	print("\n-- L'interrupteur « styles » --")
	var carte := await _changer_de_carte("essai")
	_verifier(carte.get_node("Essais/PanneauF1").find_child("Systeme_styles", true, false) == null, "la carte d'essai n'a pas l'interrupteur")
	carte = await _changer_de_carte("jeanzantest")
	carte = await _regler_les_styles(carte, false)
	await _au_niveau(20)
	var normale := _barre()
	_verifier(normale.count("") == normale.size(), "styles coupés : aucun sort, la classe n'en donne pas ici %s" % [normale])
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var chemin: String = sauvegarde.chemin
	for arme in ["", "arc", "baton", "epee"]:
		if arme != "":
			await _porter("arme", arme)
		carte = await _regler_les_styles(carte, true)
		_verifier(_barre().count("") <= 3 and Styles.actif(), "allumé, %s : %s" % [arme if arme != "" else "sans arme", _barre()])
		sauvegarde.chemin = CHEMIN
		sauvegarde.sauvegarder(Vector3.ZERO, _joueur)
		carte = await _regler_les_styles(carte, false)
		_verifier(_barre() == normale, "éteint : ses sorts quittent la barre %s" % [_barre()])
		# Le jeu fermé styles allumés : à la reprise, ils sont éteints.
		_joueur.reinitialiser()
		sauvegarde.charger(_joueur)
		await _images(3)
		_verifier(_barre() == normale, "partie reprise : toujours aucun %s" % [_barre()])
		_effacer_les_fichiers()
		sauvegarde.chemin = chemin
	carte = await _regler_les_styles(carte, true)
	await _controler_le_changement_d_arme()
	# Une barre rangée par le joueur, elle, n'est pas touchée (sur la carte d'essai, l'arbre de talents la complète).
	await _changer_de_carte("jeu")
	_joueur.personnage.sorts.retirer_de_la_barre(0)
	var rangee := _barre()
	_joueur.relire_donnees()
	_joueur.relire_donnees()
	_verifier(_joueur.personnage.sorts.connait("coup_puissant") and _barre() == rangee, "sans y toucher, la barre du joueur reste la sienne")


func _controler_le_changement_d_arme() -> void:
	await _au_niveau(20)
	await _porter("torse", "cuirasse")
	await _porter("arme", "epee")
	var personnage: Personnage = _joueur.personnage
	personnage.restaurer_tout()
	var pleins := [personnage.obtenir_pv_max(), personnage.obtenir_mana_max()]
	for arme in ["hache", "epee", "hache"]:
		await _porter("arme", arme)
	_verifier([personnage.obtenir_pv(), personnage.obtenir_mana()] == pleins
		and [personnage.obtenir_pv_max(), personnage.obtenir_mana_max()] == pleins,
		"changer d'arme ne coûte ni vie ni mana (%d / %d)" % [personnage.obtenir_pv(), personnage.obtenir_pv_max()])
	_joueur.reinitialiser()
	await _images(3)


func _regler_les_styles(carte: Node, allume: bool) -> Node:
	carte.get_node("Essais/PanneauF1").regler_systeme(Styles.SYSTEME, allume)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != carte:
			break
	await _images(10)
	return current_scene


# Sur Jeanzantest, l'écran de fin attend « Recommencer » (vagues_chateau.gd).
func _passer_l_ecran_de_fin() -> void:
	var vagues := current_scene.get_node_or_null("Vagues")
	if vagues != null and vagues.get("_ecran") != null and vagues._ecran.est_ouvert():
		vagues._ecran._fermer()
