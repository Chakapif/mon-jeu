extends SceneTree
## =============================================================================
## test_boss_final_chutes.gd — Tomber hors de l'arène, dans les cinq mondes du combat final
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_chutes.gd
## Jeté à côté, puis loin dessous : le héros revient toujours dans l'arène, ou il est mort. Avec
## et sans /immortel, et c'est au journal. La dalle de Sauron : test_boss_final_ossature.gd.

const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Etape := CombatFinal.Etape
const LOIN := {"à côté": Vector3(70.0, -30.0, 0.0), "loin dessous": Vector3(20.0, -240.0, 20.0)}

var _joueur: CharacterBody3D
var _personnage: Personnage
var _boss: CombatFinal
var _notees: Array[String] = []
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _secondes(duree: float) -> void:
	for i in roundi(duree * 60.0):
		await physics_frame


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	root.get_node("Joueur").reinitialiser()
	_personnage = root.get_node("Joueur").personnage
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if "] chute " in ligne:
			_notees.append(ligne.get_slice("] chute ", 1)))
	var monde := Node3D.new()
	root.add_child(monde)
	current_scene = monde
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = WorldBoundaryShape3D.new()
	sol.add_child(forme)
	monde.add_child(sol)
	_joueur = load("res://scenes/player.tscn").instantiate()
	monde.add_child(_joueur)
	_boss = CombatFinal.new()
	monde.add_child(_boss)
	await _secondes(0.3)
	for element: String in ReglagesBossFinal.ELEMENTS:
		for immortel: bool in [false, true]:
			await _tomber(element, immortel)
	_personnage.immortel = false
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Le vrai combat, pas un essai : un essai a son propre plancher de vie.
func _tomber(element: String, immortel: bool) -> void:
	_personnage.immortel = false
	_personnage.restaurer_tout()
	_boss.entrer()
	_boss.aller_a_la_plateforme(element)
	_boss._dresser_la_barriere()
	_boss._aller_a_la_plateforme()
	await _secondes(4.0)
	_personnage.immortel = immortel
	var nom := "%s, %s" % [element, "/immortel" if immortel else "sans /immortel"]
	_verifier(_boss.etape == Etape.PLATEFORME and not _boss.essai.en_essai, "%s : on y est" % nom)
	for ou: String in LOIN:
		if not _boss.en_cours():
			break
		_personnage.restaurer_tout()
		_notees.clear()
		OutilsJoueur.poser(_joueur, _boss.plateforme.global_transform.translated(LOIN[ou]))
		await _secondes(8.0)
		var ecart: float = _joueur.global_position.distance_to(_boss.plateforme.global_position) if _boss.plateforme != null else INF
		_verifier(not _personnage.est_vivant() or ecart < 130.0, "%s, jeté %s : %s, à %.0f m du milieu, vie %d" % [
			nom, ou, "vivant" if _personnage.est_vivant() else "mort", ecart, _personnage.obtenir_pv()])
		print("    journal : ", _notees)
	if _boss.en_cours():
		_boss.arreter()
	await _secondes(1.0)
