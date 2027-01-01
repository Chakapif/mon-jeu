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

const RegleDegats := preload("res://scripts/regle_degats.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Pilote := preload("res://scripts/boss_final/foudre/pilote_foudre.gd")
const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const SCENE := "res://scenes/boss_final/foudre/plateforme.tscn"
const FANTOME := "res://scenes/boss_final/foudre/fantome.tscn"
const Logique := preload("res://scripts/boss_final/foudre/logique.gd")
const Aide := preload("res://scripts/boss_final/commun/aide.gd")
const PARTIES := ["logique", "donnees", "cases", "boule", "ciel", "sol", "libre", "portes", "obstacles", "memoire", "mur", "balayage",
	"labyrinthe", "echiquier", "morceaux", "assemblage", "mort", "fantome", "arret", "journal", "combat", "branchement", "chrono"]
const TOUS := ["air", "eau", "feu", "terre"]
const ALLURE := 4
const PAS_S := 1.0 / 60.0
const LIEU := Vector3(0, 600, 0)


## Les erreurs de script, comptées : hors d'un jeu livré, elles laissent le code de sortie à 0.
class Oreille extends Logger:
	var erreurs: Array[String] = []

	func _log_error(_fonction: String, fichier: String, ligne: int, code: String, raison: String,
			_notifier: bool, sorte: int, _piles: Array[ScriptBacktrace]) -> void:
		if sorte == ERROR_TYPE_SCRIPT:
			erreurs.append("%s:%d %s %s" % [fichier.get_file(), ligne, code, raison])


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
	print("  %6.1f  (%.1f %.1f %.1f) charge=%d sol=%s etourdi=%s dash=%.1f bouclier=%s danger=%.1f boules=%d phase=%d %s vie=%d punitions=%d" % [
		_pas_de_trace / 60.0, ici.x, ici.y, ici.z, _aimant().charge, _joueur.is_on_floor(),
		Etourdissement.est_etourdi(_joueur), _combat.recharge_restante("dash"), _combat.bouclier_leve(),
		_pilote.danger(_joueur.global_position) if _p.phase != null else INF, _p.attaques.boules().size(), _p.rang,
		_ou_en_est_on(), _vie(), _punitions.size()])


func _ou_en_est_on() -> String:
	if _p.phase == null or _p.rang != 1:
		return ""
	return _p.chemin.etapes[_p.phase.etape][1 if _p.phase.passage != null else 0]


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


func _neuf() -> void:
	_combat.interrompre()
	_combat._recharges.clear()
	root.get_node("Joueur").personnage.restaurer_tout()
	_p.punitions.tout_lever()
	_punitions.clear()


func _aimant() -> Node3D:
	return _p.aimants[_joueur]


## Ce que porte le héros qui sert à calculer l'examen : son arme et quinze autres pièces rares.
func _armer(avec := _arme) -> void:
	var pieces := RegleDegats.objets_de_reference(ReglagesBossFinal.rarete(ReglagesBossFinal.MINIBOSS), 1, avec)
	for place: String in pieces:
		root.get_node("Joueur").personnage.equipement.equiper_objet(place, pieces[place])


# --- La logique -------------------------------------------------------------------

func _tester_logique() -> void:
	# La table des sept portes, écrite ici sans regarder logique.gd.
	var tables := {"ou": "0111", "et": "0001", "non_et": "1110", "non_ou": "1000", "ou_exclusif": "0110", "egal": "1001"}
	for nom: String in tables:
		var lue := ""
		for i in 4:
			lue += "1" if Logique.sort_un(nom, [i >= 2, i % 2 == 1]) else "0"
		_verifier(lue == tables[nom], "porte « %s » : %s" % [nom, lue])
	_verifier(Logique.sort_un("non", [false]) and not Logique.sort_un("non", [true]), "porte « non » : 10")
	_verifier(Logique.DESSINS.size() == 7, "sept portes, pas une de plus")

	var reglages: Dictionary = Formes.reglages()["assemblage"]
	var tailles := {}
	var portes_en_double := 0
	var tirages := {}
	for graine in 1000:
		var tire: RefCounted = Logique.tirer(graine, reglages)
		var gagnants: Array = tire.gagnants()
		tailles[gagnants.size()] = tailles.get(gagnants.size(), 0) + 1
		var noms := {}
		for nom: String in tire.portes:
			noms[nom] = true
		portes_en_double += 0 if noms.size() == 6 else 1
		tirages[[tire.portes, tire.fil_retourne]] = true
	_verifier(tailles.keys().all(func(n: int) -> bool: return n == 3 or n == 4),
		"mille assemblages, tous possibles : 3 ou 4 solutions sur 16 (%s)" % tailles)
	_verifier(portes_en_double == 0 and tirages.size() > 300, "toujours les sept portes, et %d assemblages différents" % tirages.size())
	var un: RefCounted = Logique.tirer(42, reglages)
	var autre: RefCounted = Logique.tirer(42, reglages)
	_verifier(un.portes == autre.portes and un.fil_retourne == autre.fil_retourne, "la même graine donne le même")


# --- Données, cases, boule, ciel ---------------------------------------------------

func _tester_donnees() -> void:
	await _preparer()
	_verifier(_p is PlateformeElement and _p.element == "foudre", "la racine est une PlateformeElement « foudre »")
	_verifier(_joueur.is_on_floor() and Formes.a_plat(_joueur.global_position, _p.chemin.centre(0)) < _p.chemin.rayon(),
		"on arrive debout sur la première plateforme")
	_verifier(_p.elementaire._animations != null, "le chevalier sans tête est là, avec ses gestes")
	var avant: int = _p.elementaire.personnage.obtenir_pv()
	_p.elementaire.subir_degats(500)
	_verifier(_p.elementaire.personnage.obtenir_pv() == avant, "debout, il est intouchable")
	# « Bloqué » est le mot d'une parade : un coup sur l'Élémentaire n'écrit jamais cela.
	var mots := []
	var ecouter := func(_c: Node3D, _s: String, _v: int, _p2: int, evite: String, _critique: bool) -> void: mots.append(evite)
	root.get_node("Joueur").coup_donne.connect(ecouter)
	for touchable: bool in [false, true]:
		_p.elementaire.touchable = touchable
		_p.elementaire.plancher = avant
		CoupDonne.porter(_p.elementaire, 500)
	root.get_node("Joueur").coup_donne.disconnect(ecouter)
	_p.elementaire.touchable = false
	_p.elementaire.plancher = 0
	_verifier(mots == [CoupDonne.HORS_D_ATTEINTE, CoupDonne.PALIER], "un coup pour rien n'écrit pas « Bloqué » : %s" % [mots])
	var portes: Array = _p.chemin.etapes.map(func(etape: Array) -> String: return etape[0])
	_verifier(portes.size() == 7 and Logique.DESSINS.keys().all(func(nom: String) -> bool: return nom in portes),
		"les sept portes, une par plateforme")
	var pres := INF
	for i in 7:
		for k in range(i + 1, 7):
			pres = minf(pres, Formes.a_plat(_p.chemin.centre(i), _p.chemin.centre(k)) - 2.0 * _p.chemin.rayon())
	_verifier(pres > 11.0, "aucune plateforme à portée de saut d'une autre (%.0f m au moins)" % pres)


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


func _tester_boule() -> void:
	var formes: GDScript = load("res://scripts/boss_final/foudre/formes.gd")
	_verifier(formes.couleur("jaune") == load("res://scripts/effets_zone/effet_zone.gd").couleur_du_geste("parer"), "la boule a l'or de tout ce qui se pare")
	await _preparer()
	_p.elementaire.placer(_en(0, -6, 9.0))
	_poser(_en(0, 8))
	_aimant().prendre(Formes.UN)
	await _secondes(0.2)
	_p.attaques.lancer("boule", _p.elementaire, _joueur)
	var charge: int = _aimant().charge
	var images := 0
	while _p.attaques.boules().size() > 0 and images < 600:
		if _p.attaques.boules()[0].global_position.distance_to(_joueur.global_position) < 5.0:
			_combat.lancer("blocage")
		await _pas()
		images += 1
	_verifier(_aimant().charge != charge, "la boule parée change la charge (%d)" % _aimant().charge)
	_verifier(_punitions.is_empty(), "parée, elle ne coûte rien")
	_verifier(images / 60.0 > 2.4, "annoncée : %.1f s avant de toucher" % (images / 60.0))

	_neuf()
	charge = _aimant().charge
	_poser(_en(0, 8))
	await _secondes(0.2)
	_p.attaques.lancer("boule", _p.elementaire, _joueur)
	images = 0
	var dashe := false
	while _p.attaques.boules().size() > 0 and images < 900:
		if not dashe and _p.attaques.boules()[0].global_position.distance_to(_joueur.global_position) < 3.4:
			_joueur.cap = PI / 2.0
			dashe = _combat.lancer("dash")
		await _pas()
		images += 1
	_verifier(dashe and _punitions.is_empty() and _aimant().charge == charge,
		"esquivée au dash, on garde sa charge : %s" % [_punitions])

	_neuf()
	_poser(_en(0, 8))
	_p.attaques.lancer("boule", _p.elementaire, _joueur)
	await _secondes(5.0)
	_verifier(_punitions == [["eau.boule", false]], "ni parée ni esquivée : %s" % [_punitions])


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
	_verifier(chutes.is_empty() and _p.ciel.menace(ici) < 0.3, "la pierre se fend et prévient : rien pendant 2,3 s")
	var annonce: Node3D = _p.ciel._annonces[0]["dessin"]
	var bord: PackedVector2Array = annonce._sol._contours[0]
	var ecart := Array(bord).map(func(point: Vector2) -> float: return absf(point.length() - float(_p.ciel._r["rayon_m"]))).max() as float
	_verifier(annonce._sol.boss == "foudre" and annonce._sol.geste == "esquiver" and annonce._sol.pieces.size() > 0 \
		and annonce._sol.global_position.distance_to(_en(0, 8, 0.0)) < 0.01 and ecart < 0.05,
		"l'annonce est en relief, en braise, sur la zone exacte qui blesse (%.2f m d'écart au pire)" % ecart)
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
	await _secondes(1.5)
	_verifier(not is_instance_valid(annonce) and get_nodes_in_group("annonces_de_la_foudre").is_empty(), "le sol fendu se referme, il n'en reste rien")

	# Celui qui ne peut pas bouger est épargné.
	_neuf()
	_poser(_en(0, 8))
	_p.ciel.annoncer(_en(0, 8, 0.0))
	await _secondes(2.0)
	_p.punir(_joueur, "eau", "boule")
	var apres := _vie()
	await _secondes(0.8)
	_verifier(chutes[-1] == 0 and _vie() >= apres, "étourdi, l'éclair ne le touche pas")


# --- Le sol -------------------------------------------------------------------------

## Court tout droit de [param depart] à [param arrivee], en dashant ou non. Rend la vitesse
## la plus basse, en part de sa vitesse de course, et l'endroit.
func _courir(depart: Vector3, arrivee: Vector3, dash: bool) -> Array:
	var sens := (arrivee - depart).normalized()
	_neuf()
	_poser(depart + Vector3.UP * 0.02)
	_joueur.cap = atan2(sens.x, sens.z)
	await _secondes(0.1)
	_vers(arrivee + sens * 20.0)
	await _secondes(0.1)
	var pire := INF
	var ou := depart
	var avant := _joueur.global_position
	for i in 60 * 12:
		if dash and i % 40 == 5:
			_combat._recharges.clear()
			_combat.lancer("dash")
		await physics_frame
		var ici := _joueur.global_position
		if (ici - depart).dot(sens) > depart.distance_to(arrivee):
			break
		var part: float = (ici - avant).dot(sens) / PAS_S / _joueur.vitesse
		if part < pire:
			pire = part
			ou = ici
		avant = ici
	_lacher_tout()
	return [pire, ou - LIEU]


## Traverse un rond de sol dans huit directions, au milieu et sur le côté.
func _croiser(milieu: Vector3, rayon: float) -> Array:
	var pire := [INF, Vector3.ZERO]
	for i in 8:
		var sens := Vector3(sin(i * PI / 4.0), 0, cos(i * PI / 4.0))
		var cote := Vector3(sens.z, 0, -sens.x) * (rayon * 0.3 if i % 2 == 0 else 0.0)
		for dash: bool in [false, true]:
			var essai := await _courir(milieu - sens * rayon + cote, milieu + sens * rayon + cote, dash)
			if essai[0] < pire[0]:
				pire = essai
	return pire


func _verifier_le_sol(lieu: String, pire: Array) -> void:
	_verifier(pire[0] > 0.95, "%s : au pire %.0f %% de sa vitesse, en %s" % [lieu, pire[0] * 100.0, (pire[1] as Vector3).snapped(Vector3.ONE * 0.1)])


## Le sol est lisse : ni joint ni bord ne freine le héros, en courant comme en dashant.
## Pylônes et rideaux ne comptent pas : on les contourne.
func _tester_sol() -> void:
	await _preparer()
	_joueur.collision_mask &= ~Formes.Calques.ARBRES
	_verifier_le_sol("le sanctuaire", await _croiser(_en(0, 0), _p.arene.demi_cote() - 2.0))
	_p.commencer_phase(1)
	_p.phase._suite = []
	for i in 7:
		_p.phase.aller_a(i)
		_p.phase.set_physics_process(false)
		_verifier_le_sol("la plateforme %d" % (i + 1), await _croiser(_p.chemin.centre(i), _p.chemin.rayon() - 1.5))
	# Un pylône, une arche : frôlés, on glisse le long.
	await _preparer()
	_p.commencer_phase(1)
	_p.phase._suite = []
	_p.phase.aller_a(1)
	for charge: int in [Formes.ZERO, Formes.UN]:
		var tronc: Vector3 = _p.phase.porte.pylone_de(charge).global_position
		var pire_retard := 0.0
		for i in 8:
			var sens := Vector3(sin(i * PI / 4.0), 0, cos(i * PI / 4.0))
			for ecart: float in [0.35, 0.6, 0.85]:
				pire_retard = maxf(pire_retard, await _retard(tronc + Vector3(sens.z, 0, -sens.x) * ecart, sens))
		_verifier(pire_retard < 0.2, "frôler le pylône %d fait perdre %.2f s au plus" % [charge, pire_retard])
	for etape: Array in _p.chemin.etapes:
		var passage := await _ouvrir(etape[1])
		_joueur.collision_mask &= ~Formes.Calques.ARBRES
		_p.phase.set_physics_process(false)
		passage.set_physics_process(false)
		if etape[1] == "echiquier":
			await _verifier_l_echiquier(passage)
			continue
		# De la plateforme à la suivante : les deux bords compris.
		var pire := [INF, Vector3.ZERO]
		for cote: float in [-0.8, 0.0, 0.8]:
			for dash: bool in [false, true]:
				var essai := await _courir(passage.en(cote, 1.0), passage.en(cote, passage.fin + 5.0), dash)
				if essai[0] < pire[0]:
					pire = essai
		_verifier_le_sol("le passage « %s », d'un bord à l'autre" % etape[1], pire)


# Le temps perdu en passant par [param point], par rapport à une course libre (5 m).
func _retard(point: Vector3, sens: Vector3) -> float:
	_neuf()
	_poser(point - sens * 2.5 + Vector3.UP * 0.02)
	_joueur.cap = atan2(sens.x, sens.z)
	await _secondes(0.05)
	_tenir("avancer", true)
	var temps := 0.0
	while (_joueur.global_position - point).dot(sens) < 2.5 and temps < 3.0:
		await physics_frame
		temps += PAS_S
	_lacher_tout()
	return temps - 5.0 / _joueur.vitesse


# Toutes ses dalles posées : d'une dalle à la suivante, quand elles se touchent.
func _verifier_l_echiquier(passage: Node3D) -> void:
	for dalle in passage.dalles:
		dalle.revenir()
	await _secondes(0.1)
	var pire := [INF, Vector3.ZERO]
	for i in passage.chemin.size() - 1:
		if (passage.chemin[i + 1] - passage.chemin[i]).length_squared() > 1:
			continue
		for dash: bool in [false, true]:
			var essai := await _courir(passage.place(i), passage.place(i + 1), dash)
			if essai[0] < pire[0]:
				pire = essai
	_verifier_le_sol("l'échiquier, d'une dalle à l'autre", pire)


## Ni les pylônes, ni les portes, ni les morceaux ne déplacent le héros.
func _tester_libre() -> void:
	await _preparer()
	_armer()
	_p.commencer_phase(1)
	_p.phase._suite = []
	var bouge := 0.0
	for etape in 7:
		_p.phase.aller_a(etape)
		var porte: Node3D = _p.phase.porte
		for charge: int in [Formes.ZERO, Formes.UN]:
			for prise in porte.prises.size():
				await _mettre(porte, prise, charge)
				var pylone: Node3D = porte.pylone_de(charge)
				_poser(pylone.global_position + (porte.global_position - pylone.global_position).normalized() * 1.2 + Vector3.UP * 0.05)
				await _secondes(0.2)
				bouge = maxf(bouge, await _glisse(1.0))
	_verifier(bouge < 0.02, "chargé, à côté des pylônes et des portes, il ne bouge pas : %.3f m" % bouge)
	await _preparer()
	_p.commencer_phase(2)
	_poser(_en(0, 0))
	await _secondes(0.2)
	bouge = await _glisse(6.0)
	_verifier(bouge < 0.02, "au milieu des morceaux non plus, même touché par une corde : %.3f m" % bouge)
	_p.phase._chasser()
	_punitions.clear()
	bouge = await _glisse(4.0)
	_verifier(bouge < 0.02 and not _punitions.is_empty(), "les contraires viennent à lui, lui ne va pas à eux : %.3f m" % bouge)


# De combien le héros se déplace sans qu'on touche à rien.
func _glisse(duree: float) -> float:
	var depart := _joueur.global_position
	var loin := 0.0
	for i in roundi(duree * 60.0):
		await physics_frame
		var ecart := _joueur.global_position - depart
		loin = maxf(loin, Vector2(ecart.x, ecart.z).length())
	return loin


# --- Les portes ---------------------------------------------------------------------

## Pose cette charge sur cette entrée, en y marchant vraiment.
func _mettre(circuit: Node3D, prise: int, charge: int) -> void:
	_poser(circuit.pylone_de(charge).global_position + (circuit.global_position - circuit.pylone_de(charge).global_position).normalized() * 1.0)
	await _secondes(0.1)
	_poser(circuit.prises[prise].global_position + Vector3.UP * 0.05)
	await _secondes(0.1)


## Tout ce qu'un circuit montre, sauf les charges posées et le fil qui en part.
func _apparence(circuit: Node3D) -> Array:
	var fils := []
	fils.append_array(circuit._fils if "_fils" in circuit else circuit._colores.map(func(colore: Array) -> Node3D: return colore[0]))
	var vu := []
	for maille: MeshInstance3D in circuit.find_children("*", "MeshInstance3D", true, false):
		var matiere := maille.material_override
		if maille in fils or circuit.prises.any(func(prise: Node3D) -> bool: return prise.is_ancestor_of(maille)):
			continue
		vu.append([maille.is_visible_in_tree(), matiere.albedo_color if matiere is StandardMaterial3D
			else [matiere.get_shader_parameter("teinte"), matiere.get_shader_parameter("force")]])
	return vu


## Rien ne souffle la réponse : ni texte, ni signe qui change avant la dernière charge.
func _verifier_le_silence(circuit: Node3D, nom: String) -> void:
	var avant := _apparence(circuit)
	var pareils := true
	for prise in circuit.prises.size() - 1:
		for charge in 2:
			circuit.prises[prise].poser(charge)
			pareils = pareils and _apparence(circuit) == avant and not circuit.ouverte
	_verifier(pareils and circuit.find_children("*", "Label3D", true, false).is_empty(),
		"%s : ni texte, ni rien qui réagisse avant la dernière charge" % nom)
	for prise: Node3D in circuit.prises:
		prise.vider()


func _tester_portes() -> void:
	await _preparer()
	_p.commencer_phase(1)
	_p.phase._suite = []  # sans ses attaques
	for etape in 7:
		_p.phase.aller_a(etape)
		var porte: Node3D = _p.phase.porte
		_neuf()
		_p.calmer_le_ciel()
		var tous: Array = range(1 << porte.prises.size()).map(func(i: int) -> Array:
			return Logique.dessin(i, porte.prises.size()).map(func(un: bool) -> int: return 1 if un else 0))
		var bons := tous.filter(porte.ouvre)
		_verifier_le_silence(porte, "porte « %s »" % porte.nom)
		var justes := true
		# D'abord tout ce qui est faux : rien ne s'ouvre, et on peut toujours recommencer.
		for dessin: Array in tous:
			if dessin in bons:
				continue
			var annonces: int = _p.ciel._annonces.size()
			for i in dessin.size():
				await _mettre(porte, i, dessin[i])
			justes = justes and not porte.ouverte and _p.ciel._annonces.size() == annonces + 1 \
				and porte.charges().all(func(c: int) -> bool: return c == Formes.RIEN)
		_verifier(justes, "        %d mauvaises réponses, aucune ne l'ouvre, chacune annonce une décharge et vide les entrées" % (tous.size() - bons.size()))
		_poser(porte.global_position + Vector3.UP * 0.1)
		_verifier(_p.phase.passage == null and not porte.franchissable, "        fermée, il n'y a pas de passage")
		var bon: Array = bons.pick_random()
		for i in bon.size():
			await _mettre(porte, i, bon[i])
		_verifier(porte.ouverte and _p.phase.passage != null, "        la bonne réponse %s l'ouvre" % [bon])
		# Ouverte, elle se voit : on ne croit pas s'être trompé.
		await _secondes(1.0)
		var forces: Array = porte.symbole.find_children("*", "MeshInstance3D", true, false).map(
			func(m: MeshInstance3D) -> float: return float(m.material_override.get_shader_parameter("force")))
		_verifier(porte.eclairee() and not forces.is_empty() and forces.max() <= 0.2,
			"        ouverte, elle se voit : stèle éteinte (force %s), passage éclairé" % [forces.max() if not forces.is_empty() else -1.0])
		# Revenir sur son choix : refusé, et dit (à l'écran une fois, au journal chaque fois).
		var lignes: Array = []
		var retenir := func(ligne: String) -> void: lignes.append(ligne)
		root.get_node("Debug").ligne_notee.connect(retenir)
		_poser(porte.pylone_de(Formes.contraire(bon[0])).global_position + (porte.global_position - porte.pylone_de(Formes.contraire(bon[0])).global_position).normalized() * 1.0)
		await _secondes(0.2)
		root.get_node("Debug").ligne_notee.disconnect(retenir)
		var refus: bool = lignes.any(func(l: String) -> bool: return "changement refusé, pylône" in l and "le choix est fait" in l)
		_verifier(refus and porte.charges() == bon, "        revenu au pylône : changement refusé, au journal, et le choix reste %s" % [porte.charges()])
		if etape == 0:
			_verifier(Aide.dites(_p).has("foudre/choix_fait"), "        et l'écran dit pourquoi : « %s »" % Aide.phrase("foudre/choix_fait"))

	# La décharge se voit, puis tombe sur les entrées.
	_p.phase.aller_a(1)
	_neuf()
	_p.calmer_le_ciel()
	await _mettre(_p.phase.porte, 0, Formes.ZERO)
	await _mettre(_p.phase.porte, 1, Formes.ZERO)
	var vie := _vie()
	await _secondes(2.2)
	_verifier(_vie() == vie, "mauvaises charges : la décharge est annoncée")
	await _secondes(0.5)
	_verifier(_vie() < vie, "resté sur les entrées, il la prend")

	# Le rideau arrête vraiment.
	_p.phase.aller_a(2)
	_neuf()
	_poser(_p.phase.porte.to_global(Vector3(0, 0.1, 0)))
	_vers(_p.phase.porte.to_global(Vector3(0, 0, -20)))
	await _secondes(1.5)
	_lacher_tout()
	_verifier(_p.phase.porte.to_local(_joueur.global_position).z > -7.4, "une porte fermée ne laisse pas passer")


# --- Les passages -------------------------------------------------------------------

## Ouvre cette porte sans la jouer, et pose le joueur devant le passage.
func _ouvrir(nom: String) -> Node3D:
	await _preparer()
	_p.commencer_phase(1)
	_p.phase._suite = []
	for i in _p.chemin.etapes.size():
		if _p.chemin.etapes[i][1] == nom:
			_p.phase.aller_a(i)
	_poser(_p.phase.porte.global_position + Vector3.UP * 0.1)
	await _secondes(0.1)
	_p.phase.porte.ouverte = true
	_p.phase.porte.fige = true
	_p.phase.porte.reussie.emit()
	_pilote = Pilote.new(_joueur, _p)
	return _p.phase.passage


## Le pilote joue ce passage. Rend le temps mis, ou INF.
func _traverser(limite: float) -> float:
	var etape: int = _p.phase.etape
	for i in roundi(limite * 60.0):
		_pilote.jouer(PAS_S)
		await _pas()
		if _p.rang != 1 or _p.phase.etape != etape:
			_lacher_tout()
			return i / 60.0
	_lacher_tout()
	return INF


## Neuf fois le bon geste, puis courir tout droit sans rien faire. Le pilote peut être
## touché, mais il passe ; sans geste, on n'arrive jamais.
func _verifier_un_passage(nom: String, limite: float) -> void:
	var durees := []
	var touches := 0
	for essai in 9:  # moins, et le hasard des tirages déciderait
		await _ouvrir(nom)
		durees.append(snappedf(await _traverser(limite), 0.1))
		touches += _punitions.size()
	_verifier(durees.all(func(s: float) -> bool: return s < limite), "« %s » : le bon geste passe, neuf fois sur neuf (%s s, touché %d fois)" % [nom, durees, touches])
	_verifier(touches <= 6, "        et sans être touché plus de deux fois sur trois : %d fois en neuf essais" % touches)
	var passage := await _ouvrir(nom)
	var etape: int = _p.phase.etape
	var arrive := false
	var trop_loin := []
	for i in 60 * 14:
		# Un choc le repousse : il ne reperd au plus que l'obstacle d'avant.
		if passage._poussees.has(_joueur):
			var ici: float = passage.ou(_joueur.global_position).y
			if ici < passage._croises[_joueur][0] - 0.5 or ici < passage.debut - 1.5:
				trop_loin.append(ici)
		if i % 30 == 0:
			root.get_node("Joueur").personnage.restaurer_tout()
		_vers(passage.en(0.0, passage.fin + 4.0))
		await _pas()
		if _p.rang != 1 or _p.phase.etape != etape:
			arrive = true
			break
	_lacher_tout()
	if nom == "mur":
		# Le mur casse dès que le plongeon le touche : collé au mur, on passe, mais en payant chaque mur.
		var murs := float(Formes.reglages()["mur"]["murs_m"].size())
		_verifier(not arrive or _punitions.size() >= murs, "        courir tout droit, sans aucun geste : %s, %d punitions en 14 s" % [
			"arrivé en payant chaque mur" if arrive else "jamais arrivé", _punitions.size()])
	else:
		_verifier(not arrive, "        courir tout droit, sans aucun geste, n'arrive jamais : %d punitions en 14 s" % _punitions.size())
	if nom in ["obstacles", "balayage"]:
		_verifier(trop_loin.is_empty() and not _punitions.any(func(x: Array) -> bool: return x[0] == "foudre.chute"),
			"        les chocs ne le jettent pas dans le vide, ni plus loin que l'obstacle d'avant %s" % [trop_loin])
	# Et après tous ces échecs, le bon geste passe encore.
	if not arrive:
		_neuf()
		root.get_node("Joueur").personnage.restaurer_tout()
		var apres := INF
		for i in 60 * 40:
			if i % 30 == 0:
				root.get_node("Joueur").personnage.restaurer_tout()
			_pilote.jouer(PAS_S)
			await _pas()
			if _p.rang != 1 or _p.phase.etape != etape:
				apres = i / 60.0
				break
		_lacher_tout()
		_verifier(apres < INF, "        après ces échecs, il reste possible : passé en %.1f s" % apres)


func _tester_obstacles() -> void:
	await _verifier_un_passage("obstacles", 14.0)
	# Un rouge n'arrive jamais avant que le dash soit revenu, un jaune avant le bouclier.
	var passage := await _ouvrir("obstacles")
	var derniers := {}
	var trop_tot := []
	var temps := 0.0
	var vus := {}
	for i in 60 * 40:
		temps += PAS_S
		await _pas()
		_poser(passage.en(0.0, passage.debut - 2.0) + Vector3.UP * 0.05)
		for obstacle: Dictionary in passage.obstacles:
			if vus.has(obstacle["noeud"]) or obstacle["devant"] > passage.debut + 5.0:
				continue
			vus[obstacle["noeud"]] = true
			var sorte: String = obstacle["sorte"]
			var attente := {"rouge": Catalogue.obtenir_capacite("dash")["delai_recharge"],
				"jaune": float(Catalogue.obtenir_capacite("blocage")["delai_recharge"]) + float(Catalogue.obtenir_capacite("blocage")["duree_blocage"]), "saut": 0.0}
			if derniers.has(sorte) and temps - derniers[sorte] < attente[sorte]:
				trop_tot.append([sorte, temps - derniers[sorte]])
			derniers[sorte] = temps
	_verifier(vus.size() > 20 and trop_tot.is_empty(), "%d obstacles : jamais deux rouges ni deux jaunes avant la fin de la recharge %s" % [vus.size(), trop_tot])
	# Une arme à deux mains pare aussi un jaune, contre une petite part du prix de l'erreur.
	passage = await _ouvrir("obstacles")
	var heros: Personnage = root.get_node("Joueur").personnage
	var arme: String = heros.equipement.obtenir("arme")
	var bouclier: String = heros.equipement.retirer_objet("bouclier")
	heros.equipement.equiper_objet("arme", "epee_deux_mains")
	for obstacle: Dictionary in passage.obstacles.duplicate():
		passage._retirer(obstacle)
	_poser(passage.en(0.0, passage.debut + 3.0) + Vector3.UP * 0.05)
	await _pas()
	_punitions.clear()
	var garde: bool = _joueur.get_node("CombatJoueur").lancer("blocage")
	passage._ajouter(passage.ou(_joueur.global_position).y)
	passage.obstacles[-1]["sorte"] = "jaune"
	var avant: int = _joueur.get_node("StatsVitales").pv_courants
	passage._croiser(passage.obstacles[-1], _joueur)
	var paye := float(avant - _joueur.get_node("StatsVitales").pv_courants) / heros.pv_max_sans_equipement()
	_verifier(garde and _punitions.is_empty() and paye > 0.0 and paye < 0.03, "l'épée à deux mains pare un jaune, pour %.1f %% de vie" % (100.0 * paye))
	heros.equipement.equiper_objet("arme", arme)
	if bouclier != "":
		heros.equipement.equiper_objet("bouclier", bouclier)


func _tester_memoire() -> void:
	await _verifier_un_passage("memoire", 24.0)
	# Après une chute, le chemin déjà refait reste acquis, et la suite se remontre.
	var passage := await _ouvrir("memoire")
	_verifier(not _p.phase.porte.franchissable, "le rideau reste baissé tant que le chemin se montre")
	while passage.temps != passage.Temps.REFAIRE:
		await _pas()
	for i in 6:
		_poser(passage.place(i) + Vector3.UP * 0.05)
		await _secondes(0.1)
	_verifier(passage.atteinte == 5 and _p.phase.porte.franchissable, "six bonnes dalles")
	var fausse := Vector2i(-1, -1)
	for case: Vector2i in passage.dalles:
		if not case in passage.chemin:
			fausse = case
	_poser(passage.dalles[fausse].global_position + Vector3.UP * 0.05)
	await _secondes(0.3)
	_verifier(passage.dalles[fausse].tombee, "une mauvaise dalle se brise")
	while _punitions.is_empty():
		await _pas()
	await _secondes(0.3)
	_verifier(_punitions == [["foudre.chute", true]] and _joueur.global_position.distance_to(passage.place(5)) < 0.5,
		"tombé, il reprend sur la sixième, pas au début : %s" % [_punitions])
	var rallumees := []
	for i in 60 * 5:
		await _pas()
		for k in passage.chemin.size():
			if passage.dalles[passage.chemin[k]].lueur() >= 1.0 and not k in rallumees:
				rallumees.append(k)
	_verifier(rallumees == range(6, passage.chemin.size()), "et la suite se montre une fois, dans l'ordre : %s" % [rallumees])
	# Tombé d'une dalle du chemin trop lointaine, sans aucune bonne : y revenir, c'était
	# retomber sans fin.
	passage = await _ouvrir("memoire")
	while passage.temps != passage.Temps.REFAIRE:
		await _pas()
	_poser(passage.place(3) + Vector3.UP * 0.05)
	while _punitions.is_empty():
		await _pas()
	await _secondes(0.3)
	var chutes := 0
	for i in 60 * 8:
		var avant := _joueur.global_position.y
		await _pas()
		chutes += 1 if _joueur.global_position.y - avant > 3.0 else 0  # reposé
	_verifier(chutes == 0 and _joueur.is_on_floor() and passage.ou(_joueur.global_position).y < passage.debut + passage._seuil,
		"tombé avant la première bonne dalle, il revient sur le bord et y tient (%d chutes de plus)" % chutes)


func _tester_mur() -> void:
	await _verifier_un_passage("mur", 18.0)
	# Resté dessous, il prend le choc, et le mur casse quand même. Une phrase lui dit quoi
	# chercher, une seule fois dans le combat ; le journal note chaque plongeon.
	var passage := await _ouvrir("mur")
	var lignes: Array = []
	var retenir := func(ligne: String) -> void: lignes.append(ligne)
	root.get_node("Debug").ligne_notee.connect(retenir)
	_poser(passage.en(0.0, passage.murs[0]["devant"] - 1.2) + Vector3.UP * 0.05)
	var murs: int = passage.murs.size()
	await _secondes(2.8)
	_verifier(passage.murs.size() == murs - 1 and _punitions == [["terre.plongeon", false]],
		"resté dessous, il est touché et le mur casse quand même : %s" % [_punitions])
	var dit := func(texte: String) -> int: return lignes.filter(func(l: String) -> bool: return texte in l).size()
	_verifier(dit.call("mur touché, 1 cassé(s), 1 joueur(s) touché(s)") == 1, "le journal note le plongeon : mur touché, cassé, joueur touché")
	_verifier(dit.call("montrée (foudre/mur) : « Attire-le sur le mur. »") == 1, "au premier plongeon qui le touche : « Attire-le sur le mur. »")
	var aides: Dictionary = Aide.dites(passage.p)
	_verifier(aides.get("foudre/mur", "") == "Attire-le sur le mur.", "l'aide est retenue pour ce combat")
	# Touché encore : la phrase ne revient pas.
	while passage.reste >= 0.0:
		await _pas()
	_poser(passage.en(0.0, passage.murs[0]["devant"] - 1.2) + Vector3.UP * 0.05 if not passage.murs.is_empty() else passage.en(0.0, passage.debut + 2.0))
	for i in 60 * 12:
		if dit.call("plongeon à") >= 2:
			break
		await _pas()
	_verifier(dit.call("montrée (foudre/mur)") == 1, "la deuxième fois, pas de phrase (%d)" % dit.call("montrée (foudre/mur)"))
	root.get_node("Debug").ligne_notee.disconnect(retenir)
	passage = await _ouvrir("mur")
	_poser(passage.en(0.0, passage.debut + 1.0) + Vector3.UP * 0.05)
	await _secondes(6.0)
	_verifier(passage.murs.size() == murs, "trop loin du mur, le plongeon ne le casse pas")


func _tester_balayage() -> void:
	await _verifier_un_passage("balayage", 16.0)
	# Du trou d'un mur au trou du suivant : au pire, d'un bord du pont à l'autre.
	var passage := await _ouvrir("balayage")
	var temps: float = float(passage._r["espacement_m"]) / float(passage._r["vitesse_ms"])
	var besoin: float = 2.0 * (passage._demi - passage._demi_trou) - 2.0 * passage.demi_trou()
	_verifier(besoin < _joueur.vitesse * (temps - 0.2), "au pire %.1f m de côté en %.1f s : sans avancer, on y arrive en courant (%.1f m), avec 0,2 s de marge" % [besoin, temps, _joueur.vitesse * temps])


func _tester_labyrinthe() -> void:
	await _verifier_un_passage("labyrinthe", 16.0)
	var courts := []
	var plus_long_ms := 0
	for i in 12:
		var passage := await _ouvrir("labyrinthe")
		var depart := Time.get_ticks_msec()
		passage.tirer()  # d'habitude sur un autre fil, pendant qu'on lit la porte
		plus_long_ms = maxi(plus_long_ms, Time.get_ticks_msec() - depart)
		courts.append(passage.chemin(passage.entree, Formes.RIEN).size())
		if not passage._toujours_possible():
			courts.append(-1)
		if absf(passage.ou(passage.milieu(passage.entree)).x) > float(Formes.reglages()["porte"]["demi_ouverture_m"]):
			courts.append(-1)  # derrière un pilier de l'arche
	_verifier(courts.min() >= 10, "douze tirages : une entrée en face de l'arche, une sortie, de partout ; chemins de %d à %d cases ; au pire %d ms de calcul" % [courts.min(), courts.max(), plus_long_ms])


func _tester_echiquier() -> void:
	await _verifier_un_passage("echiquier", 24.0)
	var passage := await _ouvrir("echiquier")
	await _secondes(0.2)
	_verifier(passage.porte(0) and not passage.porte(1), "les dalles apparaissent l'une après l'autre")
	_poser(passage.place(0) + Vector3.UP * 0.05)
	await _secondes(1.0)
	_poser(passage.place(2) + Vector3.UP * 0.05)
	await _secondes(1.2)
	_verifier(passage.atteinte == 2 and _punitions.is_empty(), "il est sur la troisième")
	while _punitions.is_empty():
		await _pas()
	await _secondes(0.3)
	_verifier(_punitions == [["foudre.chute", true]] and _joueur.global_position.distance_to(passage.place(2)) < 0.6,
		"resté dessus, elle tombe avec lui ; il y revient, pas au début : %s" % [_punitions])
	await _secondes(4.0)
	_verifier(_joueur.is_on_floor() and passage.porte(2) and not passage.porte(3), "sa dalle l'attend pendant qu'il est étourdi")
	await _secondes(1.2)
	_verifier(passage.porte(3), "puis la suite repart de là")
	_verifier(passage._tient(_joueur, Vector2(0.0, passage.debut)) and not passage._tient(_joueur, passage.ou(passage.place(0))),
		"sans dalle atteinte, il reviendrait sur le bord, jamais au-dessus du vide")


# --- Le sanctuaire --------------------------------------------------------------------

func _tester_morceaux() -> void:
	await _preparer()
	_armer()
	_p.commencer_phase(2)
	var phase: Node3D = _p.phase
	_poser(_en(0, 0))
	_verifier(phase.morceaux.map(func(m: Node3D) -> int: return m.charge) == [1, 1, 0, 0], "deux positifs, deux négatifs")
	_verifier(_aimant().charge != Formes.RIEN and phase.cordes.size() == 2, "le joueur a une charge, deux cordes se tendent")
	_verifier(absf(_p.examen.seuil_pour(_p, 8.0) * 2.0 - _p.elementaire.personnage.obtenir_pv_max()) < 4.0, "sa vie vaut deux examens")
	await _secondes(9.0)
	_verifier(["eau.corde", false] in _punitions, "sans sauter, une corde le prend : %s" % [_punitions])
	_neuf()
	# La chasse a déjà commencé toute seule : plus de tir, et la boule en vol s'efface.
	phase._suite = []
	_p.attaques.effacer()
	phase._chasser()
	_verifier(not _combat.lancer("dash") or phase.temps == phase.Temps.CHASSE, "un dash sans paire à portée ne fait rien")
	await _secondes(4.0)
	_verifier(_punitions.any(func(x: Array) -> bool: return x[0] == "eau.morceau"), "immobile, un contraire l'attrape : %s" % [_punitions])

	await _preparer()
	_armer()
	_p.commencer_phase(2)
	_ouvrir_le_ciel()
	phase = _p.phase
	_poser(_en(0, 10))
	var examens := [0]
	_p.examen_ouvert.connect(func() -> void: examens[0] += 1)
	var temps := 0.0
	while _p.rang == 2 and temps < 60.0 and _combat.est_vivant():
		temps += PAS_S
		_pilote.jouer(PAS_S)
		await _pas()
	_lacher_tout()
	_verifier(_p.rang == 3 and examens[0] == 2, "le pilote les réunit en %.1f s, deux examens (%d ouverts, vie %d) : %s" % [temps, examens[0], _vie(), _punitions])

	# Un examen raté : la paire se reforme, les coups restent acquis.
	await _preparer()
	_p.commencer_phase(2)
	phase = _p.phase
	_poser(_en(0, 18))
	await _forcer_une_percussion()
	_verifier(_p.elementaire.touchable and _p.examen.ouvert(), "percutés, il est à terre")
	_p.elementaire.subir_degats(roundi(_p.examen.seuil * 0.6))
	await _secondes(8.3)
	_verifier(phase.morceaux.size() == 4 and phase.cordes.size() == 2 and not _p.elementaire.visible, "examen raté : les quatre sont de nouveau là")
	var pv: float = _p.elementaire.personnage.obtenir_pv() / float(_p.elementaire.personnage.obtenir_pv_max())
	_verifier(pv < 0.72, "les coups restent acquis (%d %%)" % roundi(pv * 100.0))
	await _forcer_une_percussion()
	_p.elementaire.subir_degats(roundi(_p.examen.seuil * 0.45))
	await _secondes(0.2)
	_verifier(phase.morceaux.size() == 2, "le reste suffit au second essai, sans attendre la fin")
	await _secondes(2.0)
	var ecart := Formes.a_plat(phase.morceaux[0].global_position, phase.morceaux[1].global_position)
	_verifier(phase.cordes.size() == 1 and ecart > 3.0 * float(phase._r["choc_m"]),
		"les deux derniers repartent des bords, une corde entre eux (%.0f m)" % ecart)


## Rapproche deux contraires, puis dashe.
func _forcer_une_percussion() -> void:
	_neuf()
	_p.phase._chasser()
	_p.phase._attente = 1e9
	_poser(_en(0, 16))
	_p.phase.morceaux[0].placer(_en(-2, -6, 0.0))
	_p.phase.morceaux[-1].placer(_en(2, -6, 0.0))
	await _pas()
	_combat.lancer("dash")
	await _secondes(0.6)


func _tester_assemblage() -> void:
	for essai in 3:
		await _preparer()
		_p.commencer_phase(3)
		_poser(_en(0, 6))
		var circuit: Node3D = _p.phase.assemblage
		_verifier(circuit.symboles.size() == 7 and not circuit.ouverte, "sept portes au tableau, quatre entrées vides")
		_verifier_le_silence(circuit, "assemblage")
		var temps := 0.0
		while not _p.vaincu and temps < 60.0 and _combat.est_vivant():
			temps += PAS_S
			_pilote.jouer(PAS_S)
			await _pas()
		_lacher_tout()
		_verifier(_p.vaincu and _p.tonnerre != null and _p.tonnerre.fil.longueur() > 10.0,
			"le pilote en fait sortir un 1 en %.1f s : le courant passe, il meurt : %s" % [temps, _punitions])
	# Tous les états se jouent : aucune suite de gestes ne bloque.
	await _preparer()
	_p.commencer_phase(3)
	await _secondes(1.2)
	_p.phase._suite = []
	var circuit: Node3D = _p.phase.assemblage
	var perdants := range(16).map(func(i: int) -> Array: return Logique.dessin(i, 4)).filter(
		func(entrees: Array) -> bool: return not circuit.logique.calculer(entrees)["sortie"])
	var recommence := true
	for entrees: Array in perdants:
		_p.calmer_le_ciel()
		for i in 4:
			circuit.prises[i].poser(1 if entrees[i] else 0)
		recommence = recommence and circuit.charges() == [-1, -1, -1, -1] and _p.ciel._annonces.size() == 1
	_verifier(not circuit.ouverte and perdants.size() >= 12 and recommence,
		"%d mauvaises réponses : une décharge s'annonce, les entrées se vident, on recommence" % perdants.size())
	_p.calmer_le_ciel()
	for i in 4:
		circuit.prises[i].poser(1 if circuit.logique.gagnants()[0][i] else 0)
	await _secondes(0.2)
	_verifier(circuit.ouverte and _p.vaincu, "la bonne active le sanctuaire")


# --- La mort, l'autel ----------------------------------------------------------------

func _tester_mort() -> void:
	await _preparer()
	var vaincu := [false]
	var autel := [""]
	_p.miniboss_vaincu.connect(func() -> void: vaincu[0] = true)
	_p.autel_touche.connect(func(element: String) -> void: autel[0] = element)
	_p.commencer_phase(3)
	await _secondes(1.5)
	var effets := AudioServer.get_bus_effect_count(0)
	_p.phase._sur_resolu()
	await _secondes(0.2)
	_verifier(vaincu[0] and _p.tonnerre != null, "le circuit résolu : miniboss_vaincu")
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
	_verifier(_p.autel != null and _p.autel.global_position.distance_to(LIEU) < 0.1, "l'autel est au milieu du sanctuaire")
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
	_verifier(_aimant().tirer_vers(_en(0, 0)), "l'esprit le tire en éclair")
	await _secondes(0.2)
	_verifier(_aimant().intouchable() and not _p.punir(_joueur, "eau", "touche"), "en éclair, rien ne le touche")
	_p.renvoyer()
	await _secondes(0.2)
	_verifier(_joueur.is_physics_processing() and _p.aimants.is_empty(), "le temps écoulé : le joueur reprend la main")
	_p.queue_free()
	await _secondes(0.5)
	_verifier(is_instance_valid(_joueur), "la plateforme supprimée, le joueur est toujours là")
	# En plein passage, puis pendant le silence de la mort.
	for nom: String in ["memoire", "labyrinthe", "echiquier"]:
		await _ouvrir(nom)
		await _secondes(1.0)
		_p.arreter()
		await _secondes(0.2)
		_verifier(_joueur.is_physics_processing() and _p.phase == null and _joueur.get_collision_exceptions().size() <= 1,
			"arrêté pendant « %s » : plus rien ne reste" % nom)
	var effets := AudioServer.get_bus_effect_count(0)
	await _preparer()
	_p.commencer_phase(3)
	await _secondes(1.5)
	_p.phase._sur_resolu()
	await _secondes(4.0)
	_verifier(_p.tonnerre.muet(), "le silence de la mort est posé")
	_p.free()
	_verifier(AudioServer.get_bus_effect_count(0) == effets, "supprimée à ce moment-là, le son revient")


## Les 3 minutes finissent pendant la chasse des quatre morceaux. Le combat renvoie le joueur avant
## que la phase ait fait son calcul de la même image : elle le cherchait encore.
func _tester_chrono() -> void:
	var oreille := Oreille.new()
	await _preparer()
	_p.commencer_phase(2)
	var phase: Node3D = _p.phase
	phase._suite = []
	_poser(_en(0, 16))
	phase._chasser()
	# Tant qu'il est là, rien ne change : les contraires le poursuivent, les mêmes le fuient.
	for charge: int in [Formes.ZERO, Formes.UN]:
		_aimant().prendre(charge)
		_verifier(phase.morceaux.all(func(m: Node3D) -> bool:
			return phase._proie_de(m) == (_joueur if m.charge == Formes.contraire(charge) else null)),
			"charge %d : seuls les contraires le poursuivent" % charge)
	await _pas()
	_verifier(phase.temps == phase.Temps.CHASSE, "la chasse est en cours")
	OS.add_logger(oreille)
	_p.renvoyer()
	_verifier(_p.aimants.is_empty() and phase.morceaux.all(func(m: Node3D) -> bool: return phase._proie_de(m) == null),
		"renvoyé, il n'est plus une proie")
	await _secondes(0.3)
	OS.remove_logger(oreille)
	_verifier(oreille.erreurs.is_empty(), "le temps écoulé en pleine chasse : aucune erreur de script : %s" % [oreille.erreurs])
	_verifier(_p.phase == null and not is_instance_valid(phase) and _joueur.is_physics_processing(), "la phase est partie, le joueur est libre")

	# Le même instant, dans le combat entier : c'est son chrono qui finit.
	Catalogue.forcer_systeme("boss_final", true)
	await _preparer()
	_p.queue_free()
	_p = null
	var boss := CombatFinal.new()
	_monde.add_child(boss)
	await _secondes(0.3)
	boss.entrer()
	await _secondes(0.3)
	await boss.aller_a_la_plateforme("foudre")
	await _secondes(0.5)
	_p = boss.plateforme
	_p.commencer_phase(2)
	_p.phase._chasser()
	await _pas()
	oreille.erreurs.clear()
	OS.add_logger(oreille)
	boss.chrono = 0.001
	await _secondes(0.3)
	OS.remove_logger(oreille)
	_p = null
	_verifier(oreille.erreurs.is_empty(), "le chrono du combat finit en pleine chasse : aucune erreur de script : %s" % [oreille.erreurs])
	_verifier(boss.plateforme == null and boss.etape == CombatFinal.Etape.BARRIERE and boss.regles.poses.size() == 3,
		"un élément est perdu, le combat continue : %s" % [boss.regles.poses])
	_verifier(boss.chrono > 170.0 and _combat.est_vivant(), "un chrono neuf (%.0f s), le joueur est vivant" % boss.chrono)


## Tout ce qui se joue laisse une trace dans le journal de partie.
func _tester_journal() -> void:
	var debug := root.get_node("Debug")
	await _ouvrir("mur")
	var lignes := []
	var retenir := func(ligne: String) -> void: lignes.append(ligne)
	debug.ligne_notee.connect(retenir)
	_p.phase.aller_a(1)
	await _mettre(_p.phase.porte, 0, Formes.ZERO)
	await _mettre(_p.phase.porte, 1, Formes.ZERO)
	await _mettre(_p.phase.porte, 0, Formes.UN)
	await _mettre(_p.phase.porte, 1, Formes.UN)
	_p.commencer_phase(3)
	await _secondes(0.2)
	debug.ligne_notee.disconnect(retenir)
	for attendu: String in ["porte « ou »", "mauvaises charges", "porte « ou » ouverte, passage « obstacles »", "assemblage, graine", "charge 1"]:
		_verifier(lignes.any(func(ligne: String) -> bool: return ligne.contains("foudre, phase") and ligne.contains(attendu)),
			"le journal dit « %s »" % attendu)


# --- Un combat entier, bien joué ------------------------------------------------------

var _joue := 0.0  # secondes de jeu


func _tester_combat() -> void:
	await _preparer(TOUS, true)
	var personnage: Personnage = root.get_node("Joueur").personnage
	_armer()
	var etapes := []
	_joue = 0.0
	var vaincu := [false]
	_p.miniboss_vaincu.connect(func() -> void: vaincu[0] = true)
	_p.phase_commencee.connect(func(rang: int) -> void: etapes.append("phase %d à %.0f s, vie %d" % [rang, _joue, _vie()]))
	_p.examen.fini.connect(func(_reussi: bool) -> void: etapes.append("examen à %.0f s : %d %% du seuil" % [_joue, roundi(_p.examen.infliges * 100.0 / _p.examen.seuil)]))
	var fige := {}  # où -> secondes immobile sans raison visible
	var voltes := {}  # phase -> changements de direction brusques
	var cap := 0.0
	while not vaincu[0] and _joue < 180.0 and _combat.est_vivant():
		_joue += PAS_S
		_pilote.jouer(PAS_S)
		await _pas()
		if Vector2(_joueur.velocity.x, _joueur.velocity.z).length() < 0.5 and not _a_une_raison():
			fige[_ou_en_est_on()] = snappedf(fige.get(_ou_en_est_on(), 0.0) + PAS_S, 0.001)
		if absf(angle_difference(cap, _joueur.cap)) > 1.6:
			voltes[_p.rang] = voltes.get(_p.rang, 0) + 1
		cap = _joueur.cap
	_lacher_tout()
	_verifier(fige.values().reduce(func(a: float, b: float) -> float: return a + b, 0.0) < 3.0,
		"il ne reste pas planté sans raison visible (secondes, par endroit) : %s" % [fige])
	_verifier(_combat.est_vivant(), "le pilote reste en vie : %d / %d" % [_vie(), personnage.obtenir_pv_max()])
	_verifier(vaincu[0], "le pilote gagne en %.0f s (3 min au plus)" % _joue)
	print("       ", etapes)
	print("        demi-tours, par phase : ", voltes)
	var touche := [false]
	_p.autel_touche.connect(func(_element: String) -> void: touche[0] = true)
	for i in 60 * 25:
		if touche[0]:
			break
		_pilote.jouer(PAS_S)
		await _pas()
	_lacher_tout()
	_verifier(touche[0], "puis il va toucher l'autel")
	print("       punitions : ", _punitions)


# Immobile, mais on voit pourquoi : puni, il frappe, il lit, il attend qu'on lui montre.
func _a_une_raison() -> bool:
	if _p.phase == null or _p.vaincu or _p.elementaire.touchable or Etourdissement.est_etourdi(_joueur) or not _joueur.is_on_floor():
		return true
	match _p.rang:
		1:
			var passage: Node3D = _p.phase.passage
			if passage == null:
				return _pilote.reflechit(_p.phase.porte)
			return not _p.phase.porte.franchissable or _p.chemin.etapes[_p.phase.etape][1] in ["memoire", "mur", "echiquier"] \
				or not _pilote._vu(passage, Pilote.LECTURE_LABYRINTHE_S + 0.1)
		2:
			return _p.phase.temps != _p.phase.Temps.CHASSE
	return _p.phase.assemblage.fige or _pilote.reflechit(_p.phase.assemblage)


# --- Dans le vrai combat final ------------------------------------------------------

## L'ossature doit trouver la plateforme et le fantôme toute seule.
func _tester_branchement() -> void:
	Catalogue.forcer_systeme("boss_final", true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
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
	_verifier(_joueur.is_on_floor() and Formes.a_plat(_joueur.global_position, _p.chemin.centre(0)) < _p.chemin.rayon(),
		"le joueur est debout sur la première plateforme")
	await _secondes(2.5)
	_verifier(_p.rang == 1, "le combat commence tout seul")
	_p.commencer_phase(3)
	await _secondes(1.5)
	_p.phase._sur_resolu()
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
