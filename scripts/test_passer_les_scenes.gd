extends SceneTree
## =============================================================================
## test_passer_les_scenes.gd — Une scène passée finit comme une scène regardée
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_passer_les_scenes.gd
##   ... -- seulement=cethiel     une seule partie (voir PARTIES)
## Chaque scène est jouée en entier, puis passée en maintenant Espace, sur la vraie carte
## d'essai : les deux états d'arrivée sont comparés.

const Cartes := preload("res://scripts/cartes.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const EvenementManche := preload("res://scripts/evenement_manche.gd")
const PasserLaScene := preload("res://scripts/passer_la_scene.gd")
const PARTIES := ["y_aller", "cethiel", "sorcier_final", "sorcier_du_lieu", "cartes"]

var _echecs := 0
var _nb := 0
var _joueur: Node            # l'autoload
var _corps: CharacterBody3D
var _ev: Node3D
var _passeur: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _pas(n: int) -> void:
	for i in n:
		await physics_frame


func _jusqu_a(condition: Callable, images := 6000) -> bool:
	for i in images:
		if condition.call():
			return true
		await physics_frame
	return false


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_joueur = root.get_node("Joueur")
	var choix := PARTIES
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("seulement="):
			choix = Array(argument.trim_prefix("seulement=").split(","))
	for partie: String in choix:
		print("\n-- %s --" % partie)
		await call("_" + partie)
	Input.action_release("sauter")
	print("\n=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String, manche := 0, systemes := {}) -> void:
	Input.action_release("sauter")
	EvenementManche.manche_imposee = manche
	Catalogue.choisir_reglages("" if carte == "jeu" else carte)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	for nom: String in systemes:
		Catalogue.forcer_systeme(nom, systemes[nom])
	_joueur.reinitialiser()
	seed(5)
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"] and current_scene.is_node_ready():
			break
	_corps = current_scene.get_node("Player")
	_corps.get_node("StatsVitales").invincible = true
	_passeur = root.get_node_or_null("PasserLaScene")
	await _pas(90)


# Une pression courte, puis la vraie : une seconde.
func _maintenir_espace() -> void:
	_verifier(not _passeur._voile.is_visible_in_tree(), "au repos, le voile est caché : rien n'est dessiné sur l'écran")
	Input.action_press("sauter")
	await _pas(30)
	Input.action_release("sauter")
	await _pas(3)
	_verifier(not _passeur.passe, "une demi-seconde ne passe rien")
	await _pas(40)
	Input.action_press("sauter")
	await _pas(45)
	_verifier(not _passeur.passe and _passeur.part > 0.6 and _passeur._rond.visible, "le rond se remplit : %.2f" % _passeur.part)
	await _pas(18)


# --- Le bouton « Y aller » de sa fiche ------------------------------------------------

# Comme un clic dans la liste à tester : il mène au lac, et la scène commence toute seule.
func _y_aller() -> void:
	await _ouvrir("essai")
	_ev = current_scene.get_node("Essais/EvenementManche")
	var panneaux := current_scene.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_method("essayer") and "liste" in n)
	if panneaux.is_empty():
		print("[ABSENT] cette version n'a pas encore de bouton « Y aller »")
		return
	panneaux[0].liste.catalogue = true  # toutes les fiches, la deuxième liste de F2
	panneaux[0].liste.relire()
	var lignes: Array = panneaux[0].liste.lignes.filter(func(l: Dictionary) -> bool: return l["id"] == "passer_les_scenes")
	_verifier(lignes.size() == 1 and lignes[0]["commande"] == "/cethiel", "sa ligne est dans la liste à tester, avec son bouton")
	if lignes.is_empty():
		return
	panneaux[0].essayer(lignes[0])
	_verifier(await _jusqu_a(func() -> bool: return _ev.scene_a_passer() != "", 3000), "« Y aller » : la scène commence (%s)" % _ev.scene_a_passer())
	_passeur = root.get_node_or_null("PasserLaScene")
	await _pas(120)
	await _maintenir_espace()
	_verifier(_passeur.passe or _ev.scene_a_passer() == "", "une seconde : elle passe")
	_verifier(await _jusqu_a(func() -> bool: return _ev.scene_a_passer() == "" and not _passeur.passe, 600) and Engine.time_scale == 1.0, "elle finit, le jeu a son allure")
	_verifier(_ev._corps_du_boss().is_visible_in_tree() and _ev._corps_du_boss().can_process() and _corps.can_process(), "Cethiel est là, le héros est libre")
	_verifier(panneaux[0].liste.est_cochee("passer_les_scenes"), "sa ligne se coche toute seule")


# --- Cethiel ----------------------------------------------------------------------

func _cethiel() -> void:
	var arrivees := []
	var retours := []
	for passee: bool in [false, true]:
		print("· %s" % ("passée" if passee else "regardée en entier"))
		await _ouvrir("essai", 10)
		_ev = current_scene.get_node("Essais/EvenementManche")
		if passee:
			Input.action_press("sauter")  # il sautait quand la scène commence
		_verifier(await _au_bord_du_lac(), "au bord du lac")
		_verifier(await _jusqu_a(func() -> bool: return _ev.scene_a_passer() != ""), "la scène commence : %s" % _ev.scene_a_passer())
		var fin := [{}]
		_ev.etape_finie.connect(func(numero: int) -> void:
			if numero == 1:
				fin[0] = _etat())
		if passee:
			await _pas(120)
			_verifier(not _passeur.passe and _passeur.part == 0.0, "Espace tenue depuis avant la scène : rien")
			Input.action_release("sauter")
			await _pas(5)
			await _maintenir_espace()
			_verifier(_passeur.passe and Engine.time_scale > 5.0, "une seconde : la scène passe")
			_verifier(not _corps.can_process() and _passeur._voile.color.a > 0.0 and _passeur._voile.is_visible_in_tree(), "le héros est arrêté, derrière le voile")
			_appuyer("pause")
			await process_frame
			await process_frame
			_verifier(not paused, "Échap n'ouvre rien pendant ce temps")
			var images := 2
			while _passeur.passe and images < 600:
				await process_frame
				images += 1
			print("  passage : %d images" % images)
			_verifier(images < 180, "en moins de trois secondes")
			_verifier(_passeur._voile.is_visible_in_tree() and _passeur._voile.color.a > 0.5, "le voile s'efface en fondu, pas d'un coup : %.2f" % _passeur._voile.color.a)
		else:
			await _jusqu_a(func() -> bool: return not fin[0].is_empty())
		_verifier(not fin[0].is_empty() and Engine.time_scale == 1.0, "la scène est finie, le jeu a son allure")
		var journal: Array = _ev.journal.duplicate()
		await _pas(360)
		_verifier(_corps.can_process() and _corps.is_physics_processing(), "le héros est libre")
		if passee:
			_verifier(not _passeur._voile.is_visible_in_tree() and _passeur._voile.color.a == 0.0, "le voile est de nouveau caché")
		arrivees.append(fin[0].merged(_alentours()).merged({"journal": journal}))
		if get_first_node_in_group("duel_dragons") == null:
			retours.append(await _le_retour(passee))
	_comparer("l'arrivée", arrivees)
	if retours.size() == 2:
		_comparer("le retour", retours)
	EvenementManche.manche_imposee = 0


func _au_bord_du_lac() -> bool:
	var centre := Vector2(100, -105)
	for degres in [0, 20, -20, 40, -40, 60, -60, 80, -80, 110, -110]:
		var p: Vector2 = centre + (Vector2.ZERO - centre).normalized().rotated(deg_to_rad(degres)) * 65.0
		var sol := _corps.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 8.0, p.y), Vector3(p.x, -12.0, p.y)))
		if sol.is_empty():
			continue
		_corps.global_position = sol["position"] + Vector3.UP * 0.2
		_corps.velocity = Vector3.ZERO
		var vers := Vector3(100.0 - _corps.global_position.x, 0.0, -105.0 - _corps.global_position.z).normalized()
		_corps.camera_rig.tourner(angle_difference(_corps.camera_rig.rotation.y, atan2(-vers.x, -vers.z)), 0.0, true)
		await _pas(12)
		if _ev._mise.place(_corps.global_position, centre, 25.0) != null:
			return true
	return false


# Cethiel vaincue, un vol fait : le sorcier la relève.
func _le_retour(passee: bool) -> Dictionary:
	var boss: Node3D = _ev._corps_du_boss()
	for i in 60:
		boss.subir_degats(boss.pv_max)
		await _pas(6)
		if not boss.est_vivant():
			break
	_verifier(await _jusqu_a(func() -> bool: return _ev.memoire.etat.get("phase") == "montee"), "elle tombe")
	await _pas(200)
	_ev._vol_refuse = false
	_ev._sur_atterrissage()
	_verifier(_ev.scene_a_passer() == "le retour de Cethiel", "sa seconde scène")
	if passee:
		await _pas(5)
		await _maintenir_espace()
	await _jusqu_a(func() -> bool: return not _ev._en_cours)
	var fin := _etat()
	_verifier(Engine.time_scale == 1.0 and not (is_instance_valid(_passeur) and _passeur.passe), "le jeu a son allure")
	await _pas(360)
	return fin.merged(_alentours())


# Ce qui compte à l'instant où le combat commence.
func _etat() -> Dictionary:
	var boss: Node3D = _ev._corps_du_boss()
	var acteur: Node3D = _ev._acteur("boss")
	var iles: Node3D = _ev._acteur("iles")
	var dragon: Node3D = _ev._acteur("dragon_volant")
	var attaques := get_first_node_in_group("dragon_attaques")
	return {
		"étape": _ev.memoire.etat.get("etape"), "phase": _ev.memoire.etat.get("phase", "combat"),
		"morts": _ev.memoire.etat.get("morts", []).duplicate(), "acquis": _ev.memoire.acquis.duplicate(),
		"Cethiel": boss.global_position, "Cethiel visible": acteur.is_visible_in_tree(), "Cethiel agit": boss.can_process(),
		"sa vie": [boss.personnage.obtenir_pv(), boss.pv_max], "sa phase": boss.phase, "elle vit": boss.est_vivant(),
		"îles": iles.global_position, "îles visibles": iles.is_visible_in_tree(), "îles agissent": iles.can_process(),
		"dragon visible": dragon.is_visible_in_tree(), "dragon agit": dragon.can_process(),
		"barrière": is_instance_valid(_ev._barriere) and _ev._barriere.fermee, "ciel": snappedf(_ev._ciel._part, 0.01),
		"héros mortel": not _joueur.personnage.invulnerable, "héros": _corps.global_position, "héros agit": _corps.can_process(),
		"attaques": [attaques.suspendu, attaques.en_evenement],
	}


# Ce qui finit de s'effacer quelques secondes après.
func _alentours() -> Dictionary:
	var camera := root.get_camera_3d()
	return {
		"sorcier": is_instance_valid(_ev._sorcier), "portails": _ev.get_children().filter(func(n: Node) -> bool: return n is EvenementManche.Portail).size(),
		"copies des îles": _ev._mise.get_child_count(), "caméra": [snappedf(camera.h_offset, 0.01), snappedf(camera.v_offset, 0.01), camera.get_path()],
		"sons coupés": range(AudioServer.bus_count).map(func(b: int) -> bool: return AudioServer.is_bus_mute(b)),
	}


func _comparer(quoi: String, deux: Array) -> void:
	for cle: String in deux[0]:
		var a = deux[0][cle]
		var b = deux[1][cle]
		var pareil: bool = (a as Vector3).distance_to(b) < 0.6 if a is Vector3 else a == b
		if cle == "journal":
			var sans_nombres := func(ligne: String) -> String: return RegEx.create_from_string("[-0-9.,()]+").sub(ligne, "", true)
			pareil = a.map(sans_nombres) == b.map(sans_nombres)
		_verifier(pareil, "%s, %s : pareil%s" % [quoi, cle, "" if pareil else ", regardée %s, passée %s" % [a, b]])


func _appuyer(action: String) -> void:
	var evenement := InputEventAction.new()
	evenement.action = action
	evenement.pressed = true
	Input.parse_input_event(evenement)


# --- La mort du Sorcier -----------------------------------------------------------

func _sorcier_final() -> void:
	var fins := []
	for passee: bool in [false, true]:
		print("· %s" % ("passée" if passee else "regardée en entier"))
		await _ouvrir("essai", 0, {"boss_final": true})
		var iles: Node3D = get_first_node_in_group("iles_volantes")
		iles.faire_surgir()
		await _jusqu_a(func() -> bool: return iles.presentes, 1500)
		var evenement := get_first_node_in_group("evenement_manche")
		evenement._victoire = true
		evenement._presenter("iles", true)
		await _pas(80)
		var final: Node = get_first_node_in_group("boss_final")
		final.mannequins = true
		final.aller_a_la_phase(6)
		await _pas(20)
		final._finir()
		await _pas(5)
		_verifier(final.scene_a_passer() != "", "la scène commence : %s" % final.scene_a_passer())
		if passee:
			await _maintenir_espace()
			_verifier(_passeur.passe or not final.en_cours(), "une seconde : elle passe")
		_verifier(await _jusqu_a(func() -> bool: return not final.en_cours(), 1500), "elle finit")
		await _jusqu_a(func() -> bool: return not _passeur.passe, 60)
		await _pas(300)
		_verifier(Engine.time_scale == 1.0 and _corps.can_process() and _corps.is_on_floor(), "le héros est debout et libre")
		fins.append({"héros": _corps.global_position, "coffre": final.coffre.global_position if is_instance_valid(final.coffre) else Vector3.INF,
			"portail brisé": final.portail == null, "armes dues": root.get_node("Sauvegarde").compte.get(final.CLE_ARMES, 0),
			"scène effacée": not final.has_node("MortDuSorcier"), "dalle": final.dalle == null, "plancher": _joueur.personnage.plancher_pv,
			"sons coupés": range(AudioServer.bus_count).map(func(b: int) -> bool: return AudioServer.is_bus_mute(b))})
		root.get_node("Sauvegarde").compte.erase(final.CLE_ARMES)
	_comparer("la mort du Sorcier", fins)


# --- Le retour du sorcier ---------------------------------------------------------

func _sorcier_du_lieu() -> void:
	var fins := []
	for passee: bool in [false, true]:
		print("· %s" % ("passée" if passee else "regardée en entier"))
		await _ouvrir("essai", 0, {"lieu_sorcier": true})
		var lieux := get_nodes_in_group("lieux_vivants").filter(func(l: Node) -> bool: return l.id == "sorcier")
		if lieux.is_empty():
			_verifier(false, "le lieu du sorcier est sur la carte")
			return
		var lieu: Node3D = lieux[0]
		_corps.global_position = lieu.to_global(Vector3(0, 0.3, 16))
		await _pas(20)
		lieu.essayer_ici()  # pendant l'histoire, son portail se refermerait
		lieu.passer_a("vient")
		await _pas(10)
		_verifier(lieu.scene_a_passer() != "", "la scène commence : %s" % lieu.scene_a_passer())
		if passee:
			await _maintenir_espace()
			await _pas(2)
			_verifier(lieu.etape == "ouvert" and Engine.time_scale == 1.0, "une seconde : elle est passée, le jeu n'a pas accéléré")
		_verifier(await _jusqu_a(func() -> bool: return lieu.etape == "ouvert", 1500), "le portail est ouvert")
		await _pas(200)
		fins.append({"étape": lieu.etape, "sorcier": lieu.sorcier != null, "portail": lieu.portail.global_position,
			"ouvert": lieu._ouvert, "monde": lieu.monde_suivant(), "héros agit": _corps.can_process()})
	_comparer("le retour du sorcier", fins)


# --- Les autres cartes --------------------------------------------------------------

func _cartes() -> void:
	for carte: String in ["jeu", "jeanzantest"]:
		await _ouvrir(carte)
		_verifier(not Catalogue.systeme_actif(PasserLaScene.SYSTEME) and get_nodes_in_group(PasserLaScene.GROUPE).is_empty(),
			"%s : rien à passer" % carte)
	CarteHeritiere.preparer()
	await _ouvrir("essai")
	_verifier(get_nodes_in_group(PasserLaScene.GROUPE).is_empty(), "une carte qui hérite de l'essai : rien à passer")
	CarteHeritiere.ranger()
