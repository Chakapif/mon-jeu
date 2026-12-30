extends SceneTree
## =============================================================================
## test_lieu_feux.gd — Les feux d'alarme : la torche, les bûchers, les gardes, la course
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lieu_feux.gd
##   … -- --seulement=pilote,maladroit --essais=0,3 --trace    (essais : du premier, combien)
## Le lieu entier est sur la vraie carte d'essai. Un pilote court toute la chaîne avec les vraies touches. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const Feux := preload("res://scripts/lieux/feux/feux.gd")
const Pilote := preload("res://scripts/lieux/feux/pilote_feux.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Butin := preload("res://scripts/butin.gd")
const FICHE := "res://scripts/bdd/data/fiches_essais/lieu_feux.json"
const PARTIES := ["autres_cartes", "resultat", "place", "touche", "torche", "chaine", "duree", "gardes", "brule", "pilote", "moyen", "maladroit", "journal"]
const NIVEAU := 10
const ARMES := {"arme": "epee", "bouclier": "ecu"}
const COUP := 400  # un vrai coup, avant son armure
const ESSAIS_DU_MALADROIT := 8
## Deux minutes visées pour le pilote.
const DUREE_S := [75.0, 160.0]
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
	_mettre(_lieu._au_sol(_bucher(rang).global_position + Vector3(-ecart, 0.0, 0.0)))


func _mettre(ou: Vector3) -> void:
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = ou + Vector3.UP * 0.1
	_joueur.reset_physics_interpolation()


## Tout éteint, les gardes neufs, le héros au brasero.
func _neuf() -> void:
	_perso.restaurer_tout()
	_combat._recharges.clear()
	_combat._bouclier = 0.0
	_lieu._ranger_la_torche()
	for bucher: Node3D in _lieu.buchers:
		bucher.eteindre(0.0)
		bucher.reste = 0.0
		for garde: Variant in bucher.gardes:
			if is_instance_valid(garde):
				garde.free()
		bucher.gardes.clear()
	_lieu.regles.clear()
	_lieu.memoire.clear()
	_lieu.passer_a("veille")
	_lieu._poster_les_gardes()
	_mettre(_lieu._au_sol(_lieu.source.global_position + Vector3(2.0, 0.0, 0.0)))
	await _images(20)


func _prendre() -> void:
	_lieu.source.get_node("ZoneACliquer").clic_droit()
	await _images(2)


# Les gardes hors du jeu, pour regarder le reste.
func _sans_gardes() -> void:
	for bucher: Node3D in _lieu.buchers:
		for garde: Variant in bucher.gardes:
			if is_instance_valid(garde):
				garde.free()
		bucher.gardes.clear()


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
	_verifier(_lieu.etape == "veille" and _lieu.allumes() == 0 and _lieu.source.allume, "seul le brasero du départ brûle")
	for i in _lieu.buchers.size():
		print("  feu %d : %s, %s, %d garde(s)" % [i + 1, _bucher(i).global_position.snapped(Vector3.ONE * 0.1),
			_lieu.fiche["buchers"][i]["nom"], _bucher(i).gardes.size()])
	_verifier(_lieu.buchers.size() == 7, "sept bûchers")
	for i in 6:
		var loin: float = _lieu._a_plat(_bucher(i).global_position, _bucher(i + 1).global_position)
		_verifier(loin > 50.0 and loin < 130.0, "du feu %d au feu %d : %.0f m" % [i + 1, i + 2, loin])
	var arbres := current_scene.find_children("Tree*", "StaticBody3D", true, false).filter(func(a: Node3D) -> bool:
		return a.collision_layer != 0 and _lieu.buchers.any(func(b: Node3D) -> bool:
			return _lieu._a_plat(a.global_position, b.global_position) < float(_lieu.fiche["clairiere_m"])))
	_verifier(arbres.is_empty(), "aucun arbre contre un bûcher")
	var gardes: Array = _bucher(1).gardes
	_verifier(gardes.size() == 2 and gardes.all(func(g: Node3D) -> bool:
		return g.is_on_floor() and _lieu._a_plat(g.global_position, _bucher(1).global_position) < 15.0), "deux gardes tiennent le deuxième, à moins de 15 m")


# La vraie touche F, dès la première torche : le test n'a rien préparé, c'est au lieu de le faire.
func _tester_touche() -> void:
	await _neuf()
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
	_verifier(_porteur.porte() == _lieu.torche, "un clic sur le brasero met la torche dans sa main")
	_aller(3, 20.0)
	await _images(60)
	_verifier(_lieu.reste < 29.5 and _lieu.reste > 28.0, "loin de tout feu, elle se consume : %.1f s" % _lieu.reste)
	var avant: float = _lieu.reste
	_combat.recevoir_degats(COUP, true, "test")
	await _images(3)
	_verifier(_lieu.reste < avant - 5.0, "un vrai coup reçu lui coûte cher : %.1f s" % _lieu.reste)
	_perso.restaurer_tout()
	await _images(3)
	avant = _lieu.reste
	_combat.recevoir_degats(10, true, "test")
	await _images(3)
	_verifier(_lieu.reste > avant - 2.0, "une égratignure, presque rien : %.1f s" % _lieu.reste)
	_lieu.reste = 0.5
	await _images(40)
	_verifier(_lieu.reste <= 0.0 and not _lieu._image.flamme.allumee, "puis elle meurt")
	_mettre(_lieu._au_sol(_lieu.source.global_position + Vector3(2.0, 0.0, 0.0)))
	await _images(5)
	_verifier(_lieu.reste > 29.0 and _lieu._image.flamme.allumee, "un feu la ranime")


# --- Ce que lit le siège ------------------------------------------------------------------------------

func _ce_que_lit_le_siege() -> Dictionary:
	return Feux.resultat_dans(JSON.parse_string(JSON.stringify({"partie": {"lieux": root.get_node("Sauvegarde").lieux}})))


func _tester_resultat() -> void:
	var lire := func(memoire: Variant) -> Array:
		return Feux.resultat_dans({"partie": {"lieux": {"feux": {"etape": "veille", "memoire": memoire}}}}).values()
	for rien: Variant in [null, {}, {"partie": null}, {"partie": {}}, {"partie": {"lieux": {}}}, {"partie": {"lieux": {"feux": []}}}]:
		_verifier(Feux.resultat_dans(rien).values() == [0, -1.0], "aucun feu dans %s" % JSON.stringify(rien))
	_verifier(lire.call({"feux": "abîmé"}) == [0, -1.0], "ni dans une mémoire abîmée")
	_verifier(lire.call({"feux": [600.0, 598.0, 3.5, 2.0, 1.0, 9.0, 600.0], "duree_s": 96.3}) == [7, 96.3], "sept feux, et le temps de la chaîne")
	_verifier(lire.call({"feux": [0.0, 598.0, 3.5, 2.0, 1.0, 9.0, 600.0], "duree_s": 96.3}) == [6, -1.0], "un feu éteint ne compte plus, et la chaîne n'est plus complète")


# --- La chaîne ----------------------------------------------------------------------------------------

func _tester_chaine() -> void:
	await _neuf()
	_sans_gardes()
	await _prendre()
	_aller(0)
	_verifier(await _attendre(func() -> bool: return _bucher(0).allume, 4.0), "la torche allume le premier")
	await _images(60 * 10)
	_verifier(not _bucher(1).allume, "le deuxième est tenu : il ne répond pas tout seul")
	_aller(1)
	_lieu.reste = 30.0
	await _images(60)
	_combat.recevoir_degats(COUP, true, "test")
	await _images(2)
	_verifier(_bucher(1).prise < 0.1, "un vrai coup reçu, tout est à refaire")
	_lieu.reste = 30.0
	_verifier(await _attendre(func() -> bool: return _bucher(1).allume, 12.0), "la torche contre lui, il prend")
	_verifier(not _bucher(2).allume, "le troisième ne répond pas aussitôt")
	_verifier(await _attendre(func() -> bool: return _bucher(2).allume, 9.0), "il répond quelques secondes plus tard")
	_verifier(await _attendre(func() -> bool: return _bucher(4).allume, 17.0), "puis le quatrième, puis le cinquième")
	await _images(60 * 10)
	_verifier(not _bucher(5).allume and _lieu.allumes() == 5, "au bois mouillé, la chaîne s'arrête : cinq feux")
	var garde := _ce_que_lit_le_siege()
	_verifier(garde["feux"] == 5 and garde["duree_s"] < 0.0, "la partie retient cinq feux, chaîne incomplète : %s" % garde)
	_aller(5)
	_lieu.reste = 30.0
	await _images(60 * 9)
	_verifier(not _bucher(5).allume and _bucher(5).prise > 0.5, "mouillé, il prend plus lentement")
	_verifier(await _attendre(func() -> bool: return _bucher(5).allume, 8.0), "mais il prend")
	_verifier(await _attendre(func() -> bool: return _lieu.etape == "complete", 9.0), "la porte de guerre répond : la chaîne est complète")
	garde = _ce_que_lit_le_siege()
	_verifier(garde["feux"] == 7 and garde["duree_s"] > 30.0 and garde["duree_s"] < 120.0, "la partie retient sept feux et la durée : %s" % garde)
	_verifier(_lieu.au_loin == null or _lieu.au_loin.visible, "au loin, %s" % ("pas de sommets sur cette carte" if _lieu.au_loin == null else "la chaîne continue"))


func _tester_duree() -> void:
	await _neuf()
	_sans_gardes()
	for bucher: Node3D in _lieu.buchers:
		_lieu._allumer(bucher, "pour le test")
	_verifier(_lieu.etape == "complete" and _bucher(0).reste > 590.0, "un feu tient dix minutes")
	_bucher(3).reste = 10.0
	await _images(30)
	_verifier(_bucher(3)._flamme.scale.x < 0.9, "vers la fin, il faiblit")
	_bucher(3).reste = 0.2
	await _images(30)
	_verifier(not _bucher(3).allume and _lieu.etape == "veille", "puis il s'éteint, et la chaîne n'est plus complète")
	_verifier(await _attendre(func() -> bool: return _bucher(3).allume, 9.0), "son voisin brûle encore : il répond de nouveau")
	# La partie relue : ce qui brûlait brûle encore, pour le temps qui lui restait.
	_lieu._retenir()
	for bucher: Node3D in _lieu.buchers:
		bucher.eteindre(0.0)
	_lieu._reprendre_la_partie()
	_verifier(_lieu.allumes() == 7 and _bucher(0).reste < 599.0, "la partie relue, ils brûlent encore : %.0f s" % _bucher(0).reste)


# --- Les gardes -----------------------------------------------------------------------------------------

func _tester_gardes() -> void:
	for rang in 2:
		await _neuf()
		await _prendre()
		var garde: CharacterBody3D = _bucher(1).gardes[rang]
		_bucher(1).gardes[1 - rang].free()
		_mettre(_lieu._au_sol(garde.global_position + Vector3(5.0, 0.0, 0.0)))
		_lieu.reste = 30.0
		var coup: Node = garde.get_node("CoupDeGarde")
		_verifier(await _attendre(func() -> bool: return coup.tombe_dans() < INF, 8.0), "%s annonce : %s" % [garde.id_pnj, coup.regles["nom"]])
		var pv := _perso.obtenir_pv()
		_mettre(_lieu._au_sol(garde.global_position + coup._sens * 4.0))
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
	var cible: CharacterBody3D = _bucher(1).gardes[0]
	var vie: int = cible.personnage.obtenir_pv()
	cible.set_physics_process(false)
	var libre := false
	for i in 12:
		_mettre(_lieu._au_sol(cible.global_position + Vector3.BACK.rotated(Vector3.UP, TAU * i / 12.0) * 5.0))
		await _images(5)
		if (_porteur._chemin(cible.global_position)[-1] as Vector3).distance_to(cible.global_position) < 1.5:
			libre = true
			break
	_verifier(libre, "d'un côté au moins, rien n'arrête la torche")
	_lieu.reste = 30.0
	_verifier(_porteur.lancer(cible.global_position), "la torche part de sa main")
	await _attendre(func() -> bool: return _lieu.torche.libre(), 3.0)
	_verifier(cible.personnage.obtenir_pv() < vie and _lieu.regles.has("garde brûlé"), "la torche lancée sur un garde le brûle")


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
	var images := 0
	while _lieu.etape != "complete" and _combat.est_vivant() and images < 300 * 60:
		pilote.jouer()
		await physics_frame
		images += 1
		if _trace and images % 60 == 0:
			print("  %3d héros %s vie %d, flamme %.0f s, feux %s, règles %s" % [images / 60, _joueur.global_position.snapped(Vector3.ONE * 0.1),
				_perso.obtenir_pv(), _lieu.reste, _lieu.buchers.map(func(b: Node3D) -> int: return int(b.allume)), _lieu.regles])
	pilote.lacher_tout()
	var issue := "complète" if _lieu.etape == "complete" else "mort" if not _combat.est_vivant() else "temps écoulé"
	return [issue, images / 60.0, float(_perso.obtenir_pv()) / _perso.obtenir_pv_max(), _lieu.regles.duplicate(), _lieu.memoire.get("duree_s", -1.0)]


func _tester_pilote() -> void:
	# Plusieurs tirages : une seule course gagnée peut être un coup de chance.
	for graine: int in GRAINES_DU_PILOTE:
		var r := await _jouer(0.0, graine)
		print("  pilote, tirage %d : " % graine, r)
		_verifier(r[0] == "complète", "tirage %d : la chaîne est complète en %.0f s, il lui reste %.0f %% de sa vie" % [graine, r[1], r[2] * 100.0])
		_verifier(r[1] > DUREE_S[0] and r[1] < DUREE_S[1], "tirage %d : deux minutes environ" % graine)
		if r[0] != "complète":
			await _se_relever()


func _tester_moyen() -> void:
	var moyen := await _victoires("moyen", 0.3)
	_verifier(moyen > 0, "un joueur moyen peut y arriver : %d sur %d" % [moyen, _essais[1]])


# Combien un maladroit doit en rater n'est pas tranché : le test écrit son compte.
func _tester_maladroit() -> void:
	print("  joueur maladroit : %d chaînes complètes sur %d" % [await _victoires("maladroit", 0.6), _essais[1]])


func _victoires(qui: String, maladresse: float) -> int:
	var gagne := 0
	for i in range(_essais[0], _essais[0] + _essais[1]):
		var r: Array = await _jouer(maladresse, 100 + i)
		print("  %s %d : " % [qui, i], r)
		gagne += int(r[0] == "complète")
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
	for quoi: String in ["feux : étape « course »", "torche", "feu 1 allumé, à la torche", "répond", "chaîne complète"]:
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
