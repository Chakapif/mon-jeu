extends SceneTree
## La plateforme suivante du combat final est lue pendant le duel, pas à son ouverture.
##   godot --headless --path . -s res://scripts/test_plateforme_lue_avant.gd
## Code de sortie 1 si un test échoue.

const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const Fantomes := preload("res://scripts/boss_final/ossature/fantomes.gd")
const Etape := CombatFinal.Etape

var _echecs := 0
var _combat: CombatFinal


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _jusqu_a(condition: Callable, images := 3000) -> bool:
	for i in images:
		if condition.call():
			return true
		await process_frame
	return false


func _en_memoire(element: String) -> bool:
	return ResourceLoader.has_cached(CombatFinal.SCENE_PLATEFORME % element) and ResourceLoader.has_cached(Fantomes.CHEMIN % element)


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file("res://scenes/essai.tscn")
	await _jusqu_a(func() -> bool: return current_scene != null and current_scene.is_node_ready())
	for i in 60:
		await process_frame
	_combat = CombatFinal.new()
	current_scene.add_child(_combat)
	_verifier(_combat._lectures.is_empty(), "hors du combat, rien n'est lu")
	_combat.essai.commencer()

	_combat.aller_a_la_phase(1)
	_verifier(_combat.etape == Etape.DUEL and _combat._lectures.keys() == ["air"], "le duel commence : la plateforme de l'air se lit")
	_verifier(await _jusqu_a(func() -> bool: return _combat._lectures["air"].finie()) and _combat.etape == Etape.DUEL, "elle est lue avant la fin du duel")
	_verifier(_en_memoire("air"), "la scène et son fantôme sont en mémoire")
	_verifier(_combat._lectures["air"].attendre() == 0, "l'ouvrir n'attend plus aucune lecture")
	_ouvrir()
	_verifier(_ouverte("air"), "la plateforme de l'air est ouverte")

	_combat.aller_a_la_phase(2)
	_verifier(_combat._lectures.keys() == ["air", "eau"], "phase suivante : l'eau, et l'air n'est pas relu")
	_ouvrir()  # tout de suite, sans laisser finir la lecture
	_verifier(_ouverte("eau") and _combat._lectures["eau"].finie(), "ouverte avant la fin de la lecture : elle est complète quand même")

	_combat.aller_a_la_phase(6)
	_verifier(_combat._lectures.size() == 2, "les cinq éléments posés : plus rien à lire")
	_combat.arreter()
	await process_frame
	_combat.queue_free()

	_combat = CombatFinal.new()
	_combat.mannequins = true
	current_scene.add_child(_combat)
	_combat.essai.commencer()
	_combat.aller_a_la_phase(3)
	_verifier(_combat._lectures.is_empty(), "avec les mannequins, rien n'est lu")
	_combat.arreter()
	await process_frame
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir() -> void:
	_combat.sorcier.personnage.definir_pv(_combat.sorcier.plancher)
	_combat._dresser_la_barriere()
	_combat._aller_a_la_plateforme()


func _ouverte(element: String) -> bool:
	return _combat.etape == Etape.PLATEFORME and _combat.plateforme != null and _combat.plateforme.element == element
