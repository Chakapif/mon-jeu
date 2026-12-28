extends SceneTree
## =============================================================================
## test_boss_final_foudre.gd — La plateforme de l'Élémentaire de foudre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_foudre.gd
##   ... -- --seulement=combat    une seule partie (voir PARTIES)
##   ... -- --trace               ce que fait le pilote, deux fois par seconde
##
## Un pilote joue avec les vraies touches : courir, sauter, parer, dasher, et les
## vraies attaques. Le jeu tourne quatre fois plus vite, au même pas de calcul.
## Code de sortie 1 si un test échoue.

const Butin := preload("res://scripts/butin.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const SCENE := "res://scenes/boss_final/foudre/plateforme.tscn"
const FANTOME := "res://scenes/boss_final/foudre/fantome.tscn"
const PARTIES := ["donnees", "cases", "aimant", "boule", "socle", "grand_eclair", "pylones", "plongeon", "moities",
	"circuit", "examens", "mort", "fantome", "arret", "combat", "branchement"]
const TOUS := ["air", "eau", "feu", "terre"]
const ALLURE := 4
const LIEU := Vector3(0, 600, 0)

var _monde: Node3D
var _joueur: CharacterBody3D
var _combat: Node
var _p: Node3D  # la plateforme
var _echecs := 0
var _touches := {}       # action -> tenue
var _saut := 0           # pas avant de relâcher la touche
var _punitions: Array = []
var _trace := false
var _pas_de_trace := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== La plateforme de la foudre ===")
	Engine.physics_ticks_per_second = 60 * ALLURE
	Engine.max_physics_steps_per_frame = 8 * ALLURE
	Engine.time_scale = ALLURE
	seed(7)
	Catalogue.choisir_reglages("essai")
	var parties := PARTIES
	for argument in OS.get_cmdline_user_args():
		if argument == "--trace":
			_trace = true
		if argument.begins_with("--seulement="):
			parties = Array(argument.get_slice("=", 1).split(","))
	for partie: String in parties:
		print("--- ", partie)
		await call("_tester_" + partie)
		_lacher_tout()
	if _monde != null:
		_monde.free()
	Engine.time_scale = 1.0
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils --------------------------------------------------------------------

func _pas() -> void:
	if _trace:
		_tracer()
	await physics_frame


func _tracer() -> void:
	_pas_de_trace += 1
	if _pas_de_trace % 30 != 0 or _p == null or not _p.aimants.has(_joueur):
		return
	var ici: Vector3 = _joueur.global_position - LIEU
	print("  %6.1f  (%.1f %.1f %.1f) %s etat=%d sol=%s etourdi=%s dash=%.1f bouclier=%s danger=%.1f boules=%s phase=%d allumes=%s punitions=%d" % [
		_pas_de_trace / 60.0, ici.x, ici.y, ici.z, _aimant().couleur, _aimant().etat, _joueur.is_on_floor(),
		Etourdissement.est_etourdi(_joueur), _combat.recharge_restante("dash"), _combat.bouclier_leve(),
		_danger(_joueur.global_position),
		_boules().map(func(b: Node3D) -> float: return snappedf(b.global_position.distance_to(_joueur.global_position), 0.1)),
		_p.rang, _p.pylones.map(func(py: Node3D) -> int: return int(py.allume())), _punitions.size()])
	if _p.elementaire.touchable:
		print("          examen %.0f %%, à %.1f m, incante=%s occupé=%s" % [_p.examen.avance() * 100.0,
			_p.elementaire.distance_bord(_joueur.global_position), _combat.incante(), _combat.en_action()])


func _secondes(duree: float) -> void:
	for i in roundi(duree * 60.0):
		await physics_frame


## Un monde neuf : une plateforme, un joueur dessus, tous les esprits sauf la foudre.
func _preparer(acquis: Array = TOUS, demarrer := false) -> void:
	_lacher_tout()
	if _monde != null:
		_monde.free()
	root.get_node("Joueur").reinitialiser()
	_monde = Node3D.new()
	root.add_child(_monde)
	current_scene = _monde
	_joueur = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_joueur)
	_combat = _joueur.get_node("CombatJoueur")
	_p = load(SCENE).instantiate()
	_monde.add_child(_p)
	_p.global_position = LIEU
	_poser(_p.arrivee().origin)
	if not demarrer:
		_p._r = _p._r.duplicate(true)
		_p._r["entree_s"] = 1e9  # le combat ne commence pas tout seul
	_p.demarrer([_joueur], acquis)
	_punitions = []
	_p.punitions.commencee.connect(func(_j: Node3D, esprit: String, erreur: String, majeure: bool) -> void:
		_punitions.append([esprit + "." + erreur, majeure]))
	await _secondes(0.3)


func _poser(point: Vector3) -> void:
	_joueur.global_position = point
	_joueur.velocity = Vector3.ZERO


func _en(x: float, z: float, y := 0.05) -> Vector3:
	return _p.arene.to_global(Vector3(x, y, z))


func _tenir(action: String, tenue: bool) -> void:
	if _touches.get(action, false) == tenue:
		return
	_touches[action] = tenue
	if tenue:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _lacher_tout() -> void:
	_saut = 0
	Input.action_release("sauter")
	for action: String in _touches.keys():
		_tenir(action, false)


## Court vers [param point] ; vrai quand il y est.
func _vers(point: Vector3, pres := 0.6) -> bool:
	var vers := point - _joueur.global_position
	vers.y = 0.0
	if vers.length() <= pres:
		_tenir("avancer", false)
		return true
	_joueur.cap = atan2(vers.x, vers.z)
	_tenir("avancer", true)
	return false


func _sauter() -> void:
	Input.action_press("sauter")
	await _pas()
	Input.action_release("sauter")


## Pour le pilote, à chaque pas : un appui ne compte qu'au pas d'après, et un
## second appui trop tôt l'effacerait.
func _appuyer_sur_saut() -> void:
	if _saut == 0:
		_saut = 4
		Input.action_press("sauter")


func _relacher_le_saut() -> void:
	if _saut > 0:
		_saut -= 1
		if _saut == 0:
			Input.action_release("sauter")


## Saute vers [param point] en y courant.
func _sauter_vers(point: Vector3) -> void:
	_vers(point)
	await _sauter()


func _neuf() -> void:
	_combat.interrompre()
	_combat._recharges.clear()
	root.get_node("Joueur").personnage.restaurer_tout()
	_p.punitions.tout_lever()
	_punitions.clear()


func _aimant() -> Node3D:
	return _p.aimants[_joueur]


# --- Données, cases, aimant ------------------------------------------------------

func _tester_donnees() -> void:
	await _preparer()
	_verifier(_p is PlateformeElement and _p.element == "foudre", "la racine est une PlateformeElement « foudre »")
	_verifier(_p.arrivee().origin.distance_to(LIEU) < 10.0, "le repère Arrivee est sur l'arène")
	var couleurs: Array = _p.pylones.map(func(pylone: Node3D) -> String: return pylone.couleur)
	_verifier(couleurs.count("bleu") == 2 and couleurs.count("violet") == 2, "deux pylônes bleus, deux violets")
	_verifier(_joueur.is_on_floor(), "le joueur tient debout sur l'arène")
	_verifier(_p.elementaire._animations != null, "le modèle Hywirl est là, avec ses animations")
	var avant: int = _p.elementaire.personnage.obtenir_pv()
	_p.elementaire.subir_degats(500)
	_verifier(_p.elementaire.personnage.obtenir_pv() == avant, "debout, il est intouchable")


func _tester_cases() -> void:
	await _preparer()
	var case := Vector2i(4, 4)
	_poser(_p.arene.milieu(case) + Vector3.UP * 0.05)
	await _secondes(0.1)
	_p.arene.allumer(_p.arene.damier(0))
	_verifier(_p.arene.allumee(case) and not _p.arene.allumee(Vector2i(5, 4)), "une case sur deux s'allume")
	await _secondes(2.3)
	_verifier(_punitions.is_empty(), "rien pendant 2,3 s")
	await _secondes(0.4)
	_verifier(_punitions == [["terre.case", false]], "à 2,5 s, la case allumée se décharge : %s" % [_punitions])
	_p.arene.allumer(_p.arene.damier(0))
	_verifier(not _p.arene.allumee(case), "après une punition, sa case ne se rallume pas")

	_p.arene.tout_eteindre()
	_neuf()
	_poser(_p.arene.milieu(Vector2i(5, 4)) + Vector3.UP * 0.05)
	_p.arene.allumer(_p.arene.damier(0))
	await _secondes(2.8)
	_verifier(_punitions.is_empty(), "sur une case éteinte, rien")
	_poser(_p.arene.milieu(case) + Vector3.UP * 0.05)
	await _secondes(3.0)
	_p.arene.allumer(_p.arene.damier(0))
	await _secondes(2.2)
	await _sauter()
	await _secondes(1.0)
	_verifier(_punitions.is_empty(), "en l'air au moment de la décharge, rien")


func _tester_aimant() -> void:
	await _preparer()
	for pylone in _p.pylones:
		pylone.fige = true
	var bleu: Node3D = _p.pylones[0]
	var violet: Node3D = _p.pylones[1]
	_verifier(_aimant().couleur == "violet", "on commence en violet")
	_poser(_en(8, 8))
	await _secondes(0.2)
	_vers(bleu.global_position)
	await _secondes(0.1)
	_verifier(_aimant().etat == 0, "courir vers un pylône ne fait rien")
	var depart := _joueur.global_position
	var arrivee := [false]
	_aimant().accroche.connect(func(_pole: Node3D) -> void: arrivee[0] = true)
	await _sauter_vers(bleu.global_position)
	var images := 0
	var plus_vite := 0.0
	while not arrivee[0] and images < 200:
		var avant := _joueur.global_position
		await _pas()
		if _aimant().etat == 1:
			plus_vite = maxf(plus_vite, avant.distance_to(_joueur.global_position) * 60.0)
		images += 1
	_lacher_tout()
	var distance := depart.distance_to(_joueur.global_position)
	_verifier(arrivee[0] and bleu.porte(_joueur), "sauter vers le bleu l'attire : %.0f m en %.2f s" % [distance, images / 60.0])
	_verifier(plus_vite > 38.0 and plus_vite < 55.0, "à 40 m/s environ (%.0f au plus)" % plus_vite)
	_verifier(_joueur.is_physics_processing(), "à l'arrivée, le joueur a repris la main")
	await _secondes(0.3)
	_verifier(bleu.porte(_joueur) and _joueur.is_on_floor(), "il tient debout sur le socle")

	# Même couleur : de loin rien, de près repoussé.
	_poser(_en(-10, 10))
	await _secondes(0.2)
	await _sauter_vers(violet.global_position)
	await _secondes(1.2)
	_lacher_tout()
	_verifier(_aimant().etat == 0 and _punitions.is_empty(), "même couleur, de loin : un saut ordinaire")
	_poser(_en(6, -6))
	await _secondes(0.2)
	var avant_choc := _joueur.global_position
	await _sauter_vers(violet.global_position)
	await _secondes(0.1)
	_verifier(_aimant().etat == 2, "même couleur, de près : repoussé")
	_lacher_tout()
	var haut := 0.0
	for i in 120:
		await _pas()
		haut = maxf(haut, _joueur.global_position.y - LIEU.y)
	_verifier(haut > 2.5 and _joueur.is_on_floor() and _p.arene.morceau_sous(_joueur.global_position) >= 0,
		"dans les airs (%.1f m), puis reposé sur l'arène" % haut)
	_verifier(avant_choc.distance_to(violet.global_position) + 5.0 < _joueur.global_position.distance_to(violet.global_position),
		"loin du pylône")
	_verifier(_punitions == [["air.meme_couleur", false]], "une punition mineure de l'Esprit du vent : %s" % [_punitions])


func _tester_boule() -> void:
	await _preparer()
	_poser(_en(0, 8))
	await _secondes(0.2)
	_p.attaques.lancer("boule", _p.elementaire, _joueur)
	var couleur: String = _aimant().couleur
	var images := 0
	while _boules().size() > 0 and images < 600:
		if _boules()[0].global_position.distance_to(_joueur.global_position) < 5.0:
			_combat.lancer("blocage")
		await _pas()
		images += 1
	_verifier(_aimant().couleur != couleur, "la boule parée change la charge (%s)" % _aimant().couleur)
	_verifier(_punitions.is_empty(), "parée, elle ne coûte rien")
	_verifier(images / 60.0 > 2.4, "annoncée : %.1f s avant de toucher" % (images / 60.0))

	_neuf()
	couleur = _aimant().couleur
	_poser(_en(0, 8))
	await _secondes(0.2)
	_p.attaques.lancer("boule", _p.elementaire, _joueur)
	images = 0
	var dashe := false
	while _boules().size() > 0 and images < 900:
		if not dashe and _boules()[0].global_position.distance_to(_joueur.global_position) < 3.4:
			_joueur.cap = PI / 2.0
			dashe = _combat.lancer("dash")
		await _pas()
		images += 1
	_verifier(dashe and _punitions.is_empty() and _aimant().couleur == couleur,
		"esquivée au dash, on garde sa charge : %s" % [_punitions])

	_neuf()
	_poser(_en(0, 8))
	_p.attaques.lancer("boule", _p.elementaire, _joueur)
	await _secondes(5.0)
	_verifier(_punitions == [["eau.boule", false]], "ni parée ni esquivée : %s" % [_punitions])


func _tester_socle() -> void:
	await _preparer()
	var bleu: Node3D = _p.pylones[0]
	_poser(bleu.place_d_accroche(LIEU))
	await _secondes(2.2)
	_verifier(bleu.porte(_joueur) and _punitions.is_empty(), "sur un socle allumé, 2,2 s de répit")
	await _secondes(0.6)
	_verifier(_punitions == [["feu.etincelles", false]], "à y rester, les étincelles brûlent : %s" % [_punitions])

	# Dos au socle, la caméra passe au travers au lieu de se coller à la tête.
	_neuf()
	var pied := Vector3(bleu.global_position.x, LIEU.y, bleu.global_position.z)
	var dehors := (LIEU - pied).normalized()
	_poser(pied + dehors * 4.2 + Vector3.UP * 0.05)
	_joueur.cap = atan2(dehors.x, dehors.z)
	_joueur.camera_rig.rotation.y = _joueur.cap + PI
	await _secondes(0.3)
	var bras: SpringArm3D = _joueur.camera_rig.spring_arm
	_verifier(bras.get_hit_length() > bras.spring_length - 0.2,
		"dos au socle, la caméra garde ses distances (%.1f m)" % bras.get_hit_length())


func _tester_grand_eclair() -> void:
	await _preparer()
	_poser(_en(0, 8))
	await _secondes(0.2)
	_p.attaques.lancer("grand_eclair", _p.elementaire, _joueur)
	await _secondes(2.3)
	_verifier(_punitions.is_empty(), "l'ombre au sol prévient : rien pendant 2,3 s")
	await _secondes(0.4)
	_verifier(_punitions == [["foudre.grand_eclair", true]], "resté dans l'ombre, grosse punition : %s" % [_punitions])
	_neuf()
	_poser(_en(0, 8))
	await _secondes(0.2)
	_p.attaques.lancer("grand_eclair", _p.elementaire, _joueur)
	_poser(_en(7, 8))
	await _secondes(3.0)
	_verifier(_punitions.is_empty(), "sorti de l'ombre, rien")


func _boules() -> Array:
	return _p.attaques.get_children().filter(func(n: Node) -> bool: return n is Node3D and n.has_method("lancer") and not n.is_queued_for_deletion())


# --- Phase 1 -----------------------------------------------------------------------

func _tester_pylones() -> void:
	await _preparer()
	_p.commencer_phase(1)
	var bleu: Node3D = _p.pylones[0]
	_verifier(_p.phase.allumes().size() == 4, "les quatre pylônes brillent")
	bleu.subir_degats(100)
	_verifier(bleu.allume(), "frappé d'en bas, il reste allumé")
	_poser(bleu.place_d_accroche(LIEU))
	bleu.subir_degats(1)
	_verifier(not bleu.allume(), "dessus et de couleur contraire, un seul coup l'éteint")
	_poser(_p.pylones[1].place_d_accroche(LIEU))
	_p.pylones[1].subir_degats(100)
	_verifier(_p.pylones[1].allume(), "dessus mais de même couleur, il reste allumé")
	_p.phase.set_physics_process(false)
	_p.attaques.effacer()
	_poser(_en(0, 0))
	await _secondes(29.0)
	_verifier(not bleu.allume(), "encore éteint après 29 s")
	await _secondes(1.5)
	_verifier(bleu.allume(), "rallumé après 30 s")

	for essai in 3:
		await _preparer()
		_p.commencer_phase(1)
		var duree := await _jouer_les_pylones(30.0)
		_verifier(duree < 30.0, "le pilote éteint les quatre en %.1f s, %d parade(s), punitions %s" % [duree, _parades, _punitions])


var _parades := 0


## Joue la phase 1 jusqu'à ce que les quatre soient éteints. Renvoie les secondes.
func _jouer_les_pylones(limite: float) -> float:
	_parades = 0
	var compter := func(_couleur: String) -> void: _parades += 1
	_aimant().couleur_changee.connect(compter)
	var images := 0
	var derniere := -INF
	while images < limite * 60.0 and is_instance_valid(_p.phase) and _p.rang == 1 and not _p.phase.plonge:
		images += 1
		derniere = _un_pas_de_pylones(images, derniere)
		await _pas()
	_lacher_tout()
	return images / 60.0


func _un_pas_de_pylones(images: int, derniere: float) -> float:
	_relacher_le_saut()
	if not _joueur.is_physics_processing() or Etourdissement.est_etourdi(_joueur):
		return derniere
	var contraires: Array = _p.phase.allumes().filter(func(py: Node3D) -> bool: return py.couleur != _aimant().couleur)
	# Plus rien de couleur contraire : il lui faut une parade, une toutes les 5 s.
	var boules := _boules()
	if not boules.is_empty():
		var ecart: float = boules[0].global_position.distance_to(_joueur.global_position + Vector3.UP)
		if contraires.is_empty() and ecart < 4.0 and images / 60.0 - derniere >= 5.0 and _combat.lancer("blocage"):
			derniere = images / 60.0
		elif not contraires.is_empty() and ecart < 3.4 and not _combat.bouclier_leve():
			_joueur.cap += PI / 2.0
			_combat.lancer("dash")
	for pylone: Node3D in _p.pylones:
		if not pylone.porte(_joueur):
			continue
		if pylone in contraires:
			_tenir("avancer", false)
			_combat.lancer("lancer_poignards")
			return derniere
	if contraires.is_empty():
		_esquiver_vers(_en(0, 0))
		return derniere
	contraires.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return _joueur.global_position.distance_to(a.global_position) < _joueur.global_position.distance_to(b.global_position))
	var but: Node3D = contraires[0]
	var sens: Vector3 = but.global_position - _joueur.global_position
	sens.y = 0.0
	if _joueur.is_on_floor() and _aimant().pole_vise(sens) == but:
		_vers(but.global_position)
		_appuyer_sur_saut()
	else:
		_esquiver_vers(_en(0, 0))
	return derniere


## Court vers [param but] en évitant ce qui va tomber.
func _esquiver_vers(but: Vector3) -> void:
	var ici := _joueur.global_position
	var sens := but - ici
	sens.y = 0.0
	var essais: Array[Vector3] = []
	if sens.length() > 0.8:
		for angle: float in [0.0, 0.6, -0.6, 1.3, -1.3, 2.2, -2.2, PI]:
			essais.append(sens.normalized().rotated(Vector3.UP, angle))
	else:
		essais.append(Vector3.ZERO)
		for i in 8:
			essais.append(Vector3.BACK.rotated(Vector3.UP, i * TAU / 8.0))
	var choix := essais[0]
	var meilleur := -INF
	for i in essais.size():
		var la: Vector3 = ici + essais[i] * 3.5
		if _p.arene.morceau_sous(la) < 0:
			continue
		var pres: Vector3 = ici + essais[i] * 1.5
		var note := minf(_danger(la), 2.0) * 2.0 + minf(_danger(pres), 0.6) - i * 0.15
		if note > meilleur:
			meilleur = note
			choix = essais[i]
	if choix == Vector3.ZERO:
		_tenir("avancer", false)
	else:
		_vers(ici + choix * 5.0)


func _danger(point: Vector3) -> float:
	return minf(_p.arene.menace(point), _p.attaques.menace(point))


func _tester_plongeon() -> void:
	await _preparer()
	_p.commencer_phase(1)
	_eteindre_tout()
	_verifier(_p.phase.plonge, "les quatre éteints, il plonge")
	await _secondes(4.0)
	_verifier(_punitions == [["eau.plongeon", false]], "touché sans parer : %s" % [_punitions])
	_verifier(_p.rang == 1 and _p.phase != null, "et il recommence")
	_verifier(_p.phase.allumes().is_empty(), "les pylônes restent éteints pendant ce temps")
	_neuf()
	var ouvert := [0]
	_p.examen_ouvert.connect(func(rang: int) -> void: ouvert[0] = rang)
	var images := 0
	var couleur: String = _aimant().couleur
	while ouvert[0] == 0 and images < 1200:
		await _pas()
		images += 1
		if _p.phase != null and _p.phase._chute >= 0.0 and _p.phase._chute < 0.4:
			_combat.lancer("blocage")
	_verifier(ouvert[0] == 1, "paré, il se vide dans le sol : l'examen s'ouvre")
	_verifier(_p.elementaire.touchable and absf(_p.elementaire.global_position.y - LIEU.y) < 0.1, "à terre et touchable")
	_verifier(_aimant().couleur != couleur, "cette parade change aussi la charge")
	_verifier(not _combat.bouclier_leve(), "le bouclier retombe : on peut frapper tout de suite")
	await _secondes(1.0)
	_verifier(_joueur.is_on_floor() and _joueur.global_position.y > LIEU.y - 0.1,
		"il tombe à côté du joueur, sans l'enfoncer dans le sol")

	# Une boule parée juste avant : le bouclier a le temps de revenir.
	await _preparer()
	_p.commencer_phase(1)
	_p.attaques.depuis_jaune = 0.0
	_eteindre_tout()
	images = 0
	while _p.phase._chute < 0.0 and images < 900:
		await _pas()
		images += 1
	_verifier(images / 60.0 + 2.5 >= 6.9, "au moins 7 s entre deux jaunes à parer (%.1f)" % (images / 60.0 + 2.5))


func _eteindre_tout() -> void:
	for pylone in _p.pylones:
		pylone.eteindre()


# --- Phase 2 -----------------------------------------------------------------------

func _tester_moities() -> void:
	await _preparer()
	_eteindre_tout()
	_poser(_en(0, 0))
	var ciblage := _joueur.get_node("Ciblage")
	ciblage.choisir(_p.elementaire)
	_p.commencer_phase(2)
	_verifier(ciblage.cible_actuelle() == null, "il se coupe en deux : plus d'anneau de cible au sol")
	var phase: Node3D = _p.phase
	# La corde, sans sauter.
	while phase.temps != phase.Temps.CORDE:
		await _pas()
	var images := 0
	while phase.temps == phase.Temps.CORDE:
		await _pas()
		images += 1
	_verifier(_punitions == [["eau.corde", false]], "la corde prend qui reste au sol, une seule fois : %s" % [_punitions])
	_neuf()
	phase._passages = 2
	phase._tendre_la_corde()
	while phase.temps == phase.Temps.CORDE:
		_un_pas_de_corde()
		await _pas()
	_verifier(_punitions.is_empty(), "sautée deux fois, elle passe dessous : %s" % [_punitions])

	# Les rôles.
	phase._reste = 60.0
	phase._suite = []
	_poser(_en(0, 0))
	phase.moities[0].placer(_en(-14, 0))
	phase.moities[1].placer(_en(14, 0))
	await _secondes(0.7)
	var d_bleu: float = phase.moities[0].global_position.distance_to(_joueur.global_position)
	var d_violet: float = phase.moities[1].global_position.distance_to(_joueur.global_position)
	_verifier(d_bleu < 10.0 and d_violet > 14.0, "violet : la bleue fonce (%.0f m), la violette s'éloigne (%.0f m)" % [d_bleu, d_violet])
	_p._sur_parade(_joueur)
	await _secondes(0.6)
	_verifier(phase.moities[1].global_position.distance_to(_joueur.global_position) < d_violet
		and phase.moities[0].global_position.distance_to(_joueur.global_position) > d_bleu, "une parade échange les rôles")
	_combat.lancer("dash")
	await _secondes(0.1)
	_verifier(phase.temps == phase.Temps.CHASSE, "à %.0f m l'une de l'autre, un dash ne fait rien" % phase.ecart())
	await _secondes(4.0)
	_verifier(["eau.moitie", false] in _punitions, "rattrapé : %s" % [_punitions])
	while Etourdissement.est_etourdi(_joueur):
		await _pas()
	_neuf()
	_poser(_en(0, 6))
	phase.moities[0].placer(_en(-4, 0))
	phase.moities[1].placer(_en(4, 0))
	await _pas()
	_verifier(phase.pretes(), "à %.0f m, elles crépitent" % phase.ecart())
	_joueur.cap = 0.0
	var ouvert := [0]
	_p.examen_ouvert.connect(func(rang: int) -> void: ouvert[0] = rang)
	_combat.lancer("dash")
	await _secondes(0.6)
	_verifier(ouvert[0] == 2 and _p.elementaire.touchable, "le dash les fait se percuter : l'examen s'ouvre")
	_verifier(ciblage.cible_actuelle() == _p.elementaire, "à terre, il est la cible sans avoir à le désigner")

	await _preparer()
	_eteindre_tout()
	_p.commencer_phase(2)
	var duree := await _jouer_les_moities(40.0)
	_verifier(duree < 25.0 and duree > 6.0, "le pilote les fait se percuter en %.1f s, punitions %s" % [duree, _punitions])


func _un_pas_de_corde() -> void:
	_relacher_le_saut()
	var phase: Node3D = _p.phase
	if phase._reste > 0.0:
		_vers(_en(0, 0))
		return
	var ici: Vector3 = _joueur.global_position - _p.arene.global_position
	var devant: float = ici.dot(phase._marche) - phase._avance
	_tenir("avancer", false)
	if devant > 0.0 and devant < 5.6 and _joueur.is_on_floor():
		_appuyer_sur_saut()


func _jouer_les_moities(limite: float) -> float:
	var images := 0
	while images < limite * 60.0 and _p.rang == 2 and _p.phase != null:
		images += 1
		_un_pas_de_moities()
		await _pas()
	_lacher_tout()
	return images / 60.0


func _un_pas_de_moities() -> void:
	_relacher_le_saut()
	var phase: Node3D = _p.phase
	if phase.temps == phase.Temps.CORDE:
		_un_pas_de_corde()
		return
	if phase.temps != phase.Temps.CHASSE:
		return
	if phase.pretes():
		_combat.lancer("dash")
	for boule in _boules():
		if boule.global_position.distance_to(_joueur.global_position + Vector3.UP) < 4.0:
			_combat.lancer("blocage")
	var fuyarde: Node3D = phase.moities[0] if phase.moities[0].couleur == _aimant().couleur else phase.moities[1]
	_esquiver_vers(fuyarde.global_position)


# --- Phase 3 -----------------------------------------------------------------------

func _tester_circuit() -> void:
	await _preparer()
	_eteindre_tout()
	_p.commencer_phase(3)
	var morceaux := []
	_p.phase.morceau_commence.connect(func(rang: int) -> void: morceaux.append(rang))
	var duree := await _jouer_le_circuit(80.0)
	_verifier(morceaux == [0, 1, 2, 3], "les quatre morceaux, dans l'ordre : %s" % [morceaux])
	_verifier(_p.rang == 3 and _p.elementaire.touchable, "circuit fermé en %.1f s : l'examen s'ouvre" % duree)
	_verifier(_punitions.is_empty(), "sans une punition : %s" % [_punitions])
	print("       durée par morceau : ", _durees)

	# Rattrapé : la majeure, et le morceau est à refaire.
	await _preparer()
	_eteindre_tout()
	_p.commencer_phase(3)
	await _secondes(3.0)
	_verifier(_p.arene.ecart > 11.9 and _p.phase.rang == 0, "l'arène a éclaté, le fil part de la borne")
	_verifier(_joueur.global_position.distance_to(_p.phase.borne) < 2.0, "le joueur y a été tiré")
	await _secondes(6.5)
	_verifier(_punitions == [["foudre.fil", true]], "immobile, il est rattrapé : %s" % [_punitions])
	await _secondes(7.0)
	_verifier(_punitions.size() == 1, "aucune seconde punition pendant qu'il se relève")

	# Une chute.
	await _preparer()
	_eteindre_tout()
	_p.commencer_phase(3)
	await _secondes(3.0)
	_poser(_en(-6, -20, 0.0))
	await _secondes(2.0)
	_verifier(_punitions == [["foudre.chute", true]] and _p.arene.morceau_sous(_joueur.global_position) == 0,
		"tombé, il revient sur le premier morceau : %s" % [_punitions])

	# Le rail : un barrage heurté.
	await _preparer()
	_eteindre_tout()
	_p.commencer_phase(3)
	await _secondes(3.0)
	_aller_au_morceau(1)
	_poser(_p.phase.rail.depart())
	await _secondes(4.0)
	_verifier(["eau.eclair", false] in _punitions, "au milieu du rail, un court-circuit le touche : %s" % [_punitions])
	_verifier(_p.phase.rail.porte(_joueur), "mais le rail le porte toujours")

	# Le silence.
	await _preparer()
	_eteindre_tout()
	_p.commencer_phase(3)
	await _secondes(3.0)
	_poser(_en(22, 22))
	_aller_au_morceau(3)
	var silence: Node = _p.phase.silence
	while not silence.silencieux():
		_tourner_en_rond()
		await _pas()
	_verifier(silence.force == 0.0 and _p.arene._lampe.light_energy < 0.2, "quand il se tait, la lumière baisse aussi")
	for i in 20:
		_tourner_en_rond()
		await _pas()
	_verifier(_punitions == [["terre.silence", false]], "bouger dans le silence : %s" % [_punitions])


func _tourner_en_rond() -> void:
	_joueur.cap += 0.12
	_tenir("avancer", true)


## Place le combat au début d'un morceau, sans jouer ceux d'avant.
func _aller_au_morceau(rang: int) -> void:
	_p.phase.fil.suivre(_joueur.global_position + Vector3.UP * 0.15)
	_p.phase._commencer(rang)
	_p.phase._reculer_le_feu()


var _durees := []


func _jouer_le_circuit(limite: float) -> float:
	var images := 0
	var debut := 0
	var rang := -1
	_durees = []
	_etape = 0
	while images < limite * 60.0 and not _p.elementaire.touchable:
		images += 1
		if _p.phase.rang != rang:
			_durees.append(snappedf((images - debut) / 60.0, 0.1))
			debut = images
			rang = _p.phase.rang
			_etape = 0
			_lacher_tout()
		_un_pas_de_circuit()
		await _pas()
	_durees.append(snappedf((images - debut) / 60.0, 0.1))
	_lacher_tout()
	return images / 60.0


var _etape := 0


func _un_pas_de_circuit() -> void:
	_relacher_le_saut()
	if Etourdissement.est_etourdi(_joueur):
		return
	var phase: Node3D = _p.phase
	match phase.rang:
		0:
			var places: Array[Vector3] = [_en(-13, -26)]
			for nuage: Array in phase._r["nuages"]["places_m"]:
				places.append(_en(nuage[0], nuage[1], nuage[2]))
			places.append(_en(14.5, -28.5))
			_etape = mini(_etape, places.size() - 1)
			_sauter_de_place_en_place(places)
		1:
			if not phase.rail.porte(_joueur):
				_vers(phase.rail.depart(), 0.3)
				return
			_tenir("avancer", false)
			var barrage: Array = phase.rail.prochain_barrage(_joueur)
			var voulu := -2.0 * float(barrage[1]) if not barrage.is_empty() else 0.0
			var cote: float = phase.rail.cote(_joueur)
			_tenir("pas_droite", cote < voulu - 0.3)
			_tenir("pas_gauche", cote > voulu + 0.3)
		2:
			_tenir("pas_droite", false)
			_tenir("pas_gauche", false)
			var ici: Vector3 = _joueur.global_position - phase.boucle.global_position
			ici.y = 0.0
			_vers(Vector3(phase.boucle.global_position.x, LIEU.y, phase.boucle.global_position.z)
				+ ici.normalized().rotated(Vector3.UP, 0.4) * 4.6, 0.1)
		3:
			if phase.silence.force < 0.5 and phase.silence.temps != 0:
				_tenir("avancer", false)
				return
			var chemin: Array[Vector3] = [_en(18, 21), _en(-20, 22), _en(-22, 12), phase.borne]
			# Le socle du pylône est en travers : on le contourne.
			if _joueur.global_position.x > 21.0 and _joueur.global_position.z > 26.0:
				chemin[0] = _en(19, 30)
			if _vers(chemin[mini(_etape, 3)], 1.0):
				_etape += 1


# Saute dès qu'il n'y a plus de sol un peu devant lui.
func _sauter_de_place_en_place(places: Array[Vector3]) -> void:
	if _vers(places[_etape], 0.7) and _joueur.is_on_floor():
		_etape = mini(_etape + 1, places.size() - 1)
		_vers(places[_etape])
	if not _joueur.is_on_floor():
		return
	var devant: Vector3 = _joueur.global_position + _joueur.devant() * 0.6 + Vector3.UP * 0.5
	var sol := _joueur.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(devant, devant + Vector3.DOWN * 1.5, 1, [_joueur.get_rid()]))
	if sol.is_empty() and _touches.get("avancer", false):
		_appuyer_sur_saut()


# --- Les examens -------------------------------------------------------------------

func _tester_examens() -> void:
	await _preparer()
	var phases := []
	_p.phase_commencee.connect(func(rang: int, rappel: bool) -> void: phases.append([rang, rappel]))
	_p.commencer_phase(1)
	_eteindre_tout()
	_p._sur_phase_finie()
	var pv_max: int = _p.elementaire.personnage.obtenir_pv_max()
	_verifier(absf(_p.examen.seuil * 3.0 - pv_max) < 4.0, "sa vie vaut trois examens (%d)" % pv_max)
	_p.elementaire.subir_degats(roundi(_p.examen.seuil * 0.6))
	await _secondes(8.3)
	_verifier(phases[-1] == [1, true] and _p.phase.allumes().size() == 2, "raté : deux pylônes seulement se rallument")
	_verifier(_p.elementaire.personnage.obtenir_pv() < pv_max * 0.85, "les coups restent acquis")
	_p._sur_phase_finie()
	_p.elementaire.subir_degats(roundi(_p.examen.seuil * 0.45))
	await _secondes(0.2)
	_verifier(phases[-1] == [2, false], "le reste suffit au second essai, sans attendre la fin : %s" % [phases])
	_p.commencer_phase(3)
	await _secondes(3.0)
	_p._sur_phase_finie()
	await _secondes(8.3)
	_verifier(phases[-1] == [3, true] and _p.phase.rang == 3, "dernier examen raté : seul le dernier morceau est à refaire")
	await _secondes(1.5)
	_verifier(_p.arene.morceau_sous(_joueur.global_position) == 2, "il y est tiré en éclair")
	var duree := await _jouer_le_circuit(40.0)
	_verifier(_p.elementaire.touchable, "et le circuit se referme en %.1f s" % duree)


# --- La mort, l'autel ----------------------------------------------------------------

func _tester_mort() -> void:
	await _preparer()
	var vaincu := [false]
	var autel := [""]
	_p.miniboss_vaincu.connect(func() -> void: vaincu[0] = true)
	_p.autel_touche.connect(func(element: String) -> void: autel[0] = element)
	_p.commencer_phase(3)
	await _secondes(3.0)
	var effets := AudioServer.get_bus_effect_count(0)
	_p._sur_phase_finie()
	_p.elementaire.subir_degats(roundi(_p.examen.seuil * 1.1))
	await _secondes(0.2)
	_verifier(vaincu[0] and _p.tonnerre != null, "dernier examen réussi : miniboss_vaincu")
	var blancs := 0
	var clair_avant := false
	var noir_s := 0.0
	var muet_s := 0.0
	var bruit_au_blanc := false
	var temps := 0.0
	while _p.tonnerre.temps != _p.tonnerre.Temps.FINI and temps < 20.0:
		await _pas()
		temps += 1.0 / 60.0
		var voile: Color = _p.tonnerre.voile()
		var clair: bool = voile.a > 0.4 and voile.r > 0.7
		if clair and not clair_avant:
			blancs += 1
		if clair and not _p.tonnerre.muet():
			bruit_au_blanc = true
		clair_avant = clair
		if voile.a > 0.99 and voile.r < 0.01:
			noir_s += 1.0 / 60.0
		if _p.tonnerre.muet():
			muet_s += 1.0 / 60.0
	_verifier(blancs == 1 and not bruit_au_blanc, "un seul éclair blanc, sans aucun bruit")
	_verifier(noir_s >= 2.8 and noir_s < 3.6, "le noir dure %.1f s" % noir_s)
	_verifier(muet_s > noir_s and AudioServer.get_bus_effect_count(0) == effets, "le silence couvre l'éclair et le noir, puis le son revient")
	await _secondes(2.5)
	_verifier(_p.arene.ciel_degage(), "le tonnerre a soufflé les nuages")
	_verifier(_p.autel != null and _p.arene.ecart < 0.01, "l'arène est refermée, l'autel au milieu")
	_verifier(_joueur.is_on_floor() and _joueur.is_physics_processing(), "le joueur est debout et libre")
	_verifier(_p.punir(_joueur, "eau", "touche") == false, "plus rien ne le punit")
	_verifier(not _p.autel.toucher(_joueur) and autel[0] == "", "trop loin, l'autel ne répond pas")
	_poser(_en(0, 2.5))
	await _secondes(0.2)
	for appuye in [true, false]:
		var f := InputEventKey.new()
		f.physical_keycode = KEY_F
		f.pressed = appuye
		Input.parse_input_event(f)
		await process_frame
	_verifier(autel[0] == "foudre", "tout près, F donne l'élément")
	_verifier(_joueur.has_node("EtincelleDeFoudre"), "l'étincelle est dans le joueur")
	await _secondes(2.3)
	_verifier(not _joueur.has_node("EtincelleDeFoudre"), "elle ne reste pas pour toujours")


func _tester_fantome() -> void:
	await _preparer()
	_p.attaques.effacer()
	var fantome: Fantome = load(FANTOME).instantiate()
	_monde.add_child(fantome)
	fantome.global_position = _en(0, -10)
	_poser(_en(0, 8))
	await _secondes(0.2)
	_verifier(not fantome.visible and fantome.element == "foudre", "caché tant qu'il n'attaque pas")
	var finies := [0]
	var cris := [0]
	fantome.finie.connect(func() -> void: finies[0] += 1)
	fantome.crie.connect(func() -> void: cris[0] += 1)
	fantome.attaquer(_joueur)
	_verifier(cris[0] == 1 and fantome.visible, "un cri l'annonce")
	var images := 0
	while finies[0] == 0 and images < 900:
		await _pas()
		images += 1
	_verifier(finies[0] == 1 and _punitions == [["eau.fantome_foudre", false]] and images > 150,
		"la boule touche après %.1f s, puis le signal finie : %s" % [images / 60.0, _punitions])
	_neuf()
	fantome.attaquer(_joueur)
	images = 0
	while finies[0] == 1 and images < 900:
		if images > 120 and is_instance_valid(fantome._boule) \
				and fantome._boule.global_position.distance_to(_joueur.global_position) < 5.0:
			_combat.lancer("blocage")
		await _pas()
		images += 1
	_verifier(finies[0] == 2 and _punitions.is_empty(), "parée, elle ne coûte rien")
	_verifier(not fantome._corps in get_nodes_in_group("ennemis"), "un fantôme ne se vise pas")
	fantome.attaquer(_joueur)
	await _secondes(1.0)
	fantome.arreter()
	await _secondes(4.0)
	_verifier(finies[0] == 2 and _punitions.is_empty(), "arrêté en route, il ne se passe rien")


func _tester_arret() -> void:
	await _preparer()
	_p.commencer_phase(1)
	_poser(_en(0, 0))
	await _secondes(0.2)
	await _sauter_vers(_p.pylones[0].global_position)
	await _secondes(0.2)
	_verifier(_aimant().intouchable() and not _p.punir(_joueur, "eau", "touche"), "en éclair, rien ne le touche")
	_p.renvoyer()
	await _secondes(0.2)
	_verifier(_joueur.is_physics_processing() and _p.aimants.is_empty(), "le temps écoulé : le joueur reprend la main")
	_p.queue_free()
	await _secondes(0.5)
	_verifier(is_instance_valid(_joueur), "la plateforme supprimée, le joueur est toujours là")
	# Pendant le rail, puis pendant le silence de la mort.
	await _preparer()
	_eteindre_tout()
	_p.commencer_phase(3)
	await _secondes(3.0)
	_aller_au_morceau(1)
	_poser(_p.phase.rail.depart())
	await _secondes(1.0)
	_verifier(_p.phase.rail.porte(_joueur), "il est sur le rail")
	_p.arreter()
	await _secondes(0.2)
	_verifier(_joueur.is_physics_processing(), "arrêté sur le rail : il reprend la main")
	var effets := AudioServer.get_bus_effect_count(0)
	await _preparer()
	_eteindre_tout()
	_p.commencer_phase(3)
	await _secondes(3.0)
	_p._sur_phase_finie()
	_p.elementaire.subir_degats(roundi(_p.examen.seuil * 1.1))
	await _secondes(4.0)
	_verifier(_p.tonnerre.muet(), "le silence de la mort est posé")
	_p.free()
	_verifier(AudioServer.get_bus_effect_count(0) == effets, "supprimée à ce moment-là, le son revient")


# --- Un combat entier, bien joué ------------------------------------------------------

var _joue := 0.0  # secondes de jeu


func _tester_combat() -> void:
	await _preparer(TOUS, true)
	var personnage: Personnage = root.get_node("Joueur").personnage
	# L'arme attendue contre un miniboss, celle qui sert à calculer l'examen.
	var epee := Butin.cle("epee", ReglagesBossFinal.rarete(ReglagesBossFinal.MINIBOSS), 1)
	root.get_node("Joueur").inventaire.ajouter(epee, 1)
	root.get_node("Joueur").equiper("arme", epee)
	var etapes := []
	_joue = 0.0
	var vaincu := [false]
	_p.miniboss_vaincu.connect(func() -> void: vaincu[0] = true)
	_p.phase_commencee.connect(func(rang: int, rappel: bool) -> void:
		_etape = 0
		etapes.append("%s%d à %.0f s" % ["encore " if rappel else "", rang, _joue]))
	_p.examen_ouvert.connect(func(rang: int) -> void: etapes.append("examen %d à %.0f s" % [rang, _joue]))
	# Une grosse erreur ramène au début du morceau : le pilote aussi recommence.
	_p.punitions.commencee.connect(func(_j: Node3D, _e: String, _err: String, majeure: bool) -> void:
		if majeure:
			_etape = 0)
	var derniere := -INF
	var rang := -1
	var mana_min := INF
	while not vaincu[0] and _joue < 180.0:
		_joue += 1.0 / 60.0
		if _p.elementaire.touchable:
			_un_pas_d_examen()
		elif _p.rang == 1 and _p.phase != null:
			derniere = _un_pas_de_pylones(roundi(_joue * 60.0), derniere) if not _p.phase.plonge else _parer_le_plongeon(derniere)
		elif _p.rang == 2 and _p.phase != null:
			_un_pas_de_moities()
		elif _p.rang == 3 and _p.phase != null:
			if _p.phase.rang != rang:
				rang = _p.phase.rang
				_etape = 0
				_lacher_tout()
			_un_pas_de_circuit()
		mana_min = minf(mana_min, personnage.obtenir_mana())
		await _pas()
	_lacher_tout()
	_verifier(vaincu[0], "le pilote gagne en %.0f s (visé : environ 110)" % _joue)
	_verifier(_joue > 60.0 and _joue < 150.0, "durée d'un combat bien joué entre 1 min et 2 min 30")
	print("       phases : ", etapes)
	print("       punitions : ", _punitions, " ; mana la plus basse : ", mana_min, " / ", personnage.obtenir_mana_max())


func _parer_le_plongeon(derniere: float) -> float:
	_relacher_le_saut()
	if _p.phase._chute >= 0.0 and _p.phase._chute < 0.5:
		_tenir("avancer", false)
		_combat.lancer("blocage")
	else:
		_esquiver_vers(_en(0, 0))
	return derniere


# Un socle sur le chemin : passer à côté, comme le ferait un joueur.
func _contourner(but: Vector3) -> Vector3:
	var ici := Vector2(_joueur.global_position.x, _joueur.global_position.z)
	var la := Vector2(but.x, but.z)
	for pylone: Node3D in _p.pylones:
		var pied := Vector2(pylone.global_position.x, pylone.global_position.z)
		var pres := Geometry2D.get_closest_point_to_segment(pied, ici, la)
		if pres.distance_to(pied) < 3.2:
			var cote := (la - ici).orthogonal().normalized()
			if cote.dot(pres - pied) < 0.0:
				cote = -cote
			var detour := pied + cote * 4.5
			return Vector3(detour.x, but.y, detour.y)
	return but


# Au contact, ce qui rend le plus par seconde d'abord, comme dans examen_degats.gd.
func _un_pas_d_examen() -> void:
	_relacher_le_saut()
	_tenir("pas_droite", false)
	_tenir("pas_gauche", false)
	var ciblage := _joueur.get_node("Ciblage")
	if ciblage.cible_actuelle() != _p.elementaire:
		ciblage.attaquer(_p.elementaire)
	if _p.elementaire.distance_bord(_joueur.global_position) > 1.8:
		if not _combat.incante():
			_vers(_contourner(_p.elementaire.global_position))
		return
	_tenir("avancer", false)
	var vers: Vector3 = _p.elementaire.global_position - _joueur.global_position
	_joueur.cap = atan2(vers.x, vers.z)
	if _combat.en_action():
		return
	for sort: String in ["coup_puissant", "lancer_poignards", "foudre"]:
		if _combat.lancer(sort):
			return


# --- Dans le vrai combat final ------------------------------------------------------

## L'ossature doit trouver la plateforme et le fantôme toute seule.
func _tester_branchement() -> void:
	Catalogue.forcer_systeme("boss_final", true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	await _preparer()
	_p.queue_free()
	_p = null
	var boss := CombatFinal.new()
	_monde.add_child(boss)
	await _secondes(0.3)
	boss.entrer()
	await _secondes(0.3)
	boss.aller_a_la_plateforme("foudre")
	await _secondes(0.5)
	_p = boss.plateforme
	_verifier(_p != null and _p.scene_file_path == SCENE, "le portail de la foudre mène à cette plateforme")
	if _p == null:
		return
	_verifier(_joueur.is_on_floor() and _p.arene.morceau_sous(_joueur.global_position) >= 0, "le joueur est debout sur l'arène")
	await _secondes(2.5)
	_verifier(_p.rang == 1, "le combat commence tout seul")
	_p.commencer_phase(3)
	await _secondes(3.0)
	_p._sur_phase_finie()
	_p.elementaire.subir_degats(roundi(_p.examen.seuil * 3.1))
	await _secondes(12.0)
	_verifier(_p.autel != null, "vaincu, l'autel apparaît")
	_poser(_en(0, 2.5))
	await _secondes(0.2)
	_verifier(_p.autel.toucher(_joueur), "l'autel répond")
	await _secondes(0.5)
	_verifier(boss.plateforme == null, "on quitte la plateforme")
	_verifier(_joueur.is_physics_processing(), "le joueur est libre")
	_p = null
	# L'élément est posé après le retour, le fantôme arrive avec l'explosion.
	await _secondes(1.0)
	_verifier(boss.regles.complet(), "la foudre est rapportée, les cinq éléments sont là")
	await _secondes(4.5)
	var fantome: Node3D = boss.fantomes.de("foudre")
	_verifier(fantome != null and fantome.scene_file_path == FANTOME, "le fantôme est celui de la foudre")
