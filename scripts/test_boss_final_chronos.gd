extends SceneTree
## =============================================================================
## test_boss_final_chronos.gd — Un arrêt d'image ne prend de temps à personne
## =============================================================================
##   godot --headless --path . -s res://scripts/test_boss_final_chronos.gd
## Sans pas de temps fixe : avec lui, un arrêt ne se verrait pas. Les durées sont donc réelles.
## Le jeu se fige 6 s dans le Néant et dans chacun des cinq mondes : aucun décompte ne saute.
## Puis ce que le joueur en voit : le temps qui reste, et la phrase quand il est fini.

const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const Etape := CombatFinal.Etape
const ARRET_S := 6.0
const PERMIS_S := 0.5  # ce que le jeu a le droit d'avancer autour de l'arrêt

var _joueur: CharacterBody3D
var _boss: CombatFinal
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _pas(nombre: int) -> void:
	for i in nombre:
		await physics_frame
	await process_frame


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	root.get_node("Joueur").reinitialiser()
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
	await _pas(20)
	_boss.essai.commencer()
	for element: String in ReglagesBossFinal.ELEMENTS:
		_boss.aller_a_la_plateforme(element)
		if _boss.etape == Etape.DUEL:
			_boss._dresser_la_barriere()
		if _boss.etape == Etape.BARRIERE:
			_boss._aller_a_la_plateforme()
		await _pas(60)
		_verifier(_boss.etape == Etape.PLATEFORME and _boss.plateforme.element == element, "%s : on y est" % element)
		await _figer(element, _boss.plateforme)
	for etape: Etape in [Etape.A_TERRE, Etape.DERNIER_DUEL]:
		_boss.aller_a_la_phase(6)
		await _pas(10)
		if etape == Etape.A_TERRE:
			_boss._a_terre()
		await _pas(10)
		_verifier(_boss.etape == etape, "le Néant, %s" % Etape.keys()[etape])
		await _figer("le Néant", _boss)
	await _a_l_ecran()
	_boss.arreter()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Tous les nombres à virgule des scripts sous [param racine] : les décomptes en sont.
func _nombres(racine: Node) -> Dictionary:
	var vus := {}
	for noeud: Node in [racine] + racine.find_children("*", "", true, false):
		if noeud.get_script() == null:
			continue
		for champ: Dictionary in noeud.get_property_list():
			if champ["type"] == TYPE_FLOAT and champ["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
				vus[[noeud.get_instance_id(), champ["name"]]] = noeud.get(champ["name"])
	return vus


func _figer(ou: String, racine: Node) -> void:
	var minuterie := create_timer(1000.0, false)          # comme _attendre() et les autres
	var au_pas := create_timer(1000.0, false, true)
	var temoin := [0.0]
	var fondu := create_tween()
	fondu.tween_method(func(part: float) -> void: temoin[0] = part, 0.0, 1000.0, 1000.0)
	await _pas(2)
	var avant := _nombres(racine)
	var chrono := _boss.chrono
	var temps := _boss._temps
	var deja := [minuterie.time_left, au_pas.time_left, temoin[0]]
	var debut := Time.get_ticks_msec()
	OS.delay_msec(int(ARRET_S * 1000.0))
	await process_frame
	await process_frame
	var vrai := (Time.get_ticks_msec() - debut) / 1000.0
	var perdu := maxf(chrono - _boss.chrono if is_finite(chrono) else 0.0, temps - _boss._temps)
	_verifier(vrai >= ARRET_S and perdu <= PERMIS_S, "%s : figé %.1f s, le chrono en a perdu %.2f" % [ou, vrai, perdu])
	var minuteries := maxf(maxf(deja[0] - minuterie.time_left, deja[1] - au_pas.time_left), temoin[0] - deja[2])
	_verifier(minuteries <= PERMIS_S, "%s : les minuteries et les fondus non plus (%.2f s)" % [ou, minuteries])
	var apres := _nombres(racine)
	var sauts := []
	for cle: Array in avant:
		if apres.has(cle) and absf(absf(apres[cle] - avant[cle]) - vrai) < 0.6:
			sauts.append("%s.%s" % [instance_from_id(cle[0]).get_script().resource_path.get_file(), cle[1]])
	_verifier(sauts.is_empty(), "%s : %d nombres suivis, aucun n'a sauté de six secondes %s" % [ou, avant.size(), sauts])
	fondu.kill()


func _a_l_ecran() -> void:
	_boss.aller_a_la_phase(3)
	await _pas(5)
	_verifier(_boss.ecran.temps_affiche() == "", "pendant un duel, aucun décompte")
	_boss._dresser_la_barriere()
	await _pas(5)
	_verifier(_boss.ecran.temps_affiche().ends_with("3:00") or _boss.ecran.temps_affiche().ends_with("2:59"),
		"dès la barrière, le temps se lit : « %s »" % _boss.ecran.temps_affiche())
	_boss._aller_a_la_plateforme()
	await _pas(5)
	_verifier(_boss.ecran.temps_affiche() != "", "dans le monde aussi : « %s »" % _boss.ecran.temps_affiche())
	var calme: Color = _boss.ecran._temps.modulate
	_boss.chrono = 8.05
	await _pas(5)
	_verifier(_boss.ecran._temps.modulate != calme and _boss.ecran._temps.scale.x > 1.0,
		"dans les dix dernières secondes, il change et bat : « %s »" % _boss.ecran.temps_affiche())
	_boss.chrono = 0.05
	await _pas(20)
	_verifier("Trop lent" in _boss.ecran.phrase_affichee(), "fini, une phrase le dit : « %s »" % _boss.ecran.phrase_affichee())
	await create_timer(5.5).timeout
	_verifier(_boss.ecran.phrase_affichee() == "", "puis elle s'efface")
