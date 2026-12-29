extends SceneTree
## Tests headless du geste « regard » : les trois issues, et le sol qui n'existe que
## là où l'on regarde.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_geste_regard.gd

const Cartes := preload("res://scripts/cartes.gd")
const Incantation := preload("res://scripts/gestes/incantation_regard.gd")

var _echecs := 0
var _joueur: CharacterBody3D
var _gestes: Node
var _geste: Node3D
var _issues: Array = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _secondes(s: float) -> void:
	await _images(roundi(s * 60.0))


## Tourne la caméra et le héros, comme le clic droit.
func _tourner(angle: float) -> void:
	_joueur.camera_rig.tourner(angle, 0.0, true)
	await _images(1)


## Face à la cible, au début d'une incantation.
func _debut_d_incantation() -> void:
	_issues.clear()
	for i in 600:
		await _images(1)
		if _geste.incantation.phase == Incantation.Phase.OUVERTURE:
			return
	_verifier(false, "l'incantation ne commence pas")


func _visible() -> bool:
	var camera := Incantation.camera_de(_joueur)
	return _geste.points_de_la_cible().any(func(p: Vector3) -> bool: return camera.is_position_in_frustum(p))


func _effets_poses() -> int:
	return AudioServer.get_bus_effect_count(AudioServer.get_bus_index("Musique"))


func _cases_presentes() -> int:
	return _geste.sol.nombre_de_cases_montrees()


func _lancer() -> void:
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(60)
	_joueur = current_scene.get_node("Player")
	_gestes = current_scene.get_node("GestesBoss")
	_tester_le_son()
	_gestes.lancer("regard")
	_geste = _gestes.get_child(-1)
	_geste.issue.connect(func(nom: String) -> void: _issues.append(nom))
	_geste.reglages["reussites_pour_finir"] = 2
	await _tester_trop_tot()
	await _tester_trop_tard()
	await _tester_coup_d_oeil()
	await _tester_le_sol()
	await _tester_reussi()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _tester_le_son() -> void:
	print("\n-- Le gong --")
	var reglages: Dictionary = _gestes.lire_reglages("regard")
	var sons := root.get_node("Sons")
	for cle in [["son_gong", "resonance_s"], ["son_montee", "ouverture_s"]]:
		var fiche: Dictionary = sons.evenements[reglages[cle[0]]]
		var flux: AudioStream = load(fiche["fichiers"][0])
		_verifier(absf(flux.get_length() - float(reglages[cle[1]])) < 0.01,
			"%s dure exactement %.1f s" % [reglages[cle[0]], flux.get_length()])
		_verifier(fiche["bus"] == "Master", "%s : hors des bus étouffés" % reglages[cle[0]])


func _tester_trop_tot() -> void:
	print("\n-- Trop tôt --")
	await _debut_d_incantation()
	_verifier(_visible(), "la cible est à l'écran quand elle commence")
	await _secondes(1.5)
	_verifier(_issues.is_empty(), "la regarder pendant que l'œil s'ouvre : rien")
	await _tourner(PI)
	await _images(2)
	_verifier(_issues == ["trop_tot"], "se retourner avant le gong : trop tôt %s" % [_issues])
	_verifier(_visible() and _geste.phase == _geste.Phase.REPOS, "elle est de nouveau devant le joueur, et recommence")
	await _secondes(0.5)
	_verifier(_joueur.is_on_floor() and _joueur.global_position.y > 599.0, "le joueur n'est pas puni d'une chute")


func _tester_trop_tard() -> void:
	print("\n-- Trop tard --")
	await _debut_d_incantation()
	await _secondes(2.6)
	_verifier(_geste.incantation.phase == Incantation.Phase.RESONANCE and _effets_poses() == 2, "au gong, les autres sons sont étouffés")
	await _secondes(0.2)
	_verifier(_issues.is_empty(), "0,3 s après le gong : encore toléré")
	await _secondes(0.3)
	_verifier(_issues == ["trop_tard"], "la regarder encore : trop tard %s" % [_issues])
	await _secondes(0.5)
	_verifier(not _joueur.is_on_floor() and _joueur.global_position.y < 599.0, "le sol s'efface, le joueur tombe")
	await _secondes(1.6)
	_verifier(_joueur.is_on_floor() and absf(_joueur.global_position.y - 600.0) < 0.5, "puis il revient au départ, sur du sol")
	_verifier(_effets_poses() == 0, "les sons sont rendus quand le gong s'éteint")


func _tester_coup_d_oeil() -> void:
	print("\n-- Un coup d'œil en arrière --")
	await _debut_d_incantation()
	await _secondes(2.6)
	await _tourner(PI)
	await _secondes(1.0)
	_verifier(_issues.is_empty(), "retourné : rien ne se passe")
	await _tourner(PI)
	await _images(2)
	_verifier(_issues == ["coup_d_oeil"], "la revoir avant la fin : raté %s" % [_issues])
	await _secondes(2.0)


func _tester_le_sol() -> void:
	print("\n-- Le sol n'existe que là où l'on regarde --")
	await _secondes(0.5)
	_verifier(_cases_presentes() == _geste.sol.cases().size(), "hors incantation, tout le sol est là (%d cases)" % _cases_presentes())
	await _debut_d_incantation()
	await _images(3)
	_verifier(_cases_presentes() < _geste.sol.cases().size() * 0.75, "pendant l'incantation, il en manque (%d)" % _cases_presentes())
	_verifier(_joueur.is_on_floor(), "la case sous les pieds reste")
	var derriere: Vector3 = _joueur.global_position - _joueur.devant() * 12.0
	var absente: bool = not _geste.sol.porte(_geste.sol.to_local(derriere))
	await _secondes(2.3)  # dans la tolérance du gong
	await _tourner(PI)
	await _images(3)
	_verifier(absente and _geste.sol.porte(_geste.sol.to_local(derriere)), "le sol de derrière revient dès qu'on le regarde")
	# La caméra est derrière le héros : reculer ne doit jamais faire tomber par surprise.
	_issues.clear()
	var tombe := false
	for i in 40:
		_joueur.global_position -= _joueur.devant() * 0.15
		await _images(1)
		tombe = tombe or not _joueur.is_on_floor()
	_verifier(not tombe and _issues.is_empty(), "courir à reculons : le sol reste sous les pieds %s" % [_issues])
	await _secondes(2.0)


func _tester_reussi() -> void:
	print("\n-- Réussi --")
	_geste.reussites = 0  # l'essai s'arrête à la deuxième
	for fois in 2:
		await _debut_d_incantation()
		var depart: float = _geste.cible.global_position.y
		await _secondes(2.3)
		await _tourner(PI)
		await _secondes(2.5)
		_verifier(_issues.is_empty(), "%d : retourné au gong, 0,2 s d'avance permises" % (fois + 1))
		await _secondes(0.4)
		_verifier(_issues == ["reussi"] and _joueur.is_on_floor(), "%d : réussi, le joueur a son sol %s" % [fois + 1, _issues])
		await _secondes(0.8)
		_verifier(_geste.cible.global_position.y < depart - 3.0, "%d : c'est la cible qui tombe" % (fois + 1))
		if fois == 0:
			await _secondes(2.5)
			_verifier(_visible() and _geste.cible.global_position.y > 600.0, "elle revient devant le joueur")
	await _secondes(3.0)
	_verifier(not _gestes.en_cours() and _joueur.global_position.y < 100.0, "au bout des réussites, l'essai finit et le joueur rentre")
