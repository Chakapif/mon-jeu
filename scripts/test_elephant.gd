extends SceneTree
## =============================================================================
## test_elephant.gd — L'éléphant de guerre : poste, annonce, charge, étourdissement
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_elephant.gd
## La charge s'essaie sur une dalle dans le ciel de la carte d'essai : rien d'autre
## ne gêne. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const Apparition := preload("res://scripts/apparition.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const ID := "elephant_guerre"
const Controles := preload("res://scripts/controles_ennemi.gd")
const COUP_PUISSANT := {"recul": 5.0, "etourdit_s": 2.0, "interrompt": true}
const DALLE := Vector3(0, 300, 0)
const DEMI_DALLE := 60.0

## La carte des chemins ne connaît pas la dalle : tout droit.
class SansChemin extends Node:
	func chemin(_de: Vector3, _a: Vector3) -> PackedVector3Array:
		return PackedVector3Array()
	func est_prete() -> bool:
		return false

var _avec_ses_archers := false  # leurs flèches blessent au hasard : test_archers_elephant.gd les garde
var _joueur: CharacterBody3D
var _personnage: Personnage
var _elephant: CharacterBody3D
var _sans_chemin := SansChemin.new()
var _debug: Node
var _journal: Node
var _fins: Array = []  # [résultat, contre] des charges finies
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	await _tout_tester()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tout_tester() -> void:
	root.get_node("Sauvegarde").actif = false
	_personnage = root.get_node("Joueur").personnage
	_ouvrir_le_journal()
	print("-- Carte de jeu : rien ne change --")
	await _ouvrir("jeu")
	_verifier(get_nodes_in_group("elephants_guerre").is_empty() and _les_elephants().is_empty(),
		"système éteint : aucun éléphant")

	print("-- Carte d'essai --")
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	# Son allure d'avant, celle des autres cartes ; la nouvelle : test_elephant_sauvage.gd.
	Catalogue.forcer_systeme("elephant_sauvage", false)
	await _ouvrir("essai")
	_tester_le_poste()
	_tester_apparition()
	_poser_la_dalle()
	await _tester_touche()
	await _tester_esquive()
	await _tester_bouclier()
	await _tester_mur()
	await _tester_colle_au_mur()
	await _tester_bord()
	await _tester_ennemis_bouscules()
	await _tester_bouscule_disparu()
	await _tester_lenteur()
	await _tester_coups()
	await _tester_dans_le_corps()
	await _tester_mort_du_heros()
	await _tester_mort()
	_tester_le_journal()
	_fermer_le_journal()


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _images(60)
	_joueur = current_scene.get_node("Player")
	_joueur.collision_mask &= ~Calques.DOME
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)


func _les_elephants() -> Array:
	return get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return e.get("id_pnj") == ID)


func _tester_le_poste() -> void:
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	var tous := _les_elephants()
	_verifier(tous.size() == 1, "un seul éléphant sur la carte : %d" % tous.size())
	var lui: CharacterBody3D = tous[0]
	var depart: Vector3 = current_scene.get_node("SpawnPoint").global_position
	var loin := lui.global_position.distance_to(depart)
	_verifier(loin > 100.0 and lui.is_on_floor() and lui.etat == lui.Etat.REPOS,
		"au sol, au repos, à %.0f m du départ, en %s" % [loin, lui.global_position.snappedf(0.1)])
	var voisin := INF
	for ennemi: Node3D in get_nodes_in_group("ennemis"):
		if ennemi != lui and ennemi not in lui.equipage:  # ses archers, sur son dos
			voisin = minf(voisin, lui.global_position.distance_to(ennemi.global_position))
	_verifier(voisin > lui.distance_detection, "aucun autre ennemi à moins de %.0f m : le premier à %.0f m" % [
		lui.distance_detection, voisin])
	for clip: String in ["attente", "marche", "annonce", "charge", "sonne", "mort"]:
		if not lui.lecteur.has_animation("ennemi/" + clip):
			_verifier(false, "le modèle a le geste « %s »" % clip)
	var boite := AABB()
	for maille: MeshInstance3D in lui.modele_racine.find_children("*", "MeshInstance3D", true, false):
		boite = boite.merge(lui.modele_racine.global_transform.affine_inverse() * maille.global_transform * maille.get_aabb())
	_verifier(boite.size.y > 6.0 and boite.size.y < 9.5, "modèle à l'échelle : %s m" % boite.size.snappedf(0.1))
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED


func _tester_apparition() -> void:
	var squelette := Apparition.creer("squelette_guerrier")
	var elephant := Apparition.creer(ID)
	_verifier(squelette.scene_file_path == "res://scenes/ennemi.tscn"
		and elephant.scene_file_path == "res://scenes/elephant_guerre.tscn",
		"apparition.gd : chacun sa scène, celle de tous sans clé « scene »")
	squelette.free()
	elephant.free()


func _poser_la_dalle() -> void:
	_boite(DALLE + Vector3.DOWN * 0.5, Vector3(DEMI_DALLE * 2.0, 1.0, DEMI_DALLE * 2.0))


func _boite(centre: Vector3, taille: Vector3) -> StaticBody3D:
	var corps := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = taille
	corps.add_child(forme)
	current_scene.add_child(corps)
	corps.global_position = centre
	return corps


# Un éléphant neuf au milieu de la dalle, tourné vers +Z, prêt à charger.
func _neuf(place_heros: Vector3) -> void:
	if is_instance_valid(_elephant):
		_elephant.free()
	_personnage.restaurer_tout()
	_fins.clear()
	_joueur.global_position = DALLE + place_heros + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	_elephant = Apparition.creer(ID)
	_elephant.position = DALLE + Vector3.UP * 0.1
	_elephant.set_meta("poste_bulle", true)  # il ne revient pas
	current_scene.add_child(_elephant)
	if not _avec_ses_archers:
		for archer: Node in _elephant.equipage:
			archer.free()
		_elephant.equipage.clear()
	_elephant._navigation = _sans_chemin
	_elephant._recharge = 0.5  # le temps de placer le reste
	_elephant.charge_finie.connect(func(resultat: String, contre: Node) -> void: _fins.append([resultat, contre]))
	await _images(5)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


# Attend que la condition soit vraie ; renvoie les secondes passées, ou -1.
func _attendre(condition: Callable, secondes: float) -> float:
	for i in int(secondes * 60.0):
		if condition.call():
			return i / 60.0
		await physics_frame
	return -1.0


func _phase(voulue: int) -> Callable:
	return func() -> bool: return _elephant.charge == voulue


func _tester_touche() -> void:
	print("-- Un héros immobile --")
	await _neuf(Vector3(0, 0, 16))
	var pv := _personnage.obtenir_pv()
	var avant := await _attendre(_phase(_elephant.Charge.ANNONCE), 5.0)
	_verifier(avant >= 0.0 and avant < 1.5, "il annonce sa charge après %.1f s" % avant)
	var zone: MeshInstance3D = _elephant._zone
	var boite := zone.mesh.get_aabb()
	var fiche: Dictionary = _elephant.reglages["charge"]
	_verifier(absf(boite.size.x - 2.0 * _elephant._demi_couloir()) < 0.1
		and absf(boite.end.z - (_elephant.global_position.z + 16.0 + float(fiche["depassement_m"]))) < 2.5,
		"couloir rouge de %.1f m sur %.1f" % [boite.size.x, boite.size.z])
	var attente := await _attendre(_phase(_elephant.Charge.COURSE), 4.0)
	_verifier(absf(attente - float(fiche["annonce_s"])) < 0.1, "couloir visible %.2f s avant le départ" % attente)
	_verifier(_personnage.obtenir_pv() == pv, "rien ne blesse pendant l'annonce")
	var depart := _joueur.global_position
	await _attendre(_phase(_elephant.Charge.SONNE), 5.0)
	var perdu := 1.0 - float(_personnage.obtenir_pv()) / _personnage.obtenir_pv_max()
	_verifier(perdu > 0.2 and perdu <= float(fiche["degats_part"]) + 0.02, "touché : %.0f %% de la vie" % (perdu * 100.0))
	_verifier(_fins == [["heros", null]], "fin de la charge : %s" % [_fins])
	_verifier(not is_instance_valid(zone) or zone.is_queued_for_deletion(), "le couloir disparaît")
	await _images(30)
	var vol := _joueur.global_position - depart
	vol.y = 0.0
	_verifier(vol.length() > 5.0 and absf(vol.x) > 3.0, "envoyé à %.1f m, dont %.1f sur le côté" % [vol.length(), absf(vol.x)])
	_verifier(_elephant.distance_bord(_joueur.global_position) > 0.0, "il n'est pas resté sous l'éléphant")
	var sonne := await _attendre(_phase(_elephant.Charge.AUCUNE), 5.0)
	_verifier(sonne >= 0.0 and sonne < 1.3, "il se reprend vite après avoir touché")


func _tester_esquive() -> void:
	print("-- Un pas de côté --")
	await _neuf(Vector3(0, 0, 16))
	var pv := _personnage.obtenir_pv()
	await _attendre(_phase(_elephant.Charge.ANNONCE), 5.0)
	_joueur.global_position += Vector3(_elephant._demi_couloir() + 0.5, 0, 0)
	await _attendre(_phase(_elephant.Charge.SONNE), 8.0)
	_verifier(_personnage.obtenir_pv() == pv and _fins == [["vide", null]], "hors du couloir, indemne : %s" % [_fins])
	_verifier(_elephant.global_position.z - DALLE.z > 14.0, "il va au-delà du héros : %.1f m" % (_elephant.global_position.z - DALLE.z))
	var ici := _elephant.global_position
	var cap: float = _elephant._cap
	await _images(2)
	var etoiles: Node3D = _elephant._etoiles
	var au_dessus := etoiles.global_position - ici if etoiles != null else Vector3.ZERO
	_verifier(au_dessus.y > 4.5 and au_dessus.y < 7.0 and au_dessus.dot(_elephant.avant()) > 0.5,
		"des étoiles au-dessus de sa tête, à %.1f m du sol" % au_dessus.y)
	var sonne := await _attendre(_phase(_elephant.Charge.AUCUNE), 8.0)
	_verifier(absf(sonne - 2.5) < 0.1, "manqué : sonné %.1f s" % sonne)
	_verifier(ici.distance_to(_elephant.global_position) < 0.1 and is_equal_approx(cap, _elephant._cap),
		"sonné, il ne bouge ni ne tourne")
	await _images(2)
	_verifier(_elephant._etoiles == null and not is_instance_valid(etoiles), "elles partent quand il se reprend")


func _tester_bouclier() -> void:
	print("-- Bouclier levé --")
	await _neuf(Vector3(0, 0, 16))
	var combat := _joueur.get_node("CombatJoueur")
	var pv := _personnage.obtenir_pv()
	await _attendre(_phase(_elephant.Charge.COURSE), 6.0)
	_verifier(combat.lancer("blocage") and combat.bouclier_leve(), "le héros lève son bouclier")
	await _attendre(_phase(_elephant.Charge.SONNE), 5.0)
	_verifier(_personnage.obtenir_pv() == pv, "la charge se pare")


func _tester_mur() -> void:
	print("-- Un mur derrière le héros --")
	var mur := _boite(DALLE + Vector3(0, 3, 20), Vector3(20, 6, 2))
	await _neuf(Vector3(0, 0, 14))
	await _attendre(_phase(_elephant.Charge.ANNONCE), 5.0)
	_joueur.global_position += Vector3(8, 0, 0)
	await _attendre(_phase(_elephant.Charge.SONNE), 8.0)
	_verifier(_fins == [["mur", mur]], "arrêté par le mur : %s" % [_fins])
	var reste: float = mur.global_position.z - 1.0 - _elephant.global_position.z - _elephant._museau()
	_verifier(absf(reste) < 0.1, "ses défenses s'arrêtent à la pierre : %.2f m" % reste)
	var sonne := await _attendre(_phase(_elephant.Charge.AUCUNE), 8.0)
	_verifier(absf(sonne - 4.0) < 0.1, "contre un mur : sonné %.1f s" % sonne)
	mur.free()


func _tester_colle_au_mur() -> void:
	print("-- Le héros collé au mur --")
	var mur := _boite(DALLE + Vector3(0, 3, 20), Vector3(20, 6, 2))
	for x: float in [0.0, 1.2]:
		await _neuf(Vector3(0, 0, 18.5))
		await _attendre(_phase(_elephant.Charge.ANNONCE), 5.0)
		_joueur.global_position = DALLE + Vector3(x, 0.05, 18.5)
		var pv := _personnage.obtenir_pv()
		await _attendre(_phase(_elephant.Charge.SONNE), 8.0)
		_verifier(_fins == [["mur", mur]] and _personnage.obtenir_pv() < pv,
			"à %.1f m de l'axe, touché quand même : %d de vie en moins" % [x, pv - _personnage.obtenir_pv()])
		await _images(30)
	mur.free()


func _tester_bord() -> void:
	print("-- Le vide derrière le héros --")
	await _neuf(Vector3(0, 0, 16))
	_elephant.global_position.z = DALLE.z + DEMI_DALLE - 14.0
	_joueur.global_position.z = DALLE.z + DEMI_DALLE - 3.0
	await _attendre(_phase(_elephant.Charge.ANNONCE), 5.0)
	_joueur.global_position += Vector3(8, 0, 0)
	await _attendre(_phase(_elephant.Charge.SONNE), 8.0)
	var reste: float = DALLE.z + DEMI_DALLE - _elephant.global_position.z - _elephant._museau()
	_verifier(_fins == [["vide", null]] and reste > 0.0, "la course s'arrête %.1f m avant le bord" % reste)


func _tester_ennemis_bouscules() -> void:
	print("-- Des squelettes sur son chemin --")
	await _neuf(Vector3(0, 0, 18))
	var gardes: Array[CharacterBody3D] = []
	for x: float in [-0.8, 0.8]:
		var squelette := Apparition.creer("squelette_guerrier")
		squelette.position = DALLE + Vector3(x, 0.05, 10)
		squelette.set_meta("poste_bulle", true)
		current_scene.add_child(squelette)
		squelette.distance_detection = 0.0
		squelette._navigation = _sans_chemin  # dans le ciel, rien n'est « praticable »
		gardes.append(squelette)
	await _attendre(_phase(_elephant.Charge.ANNONCE), 5.0)
	_joueur.global_position += Vector3(12, 0, 0)
	# Le plus loin où ils sont allés : remis du choc, ils repartent vers le héros.
	var ecarts := [0.0, 0.0]
	await _attendre(func() -> bool:
		for i in gardes.size():
			ecarts[i] = maxf(ecarts[i], absf(gardes[i].global_position.x - DALLE.x))
		return _elephant.charge == _elephant.Charge.SONNE, 8.0)
	var plus_pres: float = ecarts.min()
	for squelette in gardes:
		_verifier(squelette.personnage.obtenir_pv() == squelette.pv_max, "un allié bousculé n'est pas blessé")
	_verifier(plus_pres > 2.5 and _fins[0][0] == "vide", "écartés de son chemin, à %.1f m au moins, sans l'arrêter" % plus_pres)
	for squelette in gardes:
		squelette.free()


# Un squelette bousculé peut disparaître avant la fin de la course.
func _tester_bouscule_disparu() -> void:
	print("-- Un squelette bousculé, disparu avant que le héros soit touché --")
	await _neuf(Vector3(0, 0, 18))
	var squelette := Apparition.creer("squelette_guerrier")
	squelette.position = DALLE + Vector3(0.8, 0.05, 10)
	squelette.set_meta("poste_bulle", true)
	current_scene.add_child(squelette)
	squelette.distance_detection = 0.0
	squelette._navigation = _sans_chemin
	var bouscule := await _attendre(func() -> bool: return squelette in _elephant._touches, 8.0)
	var pv := _personnage.obtenir_pv()
	squelette.free()
	# Une esquive partie juste avant le choc, sans quitter le couloir.
	var evite := CoupEvite.de(_joueur)
	var evites: Array = []
	var noter := func(_par: Node, attaque: String, _sort: String) -> void: evites.append(attaque)
	evite.evite.connect(noter)
	var au_contact := await _attendre(func() -> bool:
		return _joueur.global_position.z - _elephant.global_position.z < _elephant._museau() + 0.5, 5.0)
	_verifier(bouscule >= 0.0 and au_contact >= 0.0 and _personnage.obtenir_pv() == pv,
		"le squelette a disparu avant que le héros soit touché")
	evite._sur_capacite({"effet": "dash", "id": "dash"})
	await _attendre(_phase(_elephant.Charge.SONNE), 5.0)
	evite.evite.disconnect(noter)
	_verifier(_personnage.obtenir_pv() < pv and _fins == [["heros", null]], "il sait qu'il a touché le héros : %s" % [_fins])
	_verifier(evites.is_empty(), "un coup reçu n'est pas un coup évité : %s" % [evites])


func _tester_lenteur() -> void:
	print("-- Lent à tourner --")
	await _neuf(Vector3(0.5, 0, -10))
	var temps := await _attendre(_phase(_elephant.Charge.ANNONCE), 8.0)
	_verifier(temps > 2.0 and temps < 4.5, "héros dans son dos : %.1f s avant d'annoncer" % temps)

	# Le héros tourne autour plus vite que lui : il finit par charger droit devant.
	await _neuf(Vector3(5, 0, 0))
	_elephant._recharge = 0.0
	var angle := PI / 2.0
	var annonce := -1.0
	for i in 60 * 6:
		angle += deg_to_rad(100.0) / 60.0
		_joueur.global_position = _elephant.global_position + Vector3(sin(angle), 0.0, cos(angle)) * 5.0
		await physics_frame
		if _elephant.charge == _elephant.Charge.ANNONCE:
			annonce = i / 60.0
			break
	_verifier(annonce > 2.0 and annonce < 4.0, "on lui tourne autour : il prend du champ après %.1f s" % annonce)


func _tester_coups() -> void:
	print("-- Frappé --")
	await _neuf(Vector3(0, 0, 16))
	await _attendre(_phase(_elephant.Charge.ANNONCE), 5.0)
	_elephant.subir_degats(10)
	await _images(2)
	_verifier(_elephant.charge == _elephant.Charge.ANNONCE and _elephant.personnage.obtenir_pv() == _elephant.pv_max - 10,
		"un coup le blesse sans arrêter son annonce")
	_verifier(not _elephant.repoussable(), "rien ne le repousse")
	var ici := _elephant.global_position
	Controles.appliquer(_elephant, COUP_PUISSANT, Vector3.BACK)
	await _images(30)
	_verifier(_elephant.charge == _elephant.Charge.ANNONCE and ici.distance_to(_elephant.global_position) < 0.1,
		"un coup qui repousse, étourdit et interrompt : l'annonce continue, il ne recule pas")
	await _attendre(_phase(_elephant.Charge.COURSE), 4.0)
	Controles.appliquer(_elephant, COUP_PUISSANT, Vector3.BACK)
	_elephant.subir_degats(10)
	await _images(2)
	_verifier(_elephant.charge == _elephant.Charge.COURSE, "même coup en pleine course : il ne s'arrête pas")
	var fiche := Catalogue.obtenir_pnj(ID)
	var attendu := roundi(RegleDegats.vie(fiche["tient_s"], _personnage.obtenir_niveau(),
		RegleDegats.rarete_de_reference(ID, fiche["famille"])))
	_verifier(_elephant.pv_max == attendu, "sa vie suit le niveau du héros : %d" % _elephant.pv_max)
	_elephant.renforcer(2.0, 1.5)
	_verifier(_elephant.pv_max == attendu * 2 and is_equal_approx(_elephant.force, 1.5), "une vague le renforce comme les autres")


func _tester_dans_le_corps() -> void:
	print("-- Le héros dans son corps --")
	await _neuf(Vector3(0, 0, 40))
	for place: Vector3 in [Vector3(0.1, 0, 0), Vector3(-0.6, 0, 1.5), Vector3(0, 0, -2.0)]:
		_joueur.global_position = _elephant.global_position + place
		await _images(20)
		_verifier(_elephant.distance_bord(_joueur.global_position) > 0.3,
			"posé en %s, il en sort : à %.1f m du bord" % [place, _elephant.distance_bord(_joueur.global_position)])


func _tester_mort_du_heros() -> void:
	print("-- La charge tue le héros --")
	await _neuf(Vector3(0, 0, 16))
	_personnage.definir_pv(1)
	await _attendre(_phase(_elephant.Charge.COURSE), 8.0)
	var mort := await _attendre(func() -> bool: return _elephant.charge == _elephant.Charge.AUCUNE, 6.0)
	_verifier(mort >= 0.0 and not is_instance_valid(_elephant._zone), "il oublie le héros mort, sans couloir qui traîne")
	await _images(240)  # il revient au départ
	_personnage.restaurer_tout()


func _tester_mort() -> void:
	print("-- Sa mort --")
	await _neuf(Vector3(0, 0, 16))
	await _attendre(_phase(_elephant.Charge.ANNONCE), 5.0)
	var mort := [0]
	_elephant.mort.connect(func() -> void: mort[0] += 1)
	_elephant.subir_degats(_elephant.pv_max)
	await _images(3)
	_verifier(mort[0] == 1 and _elephant.collision.disabled and _elephant.charge == _elephant.Charge.AUCUNE
		and not is_instance_valid(_elephant._zone), "mort pendant l'annonce : plus de couloir, plus de choc")
	var pv := _personnage.obtenir_pv()
	await _images(180)
	_verifier(_personnage.obtenir_pv() >= pv, "mort, il ne blesse plus")
	_elephant.free()


func _ouvrir_le_journal() -> void:
	_debug = root.get_node("Debug")
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	_debug._modules["log"] = _journal


func _tester_le_journal() -> void:
	var lignes := Array(FileAccess.get_file_as_string(_journal._chemin_fichier).split("\n", false)) \
		.filter(func(l: String) -> bool: return ": charge, " in l)
	var forme := RegEx.create_from_string(
		"\\[INFO\\] \\[combat\\] elephant_guerre#\\d+ en \\(.+\\) : charge, (héros touché|héros manqué|arrêtée par .+), sonné \\d\\.\\d s$")
	_verifier(lignes.size() >= 5 and lignes.all(func(l: String) -> bool: return forme.search(l) != null),
		"le fichier de partie garde les charges : %d lignes, la première : %s" % [
			lignes.size(), "" if lignes.is_empty() else lignes[0]])


func _fermer_le_journal() -> void:
	var fichiers := [_journal._premier_fichier, _journal._chemin_fichier]
	_debug._modules.clear()
	_journal.free()
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)
