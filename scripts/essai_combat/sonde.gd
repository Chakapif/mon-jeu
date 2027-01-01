extends SceneTree
## Sonde du brouillon, sans fenêtre :
##   godot --headless --fixed-fps 60 --path . -s res://scripts/essai_combat/sonde.gd -- MODE [ESSAIS] [GRAINE] [REGLAGE=VALEUR...]
## MODE : immobile | esquive | complet | coureur | marteleur
##   immobile : ne touche à rien. Il doit mourir.
##   esquive  : avance vers l'ennemi, esquive quand le coup annoncé va partir.
##   complet  : pareil, avec le coup puissant (contre) et les poignards.
##   coureur  : court en rond sans jamais esquiver.
##   marteleur : court vers l'ennemi et appuie sur 1 sans arrêt, sans esquiver.
## Un réglage « v1 » dans la liste part des nombres de la première version.

const TOUCHES := {"avancer": KEY_W, "gauche": KEY_Q, "droite": KEY_E, "arriere": KEY_S,
	"esquive": KEY_SPACE, "puissant": KEY_1, "poignards": KEY_2, "relance": KEY_R}

var _mode := "immobile"
var _scene: Node
var _tenues := {}
var _reaction := 0.0
var _cote := 1
var _marteau := 0.0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var arguments := OS.get_cmdline_user_args()
	_mode = arguments[0] if arguments.size() > 0 else "immobile"
	var essais := int(arguments[1]) if arguments.size() > 1 else 5
	seed(int(arguments[2]) if arguments.size() > 2 else 1)
	_essayer(arguments.slice(3))
	_scene = load("res://scenes/essai_combat.tscn").instantiate()
	root.add_child(_scene)
	for essai in essais:
		await _jouer(essai)
	quit()


# Écrit une copie des réglages avec les nombres à essayer : le jeu relit celle-ci.
func _essayer(changements: Array) -> void:
	var reglages: GDScript = load("res://scripts/essai_combat/reglages.gd")
	if "v1" in changements:
		reglages.chemin = "res://scripts/essai_combat/reglages_v1.gd"
	var texte := FileAccess.get_file_as_string(reglages.chemin)
	for changement: String in changements:
		if not "=" in changement:
			continue
		var paire := changement.split("=")
		var ligne := RegEx.create_from_string("(?m)^var %s := [-0-9.]+" % paire[0])
		if ligne.search(texte) == null:
			push_error("réglage inconnu : " + paire[0])
		texte = ligne.sub(texte, "var %s := %s" % [paire[0], paire[1]])
	var copie := "user://reglages_sonde_%d.gd" % OS.get_process_id()
	FileAccess.open(copie, FileAccess.WRITE).store_string(texte)
	reglages.chemin = copie


func _jouer(essai: int) -> void:
	var combat: Node = _scene.combat
	var debut := Engine.get_physics_frames()
	var recus: int = combat.coups_recus
	var esquives: int = combat.esquives_reussies
	var contres: int = combat.contres_reussis
	var pv_vague_1 := -1
	var temps_vague_1 := 0.0
	var limite := 60 * (150 if _mode == "coureur" else 400)
	while not _scene.fini and Engine.get_physics_frames() - debut < limite:
		await physics_frame
		_piloter(combat)
		if pv_vague_1 < 0 and _scene.vague == 1 and _scene._suite_dans > 0.0:
			pv_vague_1 = combat.stats.pv_courants - _scene.reglages.soin_entre_vagues
			temps_vague_1 = (Engine.get_physics_frames() - debut) / 60.0
			if combat.coups_recus - recus <= 1:
				pv_vague_1 = 100 - 15 * (combat.coups_recus - recus)
	if not _scene.fini:
		print("toujours en vie, joueur en ", _scene.joueur.global_position)
		for e in _scene.ennemis.filter(func(x): return is_instance_valid(x)):
			print("  ", e.id_pnj, " ", e.global_position, " phase ", e.phase, " vitesse ", e.velocity)
	print("%s %d : vague %d, %s en %.1f s, %d coups reçus, %d esquivés, %d contres | vague 1 : %s" % [
		_mode, essai + 1, _scene.vague, "mort" if _scene.fini else "VIVANT",
		(Engine.get_physics_frames() - debut) / 60.0, combat.coups_recus - recus,
		combat.esquives_reussies - esquives, combat.contres_reussis - contres,
		"perdue" if pv_vague_1 < 0 else "gagnée en %.1f s, %d PV" % [temps_vague_1, pv_vague_1]])
	for nom in TOUCHES:
		_tenir(nom, false)
	for i in 10:
		await physics_frame
	if _scene.fini:
		_taper("relance")
	else:
		_scene.recommencer()
	for i in 3:
		await physics_frame


func _piloter(combat: Node) -> void:
	if _mode == "immobile" or _scene.fini:
		return
	var joueur: CharacterBody3D = _scene.joueur
	if _mode == "coureur":
		joueur.cap += 1.1 / 60.0
		_tenir("avancer", true)
		return
	if _mode == "marteleur":
		var cible: Node3D = _plus_proche()
		if cible != null:
			var vers := cible.global_position - joueur.global_position
			joueur.cap = lerp_angle(joueur.cap, atan2(vers.x, vers.z), 0.15)
		_tenir("avancer", true)
		_marteau -= 1.0 / 60.0
		if _marteau <= 0.0:
			_marteau = 0.3
			_taper("puissant")
		return
	_reaction = maxf(_reaction - 1.0 / 60.0, 0.0)
	var proche: Node3D = null
	var danger := false
	var annonces := 0
	for ennemi in _scene.ennemis:
		if not is_instance_valid(ennemi) or not ennemi.est_vivant():
			continue
		var distance: float = ennemi.global_position.distance_to(joueur.global_position)
		if proche == null or distance < proche.global_position.distance_to(joueur.global_position):
			proche = ennemi
		if ennemi.prepare_un_coup() and distance < 3.2:
			if distance < _scene.reglages.puissant_portee:
				annonces += 1  # à portée du coup puissant : un contre est possible
			if ennemi._temps > _scene.reglages.squelette_preparation - 0.2:
				danger = true
	if _mode == "complet":
		if annonces > 0 and combat._recharges[0] <= 0.0 and _reaction <= 0.0:
			_reaction = 0.3
			_taper("puissant")
			return
		if proche != null and combat._recharges[1] <= 0.0 \
				and proche.global_position.distance_to(joueur.global_position) > 4.0:
			_taper("poignards")
	if danger and _reaction <= 0.0:
		_reaction = 0.3
		_cote = -_cote
		_tenir("avancer", false)
		_tenir("gauche", _cote < 0)
		_tenir("droite", _cote > 0)
		await physics_frame
		_taper("esquive")
		return
	if _reaction > 0.0:
		return
	_tenir("gauche", false)
	_tenir("droite", false)
	if proche != null:
		var vers := proche.global_position - joueur.global_position
		joueur.cap = atan2(vers.x, vers.z)
		_tenir("avancer", vers.length() > 2.0)


func _plus_proche() -> Node3D:
	var proche: Node3D = null
	var ici: Vector3 = _scene.joueur.global_position
	for ennemi in _scene.ennemis:
		if is_instance_valid(ennemi) and ennemi.est_vivant() and (proche == null \
				or ennemi.global_position.distance_to(ici) < proche.global_position.distance_to(ici)):
			proche = ennemi
	return proche


func _taper(nom: String) -> void:
	_evenement(TOUCHES[nom], true)
	_evenement(TOUCHES[nom], false)


func _tenir(nom: String, appuyee: bool) -> void:
	if _tenues.get(nom, false) != appuyee:
		_tenues[nom] = appuyee
		_evenement(TOUCHES[nom], appuyee)


func _evenement(touche: Key, appuyee: bool) -> void:
	var evenement := InputEventKey.new()
	evenement.physical_keycode = touche
	evenement.pressed = appuyee
	Input.parse_input_event(evenement)
