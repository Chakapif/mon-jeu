extends SceneTree
## =============================================================================
## test_vague_enceinte.gd — Aucun ennemi de vague ne naît dans le château (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vague_enceinte.gd
## Héros dans la cour : /vague fait naître sa vague dehors, devant la porte, hors de sa vue ;
## porte ouverte, elle entre ; fermée, elle la frappe, la porte cède, puis elle entre. Chaque
## naissance et chaque coup a sa ligne au journal. Le héros dehors : elle naît autour de lui,
## jamais dans l'enceinte ni sous ses yeux.

const Cartes := preload("res://scripts/cartes.gd")
const Naissance := preload("res://scripts/naissance_ennemis.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const TOIT := Vector3(106.5, 0.0, 5.1)  # sur le donjon : _poser_le_heros trouve le toit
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
	if chateau == null:
		quit(1)
		return
	root.get_node("Joueur").personnage.immortel = true

	print("\n-- Le héros dans la cour, portes ouvertes --")
	await _regler_les_portes(chateau, true)
	await _poser_le_heros(COUR)
	vagues.commande(PackedStringArray())
	await _images(240)
	_verifier(_nes.size() >= 3, "%d ennemis sont nés" % _nes.size())
	_controler()
	_verifier(_lignes.any(func(l: String) -> bool: return "naît en" in l and "dans l'enceinte, il passe par" in l and "ouverte" in l),
		"le journal dit d'où chacun naît, et pourquoi là")
	_verifier(await _attendre(func() -> bool: return _entres(vagues) > 0, 40.0), "porte ouverte, ils entrent par elle")
	vagues.commande(PackedStringArray(["stop"]))
	await _images(10)

	print("\n-- Le héros dans la cour, portes fermées --")
	_nes.clear()
	_lignes.clear()
	await _regler_les_portes(chateau, false)
	await _poser_le_heros(COUR)
	vagues.commande(PackedStringArray())
	await _images(240)
	_verifier(_nes.size() >= 3, "%d ennemis sont nés" % _nes.size())
	_controler()
	_verifier(_entres(vagues) == 0, "porte fermée, personne n'est entré tout de suite")
	var tombee := await _attendre(func() -> bool: return chateau.portes.values().any(func(p: Node) -> bool: return p.est_perce()), 90.0)
	var coups := _lignes.filter(func(l: String) -> bool: return "abîmée" in l or "enfoncée" in l)
	_verifier(tombee and coups.size() >= 2, "ils frappent la porte, elle cède ; chaque coup au journal (%d lignes)" % coups.size())
	_verifier(await _attendre(func() -> bool: return _entres(vagues) > 0, 40.0), "la porte tombée, ils entrent")
	vagues.commande(PackedStringArray(["stop"]))
	for porte: Node in chateau.portes.values():
		porte.reparer()
	await _images(10)

	print("\n-- Le héros regarde la porte --")
	# C'est ce que fait qui la défend : la vague vient quand même, derrière les murs.
	var heros: CharacterBody3D = get_first_node_in_group("joueur")
	for lieu: Array in [["dans la cour", COUR], ["sur le toit du donjon", TOIT]]:
		_nes.clear()
		await _poser_le_heros(lieu[1])
		var vers: Vector3 = Naissance.vers_la_porte(self, heros.global_position)["depart"] - heros.global_position
		heros.camera_rig.global_rotation.y = atan2(-vers.x, -vers.z)
		await _images(30)
		vagues.commande(PackedStringArray())
		for i in 600:
			heros.camera_rig.global_rotation.y = atan2(-vers.x, -vers.z)
			await physics_frame
		_verifier(_nes.size() >= 3, "%s, les yeux sur la porte : %d ennemis sont nés" % [lieu[0], _nes.size()])
		_controler()
		vagues.commande(PackedStringArray(["stop"]))
		await _images(10)

	print("\n-- Le héros dehors --")
	_nes.clear()
	_lignes.clear()
	await _poser_le_heros(depart)
	vagues.commande(PackedStringArray())
	await _images(240)
	_verifier(_nes.size() >= 3, "%d ennemis sont nés" % _nes.size())
	_controler()
	_verifier(_lignes.any(func(l: String) -> bool: return "naît en" in l and "hors de sa vue" in l and not "enceinte" in l), "dehors, ils naissent autour du héros")
	vagues.commande(PackedStringArray(["stop"]))
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _sur_naissance(noeud: Node) -> void:
	if noeud is CharacterBody3D:
		var camera := root.get_viewport().get_camera_3d()
		var lieu: Vector3 = noeud.global_position
		_nes.append([noeud.name, lieu, Naissance.sous_les_yeux(camera, lieu, get_first_node_in_group("joueur").global_position)])


func _entres(vagues: Node) -> int:
	return vagues.ennemis_vivants().filter(func(e: Node3D) -> bool: return Naissance.dans_l_enceinte(e.global_position)).size()


func _regler_les_portes(chateau: Node, ouvertes: bool) -> void:
	for porte: Node in chateau.portes.values():
		if porte.ouverte != ouvertes and not porte.est_perce():
			porte.basculer()
	await _images(60)
	_verifier(chateau.portes.values().all(func(p: Node) -> bool: return p.ouverte == ouvertes), "portes %s" % ("ouvertes" if ouvertes else "fermées"))


func _attendre(quoi: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return false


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
