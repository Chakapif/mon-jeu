extends "res://scripts/test_horloge_du_monde.gd"
## =============================================================================
## test_chateau_pendant_un_voyage.gd — Le héros dans un autre monde, le château n'est pas attaqué
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_chateau_pendant_un_voyage.gd
## Derrière un portail, l'horloge du monde s'arrête : aucune vague ne commence, et celle qui était
## là attend. Revenu, elle reprend. L'horloge bat toute seule, comme en jeu. Fabriqué : l'heure de la
## vague est avancée, et le héros passe par la fonction du portail. Code 1 si échec.

const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const AILLEURS := "gnipa"
const LONGTEMPS_S := 90.0
const FAITES := 11


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	_dragons_a_leur_heure = false
	await _rouvrir()
	Horloge.imposee = 1
	var fiche: Dictionary = _horloge.memoire["evenements"]["vagues"]

	print("\n-- Entre deux vagues --")
	_placer(DEVANT)
	await _secondes(2.0)
	_verifier(_horloge.etat("vagues") == Horloge.ATTENTE, "aucune vague")
	fiche["quand_s"] = float(_horloge.memoire["temps_s"]) + float(_horloge.reglages["evenements"]["vagues"]["signes_s"]) + 10.0
	_horloge.memoire["repit_s"] = 0.0
	await _partir()
	var heure := float(_horloge.memoire["temps_s"])
	await _secondes(LONGTEMPS_S)
	_verifier(is_equal_approx(heure, float(_horloge.memoire["temps_s"])), "%.0f s ailleurs : l'horloge n'a pas bougé" % LONGTEMPS_S)
	_verifier(_horloge.etat("vagues") == Horloge.ATTENTE, "aucune vague n'a commencé")
	await _revenir()
	_verifier(await _jusqu_au(func() -> bool: return _horloge.etat("vagues") == Horloge.SIGNES, 30.0), "revenu, la vague s'annonce à son heure")

	print("\n-- Pendant une vague --")
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.LA, 200.0)
	_seule._garde["intention"] = "porte"
	_placer(LOIN)  # loin d'elle : elle marche, puis frappe le château, sans ennemi en scène
	await _secondes(float(Catalogue.reglages_horloge()["vague"]["marche_s"]) + 20.0)
	var coups := _coups()
	_verifier(coups > 0, "elle frappe le château (%d coup(s))" % coups)
	await _partir()
	coups = _coups()
	await _secondes(LONGTEMPS_S)
	_verifier(_coups() == coups, "%.0f s ailleurs : pas un coup de plus" % LONGTEMPS_S)
	_verifier(_horloge.etat("vagues") == Horloge.LA, "elle attend son retour")
	await _revenir()
	_placer(LOIN)
	_verifier(await _jusqu_au(func() -> bool: return _coups() > coups or _horloge.etat("vagues") != Horloge.LA, 60.0), "revenu, elle reprend (%d coup(s))" % _coups())
	_verifier(_nb >= FAITES - 1, "tout a été vérifié : %d sur %d" % [_nb + 1, FAITES])
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


func _jusqu_au(quand: Callable, max_s: float) -> bool:
	for i in ceili(max_s * 2.0):
		if quand.call():
			return true
		await _secondes(0.5)
	return quand.call()


func _coups() -> int:
	return int(_seule._garde.get("coups", 0))


func _partir() -> void:
	var passage := PassageMonde.de(_corps)
	passage.partir(_corps, AILLEURS)
	_verifier(await _jusqu_au(func() -> bool: return passage.ailleurs(), 30.0), "le héros est dans un autre monde")
	await _secondes(1.0)


func _revenir() -> void:
	var passage := PassageMonde.de(_corps)
	passage.revenir(_corps)
	await _jusqu_au(func() -> bool: return not passage.ailleurs(), 20.0)
	await _secondes(1.0)
