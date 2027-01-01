extends SceneTree
## =============================================================================
## test_route_du_navire.gd — Le navire fantôme : une route libre, jamais pendant une scène
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_route_du_navire.gd
## Sa coque et son mât brisé ne rencontrent ni arbre, ni rocher, ni ruine, d'un bout à l'autre. Le temps
## à bord est celui d'avant. Une scène de l'histoire (retenue.json) : il ne vient pas, et déjà en route il
## s'en va, sauf avec le héros à bord. À la quête 5, rien ne l'empêche. Au bout, qui est dans son ombre,
## à terre, contre ou sous sa coque, en sort à pied.

const Cartes := preload("res://scripts/cartes.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const TEMPS_D_AVANT := 117.5
const RUINES := Vector3(-152.0, 0.0, -6.0)
const PONT := Vector3(-2.4, 3.1, 0.6)
## Dans le repère du navire : milieu et taille. La coque avec son beaupré ; le mât qui pend côté côte.
const COQUE := [Vector3(0.0, 5.0, -0.1), Vector3(10.0, 9.0, 35.0)]
const MAT := [Vector3(8.5, 2.5, 3.0), Vector3(10.0, 3.5, 4.0)]

var _nb := 0
var _echecs := 0
var _heros: CharacterBody3D
var _navire: Node
var _horloge: Node
var _histoire: Node
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _secondes(s: float) -> void:
	for i in ceili(s * 60.0):
		await physics_frame


func _lancer() -> void:
	print("=== La route du navire ===")
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _lignes.append(t))
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and root.get_node_or_null("Histoire") != null:
			break
	await _secondes(2.0)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_heros = get_first_node_in_group("joueur")
	_navire = get_first_node_in_group("navire_fantome")
	_horloge = get_first_node_in_group("horloge_du_monde")
	_histoire = root.get_node("Histoire")
	root.get_node("Joueur").personnage.immortel = true
	_heros.get_node("CombatJoueur").intouchable = true
	Horloge.imposee = 1
	_la_route()
	await _pendant_une_scene()
	await _pres_de_la_coque()
	await _par_dessus_bord()
	Horloge.imposee = 0
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# --- La route -----------------------------------------------------------------

func _la_route() -> void:
	print("-- D'un bout à l'autre --")
	var couloir: Dictionary = _navire.reglages["couloir"]
	var touches := {}
	var z := float(couloir["de_z"])
	while z <= float(couloir["a_z"]):
		var ici := Vector3(couloir["x"], couloir["y_eau"], z)
		for boite: Array in [COQUE, MAT]:
			for quoi: String in _ce_qui_gene(ici + boite[0], boite[1]):
				touches[quoi] = [touches.get(quoi, [roundi(z)])[0], roundi(z)]  # du premier au dernier z
		z += 1.0
	_verifier(touches.is_empty(), "rien sur sa route : %s" % [touches])
	_verifier(absf(_navire.duree_du_trajet() - TEMPS_D_AVANT) <= 3.0, "le passage dure %.0f s, comme avant (%.0f s)" % [_navire.duree_du_trajet(), TEMPS_D_AVANT])
	var bout := Vector3(couloir["x"], 0.0, couloir["a_z"])
	_verifier(bout.distance_to(RUINES) > 70.0, "il s'arrête à %.0f m des ruines sous la neige" % bout.distance_to(RUINES))
	var greve: Vector3 = _navire.greve()
	_verifier(_ce_qui_gene(greve + Vector3.UP * 1.5, Vector3(3.0, 2.0, 3.0)).is_empty() and absf(greve.y) < 2.0, "la grève est libre, en %s" % greve.snappedf(0.1))


func _ce_qui_gene(milieu: Vector3, taille: Vector3) -> Array[String]:
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = BoxShape3D.new()
	demande.shape.size = taille
	demande.transform = Transform3D(Basis.IDENTITY, milieu)
	demande.exclude = [_heros.get_rid()]
	var noms: Array[String] = []
	for touche: Dictionary in _heros.get_world_3d().direct_space_state.intersect_shape(demande, 64):
		var corps: Node = touche["collider"]
		if corps is StaticBody3D and str(corps.name) not in ["Sol", "MursInvisibles"]:
			# Un corps a parfois des dizaines de formes (paysage.gd) : laquelle, et où.
			var forme: Node3D = corps.shape_owner_get_owner(corps.shape_find_owner(touche["shape"]))
			noms.append("%s/%s en %s" % [corps.get_parent().name, corps.name, forme.global_position.snappedf(0.1)])
	return noms


# --- Les scènes ---------------------------------------------------------------

func _a_l_etape(quete: int, etape: String) -> void:
	_histoire.deroulement.preparer(quete)
	for i in 20:
		var ici := str(_histoire.deroulement.etape_en_cours().get("id", ""))
		if ici == etape:
			break
		_histoire.deroulement.finir_etape(ici)
	await _secondes(1.2)
	_verifier(str(_histoire.deroulement.etape_en_cours().get("id", "")) == etape, "quête %d, étape « %s »" % [quete, etape])


# Ses signes abrégés : il est là.
func _le_faire_venir() -> void:
	_lignes.clear()
	var refus: String = _horloge.appeler("navire")
	_verifier(refus == "", "le navire s'annonce %s" % refus)
	_horloge.avancer(maxf(_horloge.dans("navire"), 0.0) + 0.1)
	await _secondes(0.3)


func _pendant_une_scene() -> void:
	print("-- Pendant une scène --")
	_poser(Vector3(-112.0, 0.0, 0.0))  # ni aux ruines ni sur la côte
	await _a_l_etape(8, "ruines")
	await _le_faire_venir()
	_verifier(_navire.pont != null, "hors d'une scène, il passe")
	await _a_l_etape(8, "ombres")
	_verifier(_navire.pont == null and _horloge.etat("navire") == Horloge.ATTENTE, "la scène commence : il s'en va")
	_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with("[navire] il passe son tour")), "au journal")
	_verifier(_horloge.appeler("navire") != "", "l'horloge ne l'appelle pas pendant la scène")
	# Passé max_s, le monde reprend ; lui, toujours pas.
	var retenue: Node = current_scene.find_children("RetenueDuMonde", "", true, false)[0]
	retenue._tenu_s = retenue.max_s + 1.0
	await _secondes(0.2)
	_verifier(not retenue.en_cours() and _horloge.appeler("navire") == "", "la scène a trop duré, le monde reprend")
	await _secondes(1.0)
	_horloge.avancer(61.0)
	await _secondes(1.0)
	_verifier(_navire.pont == null and _horloge.etat("navire") == Horloge.ATTENTE, "mais le navire ne vient pas")
	# Le héros à bord quand elle commence : il n'est pas lâché en l'air.
	await _a_l_etape(8, "ruines")
	await _le_faire_venir()
	_heros.velocity = Vector3.ZERO
	_heros.global_position = _navire.pont.to_global(PONT)
	_heros.reset_physics_interpolation()
	await _secondes(1.0)
	_verifier(_navire.a_bord, "le héros est à bord")
	await _a_l_etape(8, "ombres")
	_verifier(_navire.pont != null and _navire.a_bord, "la scène commence : le navire garde son passager")
	_horloge.finir("navire")
	await _secondes(1.0)


# --- À terre, près de lui -------------------------------------------------------

func _poser(ou: Vector3) -> void:
	var y: Variant = PlaceDeCombat.terrain(current_scene, Vector3(ou.x, 60.0, ou.z))
	_heros.velocity = Vector3.ZERO
	_heros.global_position = Vector3(ou.x, (0.0 if y == null else float(y)) + 0.2, ou.z)
	_heros.reset_physics_interpolation()


# Devant sa proue, contre son flanc, sous lui : il passe, puis il s'en va, et le héros marche.
func _pres_de_la_coque() -> void:
	print("-- À terre, près de sa coque --")
	await _a_l_etape(8, "ruines")
	for place: Array in [["devant la proue", Vector3(0.5, 0.0, 19.0)], ["contre le flanc, côté côte", Vector3(5.4, 0.0, -4.0)],
			["contre le flanc, côté large", Vector3(-5.4, 0.0, -4.0)], ["dans la coque", Vector3(0.0, 0.0, -2.0)]]:
		await _le_faire_venir()
		_poser(_navire.pont.to_global(place[1]))
		await _secondes(6.0)
		var ou: Vector3 = _navire.pont.to_local(_heros.global_position)
		_horloge.finir("navire")
		await _secondes(0.5)
		var de := _heros.global_position
		_heros.tourner(angle_difference(_heros.cap, PI / 2.0))  # vers l'est, les terres
		Input.action_press("avancer")
		await _secondes(1.5)
		Input.action_release("avancer")
		await _secondes(0.3)
		var fait := Vector2(_heros.global_position.x - de.x, _heros.global_position.z - de.z).length()
		_verifier(_heros.is_on_floor() and absf(_heros.global_position.y) < 2.0 and fait > 5.0,
			"%s : au passage en %s ; lui parti, debout en %s, %.0f m à pied" % [place[0], ou.snappedf(0.1), _heros.global_position.snappedf(0.1), fait])


# Le navire en marche, un saut par-dessus le flanc, d'un côté puis de l'autre : il tombe à terre et marche.
func _par_dessus_bord() -> void:
	print("-- Par-dessus bord --")
	for cote: float in [1.0, -1.0]:
		await _le_faire_venir()
		_heros.velocity = Vector3.ZERO
		_heros.global_position = _navire.pont.to_global(Vector3(2.6 * cote, 3.2, 1.0))
		_heros.reset_physics_interpolation()
		await _secondes(0.8)
		_verifier(_navire.a_bord and _heros.is_on_floor(), "debout contre le flanc, en %s" % _navire.pont.to_local(_heros.global_position).snappedf(0.1))
		_heros.tourner(angle_difference(_heros.cap, cote * PI / 2.0))
		Input.action_press("avancer")
		for essai in 3:
			Input.action_press("sauter")
			await _secondes(0.1)
			Input.action_release("sauter")
			await _secondes(1.4)
			if not _navire.a_bord:
				break
		await _secondes(1.0)
		Input.action_release("avancer")
		await _secondes(0.5)
		_verifier(not _navire.a_bord and _heros.is_on_floor() and absf(_heros.global_position.y) < 2.0,
			"sauté, debout à terre en %s, à %.0f m du navire" % [_heros.global_position.snappedf(0.1), absf(_navire.pont.to_local(_heros.global_position).x)])
		_horloge.finir("navire")
		await _secondes(0.5)
