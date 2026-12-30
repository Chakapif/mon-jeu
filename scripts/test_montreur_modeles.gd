extends SceneTree
## =============================================================================
## test_montreur_modeles.gd — Le montreur : chaque modèle du jeu, et chacun de ses gestes
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_montreur_modeles.gd
## Chaque entrée de data/montrer.json est posée comme dans l'arène. Chaque geste proposé
## dans « Regarder » doit vraiment faire bouger ses os.

const Montrer := preload("res://scripts/montrer.gd")
const Etal := preload("res://scripts/galerie/etal.gd")
const Panneau := preload("res://scripts/galerie/panneau.gd")
const IMAGES := 36           # images laissées à un geste pour bouger
const BOUGE := 0.004         # part de sa taille

var _nb := 0
var _echecs := 0
var _monde: Node3D
var _reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/galerie.json"))


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Les modèles du montreur ===")
	Catalogue.choisir_reglages("essai")
	_monde = Node3D.new()
	root.add_child(_monde)
	for fiche: Dictionary in Montrer.donnees()["modeles"]:
		await _un_modele(fiche)
	Catalogue.choisir_reglages("")
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _un_modele(fiche: Dictionary) -> void:
	var etal: Etal = Etal.new({"numero": "1", "jeu": fiche["id"]})
	_monde.add_child(etal)
	_verifier(etal.poser_du_jeu(), "%s est là" % fiche["id"])
	var figes := []
	var sans_nom := etal.gestes().filter(func(g: String) -> bool: return Panneau.nom_du_geste(g, _reglages) == "")
	_verifier(sans_nom.is_empty(), "%s : ses gestes ont un nom français, sauf %s" % [fiche["id"], sans_nom])
	for geste: String in etal.gestes():
		etal.jouer(geste, true)
		if await _bouge(etal) < BOUGE:
			figes.append(geste)
	if fiche["groupe"] in ["Boss", "Créatures", "Habitants"]:
		_verifier(not etal.gestes().is_empty() and figes.is_empty(), "%s : %d gestes, figés : %s" % [fiche["id"], etal.gestes().size(), figes])
	etal.free()
	await process_frame


# Le plus grand déplacement d'un os, en part de la taille du modèle.
func _bouge(etal: Etal) -> float:
	for i in 14:  # le fondu avec le geste d'avant
		await process_frame
	var avant := _os(etal)
	var plus := 0.0
	for i in IMAGES:
		await process_frame
		if i % 4 == 3:
			var ici := _os(etal)
			for k in ici.size():
				plus = maxf(plus, ici[k].distance_to(avant[k]) / etal.taille)
	return plus


func _os(etal: Etal) -> PackedVector3Array:
	var points := PackedVector3Array()
	for squelette: Skeleton3D in etal.find_children("*", "Skeleton3D", true, false):
		for os in squelette.get_bone_count():
			points.append(squelette.global_transform * squelette.get_bone_global_pose(os).origin)
	return points
