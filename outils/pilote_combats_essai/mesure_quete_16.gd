extends SceneTree
## =============================================================================
## mesure_quete_16.gd — Quête 16 : le héros a-t-il de quoi sortir des zones, et les touches
## du pilote arrivent-elles à temps ?
## =============================================================================
##   godot --headless --path . -s res://outils/pilote_combats_essai/mesure_quete_16.gd -- acc=4
## Mesures seulement : il pose le héros et change de phase (commandes), donc il ne prouve rien
## sur la quête. Le Sorcier est arrêté pendant les déplacements ; les touches et la souris
## passent par mains.gd, comme dans le combat.
##   1. la souris envoyée par la fenêtre (avant) ou en points du jeu, et les appuis
##   2. les mètres : course de face, de côté, à reculons, saut, dash, saut et dash
##   3. chaque zone, à chaque phase : les mètres pour en sortir, le temps annoncé, le temps qu'il faut

const Mains := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Cartes := preload("res://scripts/cartes.gd")
const NIVEAU := 60
const REACTION_S := 0.3
const PLACES := 60

var _joueur: CharacterBody3D
var _temps := 0.0
var _final: Node
var _mains: Mains
var _images := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _process(_delta: float) -> bool:
	_images += 1
	return false


# --- Ce que mains.gd demande au pilote ---------------------------------------------------

func _noter(texte: String) -> void:
	if texte.contains("(dash)") or texte.contains("(roulade)"):
		print("MAINS | ", texte)


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


func _touche(code: Key, enfoncee: bool) -> void:
	var evenement := InputEventKey.new()
	evenement.physical_keycode = code
	evenement.keycode = code
	evenement.pressed = enfoncee
	Input.parse_input_event(evenement)


# --- Le déroulé --------------------------------------------------------------------------

func _lancer() -> void:
	var acc := 1
	for mot in OS.get_cmdline_user_args():
		if mot.begins_with("acc="):
			acc = maxi(1, int(mot.trim_prefix("acc=")))
	seed(7)
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("boss_final", true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	root.get_node("Joueur").reinitialiser()
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready():
			break
	root.get_node("Sauvegarde").actif = false
	_joueur = current_scene.get_node("Player")
	_final = get_first_node_in_group("boss_final")
	_personnage().gagner_niveaux(NIVEAU - _personnage().obtenir_niveau())
	_personnage().restaurer_tout()
	Engine.physics_ticks_per_second = 60 * acc
	Engine.max_physics_steps_per_frame = 8 * acc
	Engine.time_scale = acc
	_mains = Mains.new(self)
	print("MESURE | accéléré %d fois ; course %.1f m/s, à reculons %.2f fois" % [acc, _joueur.vitesse, _joueur.part_recul])
	print("MESURE | barre des sorts : %s" % [_personnage().sorts.obtenir_barre()])
	print("MESURE | fenêtre %s, vue du jeu %s, échelle %s" % [root.size, root.get_visible_rect().size, root.get_final_transform().get_scale()])
	for a_l_echelle: bool in [false, true]:
		Mains.souris_a_l_echelle = a_l_echelle
		await _mesurer_les_mains("en points du jeu" if a_l_echelle else "par la fenêtre")
	Mains.souris_a_l_echelle = true
	for a_chaque_pas: bool in [false, true]:
		Mains.livre_a_chaque_pas = a_chaque_pas
		await _mesurer_les_sorts("touches livrées à chaque pas" if a_chaque_pas else "touches livrées à chaque image")
	if "sorts" in OS.get_cmdline_user_args():
		quit(0)
		return
	await _mesurer_les_metres()
	_mesurer_les_zones()
	print("=== fini ===")
	quit(0)


func _pas() -> void:
	_mains.livrer()
	await physics_frame
	_temps += 1.0 / 60.0
	_mains.tic(1.0 / 60.0)


func _attendre(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		await _pas()


# Le héros au milieu d'une dalle entière, le Sorcier et ses fantômes arrêtés.
func _poser(phase := 1) -> void:
	_mains.lacher_tout()
	Commandes.executer("/phase %d" % phase)
	_final.set_physics_process(false)
	_final.fantomes.activer(false)
	_final.sorcier.set_physics_process(false)
	_personnage().restaurer_tout()
	OutilsJoueur.poser(_joueur, Transform3D(Basis(Vector3.UP, PI), _final.sorcier.terrain.global_position + Vector3(8.0, 0.1, -12.0)))
	await _attendre(3.0)


# --- 1. La souris et les appuis -------------------------------------------------------------

func _mesurer_les_mains(comment: String) -> void:
	await _poser()
	var images := _images
	var pas := Engine.get_physics_frames()
	var voulu := wrapf(float(_joueur.cap) + PI / 2.0, -PI, PI)
	var depart := float(_joueur.cap)
	var tourne := 0.0
	var avant := depart
	var atteint := -1.0
	_mains.tourner_vers_cap(voulu)
	for i in 180:
		await _pas()
		tourne += absf(float(_joueur.cap) - avant)
		avant = float(_joueur.cap)
		if atteint < 0.0 and _mains.cap_atteint():
			atteint = i / 60.0
	print("MESURE | souris %s : %.1f pas de physique par image ; un quart de tour demandé : tourné de %.0f° en tout en 3 s, cap atteint à %.2f s, écart à la fin %.0f°" % [
		comment, float(Engine.get_physics_frames() - pas) / maxi(_images - images, 1), rad_to_deg(tourne), atteint,
		rad_to_deg(absf(angle_difference(float(_joueur.cap), voulu)))])
	var sauts := 0
	for fois in 10:
		_mains.sauter()
		var parti := false
		for i in 75:
			await _pas()
			parti = parti or not _joueur.is_on_floor()
		sauts += int(parti)
	print("MESURE | souris %s : %d sauts partis sur 10 appuis de trois pas" % [comment, sauts])


# Chaque sort de la barre, au repos : la case de l'écran l'a-t-elle vu, part-il, et sinon la
# réponse du jeu (avec --debug).
func _mesurer_les_sorts(comment: String) -> void:
	var hud: Node = null
	for n: Node in current_scene.find_children("*", "", true, false):
		if n.get("emplacements_sorts") is Array:
			hud = n
	var vus := [0]
	var compter := func(_case: Variant) -> void: vus[0] += 1
	for case: Object in hud.emplacements_sorts:
		case.sort_declenche.connect(compter)
	var dits: Array[String] = []
	var ecouter := func(ligne: String) -> void:
		if ligne.contains("refus"):
			dits.append(ligne)
	root.get_node("Debug").ligne_notee.connect(ecouter)
	for sort: String in ["dash", "coup_puissant", "boule_de_feu"]:
		await _poser()
		vus[0] = 0
		var partis := _mains.partis
		var mana := _personnage().obtenir_mana()
		_mains.lancer(sort)
		await _attendre(1.0)
		print("MESURE | %s, %s : case vue %d fois, parti %d fois, mana %d → %d, pause %s ; %s" % [comment, sort, vus[0], _mains.partis - partis,
			mana, _personnage().obtenir_mana(), paused, dits])
		dits.clear()
	for case: Object in hud.emplacements_sorts:
		case.sort_declenche.disconnect(compter)
	root.get_node("Debug").ligne_notee.disconnect(ecouter)


# --- 2. Les mètres ----------------------------------------------------------------------------

func _plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _mesurer_les_metres() -> void:
	for sens: Array in [["de face", ["avancer"]], ["de côté", ["pas_droite"]], ["à reculons", ["reculer"]], ["à reculons de biais", ["reculer", "pas_droite"]]]:
		await _poser()
		for action: String in sens[1]:
			_mains.tenir(action, true)
		await _attendre(0.2)
		var ici := _joueur.global_position
		await _attendre(1.0)
		print("MESURE | course %s : %.1f m en 1 s" % [sens[0], _plat(_joueur.global_position, ici)])
	for essai: Array in [["saut en courant", 0.0], ["saut en courant, dash à 0.30 s", 0.3], ["saut en courant, dash à 0.60 s", 0.6]]:
		await _poser()
		_mains.tenir("avancer", true)
		await _attendre(0.3)
		var ici := _joueur.global_position
		_mains.sauter()
		var t := 0.0
		var dashe := false
		while t < 3.0:
			await _pas()
			t += 1.0 / 60.0
			if float(essai[1]) > 0.0 and t >= float(essai[1]) and not dashe:
				dashe = _mains.lancer("dash")
			if t > 0.2 and _joueur.is_on_floor():
				break
		print("MESURE | %s : %.1f m d'un appui à l'autre, %.2f s en l'air%s" % [essai[0], _plat(_joueur.global_position, ici), t,
			"" if float(essai[1]) == 0.0 else ", dash parti : %s" % ("oui" if dashe else "non")])
	for sort: String in ["dash", "roulade"]:
		await _poser()
		await _attendre(3.0)
		var ici := _joueur.global_position
		if not _mains.lancer(sort):
			print("MESURE | %s : pas dans la barre de ce héros" % sort)
			continue
		await _attendre(0.6)
		print("MESURE | %s à l'arrêt : %.1f m en 0,6 s" % [sort, _plat(_joueur.global_position, ici)])


# --- 3. Les zones --------------------------------------------------------------------------------

# De la place visée au sol sûr le plus proche, tout droit, à 0,4 m du bord de la zone. Dalle entière.
func _sortie(plan: Object, terrain: Node3D, ici: Vector3) -> float:
	var loin := 0.5
	while loin <= 40.0:
		for i in 48:
			var la := ici + Vector3(loin, 0.0, 0.0).rotated(Vector3.UP, TAU * i / 48.0)
			if terrain.porte(la) and not plan.emporte(la, 0.4):
				return loin
		loin += 0.25
	return INF


func _mesurer_les_zones() -> void:
	for phase in range(1, 7):
		Commandes.executer("/phase %d" % phase)
		var sorcier: Node3D = _final.sorcier
		var terrain: Node3D = sorcier.terrain
		for attaque: Array in [["ombre", "lances"], ["ombre", "croix"], ["vide", "implosion"], ["neant", "rayon"]]:
			var magie: Node = sorcier.magies[attaque[0]]
			var fiche: Dictionary = magie.reglages[attaque[1]]
			var temps: float = sorcier._temps_de(attaque[1])[0]
			var sorties: Array = []
			for i in PLACES:
				var ici: Vector3 = terrain.place_sure(terrain.global_position + Vector3(sqrt(randf()) * 24.0, 0.0, 0.0).rotated(Vector3.UP, randf() * TAU))
				sorties.append(_sortie(terrain.prevoir(magie.zones(attaque[1], ici)), terrain, ici))
			sorties.sort()
			var pire: float = sorties[-1]
			var frein := float(fiche.get("aspiration", 0.0))
			print("MESURE | phase %d, %s : annoncée %.1f s ; sortir demande %.1f m (milieu), %.1f m (pire) ; au pire %.1f s de face, %.1f s à reculons, réaction de %.1f s comprise ; assez de temps : face %s, reculons %s" % [
				phase, attaque[1], temps, sorties[PLACES / 2], pire, REACTION_S + pire / (_joueur.vitesse - frein),
				REACTION_S + pire / maxf(_joueur.vitesse * _joueur.part_recul - frein, 0.01), REACTION_S,
				"oui" if REACTION_S + pire / (_joueur.vitesse - frein) <= temps else "NON",
				"oui" if REACTION_S + pire / maxf(_joueur.vitesse * _joueur.part_recul - frein, 0.01) <= temps else "NON"])
