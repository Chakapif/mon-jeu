extends SceneTree
## =============================================================================
## test_porte_libre.gd — Rien devant les portes du château : ni squelette, ni décor (carte d'essai)
## =============================================================================
##   godot --headless --path . -s res://scripts/test_porte_libre.gd

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const PORTE := Vector2(60.0, -10.0)
const MURS := Rect2(51.0, -39.0, 78.0, 78.0)
const MAELLE := Vector2(1.8, -6.0)
## Le couloir qui reste libre dans l'axe de chaque porte, en mètres depuis le milieu du mur, dans
## la rue comme dans la cour. Une statue à 9 m de la porte sud l'a déjà bouchée.
const DEGAGE := 12.0
const REPOUSSES_M := 40.0
const HAUTEUR := Vector2(0.6, 2.2)  # au-dessus des marches et des bordures, jusqu'à la tête

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _ouvrir(chemin: String) -> void:
	change_scene_to_file(chemin)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin:
			break
	for i in 5:
		await physics_frame


func _postes() -> Array:
	return get_first_node_in_group("postes_ennemis").obtenir_postes().map(
		func(p): return Vector2(p["position"].x, p["position"].z))


func _lancer() -> void:
	print("=== Porte du château dégagée ===")
	var r: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://scripts/bdd/data/placement_ennemis.json"))
	await _ouvrir(Cartes.CARTES["jeu"]["scene"])
	var jeu := _postes()
	var porte_jeu: Vector3 = current_scene.get_node("Ennemis/SqueletteGauche1").poste
	await _ouvrir(Cartes.CARTES["essai"]["scene"])
	# L'arène du montreur (galerie/arene.gd) repousse ceux qui attendaient contre son mur : à part.
	var repousses: Array = current_scene.find_children("*", "", true, false).filter(
		func(n: Node) -> bool: return "eloignes" in n).map(func(n: Node) -> Array:
			return n.eloignes.map(func(p: Vector3) -> Vector2: return Vector2(p.x, p.z))).reduce(
		func(tous: Array, ceux: Array) -> Array: return tous + ceux, [])
	var essai := _postes()
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])
	_verifier(essai.size() == jeu.size(), "même nombre de squelettes : %d / %d" % [essai.size(), jeu.size()])
	_verifier(repousses.all(func(p: Vector2) -> bool:
		return p.distance_to(PORTE) >= r["porte_libre"] and p.distance_to(p.clamp(MURS.position, MURS.end)) >= REPOUSSES_M),
		"ceux que l'arène repousse restent à %.0f m des murs au moins %s" % [REPOUSSES_M, repousses])
	essai = essai.filter(func(p: Vector2) -> bool:
		return repousses.all(func(q: Vector2) -> bool: return p.distance_to(q) > 0.5))
	var fautifs := essai.filter(func(p):
		return p.distance_to(PORTE) < r["porte_libre"] or p.distance_to(p.clamp(MURS.position, MURS.end)) < r["murs_libres"])
	_verifier(fautifs.is_empty(), "personne devant la porte ni près des murs %s" % [fautifs])
	var deplaces := Catalogue.deplacements_ennemis()
	var poses: Array = deplaces.values().map(func(v): return Vector2(v[0], v[2]))
	_verifier(not poses.is_empty() and poses.all(func(p):
		return p.distance_to(MAELLE) >= r["loin_du_village"] and p.length() >= r["loin_du_village"]),
		"%d déplacés, aucun près de Maëlle ni du départ" % poses.size())
	var serres := []
	var fixes := essai.filter(func(p): return poses.all(func(q): return p.distance_to(q) > 0.5))
	for p in poses:
		for q in fixes:
			if p.distance_to(q) < r["espacement_minimal"]:
				serres.append([p, q])
	_verifier(serres.is_empty(), "espacement entre groupes respecté %s" % [serres])
	var porte: Node3D = current_scene.get_node_or_null("Ennemis/SqueletteGauche1")
	_verifier(porte == null or Vector2(porte.poste.x, porte.poste.z).distance_to(PORTE) >= r["porte_libre"],
		"les squelettes de la porte reviennent à leur nouveau poste")
	var proche: float = essai.map(func(p): return p.distance_to(MAELLE)).min()
	_verifier(proche < 70.0, "quête faisable : le plus proche de Maëlle à %.0f m" % proche)
	_portes_degagees()
	await _ouvrir(Cartes.CARTES["jeu"]["scene"])
	_verifier(current_scene.get_node("Ennemis/SqueletteGauche1").poste.distance_to(porte_jeu) < 0.5,
		"carte de jeu inchangée")

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Un décor posé dans l'axe d'une porte barre l'entrée, même loin derrière elle. Les murs, les
# portes et le sol n'en sont pas ; un ennemi ou un habitant qui passe non plus.
func _portes_degagees() -> void:
	var portes := get_nodes_in_group(&"portes_du_chateau")
	_verifier(portes.size() == 3, "les trois portes du château sont là (%d)" % portes.size())
	for porte: Node3D in portes:
		var barrent := _dans_le_couloir(porte)
		_verifier(barrent.is_empty(), "%s : %.0f m libres devant et derrière %s" % [porte.reglages["nom"], DEGAGE, barrent])


func _dans_le_couloir(porte: Node3D) -> Array:
	var boite := BoxShape3D.new()
	boite.size = Vector3(porte.ouverture.x - 0.4, HAUTEUR.y - HAUTEUR.x, DEGAGE * 2.0)
	var question := PhysicsShapeQueryParameters3D.new()
	question.shape = boite
	question.transform = porte.global_transform.orthonormalized() * Transform3D(Basis.IDENTITY, Vector3.UP * (HAUTEUR.x + HAUTEUR.y) / 2.0)
	question.collision_mask = Calques.OBSTACLES
	var barrent := []
	for touche: Dictionary in porte.get_world_3d().direct_space_state.intersect_shape(question, 64):
		var corps: Node = touche["collider"]
		if corps is CharacterBody3D or corps.collision_layer & Calques.SOL or porte == corps or porte.is_ancestor_of(corps):
			continue
		barrent.append(str(corps.get_path()))
	return barrent
