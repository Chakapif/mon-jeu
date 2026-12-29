extends SceneTree
## =============================================================================
## test_paquets_sans_glissade.gd — Un paquet réécrit en jeu ne glisse pas
## =============================================================================
##   godot --headless --path . -s res://scripts/test_paquets_sans_glissade.gd
## Quand un paquet MultiMesh change de contenu, l'interpolation physique mélange
## l'ancien et le nouveau, rang par rang. Si les rangs changent (arbres triés par
## distance, éclats qui resservent), chaque objet passe un instant au mauvais
## endroit. Sans écran, on ne voit pas ce mélange : on vérifie qu'il est coupé.

const Cartes := preload("res://scripts/cartes.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _paquets(racine: Node) -> Array:
	var trouves := racine.find_children("*", "MultiMeshInstance3D", true, false)
	if racine is MultiMeshInstance3D:
		trouves.append(racine)
	return trouves


func _sans_glissade(racine: Node, quoi: String) -> void:
	var paquets := _paquets(racine)
	var fautifs := paquets.filter(func(p: Node) -> bool: return p.is_physics_interpolated())
	_verifier(not paquets.is_empty() and fautifs.is_empty(),
		"%s : %d paquets, %d interpolés" % [quoi, paquets.size(), fautifs.size()])


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_verifier(ProjectSettings.get_setting("physics/common/physics_interpolation"),
		"le projet interpole la physique : sinon ce test ne prouve rien")
	for cas: Array in [["res://scripts/effets_os.gd", "les éclats d'os"],
			["res://scripts/boss_final/air/onde_dessin.gd", "les débris de la rafale"],
			["res://scripts/boss_final/terre/monde/traces.gd", "les pas dans le sable"]]:
		var noeud: Node = (load(cas[0]) as GDScript).new()
		root.add_child(noeud)
		_sans_glissade(noeud, cas[1])
		noeud.free()

	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"]:
			break
	for i in 10:
		await physics_frame
	_sans_glissade(current_scene.get_node("Essais/Nature"), "arbres et rochers de la carte d'essai")
	_verifier(current_scene.get_node("Player").is_physics_interpolated(), "le héros, lui, reste interpolé")

	print("\nRESUME : %d échec(s)" % _echecs)
	quit(1 if _echecs > 0 else 0)
