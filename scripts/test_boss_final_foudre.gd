extends SceneTree
## =============================================================================
## test_boss_final_foudre.gd — La plateforme de l'Élémentaire de foudre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_foudre.gd
##   ... -- --seulement=combat    une seule partie (voir PARTIES)
##   ... -- --arme=arc            le héros a un arc, pas une épée
##   ... -- --trace               ce que fait le pilote, deux fois par seconde
##
## Un pilote joue avec les vraies touches : courir, sauter, parer, dasher, et les
## vraies attaques. Le jeu tourne quatre fois plus vite, au même pas de calcul.
## Code de sortie 1 si un test échoue.

const Butin := preload("res://scripts/butin.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Pilote := preload("res://scripts/boss_final/foudre/pilote_foudre.gd")
const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const SCENE := "res://scenes/boss_final/foudre/plateforme.tscn"
const FANTOME := "res://scenes/boss_final/foudre/fantome.tscn"
const PARTIES := ["donnees", "cases", "aimant", "boule", "socle", "grand_eclair", "ciel", "pylones", "plongeon", "moities",
	"gardiens", "circuit", "examens", "mort", "fantome", "arret", "combat", "autre_arme", "branchement"]
const TOUS := ["air", "eau", "feu", "terre"]
const ALLURE := 4
const PAS_S := 1.0 / 60.0
const LIEU := Vector3(0, 600, 0)

var _monde: Node3D
var _joueur: CharacterBody3D
var _combat: Node
var _p: Node3D  # la plateforme
var _echecs := 0
var _pilote: Pilote
var _punitions: Array = []
var _arme := "epee"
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
		if argument.begins_with("--arme="):
			_arme = argument.get_slice("=", 1)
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
		_pilote.danger(_joueur.global_position),
		_pilote.boules().map(func(b: Node3D) -> float: return snappedf(b.global_position.distance_to(_joueur.global_position), 0.1)),
		_p.rang, _p.pylones.map(func(py: Node3D) -> int: return int(py.allume())), _punitions.size()])
	if _p.elementaire.touchable:
		var heros: Personnage = root.get_node("Joueur").personnage
		print("          examen %.0f %%, à %.1f m, incante=%s occupé=%s, vie %d / %d, arme %s" % [_p.examen.avance() * 100.0,
			_p.elementaire.distance_bord(_joueur.global_position), _combat.incante(), _combat.en_action(),
			heros.obtenir_pv(), heros.obtenir_pv_max(), heros.equipement.obtenir("arme")])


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
		_p.ciel.viser = Callable()  # et rien ne tombe du ciel : voir _ouvrir_le_ciel()
	_p.demarrer([_joueur], acquis)
	_punitions = []
	_p.punitions.commencee.connect(func(_j: Node3D, esprit: String, erreur: String, majeure: bool) -> void:
		_punitions.append([esprit + "." + erreur, majeure]))
	_pilote = Pilote.new(_joueur, _p)
	await _secondes(0.3)


func _ouvrir_le_ciel() -> void:
	_p.ciel.viser = _p._ou_frapper


## Le circuit sans ses gardiens : les passages s'ouvrent.
func _tuer_les_gardiens() -> void:
	for gardien in _p.phase.gardiens:
		gardien.subir_degats(gardien.personnage.obtenir_pv())


func _vie() -> int:
	return root.get_node("Joueur").personnage.obtenir_pv()


func _poser(point: Vector3) -> void:
	_joueur.global_position = point
	_joueur.velocity = Vector3.ZERO


func _en(x: float, z: float, y := 0.05) -> Vector3:
	return _p.arene.to_global(Vector3(x, y, z))


## Les touches passent toutes par le pilote : lui seul sait ce qui est tenu.
func _tenir(action: String, tenue: bool) -> void:
	_pilote.tenir(action, tenue)


func _lacher_tout() -> void:
	if _pilote != null:
		_pilote.lacher_tout()


func _vers(point: Vector3) -> void:
	_pilote.aller_vers(point)


func _sauter() -> void:
	Input.action_press("sauter")
	await _pas()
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
	while _pilote.boules().size() > 0 and images < 600:
		if _pilote.boules()[0].global_position.distance_to(_joueur.global_position) < 5.0:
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
	while _pilote.boules().size() > 0 and images < 900:
		if not dashe and _pilote.boules()[0].global_position.distance_to(_joueur.global_position) < 3.4:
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


# --- Les éclairs du ciel ---------------------------------------------------------------

func _tester_ciel() -> void:
	await _preparer()
	var pv_max: int = root.get_node("Joueur").personnage.pv_max_sans_equipement()
	var prix := ceili(pv_max * float(_p.ciel._r["part_vie"]))
	var chutes := []
	_p.ciel.tombe.connect(func(_point: Vector3, touches: int) -> void: chutes.append(touches))
	_poser(_en(0, 8))
	await _secondes(0.2)
	var ici := _joueur.global_position
	_p.ciel.annoncer(_en(0, 8, 0.0))
	await _secondes(2.3)
	_verifier(chutes.is_empty() and _p.ciel.menace(ici) < 0.3, "un cercle rouge prévient : rien pendant 2,3 s")
	_combat.lancer("blocage")
	await _secondes(0.3)
	_verifier(chutes == [1] and absi(_vie() - (pv_max - prix)) <= 2,
		"à 2,5 s l'éclair tombe : %d de vie sur %d, le bouclier n'y peut rien" % [pv_max - _vie(), pv_max])
	_verifier(_punitions.is_empty() and not Etourdissement.est_etourdi(_joueur) \
		and _joueur.global_position.distance_to(ici) < 0.05 and not _p.punitions.protege(_joueur),
		"que des dégâts : ni punition, ni étourdissement, ni recul")
	_neuf()
	_p.ciel.annoncer(_en(0, 8, 0.0))
	await _secondes(1.8)
	_tenir("avancer", true)
	await _secondes(1.0)
	_lacher_tout()
	_verifier(chutes[-1] == 0 and _vie() == pv_max, "partir 0,7 s avant suffit pour l'éviter, sans dash")

	# Celui qui ne peut pas bouger est épargné.
	_neuf()
	_poser(_en(0, 8))
	_p.ciel.annoncer(_en(0, 8, 0.0))
	await _secondes(2.0)
	_p.punir(_joueur, "eau", "boule")
	var apres := _vie()
	await _secondes(0.8)
	_verifier(chutes[-1] == 0 and _vie() >= apres, "étourdi, l'éclair ne le touche pas")

	# Le rythme, et l'endroit.
	await _preparer()
	_p.commencer_phase(1)
	_p.phase.set_physics_process(false)
	_p.attaques.effacer()
	_ouvrir_le_ciel()
	var instants := []
	var temps := [0.0]
	_p.ciel.tombe.connect(func(_point: Vector3, _touches: int) -> void: instants.append(temps[0]))
	_poser(_en(0, 0))
	for i in 60 * 13:
		temps[0] += 1.0 / 60.0
		if i % 60 == 0:
			_neuf()
		await _pas()
	var ecarts := []
	for i in range(1, instants.size()):
		ecarts.append(snappedf(instants[i] - instants[i - 1], 0.01))
	_verifier(instants.size() == 4 and ecarts.all(func(e: float) -> bool: return absf(e - 2.5) < 0.05),
		"un éclair toutes les 2,5 s : %s" % [ecarts])
	_p.ciel.effacer()
	_poser(_en(-15, 0))
	_joueur.cap = PI / 2.0
	_tenir("avancer", true)
	await _secondes(0.5)
	var devant: Vector3 = _p._ou_frapper(_joueur, 2.5)["point"] - _joueur.global_position
	_verifier(absf(devant.x - 12.0) < 1.5 and absf(devant.z) < 0.5, "il vise en avant de la course (%.0f m)" % devant.x)
	_lacher_tout()
	_poser(_p.pylones[0].place_d_accroche(LIEU))
	await _secondes(0.1)
	_verifier(_p._ou_frapper(_joueur, 2.5).is_empty(), "perché sur un pylône, on n'est pas visé")
	_poser(_en(0, 0))
	await _secondes(0.1)
	_eteindre_tout()
	_verifier(_p._ou_frapper(_joueur, 2.5).is_empty(), "ni pendant qu'on attend le plongeon")
	_p.ciel.annoncer(_en(0, 0, 0.0))
	_p._sur_phase_finie()
	_verifier(_p.ciel._annonces.is_empty() and _p._ou_frapper(_joueur, 2.5).is_empty(), "ni pendant l'examen")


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
		_ouvrir_le_ciel()
		var duree := await _jouer_les_pylones(30.0)
		_verifier(duree < 30.0, "le pilote éteint les quatre en %.1f s, %d parade(s), punitions %s" % [duree, _parades, _punitions])


var _parades := 0


## Joue la phase 1 jusqu'à ce que les quatre soient éteints. Renvoie les secondes.
func _jouer_les_pylones(limite: float) -> float:
	_parades = 0
	var compter := func(_couleur: String) -> void: _parades += 1
	_aimant().couleur_changee.connect(compter)
	var images := 0
	while images < limite * 60.0 and is_instance_valid(_p.phase) and _p.rang == 1 and not _p.phase.plonge:
		images += 1
		_pilote.jouer(PAS_S)
		await _pas()
	_lacher_tout()
	return images / 60.0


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
		_pilote.un_pas_de_corde()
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
	_ouvrir_le_ciel()
	var duree := await _jouer_les_moities(40.0)
	_verifier(duree < 25.0 and duree > 6.0, "le pilote les fait se percuter en %.1f s, punitions %s" % [duree, _punitions])


func _jouer_les_moities(limite: float) -> float:
	var images := 0
	while images < limite * 60.0 and _p.rang == 2 and _p.phase != null:
		images += 1
		_pilote.jouer(PAS_S)
		await _pas()
	_lacher_tout()
	return images / 60.0


# --- Phase 3 -----------------------------------------------------------------------

func _tester_gardiens() -> void:
	await _preparer()
	_armer()
	_eteindre_tout()
	_p.commencer_phase(3)
	await _secondes(3.0)
	var phase: Node3D = _p.phase
	_verifier(phase.gardiens.size() == 4 and range(4).all(func(i: int) -> bool:
		return _p.arene.morceau_sous(phase.gardiens[i].global_position) == i), "un gardien sur chacune des quatre plateformes")
	_verifier(phase.gardiens[0]._animations != null, "le modèle Goleling est là, avec ses animations")
	_verifier(phase._nuages.is_empty() and not phase.rail.visible, "gardiens debout : ni nuages ni rail")
	_verifier(_joueur.get_node("Ciblage").cible_actuelle() == phase.gardiens[0], "le premier est déjà la cible")
	var feu: float = phase.feu
	var pv_max: int = root.get_node("Joueur").personnage.pv_max_sans_equipement()
	await _secondes(6.0)
	_verifier(phase.feu == feu, "pendant ce combat, l'Élémentaire attend")
	_verifier(_p.elementaire.global_position.y - _joueur.global_position.y > 6.0, "en l'air, sans cacher le gardien")
	_verifier(phase.gardiens[0].global_position.distance_to(_joueur.global_position) < 2.6 and _vie() < pv_max \
		and _punitions.is_empty(), "il vient au contact et frappe, sans punir : vie %d / %d" % [_vie(), pv_max])
	_neuf()
	_combat.lancer("blocage")
	phase.gardiens[0]._elan = -1.0
	phase.gardiens[0]._avant_le_coup = 0.0
	await _secondes(1.2)
	_verifier(_vie() == pv_max, "le bouclier arrête son coup")
	_verifier(phase.gardiens[1].global_position.distance_to(_p.arene.morceaux[1].global_position) < 4.0,
		"les autres restent chez eux")
	_neuf()
	_ouvrir_le_ciel()
	var images := 0
	while phase.garde(0) and images < 1200:
		images += 1
		_pilote.un_pas_de_gardien(phase.gardiens[0])
		await _pas()
	_lacher_tout()
	_verifier(images / 60.0 > 3.0 and images / 60.0 < 10.0, "le pilote le tue en %.1f s, éclairs évités compris" % (images / 60.0))
	_verifier(phase._nuages.size() == 4 and not phase.rail.visible, "mort, il ouvre les nuages, et rien d'autre")
	await _secondes(1.0)
	_verifier(phase.feu > feu, "et l'Élémentaire repart")
	await _secondes(1.0)
	_verifier(not phase.gardiens[0].visible, "son corps disparaît")


## L'arme attendue contre un miniboss, celle qui sert à calculer l'examen.
func _armer(avec := _arme) -> void:
	var arme := Butin.cle(avec, ReglagesBossFinal.rarete(ReglagesBossFinal.MINIBOSS), 1)
	root.get_node("Joueur").inventaire.ajouter(arme, 1)
	root.get_node("Joueur").equiper("arme", arme)


## Le circuit entier, à cette arme. Un gardien doit tenir 5 s, à l'épée comme à l'arc.
func _verifier_le_circuit(avec: String) -> void:
	await _preparer()
	_armer(avec)
	_eteindre_tout()
	_p.commencer_phase(3)
	_ouvrir_le_ciel()
	var morceaux := []
	_p.phase.morceau_commence.connect(func(rang: int) -> void: morceaux.append(rang))
	_p.ciel.tombe.connect(func(point: Vector3, touches: int) -> void:
		if touches > 0:
			print("       éclair reçu : morceau %d, gardien %s, en %s, héros en %s" % [_p.phase.rang,
				_p.phase.garde(_p.phase.rang), point - LIEU, _joueur.global_position - LIEU]))
	var duree := await _jouer_le_circuit(100.0)
	_verifier(morceaux == [0, 1, 2, 3], "les quatre morceaux, dans l'ordre : %s" % [morceaux])
	_verifier(_p.rang == 3 and _p.elementaire.touchable, "circuit fermé en %.1f s : l'examen s'ouvre" % duree)
	_verifier(_punitions.is_empty(), "sans une punition : %s" % [_punitions])
	var garde: float = (_gardes[0] + _gardes[1] + _gardes[2] + _gardes[3]) / 4.0
	_verifier(absf(garde - 5.0) < 1.2, "arme %s : un gardien tient %.1f s en moyenne (visé : 5) : %s" % [avec, garde,
		_gardes.map(func(s: float) -> float: return snappedf(s, 0.1))])
	print("       durée par morceau : ", _durees, ", éclairs [tombés, reçus] : ", _eclairs)


func _tester_circuit() -> void:
	await _verifier_le_circuit(_arme)

	# Rattrapé : la majeure, et le morceau est à refaire.
	await _preparer()
	_eteindre_tout()
	_p.commencer_phase(3)
	await _secondes(3.0)
	_tuer_les_gardiens()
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

	# Le rail : un éclair du ciel tombe là où il passe.
	await _preparer()
	_eteindre_tout()
	_p.commencer_phase(3)
	await _secondes(3.0)
	_aller_au_morceau(1)
	_poser(_p.phase.rail.depart())
	await _secondes(0.5)
	_verifier(not _p.phase.rail.porte(_joueur), "gardien debout, le rail ne prend personne")
	_tuer_les_gardiens()
	_poser(_p.phase.rail.depart())
	await _secondes(0.2)
	_verifier(_p.phase.rail.porte(_joueur), "gardien mort, il l'emporte")
	_ouvrir_le_ciel()
	_p.ciel._avant_le_prochain = 0.0
	_p.ciel.bilan()
	await _secondes(2.8)
	_verifier(_p.ciel.recus == 1, "sans changer de côté, l'éclair le touche en plein passage")
	_verifier(_p.phase.rail.porte(_joueur) and _punitions.is_empty(), "le rail le porte toujours, sans punition : %s" % [_punitions])

	# Le silence.
	await _preparer()
	_eteindre_tout()
	_p.commencer_phase(3)
	await _secondes(3.0)
	_tuer_les_gardiens()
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
var _eclairs := []
var _gardes := []  # secondes de combat contre chaque gardien


func _jouer_le_circuit(limite: float) -> float:
	var images := 0
	var debut := 0
	var rang := -1
	_durees = []
	_gardes = [0.0, 0.0, 0.0, 0.0]
	_p.ciel.bilan()
	while images < limite * 60.0 and not _p.elementaire.touchable:
		images += 1
		if _p.phase.rang != rang:
			_durees.append(snappedf((images - debut) / 60.0, 0.1))
			debut = images
			rang = _p.phase.rang
		if rang >= 0 and _p.phase.au_combat(_joueur):
			_gardes[rang] += PAS_S
		_pilote.jouer(PAS_S)
		if _p.ciel.tombes > 0:
			_eclairs = [_p.ciel.tombes, _p.ciel.recus]
		await _pas()
	_durees.append(snappedf((images - debut) / 60.0, 0.1))
	_lacher_tout()
	return images / 60.0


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
	_tuer_les_gardiens()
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
	_armer()
	var etapes := []
	var eclairs := [0, 0]
	_p.ciel.tombe.connect(func(_point: Vector3, touches: int) -> void:
		eclairs[0] += 1
		eclairs[1] += touches
		if touches > 0:
			etapes.append("éclair reçu à %.0f s, vie %d" % [_joue, _vie()]))
	_joue = 0.0
	var vaincu := [false]
	_p.miniboss_vaincu.connect(func() -> void: vaincu[0] = true)
	_p.phase_commencee.connect(func(rang: int, rappel: bool) -> void:
		etapes.append("%s%d à %.0f s" % ["encore " if rappel else "", rang, _joue]))
	_p.examen_ouvert.connect(func(rang: int) -> void: etapes.append("examen %d à %.0f s, vie %d" % [rang, _joue, _vie()]))
	_p.examen.fini.connect(func(_reussi: bool) -> void: etapes.append("%d %% du seuil" % roundi(_p.examen.infliges * 100.0 / _p.examen.seuil)))
	var mana_min := INF
	while not vaincu[0] and _joue < 180.0 and _combat.est_vivant():
		_joue += PAS_S
		_pilote.jouer(PAS_S)
		mana_min = minf(mana_min, personnage.obtenir_mana())
		await _pas()
	_lacher_tout()
	_verifier(_combat.est_vivant(), "le pilote reste en vie : %d / %d" % [_vie(), personnage.obtenir_pv_max()])
	_verifier(vaincu[0], "le pilote gagne en %.0f s (visé : environ 100, 3 min au plus)" % _joue)
	_verifier(_joue > 60.0 and _joue < 150.0, "durée d'un combat bien joué entre 1 min et 2 min 30")
	print("       phases : ", etapes)
	print("       éclairs du ciel : %d tombés, %d reçus" % eclairs)
	var touche := [false]
	_p.autel_touche.connect(func(_element: String) -> void: touche[0] = true)
	for i in 60 * 25:
		if touche[0]:
			break
		_pilote.jouer(PAS_S)
		await _pas()
	_lacher_tout()
	_verifier(touche[0], "puis il va toucher l'autel")
	print("       punitions : ", _punitions, " ; mana la plus basse : ", mana_min, " / ", personnage.obtenir_mana_max())


## Le même circuit avec l'autre arme.
func _tester_autre_arme() -> void:
	await _verifier_le_circuit("arc" if _arme == "epee" else "epee")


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
