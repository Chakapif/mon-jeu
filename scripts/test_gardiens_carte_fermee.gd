extends SceneTree
## =============================================================================
## test_gardiens_carte_fermee.gd — Mourir sur les îles, et fermer la carte aussitôt
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_gardiens_carte_fermee.gd
## La mort remet les gardiens à zéro à la fin de l'image, quand elle ne recharge pas
## la carte (système "tout_perdu_a_la_mort" éteint). Si la carte est partie
## entre-temps (jeu fermé pendant la mort), il n'y a plus rien à remettre.

# Les erreurs du moteur ne font échouer un test que si on les relève.
class Erreurs extends Logger:
	var vues: Array = []

	func _log_error(_fonction: String, fichier: String, ligne: int, code: String, raison: String,
			_prevenir: bool, _type: int, _piles: Array[ScriptBacktrace]) -> void:
		vues.append("%s:%d %s %s" % [fichier, ligne, code, raison])


var _echecs := 0
var _scene: Node
var _gardiens: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Gardiens, carte fermée ===")
	var cartes: GDScript = load("res://scripts/cartes.gd")
	change_scene_to_file(cartes.CARTES["essai"]["scene"])
	await scene_changed
	_scene = current_scene
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # sinon la carte se recharge
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	var evenement := _scene.find_child("EvenementManche", true, false)
	if evenement != null:
		evenement.free()
	var ancien := _scene.get_node_or_null("Essais/IlesVolantes")
	if ancien != null:
		ancien.free()
	var iles: Node3D = load("res://scenes/essais/iles_volantes.tscn").instantiate()
	iles.au_chargement = true
	_scene.add_child(iles)
	while not iles.presentes:
		await physics_frame
	for i in 10:
		await physics_frame
	_gardiens = iles.get_node("Gardiens")
	var barriere: Node3D = _gardiens.barrieres[0][0]
	var perso = root.get_node("Joueur").personnage
	var retour := get_first_node_in_group("retour_au_spawn")

	# La carte est là : la mort referme les ponts, sans erreur.
	var erreurs := Erreurs.new()
	OS.add_logger(erreurs)
	barriere.ouvrir(true)
	perso.definir_pv(0)
	retour.terminer_maintenant()
	await process_frame
	await process_frame
	_verifier(barriere.fermee, "mort sur la carte : le pont est refermé")
	_verifier(_des_iles(erreurs).is_empty(), "mort sur la carte : aucune erreur %s" % [_des_iles(erreurs)])

	# La carte part dans la même image.
	perso.restaurer_tout()
	barriere.ouvrir(true)
	await physics_frame
	erreurs.vues.clear()
	perso.definir_pv(0)
	retour.terminer_maintenant()
	root.remove_child(_scene)
	await process_frame
	await process_frame
	_verifier(_des_iles(erreurs).is_empty(), "mort, puis carte fermée : aucune erreur %s" % [_des_iles(erreurs)])
	OS.remove_logger(erreurs)
	_scene.free()

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _des_iles(erreurs: Erreurs) -> Array:
	return erreurs.vues.filter(func(vue: String) -> bool:
		return "barriere_foudre" in vue or "gardiens_iles" in vue or "get_node" in vue)


func _verifier(condition: bool, texte: String) -> void:
	print("  [%s] %s" % ["OK" if condition else "ECHEC", texte])
	if not condition:
		_echecs += 1
