extends SceneTree
## =============================================================================
## test_monde_gnipa.gd — Le voyage vers Gnipa, sa règle de glace, et rien ailleurs
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_monde_gnipa.gd
## Avec la vraie carte d'essai et la commande /monde. Après « -- », le nom d'une ou
## plusieurs parties : ailleurs, regle, crevasse, mort, chemins, traversee, retour.

const GainsFixes := preload("res://scripts/gains_fixes.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const SolGlissant := preload("res://scripts/mondes/sol_glissant.gd")
const Bousculade := preload("res://scripts/bousculade.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")

var _echecs := 0
var _scene: Node
var _heros: CharacterBody3D
var _passage: Node
var _gnipa: Node3D
var _lignes: Array[String] = []  # le journal de partie


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Gnipa, le monde de glace ===")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var demandees := OS.get_cmdline_user_args()
	var veut := func(partie: String) -> bool: return demandees.is_empty() or partie in demandees
	if veut.call("ailleurs"):
		for carte: String in ["jeu", "jeanzantest", "essai"]:
			await _rien_ne_change(carte)
	await _ouvrir("essai")
	await _aller()
	for partie: Array in [["regle", _regle], ["crevasse", _crevasses], ["mort", _mort_assis],
			["chemins", _chemins], ["traversee", _traversee], ["cour", _cour], ["retour", _retour]]:
		if veut.call(partie[0]):
			await partie[1].call()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _ouvrir(carte: String) -> void:
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin:
		await process_frame
	_scene = current_scene
	for i in 10:
		await physics_frame
	_heros = _scene.get_node("Player")


func _pas(combien: int) -> void:
	for i in combien:
		await physics_frame


func _attendre(condition: Callable, secondes: float) -> bool:
	for i in int(secondes * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


# Vrai si une ligne du journal de partie contient ce texte depuis le début du test.
func _trace(cherche: String) -> void:
	_verifier(_lignes.any(func(ligne: String) -> bool: return cherche in ligne), "au journal : « %s »" % cherche)


# --- Les trois cartes sans le voyage --------------------------------------------

# La poussée des ennemis et la bousculade du héros passent par du code partagé : sans
# monde de glace, la distance et la durée sont celles d'avant.
func _rien_ne_change(carte: String) -> void:
	print("-- %s, sans voyage" % carte)
	await _ouvrir(carte)
	_verifier(get_nodes_in_group(SolGlissant.GROUPE).is_empty(), "aucun sol glissant")
	var passage := _scene.get_node_or_null(PassageMonde.NOM)  # une quête peut l'avoir posé pour savoir où est le héros
	_verifier(passage == null or not passage.ailleurs(), "aucun voyage en cours")
	_verifier(SolGlissant.facteur(_heros) == 1.0, "le facteur vaut 1")
	_verifier(Bousculade.bousculer(_heros, Vector3.RIGHT, 3.0), "le héros peut être bousculé")
	var etat := _heros.get_node(Bousculade.NOM)
	_verifier(etat._elan.is_equal_approx(Vector3.RIGHT * 3.0) and etat._duree == Bousculade.DUREE,
		"bousculé de 3 m en %.2f s, comme avant" % Bousculade.DUREE)
	var ennemis := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.has_method("repousser") and Controles.de(e) != null and e.est_vivant() and e.repoussable())
	if ennemis.is_empty():
		print("  (les contrôles n'existent pas sur cette carte)")
		return
	var controles := Controles.de(ennemis[0])
	controles.repousser(Vector3.RIGHT, 5.0)
	_verifier(is_equal_approx(controles._metres, 5.0) and is_equal_approx(controles._duree_pousse,
		controles._regles["repousser"]["duree_s"]), "un ennemi repoussé de 5 m l'est de 5 m, dans le même temps")


# --- Aller ------------------------------------------------------------------------

func _aller() -> void:
	print("-- Aller")
	_verifier("inconnu" in Commandes.executer("/monde nullepart"), "un monde inconnu est refusé, avec les noms proches")
	# Il apparaît à un mètre du sol : on attend qu'il y soit pour noter d'où il part.
	_verifier(await _attendre(func() -> bool: return _heros.is_on_floor(), 5.0), "il est posé avant de partir")
	var avant := _heros.global_position
	var visible_avant: bool = _scene.get_node("Chateau").visible
	_passage = PassageMonde.de(_heros)
	var partis := []
	_passage.parti.connect(func(_h: Node3D, nom: String) -> void: partis.append(nom))
	_verifier("En route" in Commandes.executer("/monde gnipa"), "/monde gnipa répond")
	_verifier(await _attendre(func() -> bool: return _passage.ailleurs() and not _passage._en_route, 20.0), "le voyage se finit")
	_gnipa = _passage.monde
	_verifier(partis == ["gnipa"], "le signal « parti » est donné une fois")
	_verifier(visible_avant and not _scene.get_node("Chateau").visible \
		and _scene.get_node("Terrain").process_mode == Node.PROCESS_MODE_DISABLED, "la carte de départ est cachée et arrêtée")
	_verifier(_heros.visible and _heros.can_process(), "le héros, lui, est là")
	_verifier(not _scene.get_node("BulleEnnemis").can_process(), "les ennemis de la carte attendent, arrêtés")
	_verifier(_camera().environment != null, "le ciel du monde est posé")
	await _pas(60)
	_verifier(_heros.is_on_floor() and _heros.global_position.distance_to(_gnipa.get_node("Arrivee").global_position) < 1.5,
		"il est debout sur le sol, à l'arrivée")
	_verifier(_passage._sortie.origin.distance_to(avant) < 1.0, "le point de retour est retenu (à %.2f m)" % _passage._sortie.origin.distance_to(avant))
	_verifier(not Commandes.executer("/monde gnipa").contains("En route"), "on ne part pas deux fois")
	_verifier(_gnipa.ennemis.size() == _gnipa._donnees["ennemis"].size(), "les %d ennemis sont là" % _gnipa.ennemis.size())
	for nom in ["Arrivee", "Retour", "Boss"]:
		_verifier(_gnipa.get_node_or_null(nom) is Marker3D, "repère %s" % nom)
	var centre := _gnipa.get_node("Arene/Anneau") as Node3D
	for i in range(1, 7):
		var pierre := _gnipa.get_node_or_null("Arene/Pierre%d" % i) as Node3D
		var ecart: float = 0.0 if pierre == null else Vector2(pierre.global_position.x - centre.global_position.x, pierre.global_position.z - centre.global_position.z).length()
		_verifier(absf(ecart - 12.0) < 0.3, "pierre %d à 12 m du centre (%.1f)" % [i, ecart])
	_trace("[monde] arrivé dans « gnipa »")
	_trace("[monde] départ refusé vers « gnipa » : déjà là")


func _camera() -> Camera3D:
	return _heros.camera_rig.spring_arm.get_node("Camera3D")


# --- La règle ---------------------------------------------------------------------

func _regle() -> void:
	print("-- La glace")
	var terrain: Node = _gnipa.terrain
	_verifier(_gnipa.glace(0, 20) > 0.5, "le milieu du fjord est de la glace vive")
	_verifier(_gnipa.glace(0, 118) < 0.5, "le belvédère est de la neige")
	var ennemi: CharacterBody3D = _gnipa.ennemis[0]
	_calmer(ennemi)
	# À découvert : loin de tout, sur la neige puis sur la glace.
	var distances := {}
	for lieu: Array in [["neige", Vector2(0, 119)], ["glace", Vector2(0, 30)]]:
		_placer(ennemi, lieu[1])
		await _pas(30)
		var depart := ennemi.global_position
		var c := Controles.de(ennemi)
		c._repetitions.clear()
		c.repousser(Vector3.FORWARD if lieu[0] == "glace" else Vector3.RIGHT, 3.0, false)
		await _attendre(func() -> bool: return not c.repousse(), 4.0)
		distances[lieu[0]] = Vector2(ennemi.global_position.x - depart.x, ennemi.global_position.z - depart.z).length()
		await _pas(60)
	_verifier(absf(distances["neige"] - 3.0) < 0.5, "sur la neige, 3 m restent 3 m (%.1f)" % distances["neige"])
	_verifier(absf(distances["glace"] - 9.0) < 1.0, "sur la glace, 3 m deviennent 9 m (%.1f)" % distances["glace"])
	# Contre une pierre levée de la cour, en glissant : on cherche un côté pris par la glace.
	var essai := _pierre_sur_la_glace()
	_verifier(not essai.is_empty(), "une pierre de la cour est bordée de glace")
	if essai.is_empty():
		return
	_placer(ennemi, essai[0])
	await _pas(30)
	var pv: int = ennemi.personnage.obtenir_pv()
	Controles.de(ennemi)._repetitions.clear()
	var d: Vector2 = (essai[1] - essai[0]).normalized()
	Controles.de(ennemi).repousser(Vector3(d.x, 0, d.y), 4.0)
	await _pas(120)
	var perdu: int = pv - ennemi.personnage.obtenir_pv()
	_verifier(perdu == roundi(ennemi.pv_max * 0.25), "projeté dessus, il perd un quart de sa vie (%d sur %d)" % [perdu, ennemi.pv_max])
	_trace("heurte la pierre en glissant")


# [d'où pousser, vers où], ou rien : 6 m de glace presque plate devant une pierre.
func _pierre_sur_la_glace() -> Array:
	var terrain: Node = _gnipa.terrain
	for i in range(1, 7):
		var ici := _gnipa.to_local(_gnipa.get_node("Arene/Pierre%d" % i).global_position)
		var vers := Vector2(ici.x, ici.z)
		for tour in 16:
			var sens := Vector2.from_angle(TAU * tour / 16.0)
			var bon := true
			for metre in range(2, 8):
				var la := vers + sens * metre
				bon = bon and _gnipa.glace(la.x, la.y) > 0.5 and absf(terrain.hauteur(la.x, la.y) - terrain.hauteur(vers.x, vers.y)) < 1.0
			if bon:
				return [vers + sens * 6.5, vers]
	return []


# Il reste planté, sans attaquer, et tient bon.
func _calmer(ennemi: CharacterBody3D) -> void:
	ennemi.vitesse = 0.001
	ennemi.portee_attaque = 0.0
	ennemi.distance_detection = 0.0
	ennemi.pv_max = 100000
	ennemi.personnage.definir_pv_max(100000)
	ennemi.personnage.definir_pv(100000)


func _placer(corps: CharacterBody3D, ou: Vector2) -> void:
	corps.global_position = _gnipa.to_global(Vector3(ou.x, _gnipa.terrain.hauteur(ou.x, ou.y) + 0.1, ou.y))
	corps.velocity = Vector3.ZERO
	corps.reset_physics_interpolation()


# --- Les crevasses ----------------------------------------------------------------

func _crevasses() -> void:
	print("-- Les crevasses")
	var trou := Vector2.INF
	var fin := Vector2.ZERO  # son bord sud, là où la glace y mène
	for x in range(-20, 21):
		for z in range(-24, 12):
			if trou == Vector2.INF and _gnipa.terrain.hauteur(x, z) < -10.0:
				fin = Vector2(x, z)
				while _gnipa.terrain.hauteur(fin.x, fin.y) < 4.0:
					fin.y += 0.5
				if _gnipa.glace(x, fin.y + 1.0) > 0.5 and _gnipa.glace(x, fin.y + 4.0) > 0.5:
					trou = Vector2(x, z)
	_verifier(trou != Vector2.INF, "une crevasse coupe le fjord")
	for autre: CharacterBody3D in _gnipa.ennemis:
		_calmer(autre)  # sinon l'un d'eux frappe le héros pendant la mesure
	# Poussé pour de vrai, depuis la glace du bord sud ; le héros est assez près pour
	# qu'il soit éveillé.
	var ennemi: CharacterBody3D = _gnipa.ennemis[1]
	var morts := []
	ennemi.mort.connect(func() -> void: morts.append(true))
	_placer(_heros, fin + Vector2(3, 12))
	_placer(ennemi, fin + Vector2(0, 4))  # à 4 m du bord : 3 m de poussée n'y mènent qu'en glissant
	await _pas(30)
	Controles.de(ennemi)._repetitions.clear()
	Controles.de(ennemi).repousser(Vector3.FORWARD, 3.0)
	await _pas(240)
	_verifier(morts.size() == 1, "un ennemi poussé dedans meurt, une fois (%d ; il est en %s)" % [morts.size(),
		_gnipa.to_local(ennemi.global_position) if is_instance_valid(ennemi) else "corps retiré"])
	_verifier(_gnipa.to_local(ennemi.global_position).y > 5.0 if is_instance_valid(ennemi) else true, "son corps est remonté au bord")
	# Le héros.
	var personnage: Personnage = root.get_node("Joueur").personnage
	personnage.definir_pv(personnage.obtenir_pv_max())
	_placer(_heros, Vector2(20, 30))
	await _pas(60)
	var bord := _heros.global_position
	_heros.global_position = _gnipa.to_global(Vector3(trou.x, 7.0, trou.y))
	_heros.reset_physics_interpolation()
	await _pas(150)
	_verifier(_heros.global_position.distance_to(bord) < 2.0, "le héros qui y tombe est remis au bord")
	var attendu := personnage.obtenir_pv_max() - roundi(personnage.obtenir_pv_max() * 0.2)
	_verifier(absi(personnage.obtenir_pv() - attendu) <= personnage.obtenir_pv_max() * 0.03, "il perd un cinquième de sa vie (%d sur %d)" % [personnage.obtenir_pv(), personnage.obtenir_pv_max()])
	personnage.definir_pv(2)
	_heros.global_position = _gnipa.to_global(Vector3(trou.x, 7.0, trou.y))
	_heros.reset_physics_interpolation()
	await _pas(120)
	_verifier(personnage.est_vivant(), "presque mort, il n'en meurt pas")
	personnage.definir_pv(personnage.obtenir_pv_max())
	_trace("[gnipa] le héros tombe dans une crevasse")
	_verifier(_lignes.any(func(ligne: String) -> bool: return "tombe dans une crevasse" in ligne and not "le héros" in ligne),
		"au journal : l'ennemi tombe dans une crevasse")


# --- Le mort du navire -------------------------------------------------------------

func _mort_assis() -> void:
	print("-- Le mort du navire")
	var mort: Node3D = _gnipa.mort_assis
	_verifier(not mort.clic_droit(), "de loin, il se tait")
	_heros.global_position = mort.global_position + Vector3(1.6, 0.6, 0)
	_heros.reset_physics_interpolation()
	await _pas(20)
	var dites := []
	mort.a_parle.connect(func(numero: int) -> void: dites.append(numero))
	for i in 7:
		mort.clic_droit()
	_verifier(dites == [0, 1, 2, 3, 4, 3, 4], "une phrase par clic, puis il reprend (%s)" % [dites])
	var coffre := _gnipa.get_node("Navire/CoffreGnipa") as Node3D
	_verifier(coffre.is_in_group("coffres") and coffre.global_position.distance_to(mort.global_position) < 8.0, "un coffre est à bord")
	_verifier(GainsFixes.connue(coffre.source()) and not coffre.butin.is_empty(), "son contenu est écrit d'avance : %s (%s)" % [coffre.source(), coffre.butin])
	_trace("[gnipa] le mort du navire parle : phrase 1 sur 5")


# --- Les chemins --------------------------------------------------------------------

func _chemins() -> void:
	print("-- Les chemins des ennemis")
	var carte: Node = _gnipa.navigation
	_verifier(await _attendre(func() -> bool: return carte.est_prete(), 60.0), "la carte des chemins est calculée (%d ms)" % carte.duree_calcul_ms)
	var de := _au_sol(Vector2(0, 30))
	for but: Array in [["la cour", Vector2(0, -50)], ["le belvédère", Vector2(0, 114)]]:
		_verifier(carte.mene_a(de, _au_sol(but[1])), "un ennemi du fjord sait rejoindre %s" % but[0])
	var route: PackedVector3Array = carte.chemin(de, _au_sol(Vector2(0, -50)))
	var plus_bas := INF
	for point in route:
		plus_bas = minf(plus_bas, point.y)
	_verifier(plus_bas > 4.0, "sans passer par le fond d'une crevasse (point le plus bas : %.1f m)" % plus_bas)


# --- À pied -------------------------------------------------------------------------

# Le vrai héros, la touche d'avancer enfoncée, comme un joueur : par le milieu des
# passages, de l'arrivée à la gueule de la caverne. Rien ne doit l'arrêter.
const PROMENADE := [Vector2(0, 60), Vector2(0, 30), Vector2(22, 8), Vector2(22, -8), Vector2(0, -9), Vector2(-19, -10),
	Vector2(-19, -22), Vector2(0, -34), Vector2(6, -56), Vector2(6, -84), Vector2(0, -92), Vector2(0, -101)]


func _traversee() -> void:
	print("-- La traversée à pied")
	for autre: CharacterBody3D in _gnipa.ennemis:
		if is_instance_valid(autre) and autre.est_vivant():
			_calmer(autre)
	var de := _gnipa.get_node("Arrivee") as Node3D
	_placer(_heros, Vector2(de.position.x, de.position.z))
	await _pas(30)
	var route := PROMENADE.map(_au_sol)
	var chutes := _lignes.filter(func(l: String) -> bool: return "le héros tombe" in l).size()
	var etape := 0
	var images := 0
	var metres := 0.0
	var avant := _heros.global_position
	Input.action_press("avancer")
	while etape < route.size() and images < 60 * 90:
		var reste := Vector2(route[etape].x - _heros.global_position.x, route[etape].z - _heros.global_position.z)
		if reste.length() < 1.2:
			etape += 1
			continue
		_heros.cap = atan2(reste.x, reste.y)
		_heros.camera_rig.rotation.y = _heros.cap + PI
		await physics_frame
		images += 1
		metres += _heros.global_position.distance_to(avant)
		avant = _heros.global_position
	Input.action_release("avancer")
	await _pas(5)
	_verifier(etape == route.size(), "le héros va à pied de l'arrivée au seuil de la caverne (%.0f m en %.0f s, étape %d sur %d, il est en %s)" % [
		metres, images / 60.0, etape, route.size(), _gnipa.to_local(_heros.global_position).round()])
	_verifier(_lignes.filter(func(l: String) -> bool: return "le héros tombe" in l).size() == chutes, "sans tomber une seule fois")
	_verifier(_heros.is_on_floor(), "il finit debout sur le sol")


func _au_sol(ou: Vector2) -> Vector3:
	return _gnipa.to_global(Vector3(ou.x, _gnipa.terrain.hauteur(ou.x, ou.y), ou.y))


# --- La cour, prête pour son boss -----------------------------------------------------

var _parti := []

func _cour() -> void:
	print("-- La cour")
	_verifier(_gnipa.combat == null, "sans boss, personne n'y attend")
	var faux := GDScript.new()
	faux.source_code = "extends Node\nvar recu := []\nvar parti: Array\nfunc installer(m, a, b, p):\n\trecu = [m, a, b, p]\nfunc sortir(h):\n\tparti.append(h)\n"
	faux.reload()
	faux.take_over_path("res://faux_combat.gd")
	_gnipa._donnees["boss"] = faux.resource_path
	_gnipa._accueillir_le_boss()
	_gnipa._donnees["boss"] = ""  # lues une seule fois : le voyage suivant les retrouve
	var recu: Array = _gnipa.combat.recu
	_gnipa.combat.parti = _parti
	_verifier(recu.size() == 4 and recu[0] == _gnipa and recu[1].name == "Anneau" and recu[2].name == "Boss" and recu[3].size() == 6,
		"le combat nommé dans monde.json reçoit le monde, l'anneau, sa place et les six pierres")
	_gnipa.retenir()
	await _pas(3)
	_verifier(_passage.portail.verrouille, "combat commencé : le portail de retour est éteint")
	_gnipa.liberer()
	await _pas(3)
	_verifier(not _passage.portail.verrouille, "combat gagné : il se rallume")
	var pierre: Node3D = recu[3][1]
	var ici: Vector3 = _gnipa.to_local(pierre.global_position)
	var de: Vector3 = _gnipa.to_global(Vector3(ici.x + 3.0, 19.2, ici.z))
	var rayon := PhysicsRayQueryParameters3D.create(de, de + Vector3.LEFT * 6.0)
	_verifier(not _heros.get_world_3d().direct_space_state.intersect_ray(rayon).is_empty(), "debout, une pierre barre le chemin")
	pierre.rotate_z(0.15)  # penchée pendant qu'on tire dessus
	pierre.tomber(Vector3(0, 0, 4))
	await _pas(90)
	var axe := pierre.global_basis.y.normalized()
	_verifier(axe.dot(Vector3.BACK) > 0.95 and absf(axe.y) < 0.15, "arrachée, elle se couche du côté demandé")
	_verifier(_heros.get_world_3d().direct_space_state.intersect_ray(rayon).is_empty(), "et ne barre plus rien")


# --- Revenir ------------------------------------------------------------------------

func _retour() -> void:
	print("-- Revenir")
	var prevenus := 0 if _gnipa.combat == null else 1
	# Tombé sous le monde.
	_heros.global_position = _gnipa.to_global(Vector3(0, -25, 0))
	_heros.reset_physics_interpolation()
	await _pas(5)
	_verifier(_heros.global_position.distance_to(_gnipa.get_node("Arrivee").global_position) < 2.0, "tombé sous le monde, il est remis à l'arrivée")
	# À pied, par le portail.
	var sortie: Vector3 = _passage._sortie.origin
	var revenus := []
	_passage.revenu.connect(func(_h: Node3D, nom: String) -> void: revenus.append(nom))
	_heros.global_position = _gnipa.get_node("Retour").global_position + Vector3.UP * 0.2
	_heros.reset_physics_interpolation()
	_verifier(await _attendre(func() -> bool: return not _passage.ailleurs() and not _passage._en_route, 10.0), "traverser le portail ramène")
	_verifier(revenus == ["gnipa"], "le signal « revenu » est donné une fois")
	_verifier(_parti.size() == prevenus, "le combat de la cour est prévenu du départ")
	_verifier(_heros.global_position.distance_to(sortie) < 1.5, "au point de départ")
	_verifier(_scene.get_node("Chateau").visible and _scene.get_node("Terrain").process_mode == Node.PROCESS_MODE_INHERIT, "la carte de départ est revenue, et repart")
	_verifier(_camera().environment == null, "avec son ciel")
	_trace("[monde] revenu de « gnipa »")
	await _pas(5)
	_verifier(get_nodes_in_group(SolGlissant.GROUPE).is_empty() and SolGlissant.facteur(_heros) == 1.0, "la glace est restée là-bas")
	# Emporté ailleurs (mort, retour au départ) pendant un second voyage.
	Commandes.executer("/monde gnipa")
	await _attendre(func() -> bool: return _passage.ailleurs() and not _passage._en_route, 20.0)
	OutilsPoser.poser(_heros, Transform3D(Basis.IDENTITY, sortie))
	await _pas(5)
	_verifier(not _passage.ailleurs() and _scene.get_node("Chateau").visible, "ramené au départ par autre chose, la carte revient seule")


const OutilsPoser := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
