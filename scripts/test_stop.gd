extends SceneTree
## =============================================================================
## test_stop.gd — /stop arrête tout, et le même combat repart comme neuf
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_stop.gd

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const PRES_M := 60.0  # l'abri le plus proche peut être un peu plus loin

var _echecs := 0
var _heros: CharacterBody3D
var _joueur: Node


func _initialize() -> void:
	# Une erreur de script arrête _lancer() sans fermer Godot : sans ceci, il tournerait sans fin.
	create_timer(400.0, true, false, true).timeout.connect(func() -> void:
		print("  [ECHEC] pas fini en 400 s : une erreur de script plus haut ?")
		quit(1))
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _jusqu_a(condition: Callable, images := 900) -> bool:
	for i in images:
		if condition.call():
			return true
		await physics_frame
	return false


func _duel() -> Node:
	return get_first_node_in_group("duel_dragons")


func _essai_des_dragons() -> bool:
	return _duel() != null and _duel().is_in_group("essai_en_cours")


func _affaires() -> String:
	return JSON.stringify([_joueur.inventaire.cases(), _joueur.inventaire.pieces, _joueur.personnage.obtenir_niveau(),
		_joueur.personnage.equipement.vers_dictionnaire()])


# Plus rien ne tourne, et le héros est debout, au sol, avec ses affaires.
func _tout_est_propre(quoi: String, avant: String) -> void:
	await _images(60)
	var vagues := get_first_node_in_group("vagues")
	var final := get_first_node_in_group("boss_final")
	_verifier(not vagues.en_cours() and get_nodes_in_group("essai_en_cours").is_empty() and (final == null or not final.en_cours()),
		"%s : plus rien ne tourne" % quoi)
	_verifier(get_nodes_in_group("murs_de_feu").filter(func(m: Node) -> bool: return m.is_inside_tree()).is_empty()
		and (_duel() == null or not _duel().mene()), "%s : ni mur de feu, ni dragon qui se bat" % quoi)
	_verifier(get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return String(e.get_meta("origine", "")).begins_with("vague") or e.get_meta("origine", "") in ["appelé par une action d'essai", "/infernal"]).is_empty(),
		"%s : ni ennemi de la vague, ni corps" % quoi)
	_verifier(_affaires() == avant and _joueur.personnage.est_vivant(), "%s : rien de perdu, rien de gagné" % quoi)
	var vol := _heros.get_node("VolPlane")
	_verifier(not vol.actif() and await _jusqu_a(func() -> bool: return _heros.is_on_floor(), 300), "%s : le héros est au sol" % quoi)


func _arreter_en_vol() -> void:
	print("\n-- Dragons, héros en vol --")
	Commandes.executer("/dragons vol")
	_verifier(await _jusqu_a(func() -> bool: return _essai_des_dragons() and _heros.global_position.y > 20.0), "le héros est en haut des îles")
	await _images(60)
	_heros.get_node("VolPlane").decoller({}, true, "un test")
	await _images(90)
	_verifier(_heros.get_node("VolPlane").actif() and not _heros.is_on_floor(), "il vole")
	# « /dragons vol » fait mourir Cethiel et donne sa récompense : elle vient de lui, pas de /stop.
	var affaires := _affaires()
	print("  ", Commandes.executer("/stop"))
	await _tout_est_propre("en vol", affaires)


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("boss_final", true)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _jusqu_a(func() -> bool: return current_scene != null and current_scene.is_node_ready())
	await _images(120)
	_joueur = root.get_node("Joueur")
	_joueur.personnage.immortel = true  # l'essai porte sur l'arrêt, pas sur le combat
	_heros = get_first_node_in_group("joueur")
	_verifier(Commandes.executer("/stop") == "Rien à arrêter.", "rien ne tourne : il le dit")

	# Le combat à deux des dragons n'est pas encore partout : sans lui, il n'y a rien à arrêter.
	var dragons := Commandes.existe("dragons")
	if not dragons:
		print("\n-- Dragons : pas de /dragons dans cette version, non essayé --")
	for tour in 2 if dragons else 0:
		print("\n-- Dragons au sol, %s --" % ("la première fois" if tour == 0 else "relancés"))
		var place := _heros.global_position
		var avant := _affaires()
		Commandes.executer("/dragons 1")
		_verifier(await _jusqu_a(func() -> bool: return _essai_des_dragons() and _duel().mene()), "ils se battent")
		var cethiel: Node3D = _duel().cethiel
		_verifier(cethiel.personnage.obtenir_pv() == cethiel.pv_max, "Cethiel a toute sa vie")
		await _images(240)
		var dit := Commandes.executer("/stop")
		_verifier("dragons" in dit, dit)
		await _tout_est_propre("dragons", avant)
		_verifier(_heros.global_position.distance_to(place) < PRES_M, "le héros est revenu (%.0f m)" % _heros.global_position.distance_to(place))

	var affaires := ""
	if dragons:
		await _arreter_en_vol()

	print("\n-- Vagues --")
	for numero: int in [3, 10, 10]:
		var ici := _heros.global_position
		affaires = _affaires()
		Commandes.executer("/vague %d" % numero)
		await _images(700)
		_verifier(get_first_node_in_group("vagues").en_cours(), "la vague %d est lancée" % numero)
		var dit := Commandes.executer("/stop")
		_verifier("la vague %d" % numero in dit, dit)
		await _tout_est_propre("vague %d" % numero, affaires)
		_verifier(_heros.global_position.distance_to(ici) < PRES_M, "le héros est resté là")

	print("\n-- Ennemis appelés, météorite --")
	affaires = _affaires()
	Commandes.executer("/ennemis_appeler squelette_guerrier 2")
	Commandes.executer("/meteorite")
	Commandes.executer("/infernal")
	await _images(5)
	var fini := Commandes.executer("/stop")
	_verifier("2 ennemis appelés" in fini and "2 météorites" in fini, fini)
	await _images(300)
	await _tout_est_propre("appelés", affaires)

	print("\n-- Le gobelin voleur --")
	var ruse := get_first_node_in_group("gobelin_voleur")
	print("  ", Commandes.executer("/voleur"))
	if is_instance_valid(ruse.voleur):
		fini = Commandes.executer("/stop")
		_verifier("voleur continue" in fini and is_instance_valid(ruse.voleur), fini)
		ruse.voleur.queue_free()
		await _images(5)
	else:
		print("  pas la place pour lui ici : non essayé")

	print("\n-- Combat contre Sauron, en essai --")
	for tour in 2:
		var ici := _heros.global_position
		affaires = _affaires()
		print("  ", Commandes.executer("/phase 1"))
		_verifier(await _jusqu_a(func() -> bool: return get_first_node_in_group("boss_final").en_cours()), "le combat est lancé")
		await _images(300)
		var dit := Commandes.executer("/stop")
		_verifier("le Sorcier" in dit, dit)
		await _tout_est_propre("Sauron", affaires)
		_verifier(_heros.global_position.distance_to(ici) < PRES_M, "le héros est revenu (%.0f m)" % _heros.global_position.distance_to(ici))
	_verifier(Commandes.executer("/stop") == "Rien à arrêter.", "et plus rien à arrêter")
	print("\n-- Le vrai combat --")
	Commandes.executer("/phase 1")
	var final := get_first_node_in_group("boss_final")
	await _jusqu_a(func() -> bool: return final.en_cours())
	final.essai.en_essai = false  # comme si le héros y était entré pour de vrai
	fini = Commandes.executer("/stop")
	_verifier("vrai combat" in fini and "en gagnant ou en mourant" in fini and final.en_cours(), "il continue, et le chat dit comment en sortir")
	final.essai.en_essai = true
	Commandes.executer("/stop")
	await _images(60)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
