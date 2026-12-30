extends SceneTree
## =============================================================================
## test_vague_enceinte.gd — Aucun ennemi de vague ne naît dans le château (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vague_enceinte.gd
## Porte fermée, héros dans la cour : /vague fait naître sa vague dehors, hors de la vue du
## héros, et elle marche sur la porte ; chaque naissance a sa ligne au journal. Le héros
## dehors : elle naît autour de lui, jamais dans l'enceinte ni sous ses yeux.

const Cartes := preload("res://scripts/cartes.gd")
const Naissance := preload("res://scripts/naissance_ennemis.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const COUR := Vector3(88, 0, 3)

var _echecs := 0
var _lignes: Array[String] = []
var _nes: Array = []  # [nom, lieu, sous les yeux]


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var chemin: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(chemin)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin and current_scene.is_node_ready():
			break
	await _images(30)
	_verifier(Naissance.enceinte().has_area(), "la carte d'essai a son enceinte %s" % Naissance.enceinte())
	var depart: Vector3 = get_first_node_in_group("joueur").global_position
	_verifier(not Naissance.dans_l_enceinte(depart), "le héros part de dehors, en %s" % depart)
	var vagues: Node3D = get_first_node_in_group("vagues")
	vagues.child_entered_tree.connect(_sur_naissance)
	var chateau := get_first_node_in_group("chateau_cassable")
	_verifier(chateau != null and not chateau.portes.is_empty(), "le château a ses portes")
	for porte: Node in chateau.portes.values() if chateau != null else []:
		if porte.ouverte:
			porte.basculer()
	await _images(60)
	_verifier(chateau != null and chateau.portes.values().all(func(p: Node) -> bool: return not p.ouverte), "portes fermées")

	print("\n-- Le héros dans la cour --")
	await _poser_le_heros(COUR)
	vagues.commande(PackedStringArray())
	await _images(240)
	_verifier(_nes.size() >= 3, "%d ennemis sont nés" % _nes.size())
	_controler()
	var en_marche: Array = vagues.ennemis_vivants().filter(func(e: Node) -> bool: return e.marche != null)
	_verifier(not vagues.ennemis_vivants().is_empty() and en_marche.size() == vagues.ennemis_vivants().size(),
		"tous marchent sur la porte (%d sur %d)" % [en_marche.size(), vagues.ennemis_vivants().size()])
	_verifier(_lignes.any(func(l: String) -> bool: return "naît en" in l and "dans l'enceinte, il vise" in l),
		"le journal dit d'où chacun naît, et pourquoi là")
	await _images(300)
	var entres: Array = vagues.ennemis_vivants().filter(func(e: Node3D) -> bool: return Naissance.dans_l_enceinte(e.global_position))
	_verifier(entres.is_empty(), "porte fermée, personne n'entre en 5 s %s" % [entres.map(func(e: Node3D) -> Vector3: return e.global_position)])
	vagues.commande(PackedStringArray(["stop"]))
	await _images(10)

	print("\n-- Le héros dehors --")
	_nes.clear()
	await _poser_le_heros(depart)
	vagues.commande(PackedStringArray())
	await _images(240)
	_verifier(_nes.size() >= 3, "%d ennemis sont nés" % _nes.size())
	_controler()
	_verifier(vagues.ennemis_vivants().all(func(e: Node) -> bool: return e.marche == null), "dehors, ils viennent au héros")
	vagues.commande(PackedStringArray(["stop"]))
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _sur_naissance(noeud: Node) -> void:
	if noeud is CharacterBody3D:
		var camera := root.get_viewport().get_camera_3d()
		var lieu: Vector3 = noeud.global_position
		_nes.append([noeud.name, lieu, camera != null and camera.is_position_in_frustum(lieu + Vector3.UP)])


func _controler() -> void:
	var dedans := _nes.filter(func(n: Array) -> bool: return Naissance.dans_l_enceinte(n[1]))
	_verifier(dedans.is_empty(), "aucun n'est né dans l'enceinte %s" % [dedans])
	var vus := _nes.filter(func(n: Array) -> bool: return n[2])
	_verifier(vus.is_empty(), "aucun n'est né sous les yeux du joueur %s" % [vus])


func _poser_le_heros(ou: Vector3) -> void:
	var heros: CharacterBody3D = get_first_node_in_group("joueur")
	var sol: Variant = PlaceDeCombat.terrain(heros, Vector3(ou.x, 60.0, ou.z))
	heros.global_position = Vector3(ou.x, (sol if sol != null else 0.0) + 0.1, ou.z)
	heros.velocity = Vector3.ZERO
	heros.reset_physics_interpolation()
	await _images(60)
	print("  héros en %s, dans l'enceinte : %s" % [heros.global_position, Naissance.dans_l_enceinte(heros.global_position)])


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
