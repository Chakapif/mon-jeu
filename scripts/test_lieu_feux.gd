extends SceneTree
## =============================================================================
## test_lieu_feux.gd — Les feux d'alarme : la torche, les bûchers, les gardes, la course
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lieu_feux.gd
##   … -- --seulement=pilote,maladroit --essais=0,3 --trace    (essais : du premier, combien)
## Le lieu entier est sur la vraie carte d'essai. Un pilote le gagne avec les vraies touches,
## un joueur maladroit le perd parfois. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const Pilote := preload("res://scripts/lieux/feux/pilote_feux.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Butin := preload("res://scripts/butin.gd")
const FICHE := "res://scripts/bdd/data/fiches_essais/lieu_feux.json"
const PARTIES := ["autres_cartes", "place", "touche", "torche", "bois", "etouffe", "gardes", "brule", "ronde", "mort", "pilote", "moyen", "maladroit", "journal"]
const NIVEAU := 10
const ARMES := {"arme": "epee", "bouclier": "ecu"}
const COUP := 400  # un vrai coup, avant son armure
const ESSAIS_DU_MALADROIT := 8
## Deux minutes visées pour le pilote. Avec cinq secondes contre le bois, il en met 82 à 86 :
## réglage provisoire, on cherche plus long sans que la course devienne impossible.
const DUREE_S := [75.0, 150.0]
const GRAINES_DU_PILOTE := [11, 7, 3]

var _joueur: CharacterBody3D
var _combat: Node
var _perso: Personnage
var _lieu: Node3D
var _porteur: Node
var _debug: Node
var _journal: Node
var _trace := false
var _essais := [0, ESSAIS_DU_MALADROIT]
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	var parties: Array = PARTIES
	for argument in OS.get_cmdline_user_args():
		_trace = _trace or argument == "--trace"
		if argument.begins_with("--essais="):
			_essais = Array(argument.get_slice("=", 1).split(",")).map(func(n: String) -> int: return int(n))
		if argument.begins_with("--seulement="):
			parties = Array(argument.get_slice("=", 1).split(","))
	root.get_node("Sauvegarde").actif = false
	_perso = root.get_node("Joueur").personnage
	_ouvrir_le_journal()
	if "autres_cartes" in parties:
		await _tester_autres_cartes()
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	await _ouvrir("essai")
	_lieu = Lieu.trouver(self, "feux")
	_verifier(_lieu != null, "carte d'essai : les feux existent")
	if _lieu != null:
		var navigation := Navigation.pour(_lieu)
		_verifier(await _attendre(navigation.est_prete, 60.0), "la carte des chemins est prête")
		_equiper()
		_porteur = Porteur.de(_joueur)
		for partie: String in parties:
			if partie != "autres_cartes":
				print("-- ", partie, " --")
				await call("_tester_" + partie)
	_fermer_le_journal()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------------------

func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _images(60)
	_joueur = current_scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_joueur.collision_mask &= ~Calques.DOME
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _attendre(quoi: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return false


# Le héros pour lequel les ennemis sont réglés (equipement_de_reference) : une pièce
# peu commune à son niveau à chaque emplacement, la plus solide.
func _equiper() -> void:
	var joueur := root.get_node("Joueur")
	_perso.gagner_niveaux(NIVEAU - _perso.obtenir_niveau())
	for emplacement in Catalogue.lister_emplacements():
		var id: String = ARMES.get(emplacement["id"], "")
		if id == "":
			var pieces := Catalogue.filtrer_objets(func(o) -> bool:
				return o["emplacement"] == emplacement["accepte"] and int(o["armure"]) > 0)
			if pieces.is_empty():
				continue
			pieces.sort_custom(func(a, b) -> bool: return int(a["armure"]) > int(b["armure"]))
			id = pieces[0]["id"]
		var cle := Butin.cle(id, "peu_commun", NIVEAU)
		joueur.inventaire.ajouter(cle, 1)
		_verifier(joueur.equiper(emplacement["id"], cle), "équipé : %s" % id)


func _bucher(rang: int) -> Node3D:
	return _lieu.buchers[rang]


## Près d'un bûcher, à [param ecart] mètres de son pied.
func _aller(rang: int, ecart := 2.6) -> void:
	var ou: Vector3 = _lieu._au_sol(_bucher(rang).global_position + Vector3(-ecart, 0.0, 0.0))
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = ou + Vector3.UP * 0.1
	_joueur.reset_physics_interpolation()


func _neuf() -> void:
	_perso.restaurer_tout()
	_combat._recharges.clear()
	_combat._bouclier = 0.0
	if _lieu.engage:
		_lieu.se_degager(Lieu.QUITTE)
	_lieu.memoire.clear()
	for bucher: Node3D in _lieu.buchers:
		if is_instance_valid(bucher.garde):
			bucher.garde.free()
		bucher.garde = null
	_lieu.passer_a("veille")
	_aller(int(_lieu.fiche["premier"]))
	await _images(20)


func _prendre() -> void:
	_bucher(int(_lieu.fiche["premier"])).get_node("ZoneACliquer").clic_droit()
	await _images(2)


# Les gardes hors du jeu, pour regarder le reste.
func _sans_gardes() -> void:
	for bucher: Node3D in _lieu.buchers:
		if is_instance_valid(bucher.garde):
			bucher.garde.free()
			bucher.garde = null


func _allumes() -> int:
	return _lieu.buchers.filter(func(b: Node3D) -> bool: return b.allume).size()


# --- Ce qui ne change pas -----------------------------------------------------------------------

func _tester_autres_cartes() -> void:
	print("-- autres_cartes --")
	for carte: String in ["jeu", "jeanzantest"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte].get("reglages", ""))
		await _ouvrir(carte)
		_verifier(not Catalogue.systeme_actif("lieu_feux"), "%s : système éteint" % carte)
		_verifier(Lieu.trouver(self, "feux") == null and _joueur.get_node_or_null("Porteur") == null,
			"%s : ni feux, ni porteur" % carte)
		_perso.restaurer_tout()
		_verifier(_combat.lancer("blocage") and _combat.bouclier_leve(), "%s : le bouclier se lève comme avant" % carte)


# --- La place et la torche --------------------------------------------------------------------------

func _tester_place() -> void:
	await _neuf()
	_verifier(_lieu.etape == "veille" and _allumes() == 1 and _bucher(1).allume, "un seul feu brûle")
	var bas := 0.0
	for i in _lieu.buchers.size():
		var h: float = _bucher(i).global_position.y
		print("  bûcher %d : %s, garde %s" % [i, _bucher(i).global_position.snapped(Vector3.ONE * 0.1), _bucher(i).garde != null])
		bas = h if i == 0 else minf(bas, h)
	_verifier(_bucher(1)._colonne.visible and not _bucher(0)._colonne.visible, "seul celui qui brûle a sa colonne de fumée")
	var arbres := current_scene.find_children("Tree*", "StaticBody3D", true, false).filter(func(a: Node3D) -> bool:
		return a.collision_layer != 0 and _lieu.buchers.any(func(b: Node3D) -> bool:
			return _lieu._a_plat(a.global_position, b.global_position) < float(_lieu.fiche["clairiere_m"])))
	_verifier(arbres.is_empty(), "aucun arbre contre un bûcher")
	_verifier(bas > 3.0, "tous sont sur des hauteurs, le plus bas à %.1f m" % bas)
	var gardes: Array = _lieu.buchers.filter(func(b: Node3D) -> bool: return b.garde != null)
	_verifier(gardes.size() == 3 and gardes.all(func(b: Node3D) -> bool:
		return b.garde.is_on_floor() and b.garde.global_position.distance_to(b.global_position) < 5.0), "trois gardes, debout près de leur feu")


# La vraie touche F, dès la première torche : le test n'a rien préparé, c'est au lieu de le faire.
func _tester_touche() -> void:
	await _neuf()
	_sans_gardes()
	_joueur.get_node("Porteur").free()
	await _images(10)
	await _appuyer_sur_f()
	_porteur = Porteur.de(_joueur)
	_verifier(_porteur.porte() == _lieu.torche and _lieu.etape == "course", "F prend la toute première torche")
	for allure: String in ["debout", "en courant"]:
		if allure == "en courant":
			Input.action_press("avancer")
		var bas := INF
		for i in 40:
			await physics_frame
			await process_frame
			bas = minf(bas, _lieu._image.flamme.global_position.y - _porteur._attache.global_position.y)
		_verifier(bas > 0.5, "%s, la flamme reste au-dessus du poing : %.2f m au moins" % [allure, bas])
	var penchee: Vector3 = _lieu._image.flamme.global_basis.y.normalized()
	_verifier(_lieu._image.flamme._feu.local_coords and penchee.y > 0.6 and penchee.dot(_joueur.devant()) < -0.2, "il court : la flamme reste au bout, couchée derrière lui")
	Input.action_release("avancer")
	await _appuyer_sur_f()
	_verifier(_porteur.porte() == null and _lieu.torche.libre(), "F la pose")


func _appuyer_sur_f() -> void:
	for presse: bool in [true, false]:
		var touche: InputEvent = InputMap.action_get_events("fouiller")[0].duplicate()
		touche.pressed = presse
		Input.parse_input_event(touche)
		await _images(6)


func _tester_torche() -> void:
	await _neuf()
	_sans_gardes()
	await _prendre()
	_verifier(_porteur.porte() == _lieu.torche and _lieu.engage and _lieu.etape == "course", "un clic sur le feu met la torche dans sa main")
	_aller(1, 20.0)
	await _images(60)
	_verifier(_lieu.reste < 19.5 and _lieu.reste > 18.0, "loin du feu, elle se consume : %.1f s" % _lieu.reste)
	var avant: float = _lieu.reste
	_combat.recevoir_degats(COUP, true, "test")
	await _images(3)
	_verifier(_lieu.reste < avant - 5.0, "un coup reçu lui coûte cher : %.1f s" % _lieu.reste)
	_perso.restaurer_tout()
	await _images(3)
	avant = _lieu.reste
	_combat.recevoir_degats(10, true, "test")
	await _images(3)
	_verifier(_lieu.reste > avant - 2.0, "une égratignure, presque rien : %.1f s" % _lieu.reste)
	_lieu.reste = 0.5
	await _images(40)
	_verifier(_lieu.reste <= 0.0 and not _lieu._image.flamme.allumee, "puis elle meurt")
	_aller(1)
	await _images(5)
	_verifier(_lieu.reste > 19.0 and _lieu._image.flamme.allumee, "un feu la ranime")


func _tester_bois() -> void:
	await _neuf()
	_sans_gardes()
	await _prendre()
	_aller(0)
	await _images(120)
	_verifier(_bucher(0).prise > 0.2 and not _bucher(0).allume, "contre le bois, il commence à prendre")
	_combat.recevoir_degats(COUP, true, "test")
	await _images(2)
	_verifier(_bucher(0).prise < 0.1, "un coup reçu, tout est à refaire")
	_verifier(await _attendre(func() -> bool: return _bucher(0).allume, 9.0), "puis il prend")
	_verifier(_bucher(0)._fumee.emitting, "et il fume")
	# De loin, lancée.
	_lieu.reste = 20.0
	var but: Vector3 = _bucher(4).global_position
	_aller(4, 9.0)
	await _images(5)
	_verifier(_porteur.lancer(but + Vector3(-1.4, 0.0, 0.0)), "lancée sur un autre bûcher")
	_verifier(await _attendre(func() -> bool: return _bucher(4).allume, 10.0), "il prend aussi")


func _tester_etouffe() -> void:
	await _neuf()
	await _prendre()
	_lieu._allumer(_bucher(5))
	_bucher(5).reste = 14.0
	await _images(60 * 8)
	_verifier(_bucher(5).allume and _bucher(5)._flamme.scale.x < 0.9, "son garde au calme, le feu faiblit")
	await _images(60 * 7)
	_verifier(not _bucher(5).allume and _lieu._allumes.size() == 1, "puis le garde l'étouffe")
	_lieu._allumer(_bucher(5))
	_bucher(5).reste = 2.0
	_bucher(5).garde.subir_degats(100000)
	await _images(200)
	_verifier(_bucher(5).allume, "garde mort, le feu tient")


func _tester_gardes() -> void:
	for rang: int in [2, 3, 5]:
		await _neuf()
		await _prendre()
		_aller(rang, 6.0)
		_lieu.reste = 20.0
		var garde: CharacterBody3D = _bucher(rang).garde
		var coup: Node = garde.get_node("CoupDeGarde")
		_verifier(await _attendre(func() -> bool: return coup.tombe_dans() < INF, 8.0), "%s annonce : %s" % [garde.id_pnj, coup.regles["nom"]])
		var pv := _perso.obtenir_pv()
		_joueur.global_position = _lieu._au_sol(garde.global_position + coup._sens * 4.0) + Vector3.UP * 0.1
		await _images(2)
		_verifier(coup.touche(_joueur.global_position), "le héros est dans la zone")
		await _attendre(func() -> bool: return coup.tombe_dans() == INF, 2.0)
		var perdu := float(pv - _perso.obtenir_pv()) / _perso.obtenir_pv_max()
		var voulu: float = coup.regles["degats_part"]
		_verifier(perdu > voulu * 0.5 and perdu < voulu * 1.4, "resté dessous, il perd %.0f %% (écrit : %.0f %%)" % [perdu * 100.0, voulu * 100.0])
		if coup.regles.get("souffle", false):
			await _images(2)
			_verifier(_lieu.reste <= 0.0, "et sa torche est soufflée")


# La torche lancée sur un garde, d'où rien n'est en travers.
func _tester_brule() -> void:
	await _neuf()
	await _prendre()
	var cible: CharacterBody3D = _bucher(3).garde
	var vie: int = cible.personnage.obtenir_pv()
	cible.set_physics_process(false)
	var libre := false
	for i in 12:
		_joueur.global_position = _lieu._au_sol(cible.global_position + Vector3.BACK.rotated(Vector3.UP, TAU * i / 12.0) * 5.0) + Vector3.UP * 0.1
		_joueur.reset_physics_interpolation()
		await _images(5)
		var arrivee: Vector3 = _porteur._chemin(cible.global_position)[-1]
		if arrivee.distance_to(cible.global_position) < 1.5:
			libre = true
			break
	_verifier(libre, "d'un côté au moins, rien n'arrête la torche")
	_lieu.reste = 20.0
	_verifier(_porteur.lancer(cible.global_position), "la torche part de sa main")
	await _attendre(func() -> bool: return _lieu.torche.libre(), 3.0)
	_verifier(cible.personnage.obtenir_pv() < vie and _lieu.regles.has("garde brûlé"), "la torche lancée sur un garde le brûle")


func _tester_ronde() -> void:
	await _neuf()
	_joueur.global_position = _lieu._au_sol(Vector3(60, 0, 60)) + Vector3.UP
	_lieu.passer_a("ronde")
	var garde: CharacterBody3D = _lieu._celui_de_la_ronde()
	var depart := garde.global_position
	_verifier(await _attendre(func() -> bool: return not _bucher(1).allume, 70.0), "un garde va étouffer le dernier feu, en %.0f s" % _lieu.depuis)
	_verifier(garde.global_position.distance_to(_bucher(1).global_position) < 7.0, "il y est allé à pied, depuis %.0f m" % depart.distance_to(_bucher(1).global_position))
	_verifier(await _attendre(func() -> bool: return _lieu.etape == "veille" and _bucher(1).allume, 40.0), "la braise reprend")
	_verifier(await _attendre(func() -> bool: return garde.global_position.distance_to(depart) < 4.0, 60.0), "et il est rentré")


func _tester_mort() -> void:
	await _neuf()
	await _prendre()
	_lieu._allumer(_bucher(0))
	_lieu._allumer(_bucher(4))
	await _images(5)
	_combat.tuer(true, "test")
	_verifier(await _attendre(func() -> bool: return _lieu.etape == "s_eteignent", 2.0), "le héros mort, les feux meurent")
	_verifier(await _attendre(func() -> bool: return not _bucher(4).allume, 2.0) and _bucher(0).allume, "le dernier allumé d'abord")
	_verifier(await _attendre(func() -> bool: return _lieu.etape == "veille", 8.0) and _allumes() == 1, "et il n'en reste qu'un")
	await _se_relever()


func _se_relever() -> void:
	await _attendre(_combat.est_vivant, 20.0)
	await _images(30)
	_perso.restaurer_tout()


# --- La courir en entier ----------------------------------------------------------------------------

## Renvoie [issue, secondes, part de vie qui reste, règles servies].
func _jouer(maladresse: float, graine: int) -> Array:
	await _neuf()
	_lieu.tirage.seed = graine
	var pilote := Pilote.new(_joueur, _lieu)
	pilote.maladresse = maladresse
	pilote.tirage.seed = graine
	var issue := ["temps écoulé"]
	var sur_fin := func(engage: bool, comment: String) -> void:
		if not engage:
			issue[0] = comment
	_lieu.engage_change.connect(sur_fin)
	var images := 0
	while issue[0] == "temps écoulé" and images < 300 * 60:
		pilote.jouer()
		await physics_frame
		images += 1
		if _trace and images % 60 == 0:
			print("  %3d héros %s vie %d, flamme %.0f s, feux %s, règles %s" % [images / 60, _joueur.global_position.snapped(Vector3.ONE * 0.1),
				_perso.obtenir_pv(), _lieu.reste, _lieu.buchers.map(func(b: Node3D) -> int: return int(b.allume)), _lieu.regles])
	pilote.lacher_tout()
	_lieu.engage_change.disconnect(sur_fin)
	return [issue[0], images / 60.0, float(_perso.obtenir_pv()) / _perso.obtenir_pv_max(), _lieu.regles.duplicate()]


func _tester_pilote() -> void:
	var pieces: int = root.get_node("Joueur").inventaire.pieces
	var r: Array
	# Plusieurs tirages : une seule course gagnée peut être un coup de chance.
	for graine: int in GRAINES_DU_PILOTE:
		r = await _jouer(0.0, graine)
		print("  pilote, tirage %d : " % graine, r)
		_verifier(r[0] == Lieu.GAGNE, "tirage %d : le pilote gagne en %.0f s, il lui reste %.0f %% de sa vie" % [graine, r[1], r[2] * 100.0])
		_verifier(r[1] > DUREE_S[0] and r[1] < DUREE_S[1], "tirage %d : deux minutes environ" % graine)
		if r[0] != Lieu.GAGNE:
			await _se_relever()
	if r[0] != Lieu.GAGNE:
		return
	await _images(60)
	_verifier(_lieu.etape == "allumes" and _allumes() == 7, "les sept feux restent")
	_verifier(_lieu.buchers.all(func(b: Node3D) -> bool: return not _lieu._vivant(b.garde)), "les gardes sont tombés")
	_verifier(root.get_node("Joueur").inventaire.pieces >= pieces + int(_lieu.fiche["recompense"]["pieces"]), "et les pièces sont là")
	_verifier(root.get_node("Sauvegarde").lieux["feux"]["etape"] == "allumes", "la partie s'en souvient")


# La part de coups vus trop tard. Combien le maladroit doit en rater n'est pas tranché : le
# test écrit son compte, il ne le juge pas (issue des feux d'alarme).
func _tester_moyen() -> void:
	var moyen := await _victoires("moyen", 0.3)
	_verifier(moyen > 0, "un joueur moyen peut gagner : %d réussites sur %d" % [moyen, _essais[1]])


func _tester_maladroit() -> void:
	print("  joueur maladroit : %d réussites sur %d" % [await _victoires("maladroit", 0.6), _essais[1]])


func _victoires(qui: String, maladresse: float) -> int:
	var gagne := 0
	for i in range(_essais[0], _essais[0] + _essais[1]):
		var r: Array = await _jouer(maladresse, 100 + i)
		print("  %s %d : " % [qui, i], r)
		gagne += int(r[0] == Lieu.GAGNE)
		await _se_relever()
	return gagne


# --- Le journal ------------------------------------------------------------------------------------------

func _ouvrir_le_journal() -> void:
	_debug = root.get_node("Debug")
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	_debug._modules["log"] = _journal


func _tester_journal() -> void:
	var texte := FileAccess.get_file_as_string(_journal._chemin_fichier)
	for quoi: String in ["feux : étape « course »", "feux : engagé", "torche", "feu 0 allumé"]:
		_verifier(quoi in texte, "le fichier de partie dit : %s" % quoi)
	var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FICHE))
	var trouve := RegEx.create_from_string(fiche["trace"]).search(texte)
	_verifier(trouve != null, "la ligne annoncée par sa fiche y est : %s" % ("" if trouve == null else trouve.get_string()))


func _fermer_le_journal() -> void:
	var fichiers := [_journal._premier_fichier, _journal._chemin_fichier]
	_debug._modules.clear()
	_journal.free()
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)
