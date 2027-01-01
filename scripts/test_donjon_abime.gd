extends "res://scripts/test_vagues_chateau.gd"
## =============================================================================
## test_donjon_abime.gd — Le donjon fume, puis brûle, puis redevient propre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_donjon_abime.gd

const DonjonAbime := preload("res://scripts/donjon_abime.gd")

var _abime: Node3D


func _lancer() -> void:
	await _ouvrir_la_carte()
	_abime = _vagues.get_node_or_null("DonjonAbime")
	_verifier(_abime != null, "le donjon peut s'abîmer")
	if _abime != null:
		await _il_s_abime()
		await _il_se_repare()
		await _en_rouvrant()
		_sans_lumiere()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _a(vie: float) -> void:
	_joueur.assaut.vie = vie
	await _secondes(0.1)


func _fument(donjon := _abime) -> int:
	return donjon.fumees.filter(func(f: CPUParticles3D) -> bool: return f.emitting).size()


func _brulent(donjon := _abime) -> int:
	return donjon.flammes.filter(func(f: Node3D) -> bool: return f.allumee).size()


func _il_s_abime() -> void:
	print("\n-- Il s'abîme --")
	_verifier(_abime.global_position.distance_to(Vector3(105.0, 0.0, 0.0)) < 0.1 and _abime.fumees.size() >= 3 and _abime.flammes.size() >= 6,
		"%d fumées et %d feux prêts sur le donjon" % [_abime.fumees.size(), _abime.flammes.size()])
	for cas in [[1.0, false, false], [0.6, false, false], [0.59, true, false], [0.31, true, false], [0.29, true, true], [0.01, true, true]]:
		await _a(cas[0])
		_verifier((_fument() == _abime.fumees.size()) == cas[1] and (_brulent() == _abime.flammes.size()) == cas[2] and (cas[1] or _fument() == 0) and (cas[2] or _brulent() == 0),
			"à %d %% : %d fumées, %d feux" % [roundi(cas[0] * 100.0), _fument(), _brulent()])


func _il_se_repare() -> void:
	print("\n-- Il se répare --")
	await _a(0.2)
	_joueur.assaut.soigner(0.25)
	await _secondes(0.1)
	_verifier(_brulent() == 0 and _fument() > 0, "réparé de 20 à 45 % : les feux s'éteignent, il fume encore")
	_joueur.assaut.soigner(0.25)
	await _secondes(0.1)
	_verifier(_fument() == 0, "à 70 % : plus rien")
	await _a(0.2)
	_joueur.assaut.nouvelle_partie()
	await _a(_joueur.assaut.vie)
	_verifier(_fument() + _brulent() == 0, "une partie neuve : un donjon propre")


func _en_rouvrant() -> void:
	print("\n-- En rouvrant une partie --")
	_joueur.assaut.vie = 0.2
	var autre := DonjonAbime.new(_joueur.assaut)
	_vagues.add_child(autre)
	await _secondes(0.1)
	_verifier(_brulent(autre) == autre.flammes.size() and _fument(autre) == autre.fumees.size(), "quitté à 20 %, il brûle dès l'ouverture")
	autre.queue_free()
	await _a(1.0)


func _sans_lumiere() -> void:
	print("\n-- Sans lumière en plus --")
	_verifier(_abime.find_children("*", "Light3D", true, false).is_empty(), "aucune lampe")
	var grains := 0
	for jet in _abime.find_children("*", "CPUParticles3D", true, false):
		grains += jet.amount
	_verifier(grains < 150, "%d images de fumée et de feu au plus" % grains)
