extends SceneTree
## =============================================================================
## loin.gd — Ce que coûte, à chaque image, ce qui vit loin du héros sur la grande carte
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/fluidite/loin.gd [-- images]
## À trois endroits, héros immobile. Pour tout ce qui est à plus de 60 m, puis de 120 m : on éteint une sorte à la fois
## (les scripts d'un même fichier, les gestes, les os, les particules, les sons, les lampes, les corps qui bloquent), on
## mesure, on rallume, avec un témoin « tout allumé » avant et après. Une ligne « LOIN » par sorte, la plus chère d'abord.
## Un écart plus petit que le bruit (« bruit », d'un témoin à l'autre) ne compte pas. Sans fenêtre : rien du dessin.

const LIEUX := {"départ": Vector3(-20, 0.3, 184), "cour": Vector3(88, 0.3, 5), "forêt": Vector3(-60, 3, 40)}
const DISTANCES := [60.0, 120.0]
const PASSAGES := 3

var _images := 240
var _heros: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(3)
	if not OS.get_cmdline_user_args().is_empty():
		_images = int(OS.get_cmdline_user_args()[0])
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file("res://scenes/essai.tscn")
	for i in 600:
		await physics_frame
	root.get_node("Joueur").personnage.immortel = true
	_heros = get_first_node_in_group("joueur")
	for lieu: String in LIEUX:
		for i in 240:
			_heros.global_position = LIEUX[lieu]
			_heros.velocity = Vector3.ZERO
			await physics_frame
		for distance: float in DISTANCES:
			await _un_lieu(lieu, distance)
	quit()


func _un_lieu(lieu: String, distance: float) -> void:
	var sortes := _sortes(distance)
	var resultats := []
	var ecarts: Array[float] = []
	var avant := await _mesurer()
	for sorte: String in sortes:
		var gains: Array[float] = []
		for p in PASSAGES:
			_poser(sortes[sorte], false)
			var sans := await _mesurer()
			_poser(sortes[sorte], true)
			var apres := await _mesurer()
			gains.append((avant + apres) / 2.0 - sans)
			ecarts.append(absf(apres - avant))
			avant = apres
		gains.sort()
		resultats.append([gains[1], gains[0], gains[2], sorte, sortes[sorte].size()])
	ecarts.sort()
	resultats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("LOIN == %s, à plus de %d m : une image %.2f ms, bruit %.2f ms, %d sortes" % [lieu, distance, avant, ecarts[ecarts.size() / 2], resultats.size()])
	for r: Array in resultats.slice(0, 20):
		print("LOIN %s %d m : %.3f ms (%.3f à %.3f)  %s, %d" % [lieu, distance, r[0], r[1], r[2], r[3], r[4]])
	var tout := []
	for s: String in sortes:
		tout.append_array(sortes[s])
	_poser(tout, false)
	var rien := await _mesurer()
	_poser(tout, true)
	print("LOIN %s %d m : TOUT ENDORMI %.2f ms au lieu de %.2f" % [lieu, distance, rien, await _mesurer()])


# {nom: [[nœud, ce qu'on éteint, valeur d'avant], …]}
func _sortes(distance: float) -> Dictionary:
	var sortes := {}
	for n: Node in current_scene.find_children("*", "", true, false):
		var ou := _place(n)
		if ou == Vector3.INF or ou.distance_to(_heros.global_position) < distance:
			continue
		if n.get_script() != null:
			var nom := "script " + (n.get_script() as Script).resource_path.trim_prefix("res://scripts/")
			if n.is_processing():
				sortes.get_or_add(nom, []).append([n, &"process", true])
			if n.is_physics_processing():
				sortes.get_or_add(nom, []).append([n, &"physique", true])
		if n is AnimationPlayer and n.active and n.is_playing():
			sortes.get_or_add("gestes (AnimationPlayer)", []).append([n, &"active", true])
		elif n is Skeleton3D:
			sortes.get_or_add("os (Skeleton3D)", []).append([n, &"process_mode", n.process_mode])
		elif n is CPUParticles3D and n.emitting:
			sortes.get_or_add("particules", []).append([n, &"emitting", true])
		elif n is AudioStreamPlayer3D and n.playing:
			sortes.get_or_add("sons", []).append([n, &"stream_paused", false])
		elif n is Light3D and n.visible:
			sortes.get_or_add("lampes", []).append([n, &"visible", true])
		elif n is CollisionShape3D and not n.disabled:
			sortes.get_or_add("formes qui bloquent", []).append([n, &"disabled", false])
	return sortes


# La place du nœud, ou de son plus proche parent qui en a une. INF : il n'est nulle part (interface, règles).
func _place(n: Node) -> Vector3:
	while n != null and n != current_scene:
		if n is Node3D:
			return n.global_position
		n = n.get_parent()
	return Vector3.INF


func _poser(choses: Array, allume: bool) -> void:
	for c: Array in choses:
		if not is_instance_valid(c[0]):
			continue
		match c[1]:
			&"process":
				c[0].set_process(allume)
			&"physique":
				c[0].set_physics_process(allume)
			&"process_mode":
				c[0].process_mode = c[2] if allume else Node.PROCESS_MODE_DISABLED
			_:
				c[0].set(c[1], c[2] if allume else not c[2])


# La valeur du milieu d'une image, en ms.
func _mesurer() -> float:
	var temps: Array[float] = []
	for i in 10:
		await process_frame
	var avant := Time.get_ticks_usec()
	for i in _images:
		await process_frame
		var ici := Time.get_ticks_usec()
		temps.append((ici - avant) / 1000.0)
		avant = ici
	temps.sort()
	return temps[temps.size() / 2]
