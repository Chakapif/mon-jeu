extends SceneTree
## =============================================================================
## test_cote_modeles.gd — Les modèles choisis pour la côte de la quête 4, sur la vraie carte d'essai
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_cote_modeles.gd
## La carcasse (« Shipwreck », bckface) : posée au pied du phare, au sec, sans le sable du scan,
## un peu enfoncée, légère (30 000 triangles au plus), et le journal le dit. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")

var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _lignes.append(t))
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready():
			break
	var acte: Node = current_scene.get_node_or_null("LieuxActe1b")
	for i in 300:
		if acte != null and acte.pret:
			break
		await process_frame
	_verifier(acte != null and acte.pret, "les lieux des quêtes 4 à 6 sont posés")
	if acte != null and acte.pret:
		_tester_la_carcasse(acte.phare)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tester_la_carcasse(phare: Node3D) -> void:
	print("-- la carcasse dans le sable --")
	var fiche: Dictionary = {}
	for une: Dictionary in phare.reglages["epaves"]:
		if str(une.get("modele", "")).get_file() == "carcasse.glb":
			fiche = une
	_verifier(not fiche.is_empty() and ResourceLoader.exists(str(fiche.get("modele", ""))), "la carcasse est dans les réglages, son modèle existe")
	var epave: Node3D = null
	for n: Node in phare.get_children():
		if n.name.begins_with("Epave") and n.get_child_count() > 0 and n.get_child(0).scene_file_path.get_file() == "carcasse.glb":
			epave = n
	_verifier(epave != null and epave.is_visible_in_tree(), "la carcasse est posée et se voit")
	if epave == null:
		return
	var mailles := epave.find_children("*", "MeshInstance3D", true, false)
	var triangles := 0
	for m: MeshInstance3D in mailles:
		triangles += m.mesh.get_faces().size() / 3
	_verifier(triangles > 10000 and triangles <= 30000, "c'est le scan, pas une coque en planches, et léger (%d triangles)" % triangles)
	var sol: Variant = PlaceDeCombat.terrain(phare, Vector3(epave.global_position.x, 80.0, epave.global_position.z))
	_verifier(sol != null and float(sol) > float(phare.reglages["eau_y"]), "au sec sur la grève (sol %s, eau %.1f)" % [sol, float(phare.reglages["eau_y"])])
	var bas := epave.global_position.y  # le bas de la coque
	_verifier(sol != null and bas < float(sol) - 0.1 and bas > float(sol) - 1.5, "un peu enfoncée dans le sol (bas %.2f, sol %.2f)" % [bas, float(sol) if sol != null else 0.0])
	_verifier(epave.global_basis.y.normalized().dot(Vector3.UP) > cos(deg_to_rad(20.0)), "elle suit la pente de la grève, sans basculer")
	_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with("[histoire] phare : épave") and "carcasse.glb" in l), "au journal : la carcasse posée")
