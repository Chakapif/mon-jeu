extends SceneTree
## =============================================================================
## test_dragon_couleur.gd — Le dragon vert est vraiment vert (Jeanzantest)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_dragon_couleur.gd
## Le corps vert foncé, les ailes plus claires, sans reflet du ciel violet. Le modèle est
## partagé : la carte d'essai, ouverte après, garde ses couleurs d'origine. Elle montre
## d'habitude un autre corps (« corps_vorndrak ») : éteint ici, pour revoir ce modèle-là.

const Cartes := preload("res://scripts/cartes.gd")
const CORPS := "DarkGreen"
const AILES := "Green"

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("\n-- Jeanzantest --")
	var peintes := await _matieres("jeanzantest")
	for nom: String in [CORPS, AILES]:
		var matiere: BaseMaterial3D = peintes[nom]
		var c := matiere.albedo_color
		_verifier(c.g > c.r * 1.5 and c.g > c.b * 1.5, "%s : le vert domine %s" % [nom, c])
		_verifier(matiere.metallic == 0.0 and matiere.emission_enabled and matiere.emission.g > matiere.emission.b,
			"%s : ni reflet du ciel, ni perdu dans l'ombre" % nom)
	var corps: float = peintes[CORPS].albedo_color.srgb_to_linear().get_luminance()
	var ailes: float = peintes[AILES].albedo_color.srgb_to_linear().get_luminance()
	_verifier(corps < 0.12 and ailes > corps * 2.0, "le corps foncé (%.2f), les ailes plus claires (%.2f)" % [corps, ailes])

	print("\n-- La carte d'essai --")
	var vorndrak := await _matieres("essai")
	_verifier(not vorndrak.is_empty() and not vorndrak.has(CORPS) and not vorndrak.values().any(func(m: BaseMaterial3D) -> bool: return m in peintes.values()),
		"Vorndrak n'est pas repeint")
	Catalogue.forcer_systeme("corps_vorndrak", false)
	var dorigine := await _matieres("essai")
	Catalogue.revenir_aux_differences()
	_verifier(dorigine.values().all(func(m: BaseMaterial3D) -> bool: return m.metallic > 0.3 and not m.emission_enabled)
		and dorigine[CORPS].albedo_color.g < 0.4 and dorigine[CORPS] != peintes[CORPS], "il garde ses couleurs d'origine")
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Ce qu'on voit sur le dragon volant : {nom de la matière d'origine : celle affichée}.
func _matieres(carte: String) -> Dictionary:
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	var scene: String = Cartes.CARTES[carte]["scene"]
	var avant := current_scene
	change_scene_to_file(scene)
	while current_scene == null or current_scene == avant or current_scene.scene_file_path != scene:
		await process_frame
	for i in 30:
		await physics_frame
	var vues := {}
	var dragon: Node = current_scene.get_node("Essais/DragonVolant")
	for forme: MeshInstance3D in dragon.corps().find_children("*", "MeshInstance3D", true, false):
		for i in forme.mesh.get_surface_count():
			vues[forme.mesh.surface_get_material(i).resource_name] = forme.get_active_material(i)
	return vues
