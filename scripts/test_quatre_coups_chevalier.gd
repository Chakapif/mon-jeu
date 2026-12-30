extends "res://scripts/test_quatre_coups.gd"
## =============================================================================
## test_quatre_coups_chevalier.gd — les touches 2 et 4 du chevalier
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_quatre_coups_chevalier.gd
## Ce que ces deux touches font de plus allumées. La règle commune est dans test_quatre_coups.gd.

const QuatreCoups := preload("res://scripts/quatre_coups.gd")
const TOUR := "combat/2H_Melee_Attack_Spin"


func _lancer() -> void:
	await _ouvrir()
	await _au_niveau(10)
	await _tout_autour()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


# --- Coup brutal ----------------------------------------------------------------------

func _tout_autour() -> void:
	print("\n-- Coup brutal : devant lui, puis tout autour --")
	for cas: Array in [["dague_rouillee", 3.6], ["dague", 3.6], ["epee", 6.0], ["hache", 9.6]]:
		var vus := []
		for allumee in [false, true]:
			await _se_preparer(cas[0])
			for i in 8:  # le premier devant lui, le cinquième dans son dos
				await _poser(Vector3(0.0, 0.0, 5.0).rotated(Vector3.UP, i * TAU / 8.0), 900000)
			await _poser(Vector3(0.0, 0.0, 7.2).rotated(Vector3.UP, TAU / 16.0), 900000)
			if allumee:
				_quatre.allumer()
			_combat.lancer("coup_brutal")
			var geste := String(_joueur.get_node("AnimationPlayer").current_animation)
			var attente := _reste("coup_brutal")
			await _temps(1.2)
			vus.append({"touches": range(9).filter(func(i: int) -> bool: return _perdu(_ennemis[i]) > 0), "perdu": _perdu(_ennemis[0]), "tour": geste == TOUR, "attente": snappedf(attente, 0.1)})
		_verifier(vus[0]["touches"] == [0, 1, 7] and not vus[0]["tour"] and is_equal_approx(vus[0]["attente"], cas[1]), "%s, éteint : ceux de devant, puis %.1f s %s" % [cas[0], cas[1], vus[0]])
		_verifier(vus[1]["touches"] == range(8) and vus[1]["tour"] and absi(vus[1]["perdu"] - 2 * vus[0]["perdu"]) <= 1, "%s, allumé : les huit autour à 5 m, pas celui à 7 m, deux fois plus fort, et il tourne sur lui-même %s" % [cas[0], vus[1]])
	var bulle: String = QuatreCoups.explication(_donnees, Catalogue.obtenir_capacite("coup_brutal"))
	_verifier("tout autour" in bulle and "5,5 m" in bulle, "au survol : « %s »" % bulle)
