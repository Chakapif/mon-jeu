extends SceneTree
## =============================================================================
## test_tireurs_de_vague.gd — Arbalétriers et mages mêlés à la foule (Jeanzantest)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_tireurs_de_vague.gd
## De vrais squelettes de vague autour du héros. Code de sortie 1 si un test échoue.

const Cartes := preload("res://scripts/cartes.gd")
const Assaut := preload("res://scripts/assaut.gd")
const Danger := preload("res://scripts/danger_des_vagues.gd")
const PLAINE := Vector3(-110.0, 0.6, 60.0)
const TIREURS := {"squelette_arbaletrier": 2, "squelette_mage_foudre": 2, "squelette_mage_feu": 2}
const QUINZE := {"squelette_guerrier": 9, "squelette_arbaletrier": 2, "squelette_mage_foudre": 2, "squelette_mage_feu": 2}
const A_LA_FOIS := 3
const CADENCE_DES_TIRS := 2.4
const REACTION_S := 0.25  # le temps de voir la ligne avant de bouger

var _echecs := 0
var _joueur: Node
var _corps: CharacterBody3D
var _combat: Node
var _vagues: Node
var _heros: Personnage
var _place := PLAINE


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	change_scene_to_file(Cartes.CARTES["jeanzantest"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.has_node("Vagues"):
			break
	_corps = current_scene.get_node("Player")
	_combat = _corps.get_node("CombatJoueur")
	_vagues = current_scene.get_node("Vagues")
	_heros = _joueur.personnage
	for i in 1200:
		await physics_frame
		if _vagues._navigation.est_prete():
			break
		OS.delay_msec(10)  # calculée en tâche de fond, en temps réel
	current_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.free()
	_joueur.ameliorations.charger_dictionnaire({"paliers_choisis": 12})  # aucune carte à choisir
	_heros.definir_niveau(12)
	await _meles()
	await _les_sorts_les_touchent()
	await _trois_a_la_fois()
	await _un_tir_se_voit_venir()
	await _un_squelette_devant()
	await _frappe_en_visant()
	await _la_force_d_un_tir()
	await _hors_des_vagues()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------

## [param images] images, le héros tenu à sa place et en pleine vie.
func _tenir(images: int) -> void:
	for i in images:
		_corps.global_position = _place
		_corps.velocity = Vector3.ZERO
		await _une_image()


func _une_image() -> void:
	_heros.definir_pv(_heros.obtenir_pv_max())
	_joueur.assaut.vie = 1.0
	await physics_frame


## [param ennemis] d'une vague [param numero], en groupe à [param distance] m du héros, ou
## en cercle autour de lui.
func _poser(ennemis: Dictionary, distance: float, en_cercle := false, numero := 9) -> Array:
	_vagues._retirer_les_ennemis()
	call_group("projectiles_ennemis", "queue_free")
	_joueur.assaut.nouvelle_partie()
	_heros.restaurer_tout()
	_combat._recharges.clear()
	_combat._occupe = 0.0
	Assaut.reglages()["vagues"][str(numero)] = [{"route": "ouest", "apres_s": 0, "ennemis": ennemis}]
	_vagues.lancer(numero)
	for i in 400:
		await _une_image()
		if _vagues._total > 0 and _vagues._vivants.size() == _vagues._total:
			break
	_place = PLAINE
	await _tenir(5)
	var foule: Array = _vagues.ennemis_vivants()
	for i in foule.size():
		var ecart := Vector3(distance, 0.0, 0.0).rotated(Vector3.UP, i * TAU / foule.size()) if en_cercle \
			else Vector3(distance + i / 5 * 1.3, 0.0, (i % 5 - 2) * 1.2)
		foule[i].global_position = PLAINE + ecart
		foule[i].velocity = Vector3.ZERO
		foule[i].marche.frappe()
	return foule


func _tireurs(foule: Array) -> Array:
	return foule.filter(func(e: Node3D) -> bool: return not e.attaque.is_empty())


func _distance(ennemi: Node3D) -> float:
	return ((ennemi.global_position - _corps.global_position) * Vector3(1, 0, 1)).length()


func _moyenne(liste: Array) -> float:
	return liste.reduce(func(somme: float, n: float) -> float: return somme + n, 0.0) / maxf(liste.size(), 1.0)


func _habiller(style: String) -> void:
	for emplacement in ["arme", "bouclier", "casque", "torse"]:
		_joueur.desequiper(emplacement)
	if style != "":
		current_scene.find_child("CommandesStyles", true, false).style(PackedStringArray([style]))
	await _tenir(5)


## Le héros regarde vers [param point].
func _regarder(point: Vector3) -> void:
	var vers := point - _corps.global_position
	_corps.cap = atan2(vers.x, vers.z)
	_corps.get_node("CameraPivot").rotation.y = _corps.cap + PI


# --- Les tests ----------------------------------------------------------------------

func _meles() -> void:
	print("\n-- Quinze squelettes, dont six tireurs, autour d'un héros immobile --")
	var foule := await _poser(QUINZE, 14.0)
	await _tenir(480)
	var loin := []
	var loin_des_autres := []
	for i in 30:
		await _tenir(10)
		for ennemi in foule:
			(loin if not ennemi.attaque.is_empty() else loin_des_autres).append(_distance(ennemi))
	var pres := loin.filter(func(d: float) -> bool: return d <= 3.0).size() * 100 / loin.size()
	_verifier(pres >= 80, "tireurs à moins de 3 m : %d %% du temps, %.1f m en moyenne (%.1f à %.1f), les autres à %.1f m (%.1f à %.1f)" % [pres,
		_moyenne(loin), loin.min(), loin.max(), _moyenne(loin_des_autres), loin_des_autres.min(), loin_des_autres.max()])


# Le héros sort de la foule, se retourne, et saute dedans avec les sorts de sa classe.
func _les_sorts_les_touchent() -> void:
	print("\n-- Sauter dedans : ce que touchent les sorts de chaque classe --")
	for cas in [["guerrier", 6.0, ["charge"]], ["elfe", 0.0, ["bond", "tir_multiple"]], ["mage", 10.0, ["teleportation", "baiser_dragon"]]]:
		await _habiller(cas[0])
		var foule := await _poser(QUINZE, 14.0)
		await _tenir(480)
		var centre := PLAINE
		_place = centre + Vector3(-float(cas[1]), 0.0, 0.0)
		if cas[0] == "mage":  # il se téléporte hors de la foule, puis souffle dessus
			_place = centre
			_corps.global_position = _place
			_regarder(centre + Vector3(-5.0, 0.0, 0.0))
		else:
			_corps.global_position = _place
			_regarder(centre if cas[1] > 0.0 else centre + Vector3(5.0, 0.0, 0.0))
		_corps.velocity = Vector3.ZERO
		if cas[0] == "elfe":
			_corps.get_node("Ciblage").choisir(foule[0])
		var avant := foule.map(func(e: Node3D) -> int: return e.personnage.obtenir_pv())
		var partis := []
		for sort: String in cas[2]:
			partis.append(_combat.lancer(sort))
			for i in 24:
				await _une_image()
			if cas[0] == "mage":
				_regarder(centre)
			_combat._occupe = 0.0
		for i in 60:
			await _une_image()
		var touches := {true: 0, false: 0}
		for i in foule.size():
			if not is_instance_valid(foule[i]) or not foule[i].est_vivant() or foule[i].personnage.obtenir_pv() < avant[i]:
				touches[not foule[i].attaque.is_empty()] += 1
		_verifier(partis.all(func(p: bool) -> bool: return p) and touches[true] >= 4, "%s, %s : %d tireurs touchés sur 6, %d autres sur 9" % [cas[0],
			" puis ".join(PackedStringArray(cas[2])), touches[true], touches[false]])
	await _habiller("")


# Tous à portée, tous prêts : le pire cas de la vague 9.
func _trois_a_la_fois() -> void:
	print("\n-- Dix-huit tireurs à portée --")
	var foule := await _poser({"squelette_arbaletrier": 9, "squelette_mage_foudre": 5, "squelette_mage_feu": 4}, 8.0, true)
	var temps := [0.0]
	var tirs := []
	for tireur in foule:
		tireur.coup_donne.connect(func() -> void: tirs.append(temps[0]))
	for i in 1200:
		await _tenir(1)
		temps[0] += 1.0 / 60.0
	var ensemble := 0
	for depart: float in tirs:
		ensemble = maxi(ensemble, tirs.filter(func(t: float) -> bool: return t >= depart and t < depart + CADENCE_DES_TIRS - 0.05).size())
	_verifier(foule.size() == 18 and ensemble <= A_LA_FOIS, "%d tirs au plus en %.1f s" % [ensemble, CADENCE_DES_TIRS])
	_verifier(tirs.size() >= 12, "ils tirent quand même : %d tirs en 20 s" % tirs.size())


func _un_tir_se_voit_venir() -> void:
	print("\n-- Le voir venir --")
	for id: String in TIREURS:
		for cas in [["immobile", 0.0, true], ["un pas de côté", 1.0, false]]:
			var tireur: Node3D = (await _poser({id: 1}, 6.0))[0]
			var temps := [0.0, -1.0, -1.0]
			tireur.coup_donne.connect(func() -> void:
				if temps[2] < 0.0:
					temps[2] = temps[0])
			var vie := _heros.obtenir_pv_max()
			for i in 300:
				temps[0] += 1.0 / 60.0
				if temps[1] < 0.0 and _lignes().size() == 1:
					temps[1] = temps[0]
				if temps[1] > 0.0 and temps[0] > temps[1] + REACTION_S:
					_place = PLAINE + Vector3(0.0, 0.0, minf((temps[0] - temps[1] - REACTION_S) * 4.0, cas[1]))
				_corps.global_position = _place
				_corps.velocity = Vector3.ZERO
				await physics_frame
				if temps[2] > 0.0 and temps[0] > temps[2] + 0.8:
					break
			var touche := _heros.obtenir_pv() < vie
			_verifier(temps[1] > 0.0 and temps[2] - temps[1] >= 0.75 and touche == cas[2], "%s, %s : %s, héros %s" % [id, cas[0],
				"ligne vue %.2f s avant le tir" % (temps[2] - temps[1]) if temps[1] > 0.0 else "rien au sol", "touché" if touche else "indemne"])
	await _dans_la_foule()


# Au milieu des quinze, avec de vraies touches : immobile, puis en s'écartant de chaque ligne.
func _dans_la_foule() -> void:
	var pris := {}
	for bouge in [false, true]:
		var foule := await _poser(QUINZE, 14.0)
		await _tenir(300)
		var compte := {"tirs": 0, "touches": 0}
		for tireur in _tireurs(foule):
			tireur.coup_donne.connect(func() -> void: compte["tirs"] += 1)
		var suivis := {}
		for i in 1200:
			for tir in get_nodes_in_group("projectiles_ennemis"):
				if not suivis.has(tir.get_instance_id()):
					suivis[tir.get_instance_id()] = true
					tir.arrive.connect(_compter_la_touche.bind(compte))
			_appuyer(_cote_libre() if bouge else "")
			if not bouge:
				_corps.global_position = _place
				_corps.velocity = Vector3.ZERO
			await _une_image()
		_appuyer("")
		pris[bouge] = compte
	var part := func(c: Dictionary) -> float: return 100.0 * c["touches"] / maxf(c["tirs"], 1.0)
	_verifier(pris[false]["tirs"] >= 6 and part.call(pris[true]) <= part.call(pris[false]) * 0.5, "dans la foule, 20 s : immobile %d touches sur %d tirs, en s'écartant des lignes %d sur %d" % [
		pris[false]["touches"], pris[false]["tirs"], pris[true]["touches"], pris[true]["tirs"]])


# Un tir s'arrête sur la peau du héros : à moins de 50 cm de son axe.
func _compter_la_touche(point: Vector3, compte: Dictionary) -> void:
	var ecart := (point - _corps.global_position) * Vector3(1, 0, 1)
	compte["touches"] += int(ecart.length() < 0.5)


func _lignes() -> Array:
	return get_nodes_in_group("lignes_de_tir").filter(func(z: Node) -> bool: return not z.is_queued_for_deletion())


var _touche := ""


func _appuyer(touche: String) -> void:
	if touche == _touche:
		return
	if _touche != "":
		Input.action_release(_touche)
	_touche = touche
	if touche != "":
		Input.action_press(touche)


# Le pas de côté qui sort de la première ligne vue, "" si aucune ne passe sur lui.
func _cote_libre() -> String:
	for ligne: Node3D in _lignes():
		if Engine.get_physics_frames() - int(ligne.get_meta("vue", Engine.get_physics_frames())) < REACTION_S * 60.0:
			if not ligne.has_meta("vue"):
				ligne.set_meta("vue", Engine.get_physics_frames())
			continue
		var tir: Node = ligne.get_meta("tir")
		var ecart: Vector3 = (_corps.global_position - tir.depart()) * Vector3(1, 0, 1)
		var sens: Vector3 = (tir.direction() * Vector3(1, 0, 1)).normalized()
		var a_cote := sens.cross(Vector3.UP).dot(ecart)
		if absf(a_cote) < 0.6 and ecart.dot(sens) > 0.0:
			_regarder(tir.depart())
			return "pas_droite" if a_cote < 0.0 else "pas_gauche"
	return ""


func _un_squelette_devant() -> void:
	print("\n-- Un squelette devant le tireur --")
	for id: String in TIREURS:
		for cas in ["déjà devant", "passe devant pendant qu'il vise"]:
			var foule := await _poser({"squelette_guerrier": 1, id: 1}, 6.0)
			var tireur: Node3D = _tireurs(foule)[0]
			var guerrier: Node3D = foule.filter(func(e: Node3D) -> bool: return e != tireur)[0]
			guerrier.set_physics_process(false)
			if "approche" in tireur:
				tireur.approche = 20.0  # il reste où il est
			tireur.global_position = PLAINE + Vector3(6.0, 0.0, 0.0)
			guerrier.global_position = PLAINE + (Vector3(3.0, 0.0, 0.0) if cas == "déjà devant" else Vector3(3.0, 0.0, 4.0))
			var tirs := [0]
			tireur.coup_donne.connect(func() -> void: tirs[0] += 1)
			var vie := _heros.obtenir_pv_max()
			_heros.definir_pv(vie)
			for i in 400:
				_corps.global_position = PLAINE
				_corps.velocity = Vector3.ZERO
				await physics_frame
				if cas != "déjà devant" and not _lignes().is_empty():
					guerrier.global_position = PLAINE + Vector3(3.0, 0.0, 0.0)
			_verifier(_heros.obtenir_pv() == vie and guerrier.personnage.obtenir_pv() == guerrier.pv_max and tirs[0] == int(cas != "déjà devant"),
				"%s, %s : %d tir(s), le héros perd %d, le squelette de devant %d" % [id, cas, tirs[0],
				vie - _heros.obtenir_pv(), guerrier.pv_max - guerrier.personnage.obtenir_pv()])


func _frappe_en_visant() -> void:
	print("\n-- Dérangé pendant qu'il vise --")
	for cas in [["frappé", func(t: Node3D) -> void: t.subir_degats(1)], ["repoussé", func(t: Node3D) -> void: t.repousser(Vector3.RIGHT, 2.0)],
			["étourdi", func(t: Node3D) -> void: t.etourdir(0.5)], ["tué", func(t: Node3D) -> void: t.subir_degats(99999999)]]:
		var tireur: Node3D = (await _poser({"squelette_arbaletrier": 1}, 6.0))[0]
		var tirs := [0]
		tireur.coup_donne.connect(func() -> void: tirs[0] += 1)
		for i in 300:
			await _tenir(1)
			if not _lignes().is_empty():
				break
		var visait := _lignes().size() == 1
		var depart := tireur.global_position
		(cas[1] as Callable).call(tireur)
		await _tenir(20)
		var recul := 0.0 if cas[0] == "tué" else (tireur.global_position - depart).length()
		_verifier(visait and tirs[0] == 0 and _lignes().is_empty() and (cas[0] != "repoussé" or recul > 1.0), "%s : plus de ligne, %d tir" % [cas[0], tirs[0]])


func _la_force_d_un_tir() -> void:
	print("\n-- La force d'un tir --")
	for numero in [2, 9]:
		for id: String in TIREURS:
			var foule := await _poser({"squelette_guerrier": 1, id: 1}, 6.0, false, numero)
			var tireur: Node3D = _tireurs(foule)[0]
			var guerrier: Node3D = foule.filter(func(e: Node3D) -> bool: return e != tireur)[0]
			var tir: int = _vagues._coup_final(tireur)
			var coup: int = _vagues._coup_final(guerrier)
			_verifier(absf(float(tir) / coup - 35.0 / 40.0) < 0.02 and tir * (1.0 - _heros.reduction_armure()) <= _heros.obtenir_pv_max() * 0.12 + 1.0,
				"vague %d, %s : %d contre %d pour un guerrier" % [numero, id, tir, coup])


func _hors_des_vagues() -> void:
	print("\n-- Hors des vagues, rien ne change --")
	_vagues._retirer_les_ennemis()
	for id: String in TIREURS:
		var seul: Node3D = load("res://scenes/ennemi.tscn").instantiate()
		seul.id_pnj = id
		seul.position = PLAINE + Vector3(11.0, 0.0, 0.0)
		current_scene.add_child(seul)
		seul.reapparition = 0.0
		var tirs := [0]
		seul.coup_donne.connect(func() -> void: tirs[0] += 1)
		_place = PLAINE
		var plus_pres := INF
		var lignes := 0
		for i in 480:
			await _tenir(1)
			plus_pres = minf(plus_pres, _distance(seul))
			lignes = maxi(lignes, _lignes().size())
		_verifier(tirs[0] >= 3 and plus_pres > 10.0 and lignes == 0, "%s posté : %d tirs en 8 s, jamais à moins de %.1f m, sans ligne" % [id, tirs[0], plus_pres])
		seul.free()
