extends SceneTree
## =============================================================================
## test_mort_animee.gd — La mort du joueur se voit
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mort_animee.gd

const Cartes := preload("res://scripts/cartes.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Terminal := preload("res://scripts/terminal_test.gd")
const MenuPause := preload("res://scripts/menu_pause.gd")
const RetourAuSpawn := preload("res://scripts/retour_au_spawn.gd")
const PLACE := Vector3(-180.0, 60.0, -180.0)

var _echecs := 0
var _joueur: CharacterBody3D
var _lecteur: AnimationPlayer
var _combat: Node
var _retour: Node
var _personnage: Personnage
var _commencees := 0
var _finies := 0    # une erreur de script arrête un cas sans le dire
var _morts := 0     # pv_change à 0 reçus
var _remises := 0   # actions lancées au noir
var _coups := 0     # coups donnés par les ennemis


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _w(appui: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_W
	e.pressed = appui
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _remise() -> void:
	_remises += 1


func _charger(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _images(60)
	_relier()


## Vrai de la mort au retour complet de l'image, rechargement compris.
func _en_scene() -> bool:
	return get_first_node_in_group("ecran_mort") != null \
		or is_instance_valid(_retour) and _retour.is_inside_tree() and _retour.en_cours()


## La carte vient de se recharger : retrouve ses nœuds. Renvoie faux si c'est la même.
func _suivre_la_carte() -> bool:
	if is_instance_valid(_joueur) and _joueur.is_inside_tree():
		return false
	while current_scene == null or not current_scene.is_node_ready():
		await process_frame
	_relier()
	return true


func _finir_la_scene() -> int:
	var images := 0
	while _en_scene() and images < 900:
		await _images(1)
		await _suivre_la_carte()
		images += 1
	await _images(3)
	return images


# Les nœuds de la carte ouverte, et un sol à part pour les essais au calme.
func _relier() -> void:
	_joueur = current_scene.find_child("Player", true, false)
	_lecteur = _joueur.get_node("AnimationPlayer")
	_combat = _joueur.get_node("CombatJoueur")
	_retour = _joueur.get_node("RetourAuSpawn")
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(200, 1, 200)
	sol.add_child(forme)
	current_scene.add_child(sol)
	sol.global_position = PLACE + Vector3(0, -0.5, 0)
	for ennemi in get_nodes_in_group("ennemis"):
		if ennemi.has_signal("coup_donne"):
			ennemi.connect("coup_donne", func() -> void: _coups += 1)


func _replacer(hauteur := 0.1) -> void:
	_joueur.global_position = PLACE + Vector3(0, hauteur, 0)
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()


## Secondes d'une scène au sol, d'après les données.
func _duree_prevue() -> float:
	return Catalogue.reglage("mort_au_sol_s") + Catalogue.reglage("mort_fondu_s") \
		+ Catalogue.reglage("mort_noir_s") + Catalogue.reglage("mort_ouverture_s")


func _tete() -> float:
	var squelette: Skeleton3D = _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]
	return (squelette.global_transform
		* squelette.get_bone_global_pose(squelette.find_bone("head"))).origin.y - _joueur.global_position.y


func _fenetre_ouverte() -> bool:
	return current_scene.get_node("Hud").panneau_ouvert != null \
		or current_scene.get_node("Dialogue").est_ouvert() \
		or current_scene.get_node("Boutique").est_ouvert() \
		or current_scene.get_node("Carte").est_ouverte()


## Tue le joueur par [param cause] (tuer() sans elle) et suit la scène jusqu'au
## bout. [param acharnement] : le feu continue de frapper le corps à chaque image.
func _mourir(acharnement := false, cause := Callable()) -> Dictionary:
	_morts = 0
	_remises = 0
	if cause.is_valid():
		await cause.call()
	else:
		_combat.tuer()
	var depart := _joueur.global_position
	_coups = 0
	for i in 2:
		RetourAuSpawn.quand_sombre(_joueur, _remise)  # deux demandes, une action
	var bilan := {"longueur": _lecteur.get_animation("mort_joueur/Death_A").length, "images": 0, "clip": _lecteur.current_animation, "noir_a": -1,
		"remise_avant_le_noir": false, "hauteur_au_noir": 0.0, "derive": 0.0,
		"clip_au_retour": "", "sorts": false, "noir": 0.0, "arbre_efface": true,
		"clip_vu": 0.0, "clip_coupe": false, "tete": INF, "camera": 0.0,
		"noir_avant_retour": 0, "noir_plein": 0, "couvre": true, "trou": false, "texte": "", "fenetre": false, "revenu_a": Vector3.INF, "recharge_s": 0.0}
	while _en_scene() and bilan["images"] < 900:
		if acharnement:
			_combat.recevoir_degats(1000)
			_combat.tuer()
		if _combat.lancer("boule_de_feu"):
			bilan["sorts"] = true
		var avant := _joueur.global_position
		var debut := Time.get_ticks_msec()
		await _images(1)
		if await _suivre_la_carte():
			bilan["recharge_s"] = (Time.get_ticks_msec() - debut) / 1000.0
		bilan["images"] += 1
		var voile: ColorRect = _retour._voile
		if voile != null:
			# Noir d'un trait : l'image ne revient pas avant la carte neuve.
			if bilan["noir_plein"] > 0 and voile.color.a < 1.0 and not _personnage.est_vivant():
				bilan["trou"] = true
			bilan["noir"] = maxf(bilan["noir"], voile.color.a)
			if voile.color.a >= 1.0:
				bilan["noir_plein"] += 1
				bilan["couvre"] = bilan["couvre"] \
					and voile.get_global_rect().encloses(root.get_visible_rect())
				if not _personnage.est_vivant():
					bilan["noir_avant_retour"] += 1
				var texte := voile.get_node_or_null("Texte") as Label
				if texte != null and texte.is_visible_in_tree() and texte.modulate.a >= 1.0:
					bilan["texte"] = texte.text
		if bilan["noir_a"] >= 0 and bilan["clip_au_retour"] == "":
			bilan["clip_au_retour"] = String(_lecteur.current_animation)
		var arbre := _joueur.get_node_or_null("ArbreAnimation") as AnimationTree
		if arbre != null and bilan["images"] > 2 and not _personnage.est_vivant() and arbre.active:
			bilan["arbre_efface"] = false
		if bilan["noir_a"] < 0:
			if _personnage.est_vivant():
				bilan["noir_a"] = bilan["images"]
				bilan["hauteur_au_noir"] = avant.y - PLACE.y
				bilan["revenu_a"] = _joueur.global_position
			else:
				bilan["derive"] = maxf(bilan["derive"], _a_plat(avant, depart))
				bilan["remise_avant_le_noir"] = bilan["remise_avant_le_noir"] or _remises > 0
				# Fini, le clip laisse le lecteur vide et le corps couché.
				if _lecteur.current_animation == "mort_joueur/Death_A":
					bilan["clip_vu"] = _lecteur.current_animation_position
				elif _lecteur.current_animation != "":
					bilan["clip_coupe"] = true
				bilan["tete"] = _tete()
				bilan["camera"] = maxf(bilan["camera"], root.get_camera_3d().global_position.distance_to(
					_joueur.global_position))
				if bilan["images"] > 2:
					bilan["fenetre"] = bilan["fenetre"] or _fenetre_ouverte()
	bilan["coups"] = _coups
	await _images(3)
	return bilan


## Une mort en entier, quelle qu'en soit la cause : la même scène partout.
func _verifier_la_scene(nom: String, preparer: Callable, cause := Callable()) -> void:
	print("--- %s ---" % nom)
	_commencees += 1
	var prete = true
	if preparer.is_valid():
		prete = await preparer.call()
	if prete == false:
		_verifier(false, "%s : le cas n'a pas pu être préparé" % nom)
		return
	var ancienne := current_scene.get_instance_id()
	_personnage.gagner_niveaux(3)
	var bilan := await _mourir(false, cause)
	# Le rechargement ne se compte pas en images : son temps réel s'ajoute.
	var duree: float = bilan["images"] / 60.0 + bilan["recharge_s"]
	var noir: float = bilan["noir_plein"] / 60.0 + bilan["recharge_s"]
	var longueur: float = bilan["longueur"]
	_verifier(bilan["clip_vu"] > longueur - 0.1 and not bilan["clip_coupe"] and bilan["arbre_efface"],
		"la chute se joue en entier (%.2f s sur %.2f)" % [bilan["clip_vu"], longueur])
	_verifier(bilan["tete"] < 0.6 and bilan["camera"] < 9.0,
		"il est couché, la caméra sur lui (tête à %.2f m, caméra à %.1f m)" % [bilan["tete"], bilan["camera"]])
	_verifier(noir >= Catalogue.reglage("mort_noir_s") - 0.2 and bilan["couvre"] and not bilan["trou"],
		"l'écran entier reste noir %.2f s, dont %.2f s de rechargement" % [noir, bilan["recharge_s"]])
	_verifier(bilan["noir_avant_retour"] > 8, "noir affiché avant le retour (%d images)" % bilan["noir_avant_retour"])
	_verifier(bilan["texte"] == "Tu es mort", "texte sur le noir (« %s »)" % bilan["texte"])
	_verifier(duree >= 3.0 and duree - bilan["recharge_s"] <= 4.7, "durée totale : %.2f s" % duree)
	_verifier(_a_plat(bilan["revenu_a"], current_scene.get_node("SpawnPoint").global_position) < 1.0,
		"revenu au départ")
	_verifier(current_scene.get_instance_id() != ancienne and _personnage.obtenir_niveau() == 1 and _remises == 0,
		"carte rechargée, partie neuve")
	_verifier(_morts == 1 and not bilan["sorts"] and _personnage.obtenir_pv() == _personnage.obtenir_pv_max(),
		"une mort (%d), aucun sort (%s), vie pleine (%d)" % [_morts, not bilan["sorts"], _personnage.obtenir_pv()])
	_verifier(not bilan["fenetre"], "aucune fenêtre ne cache la chute")
	_verifier(bilan["coups"] == 0, "les ennemis ne frappent plus (%d coups)" % bilan["coups"])
	_finies += 1


func _au_calme() -> bool:
	_replacer()
	await _images(20)
	return true


## Pose le joueur sur ce qu'il y a sous [param point], et attend qu'il y tienne.
func _poser(point: Vector3) -> bool:
	var rayon := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 3.0, point + Vector3.DOWN * 10.0)
	rayon.exclude = [_joueur.get_rid()]
	var sol := _joueur.get_world_3d().direct_space_state.intersect_ray(rayon)
	if sol.is_empty():
		return false
	_joueur.global_position = sol["position"] + Vector3.UP * 0.1
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	await _images(30)
	return _joueur.is_on_floor()


# Comme l'évènement, sans l'attendre. Chaque mort les remet sous terre.
func _lever_les_iles() -> Node3D:
	var iles: Node3D = current_scene.find_child("IlesVolantes", true, false)
	iles.faire_surgir()
	while not iles.presentes:
		await _images(1)
	get_first_node_in_group("evenement_manche")._presenter("iles", true)
	await _images(10)
	return iles


# Un vrai squelette porte le vrai dernier coup.
func _par_un_squelette() -> void:
	var tueur: Node3D = null
	for ennemi in get_nodes_in_group("ennemis"):
		if ennemi.get("donnees") is Dictionary and ennemi.donnees.get("attitude", "") == "hostile" \
				and not ennemi.is_in_group("boss") and ennemi.est_vivant():
			tueur = ennemi
			break
	if tueur == null:
		return
	_joueur.global_position = tueur.global_position + Vector3(1.5, 0.3, 0.0)
	_joueur.reset_physics_interpolation()
	for i in 1200:
		if not _personnage.est_vivant():
			return
		if _personnage.obtenir_pv() > 1:
			_personnage.definir_pv(1)
		await _images(1)


func _causes_et_situations() -> void:
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)
	Catalogue.forcer_systeme("coups_plafonnes", false)  # sinon les deux dragons ne tuent plus d'un coup
	await _verifier_la_scene("tué par Cethiel", _au_calme, func() -> void:
		var boss: Node = get_first_node_in_group("boss")
		boss._joueur = _joueur
		boss._tuer_le_joueur())
	# À deux (duel_dragons), un feu enlève une part de la vie : c'est le dernier point qu'il prend.
	await _verifier_la_scene("tué par le dragon volant", _au_calme, func() -> void:
		_personnage.definir_pv(1)
		get_first_node_in_group("dragon_attaques")._tuer(true, "mur de feu"))
	await _verifier_la_scene("tué par un squelette", Callable(), _par_un_squelette)
	await _verifier_la_scene("brûlé par une explosion", _au_calme, func() -> void:
		Explosion.blesser(_joueur, 999999))
	await _verifier_la_scene("étourdi", func() -> bool:
		await _au_calme()
		Etourdissement.appliquer(_joueur, 3.0)
		await _images(20)
		return Etourdissement.est_etourdi(_joueur))
	await _verifier_la_scene("bouclier levé, coup imparable", func() -> bool:
		await _au_calme()
		return _combat.lancer("blocage"), func() -> void: _combat.tuer(true))
	await _verifier_la_scene("en incantant", func() -> bool:
		await _au_calme()
		_combat.lancer("boule_de_feu")
		await _images(5)
		return _combat.incante())
	await _verifier_la_scene("en vol", func() -> bool:
		await _au_calme()
		_joueur.get_node("VolPlane").decoller()
		await _images(40)
		return _joueur.get_node("VolPlane").actif())
	await _verifier_la_scene("sur l'escalier", func() -> bool:
		var iles: Node3D = await _lever_les_iles()
		return await _poser(iles.to_global((iles.trajets[0][0] + iles.trajets[0][3]) / 2.0)))
	await _verifier_la_scene("sur une île", func() -> bool:
		var iles: Node3D = await _lever_les_iles()
		return await _poser(iles.to_global(iles.centre(0)) + Vector3(1.5, 0.0, 1.5)))
	await _verifier_la_scene("dans l'eau du lac", func() -> bool:
		return await _poser(Vector3(100.0, 1.0, -105.0)))
	await _verifier_la_scene("sac ouvert", func() -> bool:
		await _au_calme()
		current_scene.get_node("Hud")._ouvrir_panneau(current_scene.get_node("Hud").panneau_sac)
		return _fenetre_ouverte())
	var hud: Node = current_scene.get_node("Hud")
	hud._ouvrir_panneau(hud.panneau_sac)
	_verifier(hud.panneau_ouvert != null, "le sac se rouvre après")
	hud._fermer_tous_les_panneaux()
	await _verifier_la_scene("grande carte ouverte", func() -> bool:
		await _au_calme()
		current_scene.get_node("Carte").ouvrir()
		return _fenetre_ouverte())
	for fenetre in ["Dialogue", "Boutique"]:
		await _verifier_la_scene("%s ouvert" % fenetre, func() -> bool:
			for pnj in get_nodes_in_group("pnj_amicaux"):
				if Catalogue.obtenir_pnj(pnj.id_pnj).get("marchand", false) == (fenetre == "Boutique"):
					await _poser(pnj.global_position + Vector3(1.5, 0.3, 0.0))
					current_scene.get_node(fenetre).call("_ouvrir" if fenetre == "Dialogue" else "ouvrir", pnj)
					await _images(3)
					break
			return _fenetre_ouverte())
	await _tester_le_terminal()
	await _tester_la_pause()


func _lettre(touche: Key, lettre: String) -> void:
	for appui in [true, false]:
		var e := InputEventKey.new()
		e.keycode = touche
		e.physical_keycode = touche
		e.unicode = lettre.unicode_at(0) if appui and lettre != "" else 0
		e.pressed = appui
		Input.parse_input_event(e)
	Input.flush_buffered_events()


# Écrire pendant la scène : le terminal met le jeu en pause, la scène attend.
func _tester_le_terminal() -> void:
	print("--- terminal ouvert pendant la chute ---")
	await _au_calme()
	var trouves := root.get_children().filter(func(n: Node) -> bool: return n.get_script() == Terminal)
	if trouves.is_empty():
		_verifier(false, "terminal absent")
		return
	var terminal: Node = trouves[0]
	_combat.tuer()
	await _images(10)
	terminal.ouvrir()
	await _images(3)
	_lettre(KEY_A, "a")
	_lettre(KEY_B, "b")
	await _images(300)
	_verifier(_retour.en_cours() and paused and not _personnage.est_vivant() and terminal._ligne.text == "ab",
		"on écrit (« %s »), la scène attend" % terminal._ligne.text)
	terminal.fermer()
	await _finir_la_scene()
	_verifier(is_instance_valid(terminal) and not paused and _personnage.est_vivant(),
		"puis elle se termine, et le terminal garde ses messages")


# Échap marche pendant la scène : elle attend, puis reprend où elle en était.
func _tester_la_pause() -> void:
	print("--- pause pendant la chute ---")
	await _au_calme()
	var menu: Node = current_scene.get_children().filter(
		func(n: Node) -> bool: return n.get_script() == MenuPause)[0]
	_combat.tuer()
	await _images(20)
	_lettre(KEY_ESCAPE, "")
	await _images(300)
	_verifier(paused and menu.est_ouvert() and not _personnage.est_vivant(), "la scène attend")
	_lettre(KEY_ESCAPE, "")
	var reste := await _finir_la_scene()
	_verifier(not paused and _personnage.est_vivant() and reste / 60.0 < _duree_prevue(),
		"puis elle reprend et se termine (%.2f s)" % (reste / 60.0))


func _lancer() -> void:
	_personnage = root.get_node("Joueur").personnage
	_personnage.pv_change.connect(func(pv: int, _m: int) -> void:
		if pv <= 0:
			_morts += 1)
	await _charger("essai")
	# D'abord la scène seule, sans rechargement : ce que donne l'interrupteur éteint.
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)

	print("--- au sol, W tenue ---")
	_replacer()
	await _images(20)
	_w(true)
	await _images(20)
	var bilan := await _mourir()
	_verifier(bilan["clip"] == "mort_joueur/Death_A", "clip de mort joué (%s)" % bilan["clip"])
	_verifier(absf(bilan["images"] / 60.0 - _duree_prevue()) < 0.15, "durée : %.2f s" % (bilan["images"] / 60.0))
	_verifier(bilan["noir"] > 0.99, "écran noir")
	_verifier(bilan["arbre_efface"], "l'arbre d'animation ne masque pas la chute")
	_verifier(bilan["clip_au_retour"] == "kaykit/Idle_A",
		"debout quand l'image revient (%s)" % bilan["clip_au_retour"])
	_verifier(bilan["derive"] < 0.3 and not bilan["sorts"], "ni déplacement ni sort (%.2f m)" % bilan["derive"])
	_verifier(_remises == 1 and not bilan["remise_avant_le_noir"] and _morts == 1,
		"remise à zéro une fois, au noir (%d, %d mort)" % [_remises, _morts])
	_verifier(_personnage.obtenir_pv() == _personnage.obtenir_pv_max(), "points de vie au maximum")
	_verifier(not String(_lecteur.current_animation).begins_with("mort_joueur/"),
		"l'animation normale revient (%s)" % _lecteur.current_animation)
	var ici := _joueur.global_position
	await _images(30)
	_verifier(_a_plat(ici, _joueur.global_position) > 1.0, "W toujours tenue : il repart")
	_w(false)

	print("--- dans le feu ---")
	_replacer()
	await _images(20)
	bilan = await _mourir(true)
	_verifier(_morts == 1 and _remises == 1, "coups répétés : une seule mort (%d), une remise (%d)" % [_morts, _remises])
	_verifier(absf(bilan["images"] / 60.0 - _duree_prevue()) < 0.15, "durée inchangée : %.2f s" % (bilan["images"] / 60.0))

	print("--- en l'air ---")
	_replacer(30.0)
	await _images(2)
	bilan = await _mourir()
	_verifier(bilan["hauteur_au_noir"] < 0.5, "au sol avant le noir (%.2f m, %.2f s)" % [bilan["hauteur_au_noir"], bilan["images"] / 60.0])
	_verifier(_remises == 1, "une remise à zéro")

	print("--- en vol ---")
	_replacer()
	await _images(20)
	var vol := _joueur.get_node("VolPlane")
	vol.decoller()
	await _images(40)
	_verifier(vol.actif() and _joueur.global_position.y - PLACE.y > 3.0, "il est en vol")
	bilan = await _mourir()
	_verifier(not vol.actif(), "le vol s'arrête")
	_verifier(bilan["hauteur_au_noir"] < 0.5, "au sol avant le noir (%.2f m, %.2f s)" % [bilan["hauteur_au_noir"], bilan["images"] / 60.0])

	print("--- fermeture en pleine chute ---")
	_replacer()
	await _images(20)
	_remises = 0
	_combat.tuer()
	RetourAuSpawn.quand_sombre(_joueur, _remise)
	await _images(10)
	_retour.terminer_maintenant()
	_verifier(not _retour.en_cours() and _personnage.est_vivant() and _remises == 1,
		"le retour a lieu sur-le-champ, une fois")

	print("=== La règle de la carte d'essai : tout est perdu, la carte se recharge ===")
	await _causes_et_situations()

	print("--- carte de jeu : mécanisme éteint ---")
	await _charger("jeu")
	_replacer()
	await _images(10)
	_remises = 0
	_combat.tuer()
	RetourAuSpawn.quand_sombre(_joueur, _remise)
	await _images(2)
	_verifier(_personnage.est_vivant() and not _retour.en_cours() and _remises == 1,
		"retour immédiat, comme avant")

	_verifier(_finies > 0 and _finies == _commencees, "les %d cas sont allés au bout (%d)" % [_commencees, _finies])
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
