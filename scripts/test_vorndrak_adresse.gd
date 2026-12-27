extends SceneTree
## =============================================================================
## test_vorndrak_adresse.gd — Vorndrak : arc et épée comparés
## =============================================================================
## Un joueur simulé, protégé de la mort, face au dragon volant de la carte
## d'essai : en vol de combat, puis au sol pendant ses piqués. À l'arc, il se
## tient loin ; à l'épée, au contact. On compte les dégâts qu'il fait, les coups
## reçus et les salves de runes. « esquive » : 0,35 s après avoir vu la zone des
## runes, ou un geste du dragon, il part de côté.
##
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vorndrak_adresse.gd

const PLACE := Vector3(30.0, 0.0, -20.0)
const EN_L_AIR := Vector3(30.0, 35.0, -20.0)
const VITESSE := 10.0
const REACTION := 0.35
const VOLS := 4
const VOL_S := 10.0
const SOL_S := 90.0

var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _dragon: Path3D
var _attaques: Node
var _duel: Node
var _cible: Node3D
var _runes: Node3D
var _vol: Node
var _donnees: Node
var _personnage: Personnage

var _salves := [0, 0]  # touchées, total
var _gestes := 0
var _coups := 0
var _vu_depuis := -1.0
var _sens := 1.0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Vorndrak, arc et épée ===")
	_scene = load("res://scenes/essai.tscn").instantiate()
	for nom: String in ["EvenementManche", "BulleEnnemis", "Ennemis", "BossDragon", "IlesVolantes"]:
		var noeud := _scene.find_child(nom, true, false)
		if noeud != null:
			noeud.free()
	root.add_child(_scene)
	current_scene = _scene
	await _images(60)
	_joueur = get_first_node_in_group("joueur")
	_joueur.set_physics_process(false)
	_combat = _joueur.get_node("CombatJoueur")
	_donnees = root.get_node("Joueur")
	_personnage = _donnees.personnage
	_duel = get_first_node_in_group("dragon_combat")
	_dragon = _duel.get_parent()
	_attaques = _dragon.get_node("Attaques")
	_remplacer_le_vol()
	_cible = _duel.cible
	_runes = _cible.get_node("Runes")
	_runes.salve_jugee.connect(func(touche: bool) -> void:
		_salves[0] += int(touche)
		_salves[1] += 1)
	_duel.geste_commence.connect(func(_genre: String) -> void:
		_gestes += 1
		_vu_depuis = 0.0
		_sens = -_sens)
	_duel.coup_porte.connect(func(_genre: String, _degats: int) -> void: _coups += 1)
	var bilan := {}
	for arme: String in ["arc", "epee"]:
		for maniere: String in ["droit", "esquive"]:
			bilan[arme + " " + maniere] = await _en_vol(arme, maniere)
		bilan[arme + " sol"] = await _au_sol_pendant_les_piques(arme)
	_verifier(bilan["epee droit"]["degats"] > 0, "en vol, l'épée touche")
	_verifier(bilan["epee droit"]["salves"] == 0, "en vol, au contact à l'épée : aucune salve de runes")
	_verifier(bilan["arc droit"]["salves"] > 0, "en vol, à l'arc et de loin : les runes répondent")
	_verifier(bilan["epee esquive"]["degats"] >= bilan["arc esquive"]["degats"] * 0.7,
			"en vol, l'épée vaut l'arc : %d et %d dégâts" % [bilan["epee esquive"]["degats"], bilan["arc esquive"]["degats"]])
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Le vrai vol obéit aux touches ; celui-ci dit seulement qu'on vole.
func _remplacer_le_vol() -> void:
	var vrai := _joueur.get_node("VolPlane")
	_joueur.remove_child(vrai)
	vrai.queue_free()
	var source := GDScript.new()
	source.source_code = "extends Node\nvar combat := false\nfunc actif() -> bool:\n\treturn combat\n" \
			+ "func en_vol_de_combat() -> bool:\n\treturn combat\nfunc attaques_permises() -> bool:\n\treturn combat\n" \
			+ "func en_l_air_pour_combattre() -> bool:\n\treturn combat\nfunc temps_restant() -> float:\n\treturn 10.0\n"
	source.reload()
	_vol = source.new()
	_vol.name = "VolPlane"
	_vol.add_to_group("vol_plane")
	_joueur.add_child(_vol)


func _preparer(arme: String) -> int:
	if _personnage.equipement.obtenir("arme") != arme and not _donnees.inventaire.possede(arme):
		_donnees.inventaire.ramasser(arme)
	if not _donnees.equiper("arme", arme):
		_verifier(false, "%s en main" % arme)
	_salves = [0, 0]
	_gestes = 0
	_coups = 0
	_vu_depuis = -1.0
	_runes._oublier()
	_cible.personnage.definir_pv_max(100000000)
	_cible.personnage.definir_pv(100000000)
	_joueur.get_node("Ciblage").choisir(_cible)
	return 100000000


func _en_vol(arme: String, maniere: String) -> Dictionary:
	_attaques.attente = 100000.0
	var pv := _preparer(arme)
	for n in VOLS:
		_joueur.global_position = EN_L_AIR
		_vol.combat = true
		await _images(120)  # il le rejoint
		for i in int(VOL_S * 60.0):
			_soigner(i)
			_tirer(arme)
			var vers := _a_plat(_cible.global_position - _joueur.global_position)
			var travers := vers.normalized().cross(Vector3.UP) * _sens
			var allure := Vector3.ZERO
			if arme == "arc":  # il s'éloigne en tournant, dans une arène de 40 m
				allure = travers * 0.7 - vers.normalized()
				var centre := _a_plat(EN_L_AIR - _joueur.global_position)
				if centre.length() > 40.0:
					allure = centre
			if maniere == "esquive" and _a_esquiver():
				allure = travers
			_joueur.global_position += allure.normalized() * VITESSE * (1.0 if allure != Vector3.ZERO else 0.0) / 60.0
			await physics_frame
		_vol.combat = false
		await _images(240)
	return _bilan("en vol, %s, %s" % [arme, maniere], pv, VOLS * VOL_S)


# Un geste du dragon ou la zone des runes, vus depuis assez longtemps.
func _a_esquiver() -> bool:
	if _vu_depuis >= 0.0:
		_vu_depuis += 1.0 / 60.0
		if _vu_depuis > REACTION + 0.7:
			_vu_depuis = -1.0
		elif _vu_depuis > REACTION:
			return true
	return _runes.salve_en_cours() and _runes._salve_dans < float(_runes._reglages["annonce_s"]) - REACTION \
			and _joueur.global_position.distance_to(_runes._but) < float(_runes._reglages["rayon_m"]) + 1.0


func _au_sol_pendant_les_piques(arme: String) -> Dictionary:
	var pv := _preparer(arme)
	_joueur.global_position = _au_sol(PLACE)
	_attaques.attente = 1.0
	var au_sol := 0.0
	for i in int(SOL_S * 60.0):
		_soigner(i)
		_tirer(arme)
		var allure := Vector3.ZERO
		var vers := _a_plat(_cible.global_position - _joueur.global_position)
		if _attaques.est_au_sol():
			au_sol += 1.0 / 60.0
			if arme == "epee" and _cible.distance_bord(_joueur.global_position) > 1.2:
				allure = vers.normalized() * VITESSE
			elif arme == "arc" and vers.length() < 18.0:
				allure = -vers.normalized() * VITESSE
		elif _a_plat(PLACE - _joueur.global_position).length() > 3.0:
			allure = _a_plat(PLACE - _joueur.global_position).normalized() * VITESSE
		_joueur.velocity = allure + Vector3.DOWN * (0.0 if _joueur.is_on_floor() else 8.0)
		_joueur.move_and_slide()
		await physics_frame
	_attaques.annuler()
	_attaques.attente = 100000.0
	await _images(240)
	var bilan := _bilan("au sol, %s" % arme, pv, SOL_S)
	print("  posé %.0f s sur %.0f" % [au_sol, SOL_S])
	return bilan


func _bilan(quoi: String, pv: int, secondes: float) -> Dictionary:
	var degats: int = pv - _cible.personnage.obtenir_pv()
	print("MESURE %s : %.0f dégâts par seconde ; %d coups reçus pour %d attaques ; salves de runes %d touchées sur %d" % [
		quoi, degats / secondes, _coups, _gestes, _salves[0], _salves[1]])
	return {"degats": degats, "coups": _coups, "salves": _salves[1]}


func _soigner(i: int) -> void:
	_personnage.invulnerable = true
	if i % 60 == 0:
		_personnage.restaurer_tout()


func _tirer(arme: String) -> void:
	var vers := _cible.global_position - _joueur.global_position
	_joueur.cap = atan2(vers.x, vers.z)
	_combat.lancer("coup_puissant" if arme == "epee" else "tir_puissant")


func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _au_sol(point: Vector3) -> Vector3:
	var touche := root.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(point + Vector3.UP * 20.0, point + Vector3.DOWN * 20.0, 1, [_joueur.get_rid()]))
	return touche.get("position", point) + Vector3.UP * 0.1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print(("  [OK] " if ok else "  [ECHEC] ") + texte)
	if not ok:
		_echecs += 1
