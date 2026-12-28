extends SceneTree
## =============================================================================
## test_ecran_bilan.gd — L'écran de fin de partie et de victoire (Jeanzantest)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ecran_bilan.gd
## L'écran seul. La mort et la victoire jouées sont dans test_vagues_chateau.gd.

const EcranBilan := preload("res://scripts/ecran_bilan.gd")
const Assaut := preload("res://scripts/assaut.gd")

# Tout ce que l'écran laisserait passer au reste du jeu.
class Espion extends Node:
	var vues := 0
	func _unhandled_key_input(_evenement: InputEvent) -> void:
		vues += 1


var _echecs := 0
var _appels := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _attendre(secondes: float) -> void:
	for i in ceili(secondes * 60.0):
		await process_frame


func _touche(code: Key, appuyee: bool) -> void:
	var evenement := InputEventKey.new()
	evenement.physical_keycode = code
	evenement.keycode = code
	evenement.pressed = appuyee
	Input.parse_input_event(evenement)
	await process_frame


func _taper(code: Key) -> void:
	await _touche(code, true)
	await _touche(code, false)


func _bilan(en_plus := {}) -> Dictionary:
	var bilan := {"victoire": false, "vague": 7, "tues": 84, "temps_s": 750.0, "cause": "Squelette guerrier",
		"genre": "foule", "autour": 9, "style": "guerrier", "essai": false, "cethiel_battu": 0, "foule": 15}
	bilan.merge(en_plus, true)
	return bilan


func _ouvrir(bilan: Dictionary, record := {}, moquerie := "Une moquerie.") -> CanvasLayer:
	_appels = 0
	var ecran: CanvasLayer = EcranBilan.new()
	root.add_child(ecran)
	ecran.montrer(bilan, record, moquerie, func() -> void: _appels += 1)
	await process_frame
	return ecran


func _fermer(ecran: CanvasLayer) -> void:
	ecran.queue_free()
	paused = false
	await process_frame


func _lancer() -> void:
	Catalogue.choisir_reglages("essai+jeanzantest")
	await _ce_qu_il_dit()
	await _marteler()
	await _la_souris()
	await _la_victoire()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _ce_qu_il_dit() -> void:
	print("\n-- Ce qu'il dit --")
	var record := {"victoire": false, "vague": 8, "tues": 101, "temps_s": 842.0, "foule": 22}
	var ecran := await _ouvrir(_bilan(), record)
	var texte: String = ecran.texte()
	for attendu in ["VAGUE 7", "Tué par : une foule de 9 squelettes", "Ennemis tués : 84", "Temps : 12 min 30",
			"Meilleur coup de foule : 15", "Record : vague 8, 101 ennemis, 14 min 02", "Coup de foule : 22", "Une moquerie."]:
		_verifier(attendu in texte, attendu)
	_verifier(not "Nouveau record" in texte and not "essai" in texte and not "Cethiel" in texte, "rien de trop")
	await _fermer(ecran)
	for cas in [
			[{"genre": "dragon", "cause": "souffle de Cethiel", "autour": 0}, "Tué par : souffle de Cethiel", "autour"],
			[{"genre": "dragon", "cause": "souffle de Cethiel", "autour": 3}, "Tué par : souffle de Cethiel, avec 3 squelettes autour de toi", "foule de"],
			[{"genre": "seul", "cause": "Squelette hache", "autour": 1}, "Tué par : Squelette hache", "autour"],
			[{"genre": "", "cause": "", "autour": 0}, "Tué par : on ne sait pas quoi", "foule de"],
			[{"genre": "chateau", "cause": "chute du château", "autour": 12}, "Le château est tombé", "Tué par"],
			[{"vague": 0}, "AVANT LA PREMIÈRE VAGUE", "VAGUE 0"],
			[{"essai": true}, "Partie d'essai : pas de record", "Nouveau record"],
			[{"cethiel_battu": 1}, "Cethiel vaincu", "fois"],
			[{"cethiel_battu": 3}, "Cethiel vaincu 3 fois", "zzz"],
			[{"foule": 0}, "Ennemis tués : 84", "coup de foule"],
			[{"temps_s": 42.0}, "Temps : 42 s", "min"],
			[{"temps_s": 5025.0}, "Temps : 1 h 23", "min"]]:
		ecran = await _ouvrir(_bilan(cas[0]))
		_verifier(cas[1] in ecran.texte() and not cas[2] in ecran.texte(), cas[1])
		await _fermer(ecran)
	ecran = await _ouvrir(_bilan({"vague": 9}), record)
	_verifier("Nouveau record !" in ecran.texte() and not "Record : vague 8" in ecran.texte(), "vague 9 contre 8 : nouveau record")
	await _fermer(ecran)
	ecran = await _ouvrir(_bilan({"vague": 9, "essai": true}), record)
	_verifier(not "Nouveau record" in ecran.texte() and "Record : vague 8" in ecran.texte(), "une partie d'essai ne bat rien")
	await _fermer(ecran)


func _marteler() -> void:
	print("\n-- Marteler ne ferme rien --")
	var espion := Espion.new()
	root.add_child(espion)
	var ecran := await _ouvrir(_bilan())
	_verifier(ecran.est_ouvert() and not paused, "ouvert, et le jeu continue derrière")
	for i in 25:
		await _taper([KEY_ENTER, KEY_SPACE, KEY_1][i % 3])
	_verifier(ecran.est_ouvert() and _appels == 0, "25 touches en moins d'une seconde : il reste")
	await _touche(KEY_ENTER, true)
	await _attendre(2.0)
	_verifier(ecran.est_ouvert() and _appels == 0, "Entrée tenue : il reste")
	await _touche(KEY_ENTER, false)
	await _attendre(0.4)
	await _taper(KEY_ENTER)
	_verifier(ecran.est_ouvert(), "relâchée 0,4 s seulement : il reste")
	await _attendre(1.0)
	for code in [KEY_ESCAPE, KEY_SPACE, KEY_1, KEY_6, KEY_R]:
		await _taper(code)
		await _attendre(0.9)
	_verifier(ecran.est_ouvert() and _appels == 0 and espion.vues == 0, "Échap, Espace, 1, 6 et R : rien, et rien ne passe au jeu")
	await _taper(KEY_ENTER)
	_verifier(not ecran.est_ouvert() and _appels == 1, "Entrée, au calme : il se ferme, une fois")
	await _taper(KEY_ENTER)
	_verifier(_appels == 1 and espion.vues > 0, "une seconde Entrée ne recommence rien, et les touches reviennent au jeu")
	espion.queue_free()
	await _fermer(ecran)


func _la_souris() -> void:
	print("\n-- À la souris --")
	var ecran := await _ouvrir(_bilan())
	var bouton: Button = ecran.find_child("Action", true, false)
	_verifier(bouton.text == "Recommencer" and bouton.focus_mode == Control.FOCUS_NONE, "un bouton, sans la barre d'espace")
	await _attendre(0.5)
	_verifier(bouton.mouse_filter == Control.MOUSE_FILTER_IGNORE, "sourd pendant la première seconde")
	await _attendre(0.7)
	_verifier(bouton.mouse_filter == Control.MOUSE_FILTER_STOP, "puis il répond")
	bouton.pressed.emit()
	await process_frame
	_verifier(not ecran.est_ouvert() and _appels == 1, "cliqué : fermé")
	await _fermer(ecran)


func _la_victoire() -> void:
	print("\n-- La victoire --")
	var ecran := await _ouvrir(_bilan({"victoire": true, "vague": 10, "tues": 223, "temps_s": 1200.0, "cethiel_battu": 1}))
	var bouton: Button = ecran.find_child("Action", true, false)
	_verifier("VICTOIRE" in ecran.texte() and not "Tué par" in ecran.texte() and bouton.text == "Continuer", "VICTOIRE, et « Continuer »")
	_verifier(paused, "le jeu est en pause devant elle")
	await _attendre(1.2)
	bouton.pressed.emit()
	await process_frame
	_verifier(not paused and _appels == 1, "« Continuer » : il repart")
	await _fermer(ecran)
