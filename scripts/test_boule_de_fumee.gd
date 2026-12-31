extends SceneTree
## =============================================================================
## test_boule_de_fumee.gd — Dispersion du Tisseombre : rien qu'une fumée, puis le héros revient
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boule_de_fumee.gd
## Le corps disparaît tout à fait et une fumée le suit ; il revient à la fin, si la
## Dispersion est coupée, s'il meurt, s'il quitte la façon ou la carte. Jamais un héros
## resté invisible. Sur la plateforme de banc_combat.gd.

const BancCombat := preload("res://scripts/banc_combat.gd")
const Tisseombre := preload("res://scripts/tisseombre.gd")

var _echecs := 0
var _banc := BancCombat.new()
var _donnees: Node
var _facons: Node
var _t: Node
var _traces: Array = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("=== Boule de fumée ===")
	root.add_child(_banc)
	_donnees = root.get_node("Joueur")
	root.get_node("Debug").ligne_notee.connect(_traces.append)
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	_donnees.relire_donnees()
	await _banc.ouvrir("essai")
	await _jusqu_au_bout()
	await _coupee()
	await _mort()
	await _carte_quittee()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


# Le style pris, dans la forme, la Dispersion lancée : il n'est plus qu'une fumée.
func _disperser() -> Node:
	_facons = _banc.scene.get_node("FaconsDeJouer")
	_t = _facons.get_node("Tisseombre")
	_facons.rendre()
	await _banc.vider("baton")
	var p: Personnage = _donnees.personnage
	p.immortel = false
	p.restaurer_tout()
	_banc.choisir(_banc.poser(Vector3(0.0, 0.0, 8.0)))
	var refus: String = _facons.prendre("tisseombre")
	_verifier(refus == "", "le style se prend %s" % refus)
	await _images(3)
	p.restaurer_tout()
	await _appuyer()
	_verifier(_t.etat == Tisseombre.Etat.FORME, "il entre dans la forme")
	await _images(60)
	_verifier(_banc.combat.lancer(Tisseombre.DISPERSION) and _t.disperse(), "la Dispersion part")
	await _images(3)
	return _t.get_node("Signes/BouleDeFumee")


# Un appui bref sur la touche de la forme, comme au clavier.
func _appuyer() -> void:
	for enfoncee: bool in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = (KEY_1 + _banc.combat._barre().find(Tisseombre.FORME)) as Key
		touche.keycode = touche.physical_keycode
		touche.pressed = enfoncee
		Input.parse_input_event(touche)
		Input.flush_buffered_events()
		await _images(3)


func _knight() -> Node3D:
	return _banc.joueur.get_node("Knight")


# Ce qui se voit encore de lui, en dehors de la fumée.
func _visibles() -> Array:
	return _banc.joueur.find_children("*", "GeometryInstance3D", true, false).filter(func(g: GeometryInstance3D) -> bool:
		return g.is_visible_in_tree() and not (g is CPUParticles3D))


func _jusqu_au_bout() -> void:
	print("\n-- Jusqu'au bout --")
	var avant := await _temps_par_image()
	var boule := await _disperser()
	_verifier(boule != null and boule.est_fumee(), "il n'est plus qu'une fumée")
	_verifier(not _knight().is_visible_in_tree() and _visibles().is_empty(), "rien de son corps, de son arme ni de sa cape : %s" % [_visibles().map(func(g: Node) -> String: return str(_banc.joueur.get_path_to(g)))])
	var fumee: CPUParticles3D = boule._boule
	_verifier(fumee.emitting and not fumee.local_coords, "une fumée qui le suit et traîne derrière lui")
	_verifier(_banc.joueur.get_children().any(func(n: Node) -> bool: return n.has_meta("bouffee")), "le corps se défait en fumée")
	_verifier(_traces.any(func(l: String) -> bool: return "il n'est plus qu'une fumée" in l), "le journal le dit")
	var pendant := await _temps_par_image()
	print("  temps par image (processeur, sans écran) : %.2f ms avant, %.2f ms pendant ; %d bouffées, 1 dessin de plus" % [avant, pendant, fumee.amount])
	_t._disperse = 0.02
	await _images(3)
	_verifier(_knight().is_visible_in_tree() and not boule.est_fumee() and not fumee.emitting, "à la fin, il revient d'un coup")
	_verifier(_traces.any(func(l: String) -> bool: return "il se reforme (fin de la Dispersion)" in l), "le journal dit pourquoi")


func _coupee() -> void:
	print("\n-- Coupée : il rend le style --")
	var boule := await _disperser()
	_verifier(boule.est_fumee(), "fumée")
	_facons.rendre()
	await _images(2)
	_verifier(_knight().is_visible_in_tree(), "il revient quand il quitte la façon")


func _mort() -> void:
	print("\n-- Mort pendant la Dispersion --")
	await _disperser()
	_banc.combat.tuer(true, "un ennemi")
	await _images(3)
	_verifier(_knight().is_visible_in_tree(), "mort, il se voit")
	for i in 1200:
		await physics_frame
		if _donnees.personnage.est_vivant() and not _banc.joueur.get_node("RetourAuSpawn").en_cours():
			break
	_verifier(_donnees.personnage.est_vivant() and _knight().is_visible_in_tree(), "revenu à la vie, il se voit")


func _carte_quittee() -> void:
	print("\n-- Carte quittée pendant la Dispersion --")
	await _disperser()
	await _banc.ouvrir("essai")
	await _images(5)
	_verifier(_knight().is_visible_in_tree(), "sur la carte suivante, il se voit")


# Le temps moyen d'une image, sur une seconde de jeu.
func _temps_par_image() -> float:
	var debut := Time.get_ticks_usec()
	await _images(60)
	return float(Time.get_ticks_usec() - debut) / 60.0 / 1000.0
