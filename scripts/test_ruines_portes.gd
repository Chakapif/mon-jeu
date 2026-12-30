extends SceneTree
## =============================================================================
## test_ruines_portes.gd — Les ruines sous la neige (quête 8) : les vrais modèles à la porte
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ruines_portes.gd
## Les ruines de la fiche, posées sur un sol plat. Chaque modèle nommé de la fiche est là et
## a son ligne au journal ; à la porte, plus aucune des pierres d'avant (colonnes et blocs) ;
## les murs qu'on ne voit pas tiennent leur place ; la porte fermée barre le seuil, ouverte
## elle le laisse libre, de part en part.

const Ruines := preload("res://scripts/histoire/acte2a/ruines_sous_la_neige.gd")
const FICHE := "res://scripts/bdd/data/essai/histoire/08_le_chien_de_la_porte.json"
const ANCIENNES := ["res://assets/boss_final/ver/colonne_a.glb", "res://assets/boss_final/ver/colonne_b.glb", "res://assets/nature/bloc_a.glb"]
const PORTE_X := 3.8     # m : la porte, de part et d'autre du milieu
const PORTE_Z := 1.6

var _echecs := 0
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print("[OK] " if condition else "[ECHEC] ", texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("=== Test des portes des ruines sous la neige ===")
	root.get_node("/root/Debug").ligne_notee.connect(func(t: String) -> void: _journal.append(t))
	var fiche: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string(FICHE)) as Dictionary)["ruines"]
	fiche["x"] = 0.0
	fiche["z"] = 0.0
	var carte := Node3D.new()
	carte.name = "Carte"
	root.add_child(carte)
	var sol := StaticBody3D.new()
	var plat := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(200.0, 2.0, 200.0)
	plat.shape = boite
	plat.position.y = -1.0
	sol.add_child(plat)
	carte.add_child(sol)
	await physics_frame
	await physics_frame
	var ruines := Ruines.poser(carte, fiche)
	await physics_frame
	await physics_frame

	# Les modèles nommés : là, vus, au journal.
	var nommes := (fiche["pierres"] as Array).filter(func(p: Dictionary) -> bool: return p.has("nom") and p.has("modele"))
	_verifier(not nommes.is_empty(), "la fiche a des modèles nommés : %s" % ", ".join(nommes.map(func(p: Dictionary) -> String: return p["nom"])))
	for p: Dictionary in nommes:
		var noeud := ruines.get_node_or_null(str(p["nom"])) as Node3D
		var vus := [] if noeud == null else noeud.find_children("*", "MeshInstance3D", true, false)
		_verifier(not vus.is_empty(), "%s est là, %d morceaux vus (%s)" % [p["nom"], vus.size(), p["modele"]])
		if p.has("journal"):
			_verifier(_journal.any(func(t: String) -> bool: return t.contains("ruines : %s posée" % p["journal"])), "au journal : « ruines : %s posée »" % p["journal"])
		if noeud != null:
			var taille: Vector3 = noeud.get_meta("taille") * noeud.scale
			_verifier(taille.y > 2.0 and taille.y < 12.0, "%s : %.1f m de haut, %.1f × %.1f m au sol" % [p["nom"], taille.y, taille.x, taille.z])

	# À la porte, plus rien d'avant.
	var anciennes := 0
	for p: Dictionary in fiche["pierres"]:
		if str(p.get("modele", "")) in ANCIENNES and absf(float(p.get("x", 0.0))) < PORTE_X and absf(float(p.get("z", 0.0))) < PORTE_Z:
			anciennes += 1
	_verifier(anciennes == 0, "à la porte, aucune colonne ni bloc d'avant dans la fiche (%d)" % anciennes)
	var vues := ruines.get_children().filter(func(n: Node) -> bool:
		return n is Node3D and n.get_child_count() > 0 and str(n.get_child(0).scene_file_path) in ANCIENNES \
			and absf((n as Node3D).position.x) < PORTE_X and absf((n as Node3D).position.z) < PORTE_Z)
	_verifier(vues.is_empty(), "à la porte, aucune colonne ni bloc d'avant posé (%d)" % vues.size())

	# Les murs qu'on ne voit pas, à la place des colonnes et du linteau.
	var murs := (fiche["pierres"] as Array).filter(func(p: Dictionary) -> bool: return not p.has("modele"))
	for p: Dictionary in murs:
		var mur := ruines.get_node_or_null(str(p.get("nom", ""))) as StaticBody3D
		_verifier(mur != null and mur.get_child_count() == 1, "mur sans pierre « %s » en (%.1f, %.1f)" % [p.get("nom", "?"), p.get("x", 0.0), p.get("z", 0.0)])

	# Le seuil : barré fermé, libre ouvert.
	var corps_heros := CapsuleShape3D.new()
	corps_heros.radius = 0.4
	corps_heros.height = 1.8
	var bloque := func(z: float) -> bool:
		var demande := PhysicsShapeQueryParameters3D.new()
		demande.shape = corps_heros
		demande.transform = Transform3D(Basis.IDENTITY, ruines.to_global(Vector3(0.0, 1.0, z)))
		demande.exclude = [sol.get_rid()]
		return not ruines.get_world_3d().direct_space_state.intersect_shape(demande, 8).is_empty()
	_verifier(bloque.call(float(fiche["porte"].get("z", 0.0))), "porte fermée : le seuil est barré")
	ruines.ouvrir_la_porte(0.05)
	for i in 20:
		await physics_frame
	var barres := []
	for i in 13:
		var z := -3.0 + i * 0.5
		if bloque.call(z):
			barres.append(z)
	_verifier(barres.is_empty(), "porte ouverte : on passe de part en part (barré en z = %s)" % str(barres))
	ruines.fermer_la_porte(0.05)
	for i in 20:
		await physics_frame
	_verifier(bloque.call(float(fiche["porte"].get("z", 0.0))), "refermée : le seuil est barré")
	quit(1 if _echecs > 0 else 0)
