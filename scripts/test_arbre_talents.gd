extends SceneTree
## =============================================================================
## test_arbre_talents.gd — L'arbre de talents : bouton, fenêtre, points, effets
## =============================================================================
##   godot --headless --path . -s res://scripts/test_arbre_talents.gd
## Les clics et les touches sont de vrais évènements envoyés à la fenêtre.
## `-- --plan=/chemin.json` écrit la place de chaque élément de la fenêtre.

const Cartes := preload("res://scripts/cartes.gd")
const BancCombat := preload("res://scripts/banc_combat.gd")
const Joueur := preload("res://scripts/joueur.gd")
const Talents := preload("res://scripts/talents.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const CHEMIN := "user://test_arbre_talents.json"
const DEPART := ["coup_puissant", "blocage", "dash", "", "boule_de_feu", ""]
const TENUES := {"guerrier": "cuirasse", "elfe": "cape_elfe", "mage": "robe_magicien"}
## Les noms lus par le code hors des capacités (talents.gd, valeur()).
const NOMS_GENERAUX := ["vie_max", "mana_max", "vitesse", "degats_recus", "frappe_auto.degats",
	"frappe_auto.intervalle", "tir_auto.degats", "tir_auto.portee", "tir_auto.intervalle"]
## Tailles de fenêtre essayées, dont des petites et des étroites.
const FENETRES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1024, 768), Vector2i(800, 600),
	Vector2i(640, 360), Vector2i(640, 480), Vector2i(600, 900), Vector2i(2560, 1080)]

## Vrai : tous les talents agissent (« toutes_les_branches »). Faux : la tenue choisit la branche.
var _melange := false
var _echecs := 0
var _scene: Node
var _joueur: Node
var _perso: Personnage
var _talents: RefCounted
var _hud: CanvasLayer
var _corps: CharacterBody3D
var _combat: Node
var _ennemi: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== L'arbre de talents ===")
	_joueur = root.get_node("Joueur")
	_perso = _joueur.personnage
	_talents = _joueur.talents
	await _tester_carte_de_jeu()

	for melange: bool in [false, true]:
		_melange = melange
		Catalogue.choisir_reglages("jeu")  # la carte se relit en entier, sans ce que la fois d'avant a forcé
		print("\n### %s" % ("Toutes les branches agissent" if melange else "La tenue choisit la branche"))
		await _tester_l_essai()

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tester_l_essai() -> void:
	_joueur.reinitialiser()  # comme au lancement : un héros neuf, qui sait tous ses sorts
	BancCombat.rythme_d_avant(root)  # le nouveau : test_combats_dynamiques.gd
	await _ouvrir("essai")
	_verifier(_talents.perdus.is_empty() and not _annonce().visible, "carte ouverte sans partie à lire : aucun sort à reprendre")
	# Sans les arbres enregistrés, qui ont leur test (test_maitre_d_armes.gd).
	Catalogue.forcer_systeme("maitre_d_armes", false)
	Catalogue.arbre_talents()["toutes_les_branches"] = _melange  # forcer un système relit toutes les données
	_hud._ajouter_les_talents(_talents)
	_joueur.reinitialiser()
	_tester_donnees()
	await _tester_bouton()
	await _tester_fenetre()
	await _tester_places()
	await _tester_points()
	await _tester_sorts()
	await _tester_rangees()
	await _tester_journal()
	if not _melange:
		await _tester_tenues()
	await _tester_bientot()
	await _tester_effets()
	await _tester_coups()
	_tester_boss()
	await _tester_sauvegarde()
	await _tester_annonce()
	_tester_partie_d_avant()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--plan="):
			await _dessiner_le_plan(argument.trim_prefix("--plan="))
	if _melange:  # une seule fois, à la fin : son écran noir dure plus que la carte
		await _tester_mort()
	_scene.free()


func _ouvrir(carte: String) -> void:
	_scene = load(Cartes.CARTES[carte]["scene"]).instantiate()
	root.add_child(_scene)
	# Les deux règles sont jouées ; ce que la nouvelle ajoute : test_toutes_les_branches.gd.
	Catalogue.arbre_talents()["toutes_les_branches"] = _melange  # relu à chaque carte
	_hud = _scene.get_node("Hud")
	_corps = _scene.get_node("Player")
	_combat = _corps.get_node("CombatJoueur")
	await _images()


# --- La carte de jeu ----------------------------------------------------------

func _tester_carte_de_jeu() -> void:
	print("-- Carte de jeu : rien ne change --")
	await _ouvrir("jeu")
	_talents.charger_dictionnaire({"rangs": {"vigueur": 1.0}})
	await _touche(KEY_N)
	_verifier(_hud.bouton_talents == null and _hud.panneau_talents == null and _hud.panneau_ouvert == null
		and _hud.barre_actions.get_child_count() == 4, "ni bouton, ni fenêtre, et N ne fait rien")
	_verifier(_talents.points_restants() == 0 and not _talents.mettre("vigueur")
		and _perso.obtenir_pv_max() == _perso.pv_max_sans_equipement(),
		"les points d'essai n'y valent rien (%d PV)" % _perso.obtenir_pv_max())
	_verifier(_talents.rang("vigueur") == 1, "mais ils sont gardés")
	_verifier(_hud.annonce_talents == null and not _joueur.vers_dictionnaire()["talents"].has("perdus"),
		"aucun message, et rien de plus dans la partie")
	_verifier(_perso.sorts.obtenir_barre() == Catalogue.obtenir_classe("mj")["capacites"],
		"la barre est celle de la classe %s" % [_perso.sorts.obtenir_barre()])
	_verifier(not _joueur.inventaire.possede("cape_elfe") and not _joueur.inventaire.possede("robe_magicien"),
		"les tenues d'essai n'y sont pas données")
	_scene.free()


# --- Les données --------------------------------------------------------------

func _tester_donnees() -> void:
	print("-- Les données --")
	_verifier(Catalogue.lister_erreurs().is_empty(), "sans faute : %s" % [Catalogue.lister_erreurs()])
	var vus := {}
	var fautes: Array = []
	for t: Dictionary in _talents.talents():
		var id: String = t["id"]
		if vus.has(id) or _talents.branche(t["branche"]).is_empty() or t["palier"] < 1 \
				or t["palier"] > Catalogue.arbre_talents()["paliers"].size() or not FileAccess.file_exists(t["icone"]):
			fautes.append(id)
		vus[id] = true
		if not Talents.est_pret(t):
			continue
		if t.has("debloque") and Catalogue.obtenir_capacite(t["debloque"]).is_empty():
			fautes.append("%s : capacité inconnue" % id)
		if not t.has("debloque") and not t.has("agit_sur") and not t.has("permet"):
			fautes.append("%s : prêt mais sans effet" % id)
		for nom: String in t.get("agit_sur", []):
			var morceaux := nom.split(".")
			if nom in NOMS_GENERAUX or morceaux[0] == "*" and morceaux.size() == 2:
				continue
			if typeof(Catalogue.obtenir_capacite(morceaux[0]).get(morceaux[-1])) not in [TYPE_INT, TYPE_FLOAT]:
				fautes.append("%s : « %s » ne désigne aucun nombre" % [id, nom])
	_verifier(fautes.is_empty(), "%d talents cohérents %s" % [vus.size(), fautes])
	_verifier(_barre() == DEPART, "au départ : %s" % [_barre()])


# --- Le bouton et la fenêtre --------------------------------------------------

func _tester_bouton() -> void:
	print("-- Le bouton --")
	var bouton: Button = _hud.bouton_talents
	_verifier(bouton.text == "Talents" and bouton.icon != null and bouton.is_visible_in_tree()
		and bouton.get_parent() == _hud.barre_actions, "un bouton Talents avec les autres, avec son icône")
	_verifier(bouton.pastille.visible and bouton.pastille.text == "1", "1 point au niveau 1 : pastille « %s »" % bouton.pastille.text)
	_verifier(bouton.get_global_rect().encloses(bouton.pastille.get_global_rect()),
		"la pastille tient dans le bouton %s" % bouton.pastille.get_global_rect())
	await _clic(_centre(bouton))
	_verifier(_hud.panneau_ouvert == _hud.panneau_talents and _hud.panneau_talents.is_visible_in_tree(),
		"un clic ouvre la fenêtre")
	await _clic(_centre(bouton))
	_verifier(_hud.panneau_ouvert == null and not _hud.panneau_talents.visible, "un autre la ferme")
	_perso.gagner_niveaux(59)
	await _images()
	_verifier(bouton.pastille.text == "60" and bouton.get_global_rect().encloses(bouton.pastille.get_global_rect()),
		"niveau 60 : pastille « %s », toujours dans le bouton" % bouton.pastille.text)
	_joueur.reinitialiser()
	await _images()


func _tester_fenetre() -> void:
	print("-- La fenêtre, comme les autres --")
	var menu: Node = _scene.find_child("MenuPause", true, false)
	var annonces := [0]
	_hud.panneau_ouvert_change.connect(func() -> void: annonces[0] += 1)
	await _touche(KEY_N)
	_verifier(_hud.panneau_ouvert == _hud.panneau_talents and annonces[0] == 1, "N l'ouvre, et les autres fenêtres le savent")
	await _touche(KEY_ESCAPE)
	_verifier(_hud.panneau_ouvert == null and not paused, "Échap la ferme, sans ouvrir le menu pause (%s)" % menu)
	await _touche(KEY_N)
	await _touche(KEY_N)
	_verifier(_hud.panneau_ouvert == null, "N la ferme aussi")
	await _touche(KEY_N)
	await _touche(KEY_B)
	_verifier(_hud.panneau_ouvert == _hud.panneau_sac and not _hud.panneau_talents.visible,
		"ouvrir le sac la remplace : une seule fenêtre à la fois")
	await _touche(KEY_N)
	_verifier(_hud.panneau_ouvert == _hud.panneau_talents and not _hud.panneau_sac.visible, "et inversement")
	var clics := [0]
	_hud.sort_demande.connect(func(_i): clics[0] += 1)
	await _clic(_hud.panneau_talents.get_global_rect().position + Vector2(6, 6))
	_verifier(_hud.panneau_ouvert == _hud.panneau_talents and clics[0] == 0, "un clic dans le vide de la fenêtre y reste")
	_hud._fermer_tous_les_panneaux()


func _tester_places() -> void:
	print("-- Rien ne se chevauche --")
	var avant := root.size
	_perso.gagner_niveaux(59)
	for taille: Vector2i in FENETRES:
		root.size = taille
		await _images()
		await _touche(KEY_N)
		var ecran := Rect2(Vector2.ZERO, _hud.get_node("Racine").size)
		var bas := {"boutons": _hud.barre_actions, "sorts": _hud.barre_sorts,
			"potions": _hud.get_node("Racine/BarreObjets"), "expérience": _hud.barre_experience}
		var soucis: Array = []
		for nom: String in bas:
			var place: Rect2 = bas[nom].get_global_rect()
			if not ecran.encloses(place):
				soucis.append("%s sort de l'écran %s" % [nom, place])
			for autre: String in bas:
				if autre > nom and place.intersects(bas[autre].get_global_rect()):
					soucis.append("%s sur %s" % [nom, autre])
		var fenetre: Rect2 = _hud.panneau_talents.get_global_rect()
		if not ecran.encloses(fenetre):
			soucis.append("la fenêtre sort de l'écran %s" % fenetre)
		for nom: String in bas:
			if fenetre.intersects(bas[nom].get_global_rect()):
				soucis.append("la fenêtre couvre : %s" % nom)
		# Le bouton des essais est rangé sous la minimap, ou en haut au milieu.
		var voisins: Array = _scene.find_children("*", "Button", true, false).filter(func(b: Button) -> bool:
			# La liste « À tester » se dessine sous les fenêtres (panneau_essais.gd, layer 0) : la couvrir est permis.
			return b.is_visible_in_tree() and b.get_viewport() == root and not _hud.is_ancestor_of(b) \
				and (b.get_canvas_layer_node() == null or b.get_canvas_layer_node().layer > 0))
		if voisins.is_empty():
			soucis.append("aucun bouton autour")
		voisins.append_array([_scene.find_child("ZoneMinimap", true, false),
			_scene.find_child("CadreCible", true, false).get_child(0)])
		for autour: Control in voisins:
			if fenetre.intersects(autour.get_global_rect()):
				soucis.append("la fenêtre touche %s %s" % [autour.name, autour.get_global_rect()])
		for enfant: Control in _hud.panneau_talents.find_children("*", "Control", true, false):
			if enfant.is_visible_in_tree() and not fenetre.grow(-6.0).encloses(enfant.get_global_rect()):
				soucis.append("%s dépasse de la fenêtre %s" % [enfant.name, enfant.get_global_rect()])
			if enfant is Label and enfant.is_visible_in_tree() and enfant.get_parent() is Button \
					and enfant.name != "Pastille" and enfant.get_visible_line_count() < enfant.get_line_count():
				soucis.append("texte coupé : %s" % enfant.text)
		_verifier(soucis.is_empty(), "%s (écran logique %s) : sorts à %d px, boutons à %d px %s" % [taille, ecran.size,
			_hud.barre_sorts.position.x, _hud.barre_actions.position.x, soucis])
		await _touche(KEY_N)
	root.size = avant
	_joueur.reinitialiser()
	await _images()


# --- Les points ---------------------------------------------------------------

func _tester_points() -> void:
	print("-- Mettre et reprendre un point --")
	await _touche(KEY_N)
	var pv := _perso.obtenir_pv_max()
	await _clic(_centre(_case("vigueur")))
	_verifier(_talents.rang("vigueur") == 1 and _talents.points_restants() == 0, "clic gauche : Vigueur 1, plus de point")
	_verifier(not _hud.bouton_talents.pastille.visible, "la pastille disparaît")
	_verifier(_perso.obtenir_pv_max() == roundi(pv * 1.05) and _hud.barre_pv.max_value == _perso.obtenir_pv_max(),
		"vie maximale %d -> %d, la barre suit" % [pv, _perso.obtenir_pv_max()])
	await _clic(_centre(_case("vigueur")))
	_verifier(_talents.rang("vigueur") == 1 and _message() == "Plus de point : il en vient à chaque niveau",
		"sans point, le clic est refusé et le dit : « %s »" % _message())
	var bulle: String = _case("vigueur")._get_tooltip(Vector2.ZERO)
	_verifier("Maintenant : +5 % de vie" in bulle and "Avec un point de plus : +10 % de vie" in bulle
		and "Clic droit" in bulle, "info-bulle : %s" % bulle.replace("\n", " / "))
	_perso.restaurer_tout()
	var calme: Node = _corps.get_node_or_null("Regeneration")
	if calme != null:
		calme._temps_calme = 60.0
	await _clic(_centre(_case("vigueur")), MOUSE_BUTTON_RIGHT)
	_verifier(_talents.rang("vigueur") == 0 and _talents.points_restants() == 1 and _perso.obtenir_pv_max() == pv
		and _perso.obtenir_pv() == pv, "clic droit : le point revient, la vie aussi (%d)" % _perso.obtenir_pv())
	_verifier(calme == null or calme._temps_calme >= 60.0, "la vie qui baisse ainsi n'est pas un coup reçu")
	_verifier(_hud.bouton_talents.pastille.visible, "la pastille revient")
	_perso.modifier_pv(-500)
	for i in 5:
		_talents.mettre("vigueur")
		_talents.reprendre("vigueur")
	_verifier(_perso.obtenir_pv() == pv - 500, "mettre et reprendre ne soigne pas (%d)" % _perso.obtenir_pv())
	_perso.gagner_niveaux(4)
	_verifier(_talents.points_restants() == 5, "niveau 5 : 5 points")
	_talents.mettre("vigueur")
	_talents.mettre("vigueur")
	await _images()
	await _clic(_centre(_hud.panneau_talents._tout_reprendre))
	_verifier(_talents.points_mis() == 0 and _talents.points_restants() == 5, "« Tout reprendre » rend tout")
	_joueur.reinitialiser()


func _tester_sorts() -> void:
	print("-- Choisir un sort et le ranger --")
	_perso.gagner_niveaux(4)
	await _clic(_centre(_case("lancer_poignards")))
	_verifier(_barre() == ["coup_puissant", "blocage", "dash", "lancer_poignards", "boule_de_feu", ""],
		"les poignards appris vont dans la première case vide %s" % [_barre()])
	await _glisser(_centre(_case("lancer_poignards")), _centre(_hud.emplacements_sorts[0]))
	_verifier(_barre() == ["lancer_poignards", "blocage", "dash", "coup_puissant", "boule_de_feu", ""],
		"glissés de la fenêtre à la case 1 %s" % [_barre()])
	_verifier(_talents.rang("lancer_poignards") == 1, "glisser ne met pas de point")
	await _glisser(_centre(_case("vigueur")), _centre(_hud.emplacements_sorts[0]))
	_verifier(_barre()[0] == "lancer_poignards", "un talent qui n'est pas un sort ne se glisse pas")
	await _clic(_centre(_case("lancer_poignards")), MOUSE_BUTTON_RIGHT)
	_verifier(_barre() == ["", "blocage", "dash", "coup_puissant", "boule_de_feu", ""]
		and not _perso.sorts.connait("lancer_poignards"), "repris, ils quittent la barre %s" % [_barre()])
	_joueur.reinitialiser()


func _tester_rangees() -> void:
	print("-- Les rangées --")
	_perso.gagner_niveaux(19)
	await _images()
	var bulle: String = _case("pied_leger")._get_tooltip(Vector2.ZERO)
	_verifier("Encore 3 points" in bulle, "rangée fermée : %s" % bulle.replace("\n", " / "))
	await _clic(_centre(_case("pied_leger")))
	_verifier(_talents.rang("pied_leger") == 0 and "Encore 3 points" in _message(), "le clic est refusé")
	for i in 3:
		await _clic(_centre(_case("vigueur")))
	await _clic(_centre(_case("pied_leger")))
	_verifier(_talents.rang("vigueur") == 3 and _talents.rang("pied_leger") == 1, "3 points au-dessus l'ouvrent")
	await _clic(_centre(_case("vigueur")), MOUSE_BUTTON_RIGHT)
	_verifier(_talents.rang("vigueur") == 3 and "a besoin de ce point" in _message(),
		"on ne retire pas ce qui la tient : « %s »" % _message())
	for i in 3:
		await _clic(_centre(_case("vigueur")))
	_verifier(_talents.rang("vigueur") == 4 and _message() == "Déjà au maximum", "4 rangs au plus : « %s »" % _message())
	_joueur.reinitialiser()


# --- Le fichier de partie -----------------------------------------------------

## Tient la place du module de journal (debug_log.gd) et garde ses lignes.
class FauxJournal extends Node:
	var lignes: Array = []
	var fenetres: Array = []

	func info(categorie: String, message: String) -> void:
		if categorie == "talents":
			lignes.append(message)
		elif categorie == "fenetre":
			fenetres.append(message)


func _tester_journal() -> void:
	print("-- Le fichier de partie --")
	var modules: Dictionary = root.get_node("Debug")._modules
	var avant = modules.get("log")
	var faux := FauxJournal.new()
	root.add_child(faux)
	modules["log"] = faux
	_perso.gagner_niveaux(1)
	if _hud.panneau_talents.visible:
		await _touche(KEY_N)
	faux.fenetres.clear()
	await _touche(KEY_N)
	_verifier_ligne(faux, "fenêtre ouverte : 0 point mis, 2 à placer")
	_verifier(faux.fenetres == ["ouverte : talents"], "[fenetre] %s" % " | ".join(faux.fenetres))
	await _clic(_centre(_case("vigueur")))
	_verifier_ligne(faux, "point mis : vigueur (Vigueur) 1/4, reste 1")
	await _clic(_centre(_case("pied_leger")))
	_verifier_ligne(faux, "refusé : pied_leger (Pied léger), " + _message())
	await _clic(_centre(_case("vigueur")), MOUSE_BUTTON_RIGHT)
	_verifier_ligne(faux, "point repris : vigueur (Vigueur) 0/4, reste 2")
	await _clic(_centre(_case("vigueur")), MOUSE_BUTTON_RIGHT)
	_verifier_ligne(faux, "reprise refusée : vigueur (Vigueur), Aucun point à reprendre ici")
	await _clic(_centre(_case("vigueur")))
	faux.lignes.clear()
	await _clic(_centre(_hud.panneau_talents._tout_reprendre))
	_verifier_ligne(faux, "tout repris : 1 point rendu")
	await _images()
	_verifier(faux.lignes.is_empty(), "rien d'autre ne s'écrit tout seul %s" % [faux.lignes])
	if avant == null:
		modules.erase("log")
	else:
		modules["log"] = avant
	faux.free()
	_joueur.reinitialiser()


# Une seule ligne depuis la dernière lecture, et c'est celle-là.
func _verifier_ligne(journal: FauxJournal, attendue: String) -> void:
	_verifier(journal.lignes == [attendue], "[talents] %s" % " | ".join(journal.lignes))
	journal.lignes.clear()


# --- Les tenues ---------------------------------------------------------------

func _tester_tenues() -> void:
	print("-- La tenue choisit la branche --")
	_perso.gagner_niveaux(29)
	_fournir()
	_verifier(["guerrier", "elfe", "mage"].all(func(b): return not _talents.est_eveillee(b))
		and _talents.est_eveillee("tous"), "sans tenue, seul le tronc est actif")
	await _clic(_centre(_case("foudre")))
	_verifier(_talents.rang("foudre") == 0 and _message() == "Il faut porter : Robe de magicien",
		"branche endormie : « %s »" % _message())
	for b: String in TENUES:
		_joueur.equiper("torse", TENUES[b])
		await _images()
		_verifier(_talents.est_eveillee(b) and TENUES.keys().filter(func(x): return _talents.est_eveillee(x)) == [b],
			"%s réveille %s, et elle seule" % [TENUES[b], b])
	_joueur.inventaire.ajouter("cuirasse:rare")
	_joueur.equiper("torse", "cuirasse:rare")
	_verifier(_talents.est_eveillee("guerrier"), "une cuirasse rare aussi")

	_joueur.equiper("torse", "robe_magicien")
	await _images()
	await _clic(_centre(_case("foudre")))
	await _glisser(_centre(_case("foudre")), _centre(_hud.emplacements_sorts[0]))
	await _clic(_centre(_case("esprit_clair")))
	var mage := _barre()
	_verifier(mage[0] == "foudre" and _talents.rang("esprit_clair") == 0, "en robe : la foudre, posée en 1 %s" % [mage])
	_joueur.equiper("torse", "cuirasse")
	await _images()
	_verifier("foudre" not in _barre() and "coup_puissant" in _barre() and _talents.rang("foudre") == 1,
		"en cuirasse : la foudre dort, son point reste %s" % [_barre()])
	_verifier("foudre" not in _barre() and not _perso.sorts.connait("foudre"), "elle ne se lance plus")
	await _clic(_centre(_case("lame_lourde")))
	await _clic(_centre(_case("lancer_poignards")))
	_joueur.equiper("torse", "robe_magicien")
	await _images()
	_verifier(_barre()[0] == "foudre" and _barre()[3] == mage[3] and "lancer_poignards" in _barre(),
		"robe remise : chaque sort à sa place, et les poignards appris depuis %s" % [_barre()])
	var sans_talent: Dictionary = load("res://scripts/force_des_sorts.gd").appliquer(Catalogue.obtenir_capacite("coup_puissant"),
		_joueur.base_automatique(false), _joueur.colonne_de_l_arme())
	_verifier(_joueur.capacite("coup_puissant")["degats"] == sans_talent["degats"],
		"Lame lourde (guerrier) ne compte pas en robe")
	_joueur.reinitialiser()


# Tous les talents sont faits : l'un d'eux redevient « Bientôt » le temps du test.
func _annoncer_bientot(id: String, oui: bool) -> void:
	_talents.talent(id)["pret"] = not oui


func _tester_bientot() -> void:
	print("-- « Bientôt » --")
	_verifier(_talents.talents().all(Talents.est_pret), "tous les talents de l'arbre sont dans le jeu")
	_annoncer_bientot("geant", true)
	_perso.gagner_niveaux(59)
	_fournir()
	var refuses := 0
	var attendus := 0
	var noms: Array = []
	for t: Dictionary in _talents.talents():
		if Talents.est_pret(t):
			continue
		attendus += 1
		noms.append(t["nom"])
		if TENUES.has(t["branche"]):
			_joueur.equiper("torse", TENUES[t["branche"]])
		await _clic(_centre(_case(t["id"])))
		if _talents.rang(t["id"]) == 0 and _message().begins_with("Bientôt") and _case(t["id"])._rang.text == "Bientôt" \
				and _case(t["id"]).modulate.a < 1.0:
			refuses += 1
	_verifier(attendus > 0 and refuses == attendus, "%d talents grisés, aucun ne prend de point : %s" % [refuses, ", ".join(noms)])
	# Une branche se remplit jusqu'en bas sans eux.
	for b: String in ["tous"] + TENUES.keys():
		if TENUES.has(b):
			_joueur.equiper("torse", TENUES[b])
		var mis := _remplir(b)
		var prets := 0
		for t: Dictionary in _talents.talents(b):
			prets += Talents.rang_max(t) if Talents.est_pret(t) else 0
		_verifier(mis == prets, "%s : les %d points des talents prêts se mettent tous (%d)" % [b, prets, mis])
		_talents.vider()
	_annoncer_bientot("geant", false)
	_joueur.reinitialiser()


# --- Les effets ---------------------------------------------------------------

func _tester_effets() -> void:
	print("-- Les effets --")
	_perso.gagner_niveaux(59)
	_fournir()
	var vitesse: float = _corps.vitesse
	var mana := _perso.obtenir_mana_max()
	_remplir("tous")
	_verifier(is_equal_approx(_corps.vitesse, vitesse * 1.16), "Pied léger 4 : %.1f -> %.1f m/s" % [vitesse, _corps.vitesse])
	_talents.vider()
	_verifier(is_equal_approx(_corps.vitesse, vitesse), "repris : %.1f m/s" % _corps.vitesse)

	_joueur.equiper("torse", "cuirasse")
	var nu: Dictionary = _joueur.capacite("coup_puissant")
	_remplir("guerrier")
	var coup := Catalogue.obtenir_capacite("coup_puissant")
	var intact: Dictionary = coup.duplicate(true)
	var fort: Dictionary = _joueur.capacite("coup_puissant")
	_verifier(absi(fort["degats"] - roundi(nu["degats"] * 1.2 * 1.24)) <= 1 and is_equal_approx(fort["delai_recharge"], coup["delai_recharge"] * 0.68),
		"coup puissant : %d -> %d de base, recharge %.2f -> %.2f s" % [nu["degats"], fort["degats"], coup["delai_recharge"], fort["delai_recharge"]])
	_verifier(Catalogue.obtenir_capacite("coup_puissant") == intact, "le catalogue n'a pas bougé")
	_verifier(is_equal_approx(_joueur.capacite("blocage")["duree_blocage"], 3.0), "bouclier : 2 -> 3 s")
	var bulle: String = _hud.emplacements_sorts[0]._get_tooltip(Vector2.ZERO)
	await _images()
	bulle = _hud.emplacements_sorts[0]._get_tooltip(Vector2.ZERO)
	_verifier(str(_perso.degats_au_niveau(fort["degats"]) + _perso.bonus_de_degats()) in bulle,
		"la barre annonce les dégâts améliorés : %s" % bulle.replace("\n", " / "))
	_talents.vider()

	_joueur.equiper("torse", "cape_elfe")
	_joueur.inventaire.ajouter("arc")
	_joueur.equiper("arme", "arc")
	nu = _joueur.capacite("coup_puissant")
	_remplir("elfe")
	var tir := Catalogue.obtenir_capacite("tir_puissant")
	var mieux: Dictionary = _joueur.capacite("coup_puissant")
	_verifier(mieux["id"] == "tir_puissant" and absi(mieux["degats"] - roundi(nu["degats"] * 1.2 * 1.4)) <= 1 and mieux["portee"] == tir["portee"] + 10.0,
		"tir puissant : %d -> %d de base, %d -> %d m" % [nu["degats"], mieux["degats"], tir["portee"], mieux["portee"]])
	var auto: Dictionary = _combat.get_node("CoupAutomatique")._tir()
	_verifier(auto["degats"] == roundi(_joueur.base_automatique()) and is_equal_approx(_joueur.base_automatique(), _joueur.base_automatique(false) * 1.2) and auto["portee"] == 50.0 and is_equal_approx(_talents.valeur("tir_auto.intervalle", 1.0), 0.8),
		"tir automatique : %d de base, %d m, 20 %% d'attente en moins" % [auto["degats"], auto["portee"]])
	_verifier(_corps.get_node("Ciblage")._portee_des_sorts() == 50.0, "la cible se garde jusqu'à cette portée")
	_joueur.desequiper("arme")
	_talents.vider()

	_joueur.equiper("torse", "robe_magicien")
	var feu: Dictionary = _joueur.capacite("boule_de_feu")
	_remplir("mage")
	var brasier: Dictionary = _joueur.capacite("boule_de_feu")
	_verifier(brasier["rayon_explosion"] == feu["rayon_explosion"] + 2.0 and brasier["degats_explosion"] == roundi(feu["degats_explosion"] * 1.4)
		and is_equal_approx(brasier["incantation_s"], feu["incantation_s"] * 0.68) and brasier["cout_mana"] == roundi(feu["cout_mana"] * 0.84),
		"boule de feu : rayon %.0f -> %.0f m, incantation %.2f -> %.2f s, %d -> %d mana" % [feu["rayon_explosion"], brasier["rayon_explosion"],
		feu["incantation_s"], brasier["incantation_s"], feu["cout_mana"], brasier["cout_mana"]])
	_verifier(_perso.obtenir_mana_max() == roundi(mana * 1.4), "mana %d -> %d" % [mana, _perso.obtenir_mana_max()])
	_joueur.desequiper("torse")
	if _melange:
		_verifier(_perso.obtenir_mana_max() == roundi(mana * 1.4) and _joueur.capacite("boule_de_feu") == brasier, "robe ôtée : rien ne change")
	else:
		_verifier(_perso.obtenir_mana_max() == mana and _joueur.capacite("boule_de_feu") == feu, "robe ôtée : tout redevient normal")
	_joueur.reinitialiser()


# De vrais coups, donnés et reçus.
func _tester_coups() -> void:
	print("-- En combat --")
	_hud._fermer_tous_les_panneaux()
	_fournir()
	var groupe := _scene.get_node("Ennemis")
	for e in groupe.get_children():
		e.set_physics_process(false)
	_ennemi = groupe.get_child(0)
	_perso.gagner_niveaux(59)
	_joueur.equiper("torse", "cuirasse")
	# Après les niveaux : sa vie les suit.
	_ennemi.personnage.definir_pv_max(100000)
	_ennemi.personnage.definir_pv(100000)
	var avant := await _degats_du_coup("coup_puissant")
	var auto_avant := await _degats_automatiques()
	var recu_avant := await _degats_recus()
	_remplir("guerrier")
	var attendu: int = _joueur.degats_du_sort(_joueur.capacite("coup_puissant")["degats"], {}, _combat.bonus_degats)
	var apres := await _degats_du_coup("coup_puissant")
	var auto_apres := await _degats_automatiques()
	var recu_apres := await _degats_recus()
	_verifier(avant > 0 and apres > avant and apres == attendu,
		"un vrai coup puissant : %d -> %d" % [avant, apres])
	_verifier(auto_avant > 0 and absi(auto_apres - roundi(auto_avant * 1.2)) <= 1,
		"la frappe automatique : %d -> %d" % [auto_avant, auto_apres])
	_verifier(recu_avant > 0 and absi(recu_apres - roundi(recu_avant * 0.9 * 0.84)) <= 1,
		"1000 dégâts en cuirasse : %d -> %d reçus" % [recu_avant, recu_apres])
	_joueur.reinitialiser()


func _degats_du_coup(id: String) -> int:
	_combat.get_node("CoupAutomatique")._attente = 60.0
	await _face_a_l_ennemi()
	_combat._recharges.clear()
	var pv: int = _ennemi.personnage.obtenir_pv()
	_combat.lancer(id)
	for i in 90:
		await physics_frame
	return pv - _ennemi.personnage.obtenir_pv()


func _degats_automatiques() -> int:
	await _face_a_l_ennemi()
	var auto: Node = _combat.get_node("CoupAutomatique")
	var pv: int = _ennemi.personnage.obtenir_pv()
	auto._attente = 0.0
	for i in 5:
		await physics_frame
	auto._attente = 60.0
	for i in 30:
		await physics_frame
	return pv - _ennemi.personnage.obtenir_pv()


func _degats_recus() -> int:
	_perso.restaurer_tout()
	var pv := _perso.obtenir_pv()
	_combat.recevoir_degats(1000)
	return pv - _perso.obtenir_pv()


func _face_a_l_ennemi() -> void:
	_ennemi.global_position = _corps.global_position + _corps.devant() * 1.8
	_ennemi.reset_physics_interpolation()
	for i in 3:
		await physics_frame
	_corps.get_node("Ciblage").choisir(_ennemi)


# La vie des boss vient de la barre de référence : ni la barre du joueur, ni ses
# talents ne la changent. Un talent de dégâts raccourcit donc le combat.
func _tester_boss() -> void:
	print("-- La vie des boss --")
	_perso.gagner_niveaux(59)
	_fournir()
	_joueur.equiper("torse", "robe_magicien")
	var cethiel := VieSelonNiveau.vie_pour(_corps, 120.0, "rare")
	var dragon := VieSelonNiveau.vie_dragon(_corps, "rare")
	_remplir("tous")
	_remplir("mage")
	_verifier(VieSelonNiveau.vie_pour(_corps, 120.0, "rare") == cethiel and VieSelonNiveau.vie_dragon(_corps, "rare") == dragon,
		"arbre vide ou plein : Cethiel %d PV, dragon %d PV" % [cethiel, dragon])
	_joueur.reinitialiser()


# --- Sauvegarde et mort -------------------------------------------------------

func _tester_sauvegarde() -> void:
	print("-- La sauvegarde --")
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var ancien_chemin: String = sauvegarde.chemin
	sauvegarde.chemin = CHEMIN
	_perso.gagner_niveaux(19)
	_fournir()
	_joueur.equiper("torse", "robe_magicien")
	_talents.mettre("foudre")
	_perso.sorts.deplacer_dans_barre(0, "foudre")
	var mage := _barre()
	_joueur.equiper("torse", "cuirasse")
	for i in 4:
		_talents.mettre("vigueur")
	_perso.restaurer_tout()
	var pv := _perso.obtenir_pv()
	sauvegarde.sauvegarder(Vector3.ZERO, _joueur)
	var relu := Joueur.new()
	_verifier(sauvegarde.charger(relu)["reussite"] and relu.talents.vers_dictionnaire() == _talents.vers_dictionnaire(),
		"les points sont relus %s" % [relu.talents.vers_dictionnaire()])
	_verifier(relu.personnage.obtenir_pv() == pv and relu.personnage.obtenir_pv_max() == pv,
		"la vie aussi, talent compris : %d / %d" % [relu.personnage.obtenir_pv(), relu.personnage.obtenir_pv_max()])
	_verifier(relu.personnage.sorts.obtenir_barre() == _barre(), "et la barre %s" % [_barre()])
	relu.equiper("torse", "robe_magicien")
	_verifier(relu.personnage.sorts.obtenir_barre() == mage, "la robe remise après coup : la barre du mage %s" % [mage])
	relu.free()

	var neuf: Dictionary = _joueur.vers_dictionnaire()
	_annoncer_bientot("geant", true)
	for cas in [["d'avant les talents", null], ["abîmés", "?"], ["d'un talent disparu", {"rangs": {"inconnu": 3.0}}],
			["d'un talent « Bientôt »", {"rangs": {"geant": 1.0}}],
			["dans une rangée fermée", {"rangs": {"pied_leger": 1.0}}], ["mal écrits", {"rangs": 3, "barres": [1]}]]:
		var donnees := neuf.duplicate(true)
		donnees.erase("talents")
		if cas[1] != null:
			donnees["talents"] = cas[1]
		_joueur.charger_dictionnaire(donnees)
		_verifier(_talents.points_mis() == 0 and _talents.points_restants() == 20 and "blocage" in _barre(),
			"points %s : arbre vide, 20 points à placer" % cas[0])
	_annoncer_bientot("geant", false)
	_joueur.reinitialiser()
	_perso.gagner_niveaux(3)
	_talents.charger_dictionnaire({"rangs": {"vigueur": 99.0}})
	_verifier(_talents.rang("vigueur") == 4, "trop de rangs : ramenés au maximum")
	for fichier in [CHEMIN, CHEMIN + ".precedent"]:
		DirAccess.remove_absolute(fichier)
	sauvegarde.chemin = ancien_chemin
	_joueur.reinitialiser()


# --- Le message d'une partie d'avant l'arbre ----------------------------------

# Ses sorts partis de la barre ne doivent pas sembler perdus.
func _tester_annonce() -> void:
	print("-- Le message d'une partie d'avant les talents --")
	_hud._fermer_tous_les_panneaux()
	_perso.gagner_niveaux(22)
	await _images()
	_verifier(_talents.perdus.is_empty() and not _annonce().visible, "partie neuve : aucun message")

	var anciens: Array = Catalogue.obtenir_classe("mj")["capacites"]
	var ancienne: Dictionary = _joueur.vers_dictionnaire()
	ancienne.erase("talents")
	ancienne["cadeaux"] = []
	ancienne["personnage"]["sorts"] = {"connus": anciens.duplicate(), "barre": anciens.duplicate()}
	await _rouvrir(ancienne)
	print("        " + _annonce().texte.text.replace("\n", " / "))
	_verifier(_barre() == DEPART and _talents.perdus.size() == 2 and "foudre" in _talents.perdus
		and "lancer_poignards" in _talents.perdus, "deux sorts partis de la barre, et notés %s" % [_talents.perdus])
	_verifier(_annonce().is_visible_in_tree() and _annonce().texte.text == "23 points de talents à placer, touche N",
		"une seule ligne : « %s »" % _annonce().texte.text)
	await _verifier_sa_place()
	_hud._basculer_panneau(_hud.panneau_talents)
	await _images()
	var foudre := _case("foudre")
	_verifier(["foudre", "lancer_poignards"].all(func(id: String) -> bool:
		return _case(id)._rang.text == "À reprendre" and _case(id).modulate.a == 1.0) and _case("vigueur")._rang.text == "0 / 4",
		"dans la fenêtre, les deux sorts portent « À reprendre », et eux seuls")
	_verifier(_bulle_dit(foudre, ["Tu savais ce sort", "Clic gauche : mettre un point"] if _melange
		else ["Tu savais ce sort", "Il faut porter : Robe de magicien", "sac est plein"]),
		"le détail est sur le sort : %s" % foudre._get_tooltip(Vector2.ZERO).replace("\n", " / "))
	_verifier(_hud.panneau_talents._entetes["mage"][1].text == ("Toujours active" if _melange else "Robe de magicien : ton sac est plein"),
		"robe pas encore reçue, sous le nom de la branche : « %s »" % _hud.panneau_talents._entetes["mage"][1].text)
	_hud._fermer_tous_les_panneaux()
	_joueur.cadeaux = TENUES.values()
	_joueur.inventaire.ajouter("robe_magicien")
	await _images()
	_verifier(not _bulle_dit(foudre, ["sac est plein"]) and _bulle_dit(foudre, ["Robe de magicien"]) != _melange, "robe reçue : il ne parle plus du sac")

	_hud._basculer_panneau(_hud.panneau_talents)
	await _images()
	_verifier(not _annonce().visible, "l'arbre ouvert : il se retire")
	_talents.mettre("lancer_poignards")
	_hud._fermer_tous_les_panneaux()
	await _images()
	_verifier(_annonce().visible and _dit(["22 points"]) and not _bulle_dit(_case("lancer_poignards"), ["Tu savais"])
		and _bulle_dit(_case("foudre"), ["Tu savais"]), "un sort repris : il ne reste que l'autre")
	_annonce()._process(_annonce().DUREE)
	_verifier(not _annonce().visible, "il part seul après %d s" % _annonce().DUREE)

	# Quittée ainsi puis rouverte : ce qui reste à reprendre est dans la partie.
	var quittee: Dictionary = JSON.parse_string(JSON.stringify(_joueur.vers_dictionnaire()))
	await _rouvrir(quittee)
	_verifier(_annonce().visible and _talents.perdus == ["foudre"], "il revient à l'ouverture suivante %s" % [_talents.perdus])
	_joueur.equiper("torse", "robe_magicien")
	_talents.mettre("foudre")
	await _images()
	_verifier("foudre" in _barre() and _talents.perdus.is_empty() and not _annonce().visible, "tout est repris : plus de message")
	_talents.reprendre("foudre")
	await _rouvrir(_joueur.vers_dictionnaire())
	_verifier(not _annonce().visible and not _joueur.vers_dictionnaire()["talents"].has("perdus"),
		"un point repris exprès ne le ramène pas, même en rouvrant")

	# Plus de point : il n'y a plus rien à lui conseiller.
	_joueur.reinitialiser()
	_perso.gagner_niveaux(3)
	var petite: Dictionary = _joueur.vers_dictionnaire()
	petite.erase("talents")
	petite["personnage"]["sorts"] = {"connus": DEPART.filter(func(id: String) -> bool: return id != "") + ["foudre"], "barre": DEPART}
	await _rouvrir(petite)
	_verifier(_talents.perdus == ["foudre"] and _annonce().visible and _dit(["4 points de talents"]),
		"seul ce que ce héros savait est à reprendre %s" % [_talents.perdus])
	for i in 4:
		_talents.mettre("vigueur")
	await _rouvrir(_joueur.vers_dictionnaire())
	_verifier(_talents.points_restants() == 0 and not _annonce().visible, "tous les points placés ailleurs : plus de message")
	_perso.gagner_niveaux(1)
	await _rouvrir(_joueur.vers_dictionnaire())
	_verifier(not _annonce().visible, "un niveau de plus ne le ramène pas")
	_joueur.reinitialiser()
	await _images()


func _annonce() -> PanelContainer:
	return _hud.annonce_talents


func _dit(mots: Array) -> bool:
	return mots.all(func(m: String) -> bool: return m in _annonce().texte.text)


func _bulle_dit(case: Button, mots: Array) -> bool:
	return mots.all(func(m: String) -> bool: return m in case._get_tooltip(Vector2.ZERO))


# Comme à l'ouverture d'une partie : le joueur est relu, puis la carte arrive.
func _rouvrir(donnees: Dictionary) -> void:
	_joueur.charger_dictionnaire(donnees.duplicate(true))
	_hud._ajouter_les_talents(_talents)
	await _images()


# Lisible, entier à l'écran, et sans rien couvrir de ce qui sert à jouer.
func _verifier_sa_place() -> void:
	var place := _annonce().get_global_rect()
	var soucis := []
	if not _annonce().get_viewport_rect().encloses(place):
		soucis.append("sort de l'écran")
	for autre: Control in [_hud.get_node("Racine/BarreSorts"), _hud.barre_actions, _hud.get_node("Racine/BarreExperience")]:
		if place.intersects(autre.get_global_rect()):
			soucis.append("couvre " + autre.name)
	_verifier(soucis.is_empty() and _annonce().mouse_filter == Control.MOUSE_FILTER_IGNORE, "sa place : %s %s" % [place, soucis])


# Une vraie partie d'avant l'arbre, écrite sur le disque, au niveau 23 puis 60 : la
# barre d'alors, sans "talents" ni tenue.
func _tester_partie_d_avant() -> void:
	print("-- Une partie d'avant l'arbre --")
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var ancien: Array = [sauvegarde.chemin, sauvegarde.actif]
	sauvegarde.chemin = CHEMIN
	for niveau: int in [23, 60]:
		_joueur.reinitialiser()
		_perso.gagner_niveaux(niveau - 1)
		sauvegarde.sauvegarder(Vector3.ZERO, _joueur)
		var contenu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
		var avant: Dictionary = contenu["partie"]["joueur"]
		avant.erase("talents")
		avant["cadeaux"] = ["arbalete", "arc", "hache_bucheron", "pioche", "longue_vue"]
		var sorts := ["coup_puissant", "blocage", "dash", "lancer_poignards", "boule_de_feu", "foudre"]
		avant["personnage"]["sorts"] = {"connus": sorts, "barre": sorts}
		var fichier := FileAccess.open(CHEMIN, FileAccess.WRITE)
		fichier.store_string(JSON.stringify(contenu))
		fichier.close()
		_joueur.reinitialiser()
		sauvegarde.demarrer()
		_verifier(_perso.obtenir_niveau() == niveau and _talents.points_restants() == niveau and _talents.points_mis() == 0,
			"niveau %d : %d points à placer" % [_perso.obtenir_niveau(), _talents.points_restants()])
		_verifier(_barre() == DEPART and _talents.perdus == ["lancer_poignards", "foudre"],
			"la barre perd les poignards et la foudre, à reprendre ; le reste ne bouge pas %s" % [_barre()])
		_verifier(_talents.mettre("lancer_poignards") and "lancer_poignards" in _barre(), "un point : les poignards reviennent")
		_verifier((_talents.refus("foudre") == "") == _melange, "la foudre demande la robe, sauf si toutes les branches agissent")
		_scene.get_children().filter(func(n: Node) -> bool: return n.has_method("_fournir"))[0]._fournir()
		_verifier(_joueur.inventaire.possede("robe_magicien"), "la robe est donnée à l'ouverture")
		_joueur.equiper("torse", "robe_magicien")
		_verifier(_talents.mettre("foudre") and "foudre" in _barre(), "robe mise, un point : la foudre revient %s" % [_barre()])
	sauvegarde._minuterie.stop()
	sauvegarde.chemin = ancien[0]
	sauvegarde.actif = ancien[1]
	for fichier in [CHEMIN, CHEMIN + ".precedent"]:
		DirAccess.remove_absolute(fichier)
	_joueur.reinitialiser()


func _tester_mort() -> void:
	print("-- La mort --")
	_talents.mettre("vigueur")
	_joueur.reinitialiser()
	_verifier(_talents.points_mis() == 0 and _talents.points_restants() == 1, "« Tu es mort » : la partie neuve a un arbre vide")
	# L'autre réglage de mort : les niveaux perdus, la partie gardée.
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("niveaux_perdus_a_la_mort", true)
	_talents.mettre("vigueur")
	_combat.tuer(true)
	for i in 1200:
		await physics_frame
		if _perso.est_vivant() and _talents.points_mis() == 0:
			break
	_verifier(_perso.est_vivant() and _perso.obtenir_niveau() == 1 and _talents.points_mis() == 0 and _talents.points_restants() == 1,
		"une mort efface l'arbre : niveau %d, %d point mis, %d à placer" % [_perso.obtenir_niveau(), _talents.points_mis(), _talents.points_restants()])
	_perso.gagner_niveaux(9)
	for i in 4:
		_talents.mettre("vigueur")
	_perso.perdre_les_niveaux()
	_verifier(_talents.points_mis() == 0 and _talents.points_restants() == 1, "jamais plus de points que de niveaux")
	_joueur.reinitialiser()


# --- Le plan de la fenêtre ----------------------------------------------------

# Place, texte et couleurs de tout ce qui est montré : de quoi dessiner la
# fenêtre sans carte graphique.
func _dessiner_le_plan(chemin: String) -> void:
	root.size = Vector2i(1280, 720)
	_perso.gagner_niveaux(23)
	_fournir()
	_joueur.equiper("torse", "robe_magicien")
	for id in ["foudre", "feu_ardent", "feu_ardent", "feu_ardent", "feu_ardent", "grand_brasier", "esprit_clair", "esprit_clair",
			"lancer_poignards", "vigueur", "vigueur", "vigueur", "pied_leger"]:
		_talents.mettre(id)
	_joueur.equiper("torse", "cuirasse")
	for id in ["lame_lourde", "lame_lourde"]:
		_talents.mettre(id)
	_joueur.equiper("torse", "robe_magicien")
	_hud._fermer_tous_les_panneaux()
	await _touche(KEY_N)
	_verifier(_hud.panneau_talents.visible, "la fenêtre est ouverte pour le plan")
	var elements: Array = []
	for c: Control in _hud.get_node("Racine").find_children("*", "Control", true, false):
		if not c.is_visible_in_tree():
			continue
		var place := c.get_global_rect()
		var alpha := 1.0
		var parent: Node = c
		while parent is Control:
			alpha *= parent.modulate.a
			parent = parent.get_parent()
		var element := {"classe": c.get_class(), "nom": String(c.name), "alpha": alpha,
			"place": [place.position.x, place.position.y, place.size.x, place.size.y]}
		if c is Label or c is Button:
			element["texte"] = c.text
			element["taille"] = c.get_theme_font_size("font_size")
			element["couleur"] = c.get_theme_color("font_color").to_html()
		if c is Label:
			element["alignement"] = [c.horizontal_alignment, c.vertical_alignment]
			element["retour"] = c.autowrap_mode != TextServer.AUTOWRAP_OFF
		if c is Button and c.icon != null:
			element["icone"] = c.icon.resource_path
		if c is TextureRect and c.texture != null:
			element["icone"] = c.texture.resource_path
		var cadre := c.get_theme_stylebox("panel" if c is Panel else "normal")
		if (c is Panel or c is Button or c is Label) and cadre is StyleBoxFlat:
			element["fond"] = cadre.bg_color.to_html()
			element["bord"] = [cadre.border_color.to_html(), cadre.border_width_left]
		elements.append(element)
	FileAccess.open(chemin, FileAccess.WRITE).store_string(JSON.stringify(
		{"ecran": [_hud.get_node("Racine").size.x, _hud.get_node("Racine").size.y], "elements": elements}))
	print("plan écrit : ", elements.size(), " éléments")
	_joueur.reinitialiser()


# --- Outils -------------------------------------------------------------------

func _fournir() -> void:
	for id: String in TENUES.values():
		if not _joueur.inventaire.possede(id) and _perso.equipement.obtenir("torse") != id:
			_joueur.inventaire.ajouter(id)


# Met tout ce qui se laisse mettre dans une branche ; renvoie les points mis.
func _remplir(b: String) -> int:
	var encore := true
	while encore:
		encore = false
		for t: Dictionary in _talents.talents(b):
			while _talents.mettre(t["id"]):
				encore = true
	return _talents.points_mis(b)


func _barre() -> Array:
	return _perso.sorts.obtenir_barre()


func _case(id: String) -> Button:
	return _hud.panneau_talents.find_child("Talent_" + id, true, false)


func _message() -> String:
	return _hud.panneau_talents._message.text


func _centre(controle: Control) -> Vector2:
	return controle.get_global_rect().get_center()


func _souris(evenement: InputEventMouse, ou: Vector2) -> void:
	evenement.position = ou
	evenement.global_position = ou
	root.push_input(evenement, true)


func _bouton(ou: Vector2, appui: bool, lequel := MOUSE_BUTTON_LEFT) -> void:
	var evenement := InputEventMouseButton.new()
	evenement.button_index = lequel
	evenement.pressed = appui
	_souris(evenement, ou)


func _bouger(ou: Vector2, masque: int) -> void:
	var evenement := InputEventMouseMotion.new()
	evenement.button_mask = masque
	evenement.relative = Vector2(20, 20)
	_souris(evenement, ou)


func _clic(ou: Vector2, lequel := MOUSE_BUTTON_LEFT) -> void:
	_bouger(ou, 0)
	_bouton(ou, true, lequel)
	_bouton(ou, false, lequel)
	await _images()


func _glisser(de: Vector2, vers: Vector2) -> void:
	_bouger(de, 0)
	_bouton(de, true)
	_bouger(de + Vector2(20, -20), MOUSE_BUTTON_MASK_LEFT)
	_bouger(vers, MOUSE_BUTTON_MASK_LEFT)
	_bouton(vers, false)
	await _images()


func _touche(code: Key) -> void:
	for appui in [true, false]:
		var evenement := InputEventKey.new()
		evenement.physical_keycode = code
		evenement.keycode = code
		evenement.pressed = appui
		root.push_input(evenement)
	await _images()


func _images() -> void:
	for i in 3:
		await process_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
