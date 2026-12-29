extends SceneTree
## =============================================================================
## test_classes_jouables.gd — Choisir sa classe, et le Sicaire
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_classes_jouables.gd
## Sur une plateforme en l'air, loin de tout. Après « -- », le nom d'une ou plusieurs
## parties : seulement celles-là.

const Cartes := preload("res://scripts/cartes.gd")
const ClassesJouables := preload("res://scripts/classes_jouables.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const Accueil := preload("res://scripts/accueil.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const REGLAGES := "user://test_classes_reglages.cfg"
const CHEMIN := "user://test_classes_jouables.json"
const SOL := Vector3(0.0, 300.0, 0.0)
const SORTS := ["piqure", "detourner", "volte", "rouvrir_plaies"]


## Tient la place du module de journal (debug_log.gd) et garde ses lignes.
class FauxJournal extends Node:
	var lignes: Array = []

	func info(categorie: String, message: String) -> void:
		if categorie == "classe":
			lignes.append(message)


## Sur la plateforme, la carte des chemins est celle du sol, 300 m plus bas.
class SansChemin extends Node:
	func est_prete() -> bool:
		return false

	func chemin(_depart: Vector3, _arrivee: Vector3) -> PackedVector3Array:
		return PackedVector3Array()


var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _donnees: Node
var _perso: Personnage
var _poses: Array = []
var _sans_chemin := SansChemin.new()
var _journal := FauxJournal.new()
var _infliges := 0  # par ses capacités
var _en_tout := 0   # avec les coups automatiques


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Les classes jouables ===")
	ThemeInterface.chemin_reglages = REGLAGES
	DirAccess.remove_absolute(REGLAGES)
	_donnees = root.get_node("Joueur")
	_perso = _donnees.personnage
	_donnees.coup_donne.connect(func(_c: Node3D, sort: String, voulu: int, _p: int, _e: String, critique: bool) -> void:
		var degats := voulu / 2 if critique else voulu  # un critique double le coup
		_en_tout += degats
		if sort in SORTS:
			_infliges += degats)
	root.add_child(_journal)
	var demandees := OS.get_cmdline_user_args()
	for partie: Array in [["jeu", _eteint.bind("jeu"), "jeu"], ["jeanzantest", _eteint.bind("jeanzantest"), "jeanzantest"],
			["choix", _choisir, "essai"], ["piqure", _piqure, "essai"], ["rouvrir", _rouvrir, "essai"],
			["volte", _volte, "essai"], ["detourner", _detourner, "essai"], ["souffle", _souffle, "essai"],
			["ecran", _ecran, "essai"], ["degats", _degats, "essai"], ["fichier", _fichier, "essai"],
			["accueil", _accueil, "essai"]]:
		if not demandees.is_empty() and not partie[0] in demandees:
			continue
		if _scene == null or _scene.scene_file_path != Cartes.CARTES[partie[2]]["scene"]:
			await _ouvrir(partie[2])
		print("-- %s --" % partie[0])
		await partie[1].call()
	_sans_chemin.free()
	DirAccess.remove_absolute(CHEMIN)
	DirAccess.remove_absolute(REGLAGES)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	_poses.clear()
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin:
		await process_frame
	_scene = current_scene
	root.get_node("Debug")._modules["log"] = _journal
	_donnees.reinitialiser()
	await _images(5)
	if carte != "essai":
		return
	Catalogue.forcer_systeme("attaque_1_zone", false)  # on compte les coups d'un seul ennemi
	for nom in ["EvenementManche", "Essais/IlesVolantes", "Essais/DragonVolant", "Essais/BossDragon", "Ennemis"]:
		var noeud := _scene.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_boite(SOL + Vector3(0.0, -0.5, 0.0), Vector3(60.0, 1.0, 60.0))


func _boite(ou: Vector3, taille: Vector3) -> StaticBody3D:
	var corps := StaticBody3D.new()
	corps.collision_layer = 1
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	corps.add_child(forme)
	corps.position = ou
	_scene.add_child(corps)
	return corps


## Un ennemi qui regarde le héros. [param actif] : faux, il n'avance ni ne frappe.
func _poser(ecart: Vector3, id := "squelette_guerrier", actif := false) -> Node3D:
	var e: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = id
	e.position = SOL + ecart + Vector3.UP * 0.02
	_scene.add_child(e)
	e.reapparition = 0.0
	e._navigation = _sans_chemin
	e.pv_max = 1000000
	e.personnage.definir_pv_max(1000000)
	e.personnage.definir_pv(1000000)
	if not actif:
		e.vitesse = 0.001
		e.portee_attaque = 0.0
	e._regarder(SOL - e.position)
	_poses.append(e)
	return e


## Le héros au milieu de la plateforme, en pleine forme, dans la classe voulue.
func _vider(classe := "sicaire") -> void:
	for e in _poses:
		if is_instance_valid(e):
			e.free()
	_poses.clear()
	for touche in ["avancer", "reculer", "pas_gauche", "pas_droite"]:
		Input.action_release(touche)
	_perso.jouer_la_classe(classe)
	_perso.restaurer_tout()
	_combat.interrompre()
	_combat._recharges.clear()
	var etat := _joueur.get_node_or_null(Etourdissement.NOM)
	if etat != null:
		etat.free()
	_joueur.global_position = SOL + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = 0.0
	_journal.lignes.clear()
	await _images(5)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _secondes(s: float) -> void:
	await _images(roundi(s * 60.0))


# Une capacité, son geste et sa recharge terminés.
func _jouer(id: String) -> bool:
	var parti: bool = _combat.lancer(id)
	await _secondes(1.0)
	return parti


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _a_ecrit(debut: String) -> bool:
	return _journal.lignes.any(func(ligne: String) -> bool: return ligne.begins_with(debut))


# --- Les deux autres cartes ----------------------------------------------------

func _eteint(carte: String) -> void:
	var barre: Array = _perso.sorts.obtenir_barre()
	var mana := _perso.obtenir_mana_max()
	var vie := _perso.obtenir_pv_max()
	_perso.jouer_la_classe("sicaire")
	await _images(5)
	_verifier(not ClassesJouables.actif() and _scene.get_node("Player/CombatJoueur").classe == null,
		"%s : système éteint, aucune classe posée" % carte)
	_verifier(_perso.sorts.obtenir_barre() == barre and _perso.obtenir_mana_max() == mana and _perso.obtenir_pv_max() == vie,
		"%s : même demandée, elle ne change ni la barre, ni la mana, ni la vie" % carte)
	_perso.jouer_la_classe("")
	Catalogue.forcer_systeme(ClassesJouables.SYSTEME, true)
	_verifier(carte == "jeu" or not ClassesJouables.actif() or Catalogue.systeme_actif("arbre_talents"),
		"%s : sans arbre de talents, pas de classe" % carte)
	Catalogue.forcer_systeme(ClassesJouables.SYSTEME, false)


# --- Choisir -------------------------------------------------------------------

func _choisir() -> void:
	await _vider("")
	var barre: Array = _perso.sorts.obtenir_barre()
	var mana := _perso.obtenir_mana_max()
	var vie := _perso.obtenir_pv_max()
	_verifier(barre.slice(0, 3) == ["coup_puissant", "blocage", "dash"] and "boule_de_feu" in barre and _combat.classe == null,
		"sans choix : le héros d'avant, barre %s" % [barre])
	_perso.sorts.deplacer_dans_barre(3, "coup_puissant")
	var rangee: Array = _perso.sorts.obtenir_barre()

	_verifier("Sicaire" in Commandes.executer("/classe sicaire"), "/classe sicaire")
	await _images(3)
	_verifier(_perso.sorts.obtenir_barre().slice(0, 4) == SORTS and _combat.classe != null,
		"Sicaire : barre %s" % [_perso.sorts.obtenir_barre()])
	_verifier(_perso.obtenir_mana_max() == 100 and _perso.obtenir_mana() == 100 and _perso.obtenir_pv_max() == roundi(vie * 0.9),
		"100 de souffle, vie %d -> %d" % [vie, _perso.obtenir_pv_max()])
	_verifier(_a_ecrit("jouée : Sicaire"), "la classe est écrite au journal")
	_perso.gagner_niveaux(4)
	_verifier(_perso.obtenir_mana_max() == 100, "le souffle ne grandit pas avec le niveau")
	_verifier("dort" in _donnees.talents.refus("lame_lourde") or _donnees.talents.talent("lame_lourde").is_empty(),
		"branche du chevalier : %s" % _donnees.talents.refus("lame_lourde"))
	_verifier(_donnees.talents.mettre("vigueur"), "« Pour tous » reste ouvert")

	_perso.sorts.deplacer_dans_barre(0, "volte")
	var la_sienne: Array = _perso.sorts.obtenir_barre()
	Commandes.executer("/classe heros")
	await _images(3)
	_verifier(_perso.sorts.obtenir_barre() == rangee and _combat.classe == null and _perso.obtenir_mana_max() > mana - 1,
		"retour au héros : sa barre comme il l'avait rangée, et sa mana")
	Commandes.executer("/classe sicaire")
	_verifier(_perso.sorts.obtenir_barre() == la_sienne, "le Sicaire retrouve la sienne aussi")
	_verifier("inconnue" in Commandes.executer("/classe roi"), "une classe inconnue est refusée")
	_perso.jouer_la_classe("jamais_vue")
	_verifier(_combat.classe == null and _perso.sorts.connait("coup_puissant"), "classe disparue du jeu : le héros d'avant")
	_donnees.reinitialiser()


# --- Les capacités --------------------------------------------------------------

func _piqure() -> void:
	await _vider()
	var e := _poser(Vector3(0.0, 0.0, 1.8))
	await _images(3)
	var classe: Node = _combat.classe
	_infliges = 0
	_verifier(await _jouer("piqure") and classe.plaies_de(e) == 1 and _infliges == _perso.degats_portes(36, _combat.bonus_degats, _perso.caracteristique_de(Catalogue.obtenir_capacite("piqure"))),
		"de face : 1 plaie, %d dégâts" % _infliges)
	_verifier(_perso.obtenir_mana() >= 85 and _perso.obtenir_mana() < 100, "15 de souffle dépensé, un peu revenu (%d)" % _perso.obtenir_mana())
	e.set_physics_process(false)  # sinon il se retourne au premier coup
	e._regarder(Vector3(0.0, 0.0, 1.0))
	_verifier(classe.dans_le_dos(e), "il tourne le dos")
	_verifier(await _jouer("piqure") and classe.plaies_de(e) == 3, "dans le dos : 2 de plus (%d)" % classe.plaies_de(e))
	for i in 3:
		await _jouer("piqure")
	_verifier(classe.plaies_de(e) == 5, "jamais plus de cinq (%d)" % classe.plaies_de(e))
	await _secondes(8.2)
	_verifier(classe.plaies_de(e) == 0, "refermées 8 s après la dernière")
	Catalogue.forcer_systeme("attaque_1_zone", true)
	_poser(Vector3(1.0, 0.0, 2.0))
	await _images(3)
	_infliges = 0
	await _jouer("piqure")
	var un_seul: int = _perso.degats_portes(36, _combat.bonus_degats, _perso.caracteristique_de(Catalogue.obtenir_capacite("piqure")))
	_verifier(_infliges == un_seul, "« attaque 1 en zone (test) » allumée : un seul ennemi touché quand même (%d)" % _infliges)
	Catalogue.forcer_systeme("attaque_1_zone", false)
	_donnees.personnage.equipement.equiper_objet("arme", "arc")
	_verifier(not _combat.lancer("piqure"), "pas de piqûre avec un arc")
	_donnees.reinitialiser()


func _rouvrir() -> void:
	await _vider()
	var e := _poser(Vector3(0.0, 0.0, 1.8))
	await _images(3)
	var classe: Node = _combat.classe
	var souffle := _perso.obtenir_mana()
	_verifier(not _combat.lancer("rouvrir_plaies") and _perso.obtenir_mana() == souffle
		and _combat.recharge_restante("rouvrir_plaies") == 0.0, "sans plaie : refusé, rien n'est dépensé")
	var plein: int = _perso.degats_portes(200, _combat.bonus_degats, _perso.caracteristique_de(Catalogue.obtenir_capacite("rouvrir_plaies")))
	var de_dos := float(Catalogue.obtenir_capacite("rouvrir_plaies")["facteur_de_dos"])
	for cas: Array in [[1, false, 0.2], [5, false, 1.0], [5, true, de_dos]]:
		await _vider()
		e = _poser(Vector3(0.0, 0.0, 1.8))
		e.set_physics_process(false)
		if cas[1]:
			e._regarder(Vector3(0.0, 0.0, 1.0))
		await _images(3)
		classe._plaies[e.get_instance_id()] = [e, cas[0], 8.0]
		_infliges = 0
		_combat.lancer("rouvrir_plaies")
		await _secondes(0.4)
		var effets := _scene.find_children("PlaiesRouvertes*", "Node3D", true, false)
		_verifier(effets.size() == 1 and effets[0].find_children("*", "MeshInstance3D", true, false).size() == cas[0],
			"une entaille par plaie (%d)" % cas[0])
		await _secondes(1.2)
		_verifier(absi(_infliges - roundi(plein * cas[2])) <= 1 and classe.plaies_de(e) == 0,
			"%d plaie(s)%s : %d dégâts sur %d" % [cas[0], " dans le dos" if cas[1] else "", _infliges, plein])
	_verifier(_scene.find_children("PlaiesRouvertes*", "Node3D", true, false).is_empty(), "l'effet s'efface")
	_verifier(_a_ecrit("5 plaies rouvertes sur"), "écrit au journal : %s" % [_journal.lignes])


func _volte() -> void:
	for depart: Vector3 in [Vector3(0.0, 0.0, 5.0), Vector3(3.0, 0.0, 12.0), Vector3(-1.0, 0.0, 1.5)]:
		await _vider()
		var e := _poser(depart, "squelette_guerrier", true)
		await _images(3)
		_joueur.get_node("Ciblage").choisir(e)  # sans cible désignée, elle ne vise qu'à 9 m
		var place := e.global_position
		_verifier(_combat.lancer("volte"), "volte à %.1f m" % depart.length())
		await _secondes(0.6)
		var ecart: float = Vector2(_joueur.global_position.x - e.global_position.x, _joueur.global_position.z - e.global_position.z).length()
		_verifier(_combat.classe.regard(e).dot(_combat.classe._vers(e)) > 0.8 and ecart < 2.6,
			"à %.1f m derrière lui, il ne s'est pas retourné" % ecart)
		_verifier(e.global_position.distance_to(place) < 0.3, "il n'a pas bougé, surpris")
		await _secondes(0.8)
		_verifier(_combat.classe.regard(e).dot(_combat.classe._vers(e)) < 0.0, "puis il fait face")
	_verifier(_a_ecrit("volte dans le dos de squelette"), "écrite au journal")

	# Son coup part dans le vide quand on passe derrière.
	await _vider()
	var frappeur := _poser(Vector3(0.0, 0.0, 1.6), "squelette_guerrier", true)
	for i in 300:
		await physics_frame
		if frappeur._impact_dans >= 0.0:
			break
	var vie := _perso.obtenir_pv()
	_combat._recharges.clear()
	_combat.lancer("volte")
	await _secondes(0.7)
	_verifier(_perso.obtenir_pv() >= vie, "elle évite le coup déjà levé")

	# Un mur à droite, puis des deux côtés, puis le vide derrière la cible.
	await _vider()
	var cible := _poser(Vector3(0.0, 0.0, 5.0))
	var mur := _boite(SOL + Vector3(2.0, 1.5, 6.0), Vector3(1.6, 3.0, 5.0))
	await _images(3)
	_combat.lancer("volte")
	await _secondes(0.7)
	_verifier(_joueur.global_position.z > cible.global_position.z + 0.8, "un mur d'un côté : elle passe de l'autre")
	await _vider()
	cible = _poser(Vector3(0.0, 0.0, 5.0))
	var autre := _boite(SOL + Vector3(-2.0, 1.5, 6.0), Vector3(1.6, 3.0, 5.0))
	await _images(3)
	_combat.lancer("volte")
	await _secondes(0.7)
	_verifier(_a_ecrit("volte : esquive"), "des murs des deux côtés : une simple esquive (%s)" % [_journal.lignes])
	mur.free()
	autre.free()
	await _vider()
	_joueur.global_position = SOL + Vector3(0.0, 0.05, 25.0)
	cible = _poser(Vector3(0.0, 0.0, 29.0))
	cible._regarder(Vector3(0.0, 0.0, -1.0))
	await _images(3)
	_combat.lancer("volte")
	await _secondes(0.1)
	_verifier(not _a_ecrit("volte dans le dos"), "le vide derrière lui : elle n'y va pas")

	await _vider()
	_poser(Vector3(0.0, 0.0, 4.0))
	Input.action_press("pas_droite")
	await _images(3)
	var avant := _joueur.global_position
	_combat.lancer("volte")
	await _images(18)
	Input.action_release("pas_droite")
	var fait := _joueur.global_position - avant
	_verifier(absf(fait.x) > 5.0 and absf(fait.x) < 7.5 and absf(fait.z) < 0.5, "en courant de côté : esquive de %.1f m" % absf(fait.x))
	await _vider()
	_verifier(_combat.lancer("dash") and _combat.recharge_restante("volte") > 1.5 and _combat.recharge_restante("dash") > 1.5,
		"ce qui demande un dash (pilotes, salles des boss) fait une volte")

	# Les combats finaux demandent un dash : sans la volte, le Sicaire y resterait bloqué.
	await _vider()
	var gestes: Node = load("res://scripts/boss_final/terre/gestes.gd").new()
	_scene.add_child(gestes)
	gestes.suivre([_joueur])
	_combat.lancer("volte")
	await _images(3)
	_verifier(gestes.esquive(_joueur), "dans un combat final, la volte compte comme un dash")
	gestes.free()

	# Système « combats_dynamiques » : une touche peut être retenue 0,35 s, mais pas elle.
	await _vider()
	_combat.lancer("detourner")
	await _secondes(0.6)
	_verifier(_combat.bouclier_leve() and _combat.lancer_case(2) and _combat.recharge_restante("volte") > 1.5,
		"touche 3 à la fin d'une garde : elle part tout de suite")
	await _vider()
	_combat.lancer("piqure")
	await _images(2)
	_combat.lancer_case(2)
	await _secondes(0.3)
	_verifier(_combat.recharge_restante("volte") > 1.5, "touche 3 en plein coup : elle part dès qu'il a porté")


func _detourner() -> void:
	await _vider()
	_perso.definir_mana(20)
	_combat._recharges["volte"] = 1.8
	var vie := _perso.obtenir_pv()
	_verifier(_combat.lancer("blocage") and _combat.bouclier_leve(), "« blocage » lève la garde du Sicaire")
	_combat.recevoir_degats(500)
	_combat.recevoir_degats(500)
	_combat.tuer()
	_verifier(_perso.obtenir_pv() == vie, "coup, coup, et mort en un coup : tout est paré")
	_verifier(_perso.obtenir_mana() >= 60 and _perso.obtenir_mana() <= 61, "une garde ne paie qu'une fois : %d de souffle" % _perso.obtenir_mana())
	_verifier(_combat.recharge_restante("volte") == 0.0, "la volte est prête")
	var e := _poser(Vector3(0.0, 0.0, 1.8))
	_verifier(_combat.classe.dans_le_dos(e), "ses coups comptent comme dans le dos, même de face")
	await _secondes(0.85)
	_verifier(not _combat.bouclier_leve() and _perso.obtenir_pv() == vie, "la garde retombe après 0,8 s")
	_combat.recevoir_degats(10)
	_verifier(_perso.obtenir_pv() < vie, "sans garde, il est blessé")
	await _secondes(1.6)
	_verifier(not _combat.classe.dans_le_dos(e), "puis il faut de nouveau son dos")
	await _secondes(1.6)
	_verifier(_combat.recharge_restante("blocage") == 0.0 and _combat.lancer("detourner"), "prête de nouveau après 3 s")
	_verifier(_a_ecrit("coup détourné : +40"), "écrit au journal : %s" % [_journal.lignes])


func _souffle() -> void:
	await _vider()
	var regeneration := Regeneration.new()
	regeneration.personnage = _perso
	_perso.definir_mana(0)
	regeneration.signaler_combat()
	regeneration.avancer_temps(4.0)
	var en_combat := _perso.obtenir_mana()
	regeneration.avancer_temps(1.0)
	_perso.definir_mana(0)
	regeneration.avancer_temps(2.0)
	var ressource := ClassesJouables.ressource("sicaire")
	_verifier(en_combat == int(ressource["par_seconde_en_combat"] * 4) and _perso.obtenir_mana() == int(ressource["par_seconde"] * 2),
		"%d en 4 s de combat, %d en 2 s au repos" % [en_combat, _perso.obtenir_mana()])
	regeneration.free()
	_perso.definir_mana(0)
	_verifier(_combat.lancer("detourner"), "à sec, il peut encore parer")
	await _secondes(1.0)
	_perso.definir_mana(0)
	_verifier(_combat.lancer("volte") and not _combat.lancer("piqure"), "et esquiver, pas attaquer")


# --- L'écran --------------------------------------------------------------------

func _ecran() -> void:
	await _vider()
	var hud: Node = _scene.get_node("Hud")
	var souffle := Color("#a8905c")
	var style: Node = _scene.get_node("ThemeInterface")
	for id: String in ["bois", "pierre", "sobre", "fer"]:  # le fer en dernier : celui de départ
		style.choisir(id)
		await process_frame
		var barre: StyleBox = hud.barre_mana.get_theme_stylebox("fill")
		var couleur: Color = barre.modulate_color if barre is StyleBoxTexture else barre.bg_color
		_verifier(is_equal_approx(couleur.h, souffle.h) and absf(couleur.s - souffle.s) < 0.01
			and (barre is StyleBoxTexture) == (id == "fer"), "style « %s » : la barre a la couleur du souffle" % id)
	_verifier(hud.etiquette_mana.text == "100 / 100", "et montre 100 / 100")
	var cases: Array = hud.emplacements_sorts
	_verifier(cases[0].etiquette_info.text == "15 souffle" and cases[1].etiquette_info.text == "",
		"cases : « %s », et rien pour un geste gratuit" % cases[0].etiquette_info.text)
	_verifier(cases.slice(0, 4).all(func(c: Node) -> bool: return c.image_icone.texture != null), "chaque sort a son icône")
	var detail: String = cases[0].sort_actuel["detail"].call()
	_verifier("plaie" in detail and not "{" in detail and "Dégâts" in detail, "info-bulle : %s" % detail.replace("\n", " / "))
	var e := _poser(Vector3(0.0, 0.0, 1.8))
	_joueur.get_node("Ciblage").choisir(e)
	_combat.classe._plaies[e.get_instance_id()] = [e, 3, 8.0]
	await process_frame
	await process_frame
	var signes: HBoxContainer = _combat.classe._signes
	var pleins := signes.get_children().filter(func(g: TextureRect) -> bool: return g.modulate.r > 0.5).size()
	_verifier(signes.is_visible_in_tree() and signes.get_child_count() == 5 and pleins == 3, "3 gouttes pleines sur 5 sous la vie de la cible")
	_perso.jouer_la_classe("")
	await _images(3)
	_verifier(not is_instance_valid(signes) and not hud.barre_mana.has_theme_stylebox_override("fill")
		and cases[0].etiquette_info.text.ends_with(" mana"), "retour au héros : ni gouttes, ni souffle")


# --- Les dégâts -----------------------------------------------------------------

func _degats() -> void:
	for id: String in ["piqure", "rouvrir_plaies"]:
		var fiche := Catalogue.obtenir_capacite(id)
		_verifier(RegleDegats.dans_la_regle(fiche), "%s : base %d, la règle dit %.1f" % [id, fiche["degats"], RegleDegats.attendu(fiche)])
	# Une minute contre un ennemi qui ne meurt pas. Un pilote sans parade : cinq plaies,
	# puis « Rouvrir » dans le dos, en passant derrière dès que la volte est prête.
	await _vider()
	var e := _poser(Vector3(0.0, 0.0, 1.8))
	await _images(3)
	_joueur.get_node("Ciblage").choisir(e)
	_infliges = 0
	_en_tout = 0
	for i in 3600:
		var derriere: bool = _combat.classe.dans_le_dos(e)
		if _combat.classe.plaies_de(e) == 5 and _combat.recharge_restante("rouvrir_plaies") == 0.0 \
				and (derriere or _combat.recharge_restante("volte") > 0.5):
			_combat.lancer("rouvrir_plaies")
		elif not derriere and _combat.recharge_restante("volte") == 0.0:
			_combat.lancer("volte")
		elif _combat.recharge_restante("piqure") == 0.0:
			_combat.lancer("piqure")
		await physics_frame
	var sicaire := _en_tout / 60.0
	# Ce que ferait un joueur sans faute avec le héros sur qui les combats sont réglés.
	var possible: Vector2 = VieSelonNiveau.possible(_joueur, 60.0, 1.0, "")
	var heros := (possible.x + possible.y) / 60.0
	print("[INFO] par seconde : Sicaire %.0f sans parer, dont %.0f par ses capacités ; héros de référence sans faute %.0f (rapport %.2f)" % [
		sicaire, _infliges / 60.0, heros, sicaire / heros])
	_verifier(sicaire > heros * 0.8 and sicaire < heros * 1.2, "ses dégâts valent ceux du héros sur qui les combats sont réglés, à 20 % près")


# --- Le fichier de partie --------------------------------------------------------

func _fichier() -> void:
	await _vider("")
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var ancien: String = sauvegarde.chemin
	sauvegarde.chemin = CHEMIN
	_donnees.reinitialiser()
	_perso.gagner_niveaux(6)
	sauvegarde.sauvegarder(Vector3.ZERO, _donnees)
	var ecrit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	_verifier(not ecrit["compte"].has("classe_jouee"), "sans classe, rien de nouveau dans le fichier")
	var barre: Array = _perso.sorts.obtenir_barre()
	sauvegarde.demarrer()
	_verifier(_perso.classe_jouee == "" and _perso.obtenir_niveau() == 7 and _perso.sorts.obtenir_barre() == barre,
		"une partie d'avant s'ouvre avec le héros d'avant")

	_perso.jouer_la_classe("sicaire")
	_perso.sorts.deplacer_dans_barre(0, "volte")
	_perso.definir_mana(37)
	barre = _perso.sorts.obtenir_barre()
	sauvegarde.sauvegarder(Vector3.ZERO, _donnees)
	sauvegarde.fermer_carte()
	_verifier(_perso.classe_jouee == "", "quitter la carte n'en laisse rien en mémoire")
	sauvegarde.demarrer()
	_verifier(_perso.classe_jouee == "sicaire" and _perso.sorts.obtenir_barre() == barre and _perso.obtenir_mana() == 37
		and _perso.obtenir_niveau() == 7, "relu : Sicaire, sa barre, 37 de souffle, niveau 7")

	sauvegarde.actif = true
	_verifier(sauvegarde.perdre_la_partie(Vector3.ZERO), "mort : tout est perdu")
	sauvegarde.fermer_carte()
	sauvegarde.demarrer()
	_verifier(_perso.classe_jouee == "sicaire" and _perso.obtenir_niveau() == 1 and _perso.sorts.connait("piqure"),
		"sauf la classe choisie")

	# Une version du jeu sans les classes : le système éteint, le même fichier.
	sauvegarde.sauvegarder(Vector3.ZERO, _donnees)
	Catalogue.forcer_systeme(ClassesJouables.SYSTEME, false)
	sauvegarde.demarrer()
	_verifier(_perso.sorts.connait("coup_puissant") and not _perso.sorts.connait("piqure") and _perso.obtenir_mana_max() > 100,
		"système éteint : la même partie s'ouvre avec le héros d'avant")
	Catalogue.forcer_systeme(ClassesJouables.SYSTEME, true)

	for abime in [12.0, ["sicaire"], {"a": 1.0}]:
		var contenu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
		contenu["compte"]["classe_jouee"] = abime
		var f := FileAccess.open(CHEMIN, FileAccess.WRITE)
		f.store_string(JSON.stringify(contenu))
		f.close()
		sauvegarde.demarrer()
		_verifier(_perso.classe_jouee == "", "classe abîmée (%s) : le héros d'avant, la partie se lit" % [abime])

	sauvegarde.classe_demandee = "sicaire"
	sauvegarde.ouvrir_carte("essai")
	_verifier(_perso.classe_jouee == "sicaire" and sauvegarde.classe_demandee == null, "la classe demandée à l'accueil est prise, une fois")
	sauvegarde.fermer_carte()
	sauvegarde.chemin = ancien
	for nom in DirAccess.get_files_at("user://"):
		if nom.begins_with(CHEMIN.get_file()):
			DirAccess.remove_absolute("user://" + nom)


func _accueil() -> void:
	var f := FileAccess.open(CHEMIN, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 5, "compte": {"classe_jouee": "sicaire"}}))
	f.close()
	_verifier(Accueil.classe_enregistree(CHEMIN) == "sicaire" and Accueil.classe_enregistree("user://absent.json") == "",
		"l'accueil lit la classe de la partie")
	change_scene_to_file(Cartes.ACCUEIL)
	while current_scene == null or current_scene.scene_file_path != Cartes.ACCUEIL:
		await process_frame
	await _images(3)
	var choix: OptionButton = current_scene.choix_classe
	var noms := range(choix.item_count).map(func(i: int) -> String: return choix.get_item_text(i))
	_verifier(choix.is_visible_in_tree() and choix.item_count == 1 + ClassesJouables.toutes().size()
		and choix.get_selected_metadata() == "", "au choix sous la carte d'essai : %s" % [noms])
	choix.select(1)
	current_scene.choisir("jeu")
	_verifier(root.get_node("Sauvegarde").classe_demandee == null, "la carte de jeu n'en reçoit pas")
	while current_scene == null or current_scene.scene_file_path != Cartes.CARTES["jeu"]["scene"]:
		await process_frame
	change_scene_to_file(Cartes.ACCUEIL)
	while current_scene == null or current_scene.scene_file_path != Cartes.ACCUEIL:
		await process_frame
	current_scene.choix_classe.select(1)
	current_scene.choisir("essai")
	while current_scene == null or current_scene.scene_file_path != Cartes.CARTES["essai"]["scene"]:
		await process_frame
	await _images(3)
	_verifier(_perso.classe_jouee == "sicaire" and current_scene.get_node("Player/CombatJoueur").classe != null
		and _perso.sorts.obtenir_barre().slice(0, 4) == SORTS
		and current_scene.get_node("Player/CombatJoueur").classe._signes != null, "la carte d'essai s'ouvre avec le Sicaire")
