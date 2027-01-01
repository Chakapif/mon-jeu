extends SceneTree
## =============================================================================
## test_hors_carte.gd — Sous la carte, on revient ; ailleurs, rien ne se passe
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_hors_carte.gd
##
## D'abord tout ce qui ne doit RIEN déclencher (vols, tremplins, canon, sous les
## îles), sur le vrai terrain, puis les vraies chutes : héros, ennemis, vague.

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const SCENE_ENNEMI := preload("res://scenes/ennemi.tscn")
## Au-delà des murs invisibles (245 m) et du terrain.
const DEHORS := Vector3(300.0, 5.0, 40.0)


## Le journal de partie, gardé en mémoire.
class FauxJournal extends Node:
	var lignes: Array[String] = []

	func info(categorie: String, message: String) -> void:
		lignes.append("[%s] %s" % [categorie, message])


var _echecs := 0
var _scene: Node
var _corps: CharacterBody3D
var _vol: Node3D
var _joueur: Node
var _perso: Personnage
var _journal := FauxJournal.new()
var _morts := 0
var _fini_avant := 0


func _initialize() -> void:
	_fini_avant = Time.get_ticks_msec() + 540000
	process_frame.connect(_surveiller)
	_lancer.call_deferred()


# Une erreur de script arrête le déroulé sans quitter : on ne l'attend pas.
func _surveiller() -> void:
	if Time.get_ticks_msec() > _fini_avant:
		_fini_avant += 1000000
		_verifier(false, "test figé")
		quit(1)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _lancer() -> void:
	print("=== Hors de la carte ===")
	_joueur = root.get_node("Joueur")
	_perso = _joueur.personnage
	_perso.pv_change.connect(func(pv: int, _maximum: int) -> void:
		if pv <= 0:
			_morts += 1)
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal
	await _ouvrir("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)

	print("-- Rien à signaler --")
	_seuil_sous_le_terrain()
	# Le sujet est le bord de la carte : du haut d'une île, la chute seule tuerait.
	var protege: bool = _perso.invulnerable
	_perso.invulnerable = true
	await _sous_les_iles()
	await _tremplins()
	await _canon()
	await _longue_vue()
	_perso.invulnerable = protege
	_verifier(_morts == 0 and not _perso.invulnerable, "aucune mort en route, et la suite se joue avec un héros mortel")
	_verifier(_chutes().is_empty(), "aucun de ces trajets n'est pris pour une sortie : %s" % [_chutes()])

	print("-- Le héros --")
	await _heros("à pied", func() -> void: pass)
	await _heros("en vol plané", func() -> void:
		_vol.decoller()
		_vol._planer())
	await _heros("avec /immortel", func() -> void: Commandes.executer("/immortel"))
	Commandes.executer("/immortel")
	await _mort_en_tombant()
	await _au_dernier_sol()

	print("-- Les ennemis --")
	await _ennemi_ramene()
	await _boss_ramene()
	await _vague()

	print("-- Système éteint --")
	Catalogue.forcer_systeme("hors_carte", false)
	await _toujours_sans_fin("système éteint")
	Commandes.executer("/immortel")
	await _tomber(DEHORS)
	_verifier(_au_depart(), "système éteint, /immortel actif : ramené quand même")
	Commandes.executer("/immortel")
	print("-- Carte de jeu --")
	_scene.free()
	await _ouvrir("jeu")
	_seuil_sous_le_terrain()
	await _heros("carte de jeu", func() -> void: pass)
	await _ennemi_ramene()

	root.get_node("Debug")._modules.clear()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	_scene = load(Cartes.CARTES[carte]["scene"]).instantiate()
	# Ni évènement ni squelettes : le test pose les siens.
	for nom: String in ["EvenementManche", "BulleEnnemis", "Ennemis"]:
		var noeud := _scene.find_child(nom, true, false)
		if noeud != null:
			noeud.free()
	root.add_child(_scene)
	current_scene = _scene
	_corps = _scene.get_node("Player")
	_vol = _corps.get_node("VolPlane")
	for dragon in get_nodes_in_group("dragon_attaques"):
		dragon.reglages["actives"] = false
	await _images(60)


func _depart() -> Vector3:
	return _scene.get_node("SpawnPoint").global_position


func _au_depart() -> bool:
	return _corps.global_position.distance_to(_depart()) < 2.0 and _corps.is_on_floor()


func _chutes() -> Array:
	return _journal.lignes.filter(func(l: String) -> bool: return l.begins_with("[chute] hors de la carte"))


func _poser(ou: Vector3) -> void:
	_vol.arreter()
	_corps.global_position = ou
	_corps.velocity = Vector3.ZERO
	_corps.reset_physics_interpolation()


func _sol(point: Vector3) -> Vector3:
	return Vector3(point.x, PlaceDeCombat.terrain(_scene, point), point.z)


# Tout ce qu'une mort peut coûter, sans la vie ni la mana (elles remontent).
func _biens() -> String:
	var tout: Dictionary = _joueur.vers_dictionnaire()
	for jauge in ["points_de_vie", "mana"]:
		tout["personnage"].erase(jauge)
	return JSON.stringify(tout)


# --- Ce qui ne doit rien déclencher ---------------------------------------------

func _seuil_sous_le_terrain() -> void:
	var seuil := Catalogue.reglage("hors_carte_y")
	var sol: CollisionShape3D = _scene.get_node("Terrain/Sol/Collision")
	var plus_bas: float = (sol.global_transform * sol.shape.get_debug_mesh().get_aabb()).position.y
	_verifier(seuil < plus_bas - 20.0, "repris bien en dessous du terrain (%.0f m, terrain le plus bas %.1f m)" % [seuil, plus_bas])


# Va jusqu'au sol, vol compris. Renvoie le plus bas atteint.
func _jusqu_au_sol() -> float:
	var bas := _corps.global_position.y
	for i in 4800:
		await physics_frame
		bas = minf(bas, _corps.global_position.y)
		if i > 10 and not _vol.actif() and _corps.is_on_floor():
			break
	return bas


func _trajet(nom: String) -> void:
	var avant := _chutes().size()
	var bas := await _jusqu_au_sol()
	_verifier(_corps.is_on_floor() and _chutes().size() == avant,
		"%s : se pose tout seul en %s, au plus bas %.1f m" % [nom, _corps.global_position.snappedf(0.1), bas])


func _sous_les_iles() -> void:
	var iles: Node3D = get_first_node_in_group("iles_volantes")
	for i in iles.positions.size():
		var centre: Vector3 = iles.centre(i)
		_poser(_sol(centre + Vector3.DOWN * 12.0) + Vector3.UP * 0.1)
		await _trajet("sous l'île %d, à pied" % i)
		_vol.decoller()
		await _trajet("sous l'île %d, envol" % i)
		_poser(centre + Vector3.RIGHT * (iles.positions[i].w + 3.0) + Vector3.UP)
		await _trajet("tombé du bord de l'île %d" % i)


# Chaque tremplin de la carte, dans quatre directions.
func _tremplins() -> void:
	var tremplins := get_nodes_in_group("tremplin")
	_verifier(tremplins.size() >= 2, "%d tremplins sur la carte" % tremplins.size())
	for tremplin in tremplins:
		tremplin.eteint = false
		for quart in 4:
			_corps.cap = quart * PI / 2.0
			_poser(tremplin.global_position + Vector3.UP * 0.1)
			await _images(5)
			var parti: bool = _vol.actif()
			await _trajet("tremplin %s, vers %d°%s" % [tremplin.get_parent().name, quart * 90, "" if parti else " (PAS PARTI)"])
			_verifier(parti, "tremplin %s : a lancé le vol" % tremplin.get_parent().name)
	# Le vol de combat, monté le plus haut possible. Vorndrak dort : contre lui, ce vol dure
	# tant que le combat dure, et le héros ne redescendrait pas tout seul.
	var dragon := _scene.find_child("DragonVolant", true, false)
	if dragon != null:
		dragon.process_mode = Node.PROCESS_MODE_DISABLED
	_poser(_depart())
	await _images(10)
	_vol.decoller({}, true)
	Input.action_press("sauter")
	await _images(60 * 14)
	Input.action_release("sauter")
	await _trajet("vol de combat, monté à fond")
	if dragon != null:
		dragon.process_mode = Node.PROCESS_MODE_INHERIT


# Le canon de la tour de guet (PR 288), s'il est sur la carte.
func _canon() -> void:
	var canon := _scene.find_child("Canon", true, false)
	if canon == null:
		print("(pas de canon sur cette carte : non essayé)")
		return
	for quart in 4:
		for angle: float in [float(canon.reglages["angle_min"]), 45.0, float(canon.reglages["angle_max"])]:
			_poser(canon.global_position + Vector3.UP * 1.65)
			_corps.global_position = canon._bouche.global_position
			canon.lacet = quart * PI / 2.0
			canon.angle = angle
			canon._orienter()
			await _images(1)
			_poser(canon._bouche.global_position)
			_vol.tirer(canon.direction() * float(canon.reglages["puissance"]))
			await _trajet("canon, vers %d°, %d° de haut" % [quart * 90, angle])


# Le MJ vole où il veut, même sous la carte ; longue-vue rangée, il en revient.
func _longue_vue() -> void:
	var vol := _corps.get_node_or_null("VolMJ")
	if vol == null:
		_verifier(false, "la longue-vue est sur la carte d'essai")
		return
	_poser(_depart())
	await _images(30)
	vol.tenir(true)
	vol.allumer()
	_corps.global_position = DEHORS + Vector3.DOWN * 70.0
	await _images(60)
	_verifier(vol.actif() and _corps.global_position.distance_to(DEHORS + Vector3.DOWN * 70.0) < 1.0,
		"longue-vue en main, sous la carte : il y reste (%s)" % _corps.global_position.snappedf(0.1))
	vol.tenir(false)
	await _images(60)
	_verifier(not vol.actif() and _au_depart(), "longue-vue rangée sous la carte : revenu d'où il s'était envolé")


# --- Le héros -------------------------------------------------------------------

func _tomber(ou: Vector3) -> void:
	_poser(ou)
	await _images(60 * 5)


func _heros(comment: String, avant: Callable) -> void:
	_poser(_depart() + Vector3(4.0, 0.0, 4.0))
	await _images(30)
	var dernier_sol := _corps.global_position
	_perso.modifier_pv(-10)
	_morts = 0
	var biens := _biens()
	var pv := _perso.obtenir_pv()
	var mana := _perso.obtenir_mana()
	var lignes := _chutes().size()
	_poser(DEHORS)
	avant.call()
	await _images(60 * 14 if _vol.actif() else 60 * 5)
	_verifier(_au_depart() and not _vol.actif(), "%s : ramené au départ, debout (en %s)" % [comment, _corps.global_position.snappedf(0.1)])
	_verifier(_morts == 0 and _perso.obtenir_pv() >= pv and _perso.obtenir_mana() >= mana and _biens() == biens
		and get_first_node_in_group("ecran_mort") == null, "%s : rien de perdu, vie et mana comprises" % comment)
	var neuves := _chutes().slice(lignes)
	var lieu: String = root.get_node("Debug").lieu(dernier_sol)
	_verifier(neuves.size() == 1 and "joueur" in neuves[0] and lieu in neuves[0],
		"%s : une seule ligne au journal, avec le dernier sol %s : %s" % [comment, lieu, neuves])


# Le choix de Jeanzantest : le dernier sol touché, le départ si on retombe aussitôt.
func _au_dernier_sol() -> void:
	Catalogue._reglages["hors_carte_dernier_sol"] = 1.0
	var ici := await _debout(Vector3(20.0, 0.0, 20.0))
	var la := await _debout(Vector3(-20.0, 0.0, 20.0))
	_verifier(ici.distance_to(la) > 10.0 and ici.distance_to(_depart()) > 10.0 and la.distance_to(_depart()) > 10.0,
		"deux endroits loin l'un de l'autre et du départ : %s et %s" % [ici, la])
	var biens := _biens()
	var pv := _perso.obtenir_pv()
	var lignes := _chutes().size()
	await _tomber(DEHORS)
	_verifier(_debout_en(la), "dernier sol : repris là où il était (%s)" % _corps.global_position.snappedf(0.1))
	_verifier(_biens() == biens and _perso.obtenir_pv() >= pv, "dernier sol : rien de perdu")
	_verifier(_chutes().size() == lignes + 1 and _chutes()[-1].ends_with("retour au dernier sol touché"),
		"dernier sol : le journal le dit : %s" % [_chutes().slice(lignes)])
	await _tomber(DEHORS)
	_verifier(_au_depart(), "retombé aussitôt au même endroit : retour au départ")
	await _debout(ici)
	await _tomber(DEHORS)
	_verifier(_debout_en(ici), "tombé d'ailleurs : au dernier sol")
	await _debout(la)
	await _tomber(DEHORS)
	_verifier(_debout_en(la), "retombé aussitôt, mais d'un autre endroit : au dernier sol")
	await _images(60 * 11)
	await _tomber(DEHORS)
	_verifier(_debout_en(la), "retombé au même endroit, bien plus tard : au dernier sol")
	Catalogue._reglages["hors_carte_dernier_sol"] = 0.0
	_poser(_depart())
	await _images(30)


func _debout(ou: Vector3) -> Vector3:
	_poser(_sol(ou) + Vector3.UP * 0.1)
	await _images(60)
	return _corps.global_position


func _debout_en(ou: Vector3) -> bool:
	return _corps.global_position.distance_to(ou) < 1.0 and _corps.is_on_floor()


# La scène de la mort s'occupe déjà de lui : elle va jusqu'au bout.
func _mort_en_tombant() -> void:
	var lignes := _chutes().size()
	_morts = 0
	_poser(DEHORS + Vector3.DOWN * 25.0)
	_perso.modifier_pv(-1000000)
	await _images(60 * 8)
	_verifier(_morts == 1 and _au_depart() and _perso.est_vivant() and _chutes().size() == lignes,
		"mort pendant la chute : une seule mort, la scène habituelle")


# --- Les ennemis ----------------------------------------------------------------

func _creer_ennemi() -> CharacterBody3D:
	var ennemi := SCENE_ENNEMI.instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	ennemi.position = _sol(Vector3(30.0, 20.0, 30.0)) + Vector3.UP * 0.1
	ennemi.set_meta("poste_bulle", true)  # pas de réapparition
	_scene.add_child(ennemi)
	return ennemi


# Réveillé : endormi loin du joueur, il ne tomberait pas (ennemi.gd).
func _jeter(ennemi: CharacterBody3D) -> void:
	ennemi.global_position = DEHORS
	ennemi._changer_etat(ennemi.Etat.POURSUITE)


func _ennemi_ramene() -> void:
	_poser(_depart())
	var ennemi := _creer_ennemi()
	await _images(30)
	var poste: Vector3 = ennemi.poste
	for fois in 2:
		var lignes := _chutes().size()
		_jeter(ennemi)
		await _images(60 * 4)
		_verifier(is_instance_valid(ennemi) and ennemi.est_vivant() and ennemi.is_on_floor()
			and ennemi.global_position.y > -5.0, "squelette tombé (%d) : revenu sur la carte, en vie" % (fois + 1))
		var neuves := _chutes().slice(lignes)
		_verifier(neuves.size() == 1 and "squelette_guerrier#" in neuves[0], "squelette tombé : une ligne, avec son numéro : %s" % [neuves])
	_verifier(ennemi.poste.distance_to(poste) < 0.1, "son poste n'a pas bougé")
	# Son poste est au-dessus d'un trou : il ne tombe pas en boucle.
	_jeter(ennemi)
	await _images(60 * 4)
	_verifier(not is_instance_valid(ennemi) or not ennemi.est_vivant(), "troisième chute : il meurt, il ne tombe pas en boucle")
	if is_instance_valid(ennemi):
		ennemi.free()


func _boss_ramene() -> void:
	var boss: CharacterBody3D = get_first_node_in_group("boss")
	boss.process_mode = Node.PROCESS_MODE_INHERIT
	boss.circuit = PackedVector3Array()
	var poste := _sol(Vector3(-60.0, 30.0, 40.0)) + Vector3.UP * 0.1
	boss.deplacer_poste(poste)
	await _images(10)
	for fois in 4:
		boss.global_position = DEHORS + Vector3.DOWN * 40.0
		await _images(60)
	_verifier(boss.est_vivant() and boss.global_position.distance_to(poste) < 6.0,
		"Cethiel tombé quatre fois : à son poste, en vie (en %s)" % boss.global_position.snappedf(0.1))


func _vague() -> void:
	_poser(_depart())
	_perso.invulnerable = true
	var vagues: Node = _scene.get_node("Vagues")
	vagues.lancer(1)
	await _images(60 * 3)
	var troupe: Array = vagues.ennemis_vivants()
	for ennemi: Node3D in troupe:
		_jeter(ennemi)
	await _images(60 * 5)
	_verifier(not troupe.is_empty() and vagues.ennemis_vivants().all(func(e: Node3D) -> bool: return e.global_position.y > -10.0),
		"vague de %d tombée tout entière : aucun ne tombe encore" % troupe.size())
	vagues.arreter()
	_perso.invulnerable = false
	await _images(5)


# --- Là où rien ne change -------------------------------------------------------

func _toujours_sans_fin(nom: String) -> void:
	await _tomber(DEHORS)
	_verifier(_corps.global_position.y < -100.0, "%s : la chute reste sans fin, comme avant (%.0f m)" % [nom, _corps.global_position.y])
	_poser(_depart())
	await _images(30)
