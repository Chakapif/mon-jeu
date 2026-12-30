extends SceneTree
## =============================================================================
## test_duelliste_carte.gd — Le chevalier du pont dans la vraie carte d'essai
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_duelliste_carte.gd
## - rivière : il tombe par trois trous différents, puis marche avec les vraies touches vers
##   chaque rive, des deux côtés du pont. Aucune sortie ne doit le coincer ;
## - mort : mourir sur le pont fait la même chose que mourir ailleurs sur la carte.

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const TROUS := [-4.0, 0.8, 4.0]  # x, dans le repère du pont
const A_COTE_M := 8.0            # d'abord sortir de sous l'arche
const RIVE_M := 21.0
const LIMITE_S := 25.0

var _echecs := 0
var _verifs := 0
var _heros: CharacterBody3D
var _lieu: Node3D


func _initialize() -> void:
	create_timer(1200.0).timeout.connect(quit.bind(1))  # jamais bloqué sans fin
	_lancer.call_deferred()


func _verifier(ok: bool, quoi: String) -> void:
	_verifs += 1
	_echecs += 0 if ok else 1
	print("[OK] " if ok else "[ECHEC] ", quoi)


func _jusqu_a(condition: Callable, limite: float) -> float:
	for i in roundi(limite * 60.0):
		if condition.call():
			return i / 60.0
		await physics_frame
	return limite


func _ouvrir_la_carte() -> void:
	paused = false
	root.get_node("Sauvegarde").actif = false  # rien n'est lu ni écrit
	root.get_node("Joueur").reinitialiser()
	var chemin: String = Cartes.CARTES["essai"]["scene"]
	# Les météorites tombent au hasard près du héros : elles blesseraient pendant qu'on mesure une chute.
	Catalogue.forcer_systeme("meteorites", false)
	var ancienne := current_scene
	change_scene_to_file(chemin)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene != ancienne and current_scene.scene_file_path == chemin:
			break
	for i in 90:
		await physics_frame
	root.get_node("Sauvegarde").actif = false
	_heros = get_first_node_in_group("joueur")
	_lieu = LieuVivant.trouver(self, "duelliste")


func _lancer() -> void:
	print("=== Le chevalier du pont, dans la vraie carte ===")
	await _ouvrir_la_carte()
	await _riviere()
	await _mort()
	_relacher()
	print("=== %d vérifications, %d échec(s) ===" % [_verifs, _echecs])
	quit(1 if _echecs > 0 else 0)


# --- La rivière --------------------------------------------------------------------------

func _riviere() -> void:
	print("--- riviere")
	print("     ", Commandes.executer("/lieu duelliste").get_slice("\n", 0))
	await _jusqu_a(func() -> bool: return _heros.is_on_floor(), 3.0)
	print("     arrivé en %s, pont en %s" % [_ici(), _lieu.global_position.snappedf(0.1)])
	_verifier(_heros.is_on_floor() and _lieu.distance_du_heros() < 60.0, "/lieu duelliste mène près du pont")
	for x: float in TROUS:
		for cote: float in [-1.0, 1.0]:
			for rive: float in [-1.0, 1.0]:
				await _tomber_et_remonter(x, cote, rive)


func _tomber_et_remonter(x: float, cote: float, rive: float) -> void:
	var nom := "trou %+.1f, côté %s, rive %s" % [x, "nord" if cote < 0.0 else "sud", "ouest" if rive < 0.0 else "est"]
	var personnage: Personnage = root.get_node("Joueur").personnage
	personnage.restaurer_tout()
	if not await _engager():
		_verifier(false, nom + " : le duel ne s'engage pas, étape " + _lieu.etape)
		return
	_lieu.pont.casser(_lieu.to_global(Vector3(x, 2.2, 0.0)), 0.0)
	await _jusqu_a(func() -> bool: return false, 0.3)
	# Un ennemi de la carte qui passe au bord de l'eau frapperait pendant qu'on mesure la chute.
	for ennemi: Node3D in get_nodes_in_group("ennemis"):
		if ennemi != _lieu.chevalier and ennemi.global_position.distance_to(_lieu.global_position) < 60.0:
			ennemi.queue_free()
	await process_frame
	var pv := personnage.obtenir_pv()
	var dites: Array[String] = []
	var ecouter := func(ligne: String) -> void: dites.append(ligne.strip_edges())
	root.get_node("Debug").ligne_notee.connect(ecouter)
	# Ce qui compte ici : la chute ne blesse pas. Un coup du chevalier, lancé avant qu'on tombe, le peut.
	var coups := [0]
	var touche := func(quoi: String, _nom: String) -> void: coups[0] += int(quoi == "touche")
	_lieu.chevalier.fait.connect(touche)
	_poser(Vector3(x, 2.6, 0.0))
	await _jusqu_a(func() -> bool: return not _lieu.engage, 8.0)
	root.get_node("Debug").ligne_notee.disconnect(ecouter)
	if is_instance_valid(_lieu.chevalier) and _lieu.chevalier.fait.is_connected(touche):
		_lieu.chevalier.fait.disconnect(touche)
	var fond := _ici()
	var sans_chute := not dites.any(func(ligne: String) -> bool: return ligne.begins_with("[chute]"))
	_verifier(not _lieu.engage and _lieu.etape == "garde" and (personnage.obtenir_pv() >= pv or coups[0] > 0 and sans_chute) and fond.y < -0.4,
		"%s : au fond en %s, duel arrêté, %d de vie sur %d%s" % [nom, fond, personnage.obtenir_pv(), pv,
		"" if personnage.obtenir_pv() >= pv else " (%d coup(s) du chevalier, aucun dégât de chute) — au journal : %s" % [coups[0], " | ".join(dites.slice(-6))]])
	var temps := await _marcher(Vector3(x, 0.0, cote * A_COTE_M))
	temps += await _marcher(Vector3(rive * RIVE_M, 0.0, cote * A_COTE_M))
	var sorti := _ici()
	_verifier(absf(sorti.x) > RIVE_M - 2.0 and _heros.is_on_floor(), "%s : remonté en %.0f s, en %s" % [nom, temps, sorti])
	temps = await _marcher(Vector3(rive * RIVE_M, 0.0, 0.0))
	temps += await _marcher(Vector3(rive * 9.0, 0.0, 0.0))
	_verifier(_lieu.engage, "%s : revenu sur le pont en %.0f s, le duel reprend" % [nom, temps])
	_lieu.se_degager(_lieu.QUITTE)


# Le duel commence, et lui ne décide rien.
func _engager() -> bool:
	_poser(Vector3(-9.0, 2.2, 0.0))
	await _jusqu_a(func() -> bool: return _lieu.engage and _lieu.chevalier.en_duel(), 8.0)
	_lieu.chevalier._reste = 1000.0
	_lieu.chevalier._loin = -1000.0
	return _lieu.engage


# Il court droit vers ce point du pont ; arrêté par une pierre, il saute.
func _marcher(vers: Vector3) -> float:
	var avant := [_ici(), 0.0]
	var temps := await _jusqu_a(func() -> bool:
		var ecart := (vers - _ici()) * Vector3(1, 0, 1)
		var sens: Vector3 = _lieu.global_basis * ecart
		_heros.cap = atan2(sens.x, sens.z)
		Input.action_press("avancer")
		avant[1] += 1.0 / 60.0
		if avant[1] >= 0.5:
			if _ici().distance_to(avant[0]) < 0.5:
				Input.action_press("sauter")
			avant[0] = _ici()
			avant[1] = 0.0
		else:
			Input.action_release("sauter")
		return ecart.length() < 1.0, LIMITE_S)
	_relacher()
	return temps


func _relacher() -> void:
	Input.action_release("avancer")
	Input.action_release("sauter")


func _poser(ici: Vector3) -> void:
	_heros.velocity = Vector3.ZERO
	_heros.global_position = _lieu.to_global(ici)
	_heros.reset_physics_interpolation()


func _ici() -> Vector3:
	return _lieu.to_local(_heros.global_position).snappedf(0.1)


# --- La mort -------------------------------------------------------------------------------

func _mort() -> void:
	print("--- mort")
	var suites := {}
	for ou: String in ["sur la carte", "sur le pont"]:
		await _ouvrir_la_carte()
		await _jusqu_a(func() -> bool: return false, 6.0)  # la protection d'une carte ouverte est finie
		if ou == "sur le pont":
			_verifier(await _engager(), "le duel est engagé")
		suites[ou] = await _mourir()
		print("     %s : %s" % [ou, suites[ou]])
	_verifier(suites["sur la carte"]["partie perdue"], "sur la carte d'essai, la mort fait perdre la partie")
	_verifier(suites["sur le pont"] == suites["sur la carte"], "mourir sur le pont fait la même chose que mourir sur la carte")


func _mourir() -> Dictionary:
	var signaux := [0]
	var compter := func() -> void: signaux[0] += 1
	root.get_node("Sauvegarde").partie_perdue.connect(compter)
	_heros.get_node("CombatJoueur").tuer(true, "essai")
	await _jusqu_a(func() -> bool: return false, 0.5)
	root.get_node("Sauvegarde").partie_perdue.disconnect(compter)
	var retour := _heros.get_node("RetourAuSpawn")
	return {"partie perdue": retour._perdue, "annoncée": signaux[0], "à terre": retour.en_cours(),
		"vivant": _heros.get_node("CombatJoueur").est_vivant()}
