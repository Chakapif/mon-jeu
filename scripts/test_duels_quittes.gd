extends SceneTree
## =============================================================================
## test_duels_quittes.gd — Quitter le lieu d'un duel remet son boss à neuf
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_duels_quittes.gd
## Benkei et Talos, blessés à moitié en plein duel : le héros s'en va, revient, et la vie est relue. Se
## soigner dehors ne permet pas de les user petit à petit. Fabriqué : la blessure est posée à la main, et
## le héros part par le voyage lui-même (le portail est fermé pendant un duel). Code 1 si échec.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Quitter un duel ===")
	change_scene_to_file("res://scenes/essai.tscn")
	while current_scene == null or current_scene.scene_file_path != "res://scenes/essai.tscn":
		await process_frame
	await _pas(60)
	for lieu: String in ["pont_des_sabres", "labyrinthe"]:
		await _duel(lieu)
	print("RÉSULTAT : %s" % ("SUCCÈS" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _pas(combien: int) -> void:
	for i in combien:
		await physics_frame


func _attendre(condition: Callable, secondes: float) -> bool:
	for i in int(secondes * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _passage() -> Node:
	return PassageMonde.de(current_scene.get_node("Player"))


func _aller(lieu: String) -> Node:
	Commandes.executer("/monde " + lieu)
	var passage := _passage()
	_verifier(await _attendre(func() -> bool: return passage.ailleurs() and not passage._en_route, 40.0), "arrivé : %s" % lieu)
	return passage.monde.combat


func _part(boss: Node) -> float:
	return float(boss.cible.personnage.obtenir_pv()) / boss.cible.personnage.obtenir_pv_max()


func _duel(lieu: String) -> void:
	print("\n-- %s --" % lieu)
	var boss: Node = await _aller(lieu)
	if boss.has_method("recommencer"):
		boss.recommencer()
	else:
		boss.commencer()
	await _pas(120)
	boss.cible.personnage.definir_pv(roundi(boss.cible.personnage.obtenir_pv_max() * 0.5))
	await _pas(30)
	_verifier(not boss.get_parent().retour_permis() and _part(boss) < 0.6, "en plein duel, blessé : %d %%, le portail est fermé" % roundi(_part(boss) * 100.0))
	var passage := _passage()
	passage.revenir(current_scene.get_node("Player"))
	_verifier(await _attendre(func() -> bool: return not passage.ailleurs() and not passage._en_route, 20.0), "le héros est sorti")
	await _pas(120)
	boss = await _aller(lieu)
	await _pas(60)
	_verifier(_part(boss) == 1.0, "revenu : il a %d %% de sa vie" % roundi(_part(boss) * 100.0))
	Commandes.executer("/monde")
	await _attendre(func() -> bool: return not passage.ailleurs() and not passage._en_route, 20.0)
	await _pas(60)
