extends SceneTree
## =============================================================================
## test_lieu_sorcier.gd — Le retour du sorcier, son portail et le monde derrière
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lieu_sorcier.gd
##   ... -- seulement=voyage      une seule partie (voir PARTIES)
## Un sol plat et le héros du jeu, qui marche avec les vraies touches.

const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const PortailCrocs := preload("res://scripts/portail_crocs/portail_crocs.gd")
const CorpsSorcier := preload("res://scripts/boss_final/sorcier/corps_sorcier.gd")
const LIEU := "res://scenes/essais/retour_du_sorcier.tscn"
const PARTIES := ["cartes", "donnees", "deroulement", "commande", "voyage", "mort", "retenu", "combat"]
const PAS := 1.0 / 60.0

var _nb := 0
var _echecs := 0
var _monde: Node3D
var _heros: CharacterBody3D
var _combat: Node
var _lieu: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Le retour du sorcier ===")
	var choix := PARTIES
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("seulement="):
			choix = Array(argument.trim_prefix("seulement=").split(","))
	if "cartes" in choix:
		_cartes()
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	root.get_node("Joueur").reinitialiser()
	_monde = Node3D.new()
	root.add_child(_monde)
	_poser_le_sol()
	_heros = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_heros)
	_combat = _heros.get_node("CombatJoueur")
	await _attendre(0.2)
	for partie: String in choix:
		if partie == "cartes":
			continue
		print("--- ", partie)
		await call("_combat_derriere" if partie == "combat" else "_" + partie)
	Input.action_release("avancer")
	_monde.free()
	Catalogue.choisir_reglages("")
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


# --- Outils ---------------------------------------------------------------------------

func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _attendre(duree: float) -> void:
	for i in maxi(roundi(duree / PAS), 1):
		await physics_frame


func _jusqu_a(condition: Callable, limite: float) -> float:
	var temps := 0.0
	while not condition.call() and temps < limite:
		await physics_frame
		temps += PAS
	return temps


func _poser_le_sol() -> void:
	var fiche := LieuVivant.lire("sorcier")
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(160.0, 2.0, 160.0)
	sol.add_child(forme)
	sol.position = Vector3(fiche["x"], -1.0, fiche["z"])
	_monde.add_child(sol)


func _neuf() -> void:
	Input.action_release("avancer")
	if is_instance_valid(_lieu):
		_lieu.free()
	root.get_node("Sauvegarde").lieux.clear()
	root.get_node("Joueur").personnage.restaurer_tout()
	_lieu = load(LIEU).instantiate()
	_monde.add_child(_lieu)
	_lieu.fiche["destination"] = "mondes"  # le voyage se juge dans le monde sans combat
	_lieu.fiche["mondes"] = ["arene_vide"]
	var fiche := LieuVivant.lire("sorcier")
	_heros.global_position = Vector3(fiche["x"], 0.1, fiche["z"] - 20.0)
	_heros.velocity = Vector3.ZERO
	await _attendre(0.3)


func _passage() -> Node:
	return PassageMonde.de(_heros)


## Le portail ouvert, le héros devant : il marche dedans et arrive de l'autre côté.
func _franchir() -> float:
	_lieu.passer_a("ouvert")
	await _attendre(1.5)
	_devant(_lieu.portail, 5.0)
	Input.action_press("avancer")
	var temps := await _jusqu_a(func() -> bool: return _passage().ailleurs(), 6.0)
	Input.action_release("avancer")
	await _attendre(1.0)
	return temps


## Le héros à [param loin] m devant ce portail (+Z), tourné vers lui.
func _devant(portail: Node3D, loin: float) -> void:
	_heros.velocity = Vector3.ZERO
	_heros.global_position = portail.to_global(Vector3(0.0, 0.2, loin))
	var vers := portail.global_position - _heros.global_position
	_heros.cap = atan2(vers.x, vers.z)
	_heros.camera_rig.rotation.y = _heros.cap + PI


# --- Les parties ----------------------------------------------------------------------

func _cartes() -> void:
	print("--- cartes")
	for carte: String in ["", "essai", "jeanzantest"]:
		Catalogue.choisir_reglages(carte)
		_verifier(Catalogue.systeme_actif("portails_de_pierre") == (carte == "essai"), "crocs de pierre, carte « %s »" % (carte if carte != "" else "jeu"))
		_verifier(Catalogue.systeme_actif("lieu_sorcier") == (carte == "essai"),
			"carte « %s » : %s" % [carte if carte != "" else "jeu", "allumé" if carte == "essai" else "éteint"])


func _donnees() -> void:
	var fiche := LieuVivant.lire("sorcier")
	_verifier(fiche["destination"] in ["combat_final", "mondes"], "le portail mène quelque part : « %s »" % fiche["destination"])
	var mondes := PassageMonde.mondes()
	for nom: String in fiche["mondes"]:
		_verifier(mondes.has(nom) and ResourceLoader.exists(mondes[nom]["scene"]), "le monde « %s » existe" % nom)
	var arene: Node3D = load(mondes["arene_vide"]["scene"]).instantiate()
	_verifier(["Arrivee", "Retour", "Boss"].all(func(n: String) -> bool: return arene.get_node_or_null(n) is Marker3D),
		"l'arène a ses trois repères : arrivée, retour, boss")
	arene.free()


# Tout se fait seul, sans le héros ; on le hâte seulement jusqu'au premier éclair.
func _deroulement() -> void:
	await _neuf()
	var vues: Array[String] = [_lieu.etape]
	_lieu.etape_changee.connect(func(_avant: String, apres: String) -> void: vues.append(apres))
	_verifier(_lieu.etape == "bientot" and _lieu.sorcier == null, "d'abord, rien : il n'est pas là")
	var pres := INF
	for i in 300:
		var ou: Vector3 = _lieu.ou_frapper(i / 300.0)
		pres = minf(pres, Vector2(ou.x - _heros.global_position.x, ou.z - _heros.global_position.z).length())
	_verifier(pres > 8.9, "sa foudre ne tombe jamais sur le héros : %.1f m au plus près" % pres)
	_lieu.passer_a("signe")
	var temps := await _jusqu_a(func() -> bool: return _lieu.etape == "vient", 20.0)
	_verifier(temps > 8.0 and temps < 19.0, "la foudre prévient %.0f s avant lui" % temps)
	_verifier(_lieu.sorcier is CorpsSorcier, "il est là, et c'est le roi déchu")
	_verifier(_lieu.portail is PortailCrocs and not _lieu.portail.visible, "son portail est de pierre, encore sous terre")
	var debut: Vector3 = _lieu.sorcier.position
	await _jusqu_a(func() -> bool: return _lieu.etape == "ouvre", 8.0)
	_verifier(_lieu.sorcier.position.distance_to(debut) > 3.0, "il s'avance vers la place du portail")
	await _attendre(_lieu.portail.duree_ouverture + 0.2)
	_verifier(_lieu.portail.visible and _lieu.portail._avance >= 0.99, "les crocs sont sortis, le passage est ouvert")
	await _jusqu_a(func() -> bool: return _lieu.etape == "ouvert", 12.0)
	_verifier(_lieu.sorcier == null, "il est passé, il n'est plus là")
	_verifier(vues == ["bientot", "signe", "vient", "ouvre", "s_en_va", "ouvert"], "dans l'ordre : %s" % ", ".join(vues))
	_lieu.passer_a("ferme")
	await _jusqu_a(func() -> bool: return _lieu.etape == "absent", 6.0)
	_verifier(_lieu.etape == "absent", "le portail se referme, il reviendra plus tard")
	_verifier(not _lieu.portail.visible, "les crocs sont rentrés sous terre")


func _commande() -> void:
	await _neuf()
	var dit := LieuVivant.commande(PackedStringArray(["sorcier"]), self)
	var loin: float = _heros.global_position.distance_to(_lieu.global_position)
	_verifier(loin > 10.0 and loin < 30.0, "/lieu sorcier y mène, à %.0f m : %s" % [loin, dit])
	LieuVivant.commande(PackedStringArray(["sorcier", "ouvert"]), self)
	_verifier(_lieu.etape == "ouvert", "/lieu sorcier ouvert ouvre le portail tout de suite")


func _voyage() -> void:
	await _neuf()
	var temps := await _franchir()
	_verifier(_passage().nom == "arene_vide", "il marche dans le portail : arrivé dans « %s » en %.1f s" % [_passage().nom, temps])
	if not _passage().ailleurs():
		return
	var sauvegarde := root.get_node("Sauvegarde")
	sauvegarde._corps = _heros
	var reprise: Vector3 = sauvegarde._ou_reprendre()
	_verifier(reprise.distance_to(_lieu.global_position) < 12.0 and _heros.global_position.distance_to(_lieu.global_position) > 1000.0,
		"jeu fermé là-bas : la partie reprendra près du portail, sur la carte")
	var monde: Node3D = _passage().monde
	_verifier(_heros.is_on_floor() and absf(monde.to_local(_heros.global_position).y) < 0.4, "debout sur les dalles de l'arène")
	_verifier(not _lieu.is_visible_in_tree(), "la carte de départ ne se dessine plus")
	# Faire le tour : partout sur les dalles, on tient debout.
	var tombe := false
	for i in 12:
		for loin: float in [6.0, 14.0, 20.0]:
			_heros.global_position = monde.to_global(Vector3(cos(i * TAU / 12 + 0.26) * loin, 0.5, sin(i * TAU / 12 + 0.26) * loin))
			_heros.velocity = Vector3.ZERO
			await _attendre(0.4)
			tombe = tombe or not _heros.is_on_floor()
	_verifier(not tombe, "36 endroits de l'arène : jamais dans le vide")
	_devant(_passage().portail, -4.0 if _passage().portail.to_local(monde.global_position).z < 0.0 else 4.0)
	Input.action_press("avancer")
	var retour := await _jusqu_a(func() -> bool: return not _passage().ailleurs(), 6.0)
	Input.action_release("avancer")
	await _attendre(1.0)
	_verifier(not _passage().ailleurs() and _heros.global_position.distance_to(_lieu.global_position) < 12.0,
		"le passage du retour le rend à la carte, près du portail (%.1f s)" % retour)
	_verifier(sauvegarde._ou_reprendre().distance_to(_heros.global_position) < 0.01, "revenu : c'est de nouveau sa vraie place")
	sauvegarde._corps = null
	_verifier(_lieu.etape in ["ferme", "absent"] and not _lieu.engage, "le portail se referme derrière lui")
	_verifier(int(_lieu.memoire.get("voyages", 0)) == 1, "le voyage est compté : le prochain mène au monde suivant")


# Mort là-bas, il revient au départ de la carte ; le portail l'attend encore.
func _mort() -> void:
	await _neuf()
	await _franchir()
	if not _passage().ailleurs():
		_verifier(false, "pas parti")
		return
	_combat.tuer(true, "essai")
	await _jusqu_a(func() -> bool: return _combat.est_vivant() and not _passage().ailleurs(), 20.0)
	await _attendre(0.5)
	_verifier(not _passage().ailleurs() and not _lieu.engage, "mort là-bas : la carte de départ est rendue")
	_verifier(_lieu.etape == "ouvert" and int(_lieu.memoire.get("voyages", 0)) == 0, "le portail reste ouvert vers le même monde")


# Ce qu'un boss fera : retenir le retour, puis le rendre.
func _retenu() -> void:
	await _neuf()
	await _franchir()
	if not _passage().ailleurs():
		_verifier(false, "pas parti")
		return
	_passage().monde.retenir()
	await _attendre(0.1)
	_verifier(_passage().portail.verrouille, "un combat commence : le portail de retour s'éteint")
	_passage().monde.liberer()
	await _attendre(0.1)
	_verifier(not _passage().portail.verrouille, "il est fini : le portail se rallume")
	_passage().revenir(_heros)
	await _attendre(1.5)


# --- Le vrai combat : traverser le lance, en sortir ramène devant le portail -----------

func _combat_final() -> Node:
	return get_first_node_in_group("boss_final")


func _au_combat() -> bool:
	return _combat_final() != null and _combat_final().en_cours()


# Tout ce qu'il a, sauf la vie et le mana, que la fin d'un essai remplit.
func _affaires() -> String:
	var tout: Dictionary = root.get_node("Joueur").vers_dictionnaire()
	for cle: String in ["points_de_vie", "mana"]:
		tout["personnage"].erase(cle)
	return JSON.stringify([tout, root.get_node("Joueur").inventaire.cases()])


func _entrer_au_combat() -> bool:
	_devant(_lieu.portail, 5.0)
	Input.action_press("avancer")
	await _jusqu_a(_au_combat, 8.0)
	Input.action_release("avancer")
	return _au_combat()


func _revenu_devant() -> bool:
	return _heros.global_position.distance_to(_lieu.portail.to_global(Vector3(0.0, 0.0, 5.0))) < 2.0


func _combat_derriere() -> void:
	await _neuf()
	_lieu.fiche["destination"] = "combat_final"
	_verifier(not Catalogue.systeme_actif("boss_final") and _combat_final() == null, "le combat final est éteint, il n'existe pas")
	var abri: Node = (load("res://scripts/retour_sur.gd") as GDScript).new()
	_monde.add_child(abri)
	var perso: Personnage = root.get_node("Joueur").personnage
	var avant := _affaires()
	_devant(_lieu.portail, 25.0)
	_lieu.passer_a("ouvert")
	await _attendre(1.0)
	_verifier(_lieu.sorcier == null, "de loin, rien")
	var lecture: Node = _lieu._combat._lecture
	_verifier(lecture != null, "le portail à peine ouvert, le combat se lit en tâche de fond")
	_devant(_lieu.portail, 12.0)
	await _attendre(1.0)
	_verifier(_lieu.sorcier is CorpsSorcier, "à l'approche, le sorcier paraît dans son portail")
	await _attendre(3.0)
	_verifier(_lieu.sorcier == null, "il y est rentré")
	_verifier(await _entrer_au_combat(), "marcher dans le portail lance le combat")
	if not _au_combat():
		abri.free()
		return
	_verifier(lecture != null and lecture.finie() and lecture.part() == 1.0, "tout était lu en entrant")
	var combat := _combat_final()
	_verifier(combat.essai.en_essai and combat.regles.poses.is_empty() and combat.sorcier != null, "dès la première phase, en essai")
	_verifier(_heros.global_position.distance_to(_lieu.global_position) > 500.0 and not _passage().ailleurs(), "dans le Néant, pas dans l'arène vide")
	await _attendre(5.0)
	_verifier(_lieu.engage and _lieu.etape == "ouvert", "pendant le combat, le portail l'attend")
	combat.arreter()
	await _attendre(0.5)
	_verifier(_revenu_devant() and not _lieu.engage, "/phase 0 : revenu devant le portail, à %.1f m" % _heros.global_position.distance_to(_lieu.portail.global_position))
	_verifier(_affaires() == avant, "avec les mêmes affaires")
	_verifier(perso.obtenir_pv() == perso.obtenir_pv_max() and _lieu.etape == "ouvert", "la vie pleine, et le portail reste ouvert")
	_verifier(await _entrer_au_combat(), "il peut y retourner aussitôt")
	if _au_combat():
		combat = _combat_final()
		combat._finir()
		await _jusqu_a(func() -> bool: return not _au_combat(), 40.0)
		await _attendre(0.5)
		_verifier(_revenu_devant() and _affaires() == avant, "gagné : devant le portail, avec les mêmes affaires")
		_verifier(_lieu.etape in ["ferme", "absent"], "et le portail se referme")
	await _attendre(6.0)
	_verifier(_combat_final() == null, "le combat est rangé : le portail noir des îles reste fermé")
	abri.free()
