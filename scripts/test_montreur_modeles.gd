extends SceneTree
## =============================================================================
## test_montreur_modeles.gd — Le montreur : chaque modèle du jeu, et chacun de ses gestes
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_montreur_modeles.gd
## Chaque entrée de data/montrer.json est posée comme dans l'arène. Chaque geste proposé
## dans « Regarder » doit vraiment faire bouger ses os. Et chaque corps doit être celui du
## jeu, à la même taille : on pose les deux et on compare.

const Montrer := preload("res://scripts/montrer.gd")
const Etal := preload("res://scripts/galerie/etal.gd")
const Panneau := preload("res://scripts/galerie/panneau.gd")
const Realistes := preload("res://scripts/gardiens_realistes.gd")
const SOURCES := ["boss", "dragon", "pnj", "loup", "corps", "montre", "objet", "decor", "scene"]
## Un ennemi qui a sa propre scène ; les autres : ennemi.tscn, ou pnj_amical.tscn.
const SCENES := {"infernal": "res://scenes/infernal.tscn", "elephant_guerre": "res://scenes/elephant_guerre.tscn",
	"gobelin_voleur": "res://scenes/gobelin_voleur.tscn"}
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
	root.get_node("Joueur").reinitialiser()
	_monde = Node3D.new()
	root.add_child(_monde)
	var heros: Node3D = load("res://scenes/player.tscn").instantiate()  # le loup le cherche
	heros.position.x = 500.0
	heros.process_mode = Node.PROCESS_MODE_DISABLED
	_monde.add_child(heros)
	for fiche: Dictionary in Montrer.donnees()["modeles"]:
		_verifier(_dit_ou_le_prendre(fiche), "%s : la ligne dit où le jeu le prend, sans écrire de fichier" % fiche["id"])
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
	var auteur := str(etal.candidat.get("auteur", ""))
	_verifier(auteur != "" and not "/" in auteur and not ".md" in auteur, "%s : l'auteur est un nom, pas un fichier : « %s »" % [fiche["id"], auteur])
	var vrai := _celui_du_jeu(fiche)
	if vrai != null:
		var montre := _corps(etal)
		var fichiers := [montre.scene_file_path, _corps(vrai).scene_file_path]
		var tailles := [montre.global_basis.get_scale().y, _corps(vrai).global_basis.get_scale().y]
		_verifier(fichiers[0] == fichiers[1] and is_equal_approx(tailles[0], tailles[1]),
			"%s : le corps du jeu, %s, à sa taille %s" % [fiche["id"], fichiers, tailles])
		vrai.free()
	var figes := []
	var sans_nom := etal.gestes().filter(func(g: String) -> bool: return Panneau.nom_du_geste(g, _reglages) == "")
	_verifier(sans_nom.is_empty(), "%s : ses gestes ont un nom français, sauf %s" % [fiche["id"], sans_nom])
	for geste: String in etal.gestes():
		etal.jouer(geste, true)
		if await _bouge(etal) < BOUGE:
			figes.append(geste)
	if fiche["theme"] != "Armes et objets":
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


# --- Le même que dans le jeu ------------------------------------------------------------------

func _dit_ou_le_prendre(fiche: Dictionary) -> bool:
	var reste := fiche.duplicate()
	reste.erase("credits")
	return SOURCES.filter(func(source: String) -> bool: return reste.has(source)).size() == 1 \
		and not "res://assets" in JSON.stringify(reste)


# Le premier morceau venu d'un fichier de modèle.
func _corps(ou: Node) -> Node3D:
	for porteur: Node in [ou] + ou.find_children("*", "CharacterBody3D", true, false):
		if "modele_racine" in porteur:
			return porteur.modele_racine.get_child(0)
	for noeud: Node3D in ou.find_children("*", "Node3D", true, false):
		if noeud.scene_file_path.get_extension() == "glb" or not noeud.scene_file_path.is_empty() \
				and not noeud.find_children("*", "Skeleton3D", true, false).is_empty():
			return noeud
	return null


# Le vrai, posé par ses propres scripts ; null pour ce qui n'a pas d'autre corps que sa fiche.
# Les deux dragons, sur la vraie carte : test_montrer.gd.
func _celui_du_jeu(fiche: Dictionary) -> Node3D:
	var vrai: Node3D = null
	if fiche.has("loup"):
		vrai = load("res://scripts/loup.gd").new()
	elif fiche.has("corps"):
		vrai = load("res://scripts/sorcier_roi.gd").new()
	elif fiche.has("pnj"):
		var id: String = fiche["pnj"]
		var gardien := not Realistes.entree(id).is_empty()
		var amical: bool = not gardien and Catalogue.obtenir_pnj(id)["attitude"] == "amical"
		vrai = load("res://scenes/pnj_amical.tscn" if amical else SCENES.get(id, "res://scenes/ennemi.tscn")).instantiate()
		if gardien:
			vrai.set_script(load("res://scripts/gardien_realiste.gd"))
			var iles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/gardiens_iles.json"))
			vrai.reglage = Realistes.monstres(iles["monstres"])[id]
		vrai.id_pnj = id
	if vrai == null:
		return null
	vrai.process_mode = Node.PROCESS_MODE_DISABLED
	_monde.add_child(vrai)
	return vrai
