extends SceneTree
## =============================================================================
## test_potions_en_plus.gd — Grandes potions et potions à effet (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_potions_en_plus.gd
## Avec un écran et `-- --image=/chemin.png`, enregistre les icônes à l'écran.

const Butin := preload("res://scripts/butin.gd")
const Cartes := preload("res://scripts/cartes.gd")
const EffetsPotions := preload("res://scripts/effets_potions.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const SYSTEME := "potions_en_plus"
const GRANDES := ["grande_potion_vie", "grande_potion_mana"]
const A_EFFET := ["potion_vitesse", "potion_resistance", "potion_force", "potion_regeneration"]
const DEPART := Vector3(63.0, 0.05, -10.0)  # dans la cour, le passage est libre
const COURSE_S := 1.5

var _nb := 0
var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _donnees: Node
var _heros: Personnage
var _butin: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _lancer() -> void:
	print("=== Plus de potions ===")
	root.size = Vector2i(1280, 720)
	_donnees = root.get_node("Joueur")
	await _ouvrir("jeu")
	_tester_carte_de_jeu()
	_tester_carte_heritiere()
	await _ouvrir("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_tester_stock()
	_tester_grandes()
	var journal := _ouvrir_le_journal()
	await _tester_boire()
	await _tester_une_seule()
	await _tester_ecran()
	_tester_fin()
	await _tester_vitesse()
	_tester_resistance()
	_tester_force()
	_tester_regeneration()
	_tester_mort()
	_tester_journal(_fermer_le_journal(journal))
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# --- Outils -------------------------------------------------------------------

func _ouvrir(carte: String) -> void:
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin and current_scene != _scene:
			break
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	_heros = _donnees.personnage
	_butin = _scene.get_node("ButinJoueur")
	_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	await _attendre(0.5)


func _attendre(duree: float) -> void:
	for i in roundi(duree * Engine.physics_ticks_per_second):
		await physics_frame
	await process_frame


func _ouvrir_le_journal() -> Node:
	var journal: Node = load("res://scripts/debug_log.gd").new()
	journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	root.add_child(journal)
	root.get_node("Debug")._modules["log"] = journal
	return journal


func _fermer_le_journal(journal: Node) -> String:
	var chemin: String = journal._chemin_fichier
	root.get_node("Debug")._modules.erase("log")
	journal.free()
	var texte := FileAccess.get_file_as_string(chemin)
	DirAccess.remove_absolute(chemin)
	return texte


# Boit une potion de plus, par le même chemin que le clic droit du sac.
func _boire(id: String) -> void:
	_donnees.inventaire.ajouter(id)
	_butin.utiliser(id)


func _messages() -> Array:
	return _butin._messages.get_children().map(func(l: Label) -> String: return l.text)


# --- Données ------------------------------------------------------------------

func _tester_carte_de_jeu() -> void:
	print("-- Carte de jeu --")
	_verifier(not Catalogue.systeme_actif(SYSTEME) and not _scene.has_node("BarreEffets"), "rien de neuf à l'écran")
	_donnees.marchand.renouveler_si_besoin(_donnees.quetes, RandomNumberGenerator.new())
	_verifier((GRANDES + A_EFFET).all(func(id: String) -> bool: return not _donnees.marchand.stock.has(id)),
		"Gaspard ne vend aucune des nouvelles potions")


## Jeanzantest reprend les réglages de la carte d'essai : rien n'y change non plus.
func _tester_carte_heritiere() -> void:
	print("-- Carte qui reprend les réglages d'essai --")
	CarteHeritiere.preparer()
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	_verifier(not Catalogue.systeme_actif(EffetsPotions.SYSTEME_UNE_SEULE) and not Catalogue.systeme_actif(SYSTEME)
		and EffetsPotions.regle() == "", "la règle n'y est pas, les potions à effet non plus")
	CarteHeritiere.ranger()
	# Sinon la carte d'essai s'ouvrirait sans refaire le héros : pour elle, rien n'aurait changé.
	Catalogue.choisir_reglages(Cartes.CARTES["jeu"]["reglages"])


func _tester_stock() -> void:
	print("-- Chez Gaspard --")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	_donnees.marchand.renouveler_si_besoin(_donnees.quetes, RandomNumberGenerator.new())
	var articles: Dictionary = _donnees.marchand.articles_de("pnj_marchand")
	_verifier((GRANDES + A_EFFET).all(func(id: String) -> bool: return articles.get(id, 0) >= 2),
		"il a toujours les six : %s" % [articles])
	_verifier(["potion_vie", "potion_mana", "hache_bucheron"].all(func(id: String) -> bool: return articles.has(id)),
		"et ce qu'il avait avant")
	for id: String in GRANDES + A_EFFET:
		var objet := Catalogue.obtenir_objet(id)
		_verifier(ResourceLoader.exists(objet["icone"]) and Marchand.prix_rachat(id) < Marchand.prix_achat(id),
			"%s : une icône, %d cuivre" % [objet["nom"], Marchand.prix_achat(id)])


func _tester_grandes() -> void:
	print("-- Grandes potions --")
	_heros.definir_pv(1)
	_heros.definir_mana(0)
	_donnees.attente_potion = 0.0
	_boire("grande_potion_vie")
	_verifier(_heros.obtenir_pv() == 1 + roundi(_heros.obtenir_pv_max() * 0.6), "vie : 60 %% (%d sur %d)" % [
		_heros.obtenir_pv(), _heros.obtenir_pv_max()])
	_boire("grande_potion_mana")
	_verifier(_heros.obtenir_mana() == 0 and _donnees.inventaire.compter("grande_potion_mana") == 1,
		"même attente que les petites : la seconde n'est pas perdue")
	_donnees.attente_potion = 0.0
	_butin.utiliser("grande_potion_mana")
	_verifier(_heros.obtenir_mana() == roundi(_heros.obtenir_mana_max() * 0.6), "mana : 60 %")


# --- Boire et voir --------------------------------------------------------------

func _tester_boire() -> void:
	print("-- Boire --")
	_donnees.attente_potion = 5.0
	_boire("potion_vitesse")
	_verifier(_heros.effets.restant("potion_vitesse") == 20.0 and _donnees.inventaire.compter("potion_vitesse") == 0,
		"elle se boit même quand les potions de vie se font attendre")
	_verifier("Vitesse +30 % pendant 20 s" in _messages(), "message : %s" % [_messages()])
	_boire("potion_vitesse")
	_verifier(_donnees.inventaire.compter("potion_vitesse") == 1, "la même ne se reboit pas : elle reste dans le sac")
	_verifier(_messages().any(func(t: String) -> bool: return t.contains("agit encore")), "et le jeu dit pourquoi")
	var donnees = _scene.get_node("Hud").fournisseur_donnees
	var attente: Vector2 = donnees._apparence("potion_vitesse")["recharge"].call()
	_verifier(attente.x > 0.0 and attente.y == 20.0, "sa case est voilée jusqu'à la fin")
	var bulle: String = donnees._detail(Catalogue.obtenir_objet("potion_resistance"))
	_verifier(bulle == "Dégâts reçus -30 % (pendant 20 s)\nUn seul effet à la fois : il remplace celui en cours\nClic droit : boire",
		"info-bulle : %s" % bulle.replace("\n", " / "))
	_verifier(donnees._detail(Catalogue.obtenir_objet("potion_vie")).count("\n") == 1, "rien de plus sur une potion de vie")


## Celle qu'on boit remplace celle en cours ; les potions de vie ne comptent pas.
func _tester_une_seule() -> void:
	print("-- Une seule à la fois --")
	_heros.avancer_effets(5.0)
	_boire("potion_force")
	_verifier(_heros.effets.en_cours() == ["potion_force"] and _heros.effets.restant("potion_force") == 20.0,
		"force après vitesse : il ne reste que la force, pour 20 s entières")
	_verifier(_heros.effets.facteur("vitesse") == 1.0 and is_equal_approx(_heros.effets.facteur("degats"), 1.25), "on court comme avant, on frappe plus fort")
	_verifier("Potion de vitesse : remplacée" in _messages(), "et le jeu le dit : %s" % [_messages()])
	await _attendre(0.1)
	_verifier(_scene.get_node("BarreEffets").rangee.get_child_count() == 1, "une seule icône")
	_heros.definir_pv(1)
	_donnees.attente_potion = 0.0
	_boire("potion_vie")
	_verifier(_heros.obtenir_pv() > 1 and _heros.effets.en_cours() == ["potion_force"], "une potion de vie se boit en plus, et n'arrête rien")
	_boire("potion_force")
	_verifier(_donnees.inventaire.compter("potion_force") == 1, "la même ne se reboit toujours pas")
	_donnees.inventaire.retirer("potion_force")
	_heros.effets.vider()
	_butin.utiliser("potion_vitesse")
	_donnees.inventaire.ajouter("potion_vitesse")
	# Le reste du test regarde les quatre effets ensemble : système éteint, comme avant.
	Catalogue.forcer_systeme(EffetsPotions.SYSTEME_UNE_SEULE, false)
	_verifier(not _info_bulle("potion_force").contains("Un seul effet"), "système éteint : l'info-bulle ne le dit plus")


func _info_bulle(id: String) -> String:
	return _scene.get_node("Hud").fournisseur_donnees._detail(Catalogue.obtenir_objet(id))


func _tester_ecran() -> void:
	print("-- À l'écran --")
	for id: String in A_EFFET.slice(1):
		_boire(id)
	await _attendre(0.5)
	var barre: CanvasLayer = _scene.get_node("BarreEffets")
	_verifier(barre.rangee.get_child_count() == 4, "une icône par effet, quatre à la fois (système éteint)")
	var noms: Array = barre.rangee.get_children().map(func(c: Node) -> String: return c.get_child(1).text)
	_verifier(noms == ["Vitesse", "Résistance", "Force", "Régénération"], "leurs noms : %s" % [noms])
	var voile: Node = barre._voiles["potion_vitesse"]
	var affiche: String = voile.etiquette.text
	_verifier(voile.visible and affiche == "%ds" % ceili(_heros.effets.restant("potion_vitesse")), "les secondes : %s" % affiche)
	var place: Rect2 = barre.rangee.get_global_rect()
	_verifier(Rect2(Vector2.ZERO, Vector2(1280, 720)).encloses(place), "dans l'écran : %s" % place)
	var voisins := {"barres de vie": _scene.get_node("Hud/Racine/ZoneVitales"),
		"suivi des quêtes": _scene.get_node("SuiviQuetes").panneau}
	for cadre in _scene.find_children("Cadre", "PanelContainer", true, false):
		voisins["cible"] = cadre
	for nom: String in voisins:
		_verifier(not place.intersects(voisins[nom].get_global_rect()), "ne touche pas : %s %s" % [nom, voisins[nom].get_global_rect()])
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--image="):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(argument.trim_prefix("--image="))


func _tester_fin() -> void:
	_heros.avancer_effets(19.0)
	var reste: float = _heros.effets.restant("potion_regeneration")
	_verifier(_heros.effets.en_cours().has("potion_regeneration") and reste < 1.0, "19 s plus tard, il reste %.1f s" % reste)
	_heros.avancer_effets(1.0)
	_verifier(_heros.effets.en_cours().is_empty() and _scene.get_node("BarreEffets").rangee.get_child_count() == 0,
		"à la fin, les icônes partent")
	_verifier(["vitesse", "degats", "degats_recus"].all(func(c: String) -> bool: return _heros.effets.facteur(c) == 1.0),
		"et tout redevient comme avant")


# --- Les effets ---------------------------------------------------------------

# Mètres parcourus en ligne droite, en tenant vraiment la touche.
func _courir() -> float:
	_joueur.global_position = DEPART
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = atan2(1.0, 0.0)
	await _attendre(0.3)
	var depuis := _joueur.global_position
	Input.action_press("avancer")
	await _attendre(COURSE_S)
	Input.action_release("avancer")
	var fait := _joueur.global_position - depuis
	await _attendre(0.2)
	return Vector2(fait.x, fait.z).length()


func _tester_vitesse() -> void:
	print("-- Vitesse --")
	var sans := await _courir()
	_butin.utiliser("potion_vitesse")
	var avec := await _courir()
	_verifier(sans > 5.0 and absf(avec / sans - 1.3) < 0.03, "%.1f m sans potion, %.1f m avec" % [sans, avec])
	_heros.effets.vider()


func _perte(degats: int) -> int:
	_heros.definir_pv(_heros.obtenir_pv_max())
	_joueur.get_node("CombatJoueur").recevoir_degats(degats)
	return _heros.obtenir_pv_max() - _heros.obtenir_pv()


func _tester_resistance() -> void:
	print("-- Résistance --")
	var sans := _perte(100)
	_boire("potion_resistance")
	var avec := _perte(100)
	_verifier(sans > 0 and absi(avec - roundi(sans * 0.7)) <= 1, "un coup de %d n'en fait plus que %d" % [sans, avec])
	_heros.effets.vider()


func _tester_force() -> void:
	print("-- Force --")
	var combat: Node = _joueur.get_node("CombatJoueur")
	var vie_reglee := VieSelonNiveau.vie_pour(_joueur, 10.0, "")  # "" : selon le héros lui-même
	combat._en_cours = {"degats": 40}
	var sans: int = combat._degats("degats")
	_boire("potion_force")
	var avec: int = combat._degats("degats")
	combat._en_cours = {}
	_verifier(sans > 0 and avec == roundi(sans * 1.25), "un coup de %d en fait %d" % [sans, avec])
	_verifier(VieSelonNiveau.vie_pour(_joueur, 10.0, "") == vie_reglee, "les ennemis ne deviennent pas plus solides pour autant")
	_heros.effets.vider()


func _tester_regeneration() -> void:
	print("-- Régénération --")
	_heros.definir_pv(1)
	_boire("potion_regeneration")
	var hausses := [0]
	var compter := func(_pv: int, _maximum: int) -> void: hausses[0] += 1
	_heros.pv_change.connect(compter)
	for i in 20 * 60 + 5:
		_heros.avancer_effets(1.0 / 60.0)
	_heros.pv_change.disconnect(compter)
	var voulu := 1 + 20 * roundi(_heros.obtenir_pv_max() * 0.02)
	_verifier(_heros.obtenir_pv() == voulu, "40 %% de la vie en 20 s : %d sur %d" % [_heros.obtenir_pv(), _heros.obtenir_pv_max()])
	_verifier(hausses[0] == 20, "une fois par seconde (%d fois)" % hausses[0])


func _tester_mort() -> void:
	print("-- Mort --")
	_boire("potion_force")
	_heros.definir_pv(0)
	_verifier(_heros.effets.en_cours().is_empty(), "la mort arrête les effets")
	_heros.definir_pv(_heros.obtenir_pv_max())


func _tester_journal(texte: String) -> void:
	print("-- Journal --")
	for id: String in A_EFFET:
		_verifier(texte.contains("bu : %s (" % id) and texte.contains("[potion] effet commencé : %s, " % id)
			and texte.contains("[potion] effet fini : %s" % id), "%s : bu, commencé et fini" % id)
	_verifier(texte.contains("effet fini : potion_force, arrêté 20 s trop tôt"), "un effet perdu se voit")
	_verifier(texte.contains("[potion] une seule à la fois : potion_force remplace potion_vitesse"), "un effet remplacé aussi")
	_verifier(texte.count("[potion]") < 30, "pas une ligne par image (%d)" % texte.count("[potion]"))
