extends SceneTree
## =============================================================================
## mesurer_bataille.gd — Ce que coûte le grand siège en pleine bataille, image par image
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/mesurer_bataille.gd [-- images=1200 hommes=0.5 vrais=8 pres=16]
## Une carte vide ne dit rien de la bataille : ici le héros est au milieu, à trois moments de la nuit (les
## échelles, le mur tombé, la herse baissée), et chaque image est chronométrée. Sans fenêtre : le calcul seul, pas
## le dessin. À jouer sur la version d'avant et sur la neuve, en même temps et sur la même machine : seul l'écart
## compte. Le « témoin » (un calcul fixe) dit si la machine était occupée.
## « hommes » : la part des nôtres gardée ; « vrais », « pres » : debout_max et vrai_m de nuit.json. Pour choisir.
## Une ligne « BATAILLE » par moment, puis la moyenne. Tout s'y lit : images lentes, hommes et ennemis debout.

const Cartes := preload("res://scripts/cartes.gd")
## Le moment (/nuit), les secondes laissées à la bataille pour s'engager, la place du héros.
const MOMENTS := [["echelles", 110.0, Vector3(0.0, 10.0, 0.0)], ["breche", 60.0, Vector3(0.0, 7.1, 60.0)], ["herse", 30.0, Vector3(-8.0, 7.1, 52.0)]]

var _nuit: Node3D
var _heros: Node3D
var _doses := {}


func _initialize() -> void:
	_tout.call_deferred()


func _tout() -> void:
	var images := 1200
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("images="):
			images = a.get_slice("=", 1).to_int()
		elif "=" in a:
			_doses[a.get_slice("=", 0)] = a.get_slice("=", 1).to_float()
	root.get_node("Sauvegarde").actif = false
	change_scene_to_file(Cartes.CARTES["grand_siege"]["scene"])
	for i in 3600:
		await physics_frame
		if current_scene != null and current_scene.is_node_ready():
			break
	for i in 180:
		await physics_frame
	_nuit = current_scene.nuit
	_heros = get_first_node_in_group("joueur")
	_doser()
	var somme := 0.0
	for m: Array in MOMENTS:
		_nuit.aller_au_moment(PackedStringArray([m[0]]))
		for i in int(m[1] * 60.0):
			await _une_image(m[2])
		somme += await _mesurer(m[0], m[2], images)
	print("BATAILLE moyenne des trois moments : %.2f ms par image" % (somme / MOMENTS.size()))
	quit(0)


func _une_image(ou: Vector3) -> void:
	await physics_frame
	root.get_node("Joueur").personnage.restaurer_tout()
	_heros.global_position = ou


func _mesurer(nom: String, ou: Vector3, images: int) -> float:
	var durees := PackedFloat32Array()
	var notres := 0
	var vrais := 0
	var temoin := _temoin()
	var avant := Time.get_ticks_usec()
	for i in images:
		await _une_image(ou)
		var ici := Time.get_ticks_usec()
		durees.append((ici - avant) / 1000.0)
		avant = ici
		vrais += _nuit.vivants().size()
		notres += _nuit.defenseurs.filter(func(h: Variant) -> bool: return is_instance_valid(h) and h.debout()).size()
	var somme := 0.0
	for d in durees:
		somme += d
	durees.sort()
	print("BATAILLE %-9s %.2f ms par image, une sur deux sous %.2f, 95 sur 100 sous %.2f, pire %.1f ; des nôtres debout %.0f, vrais ennemis %.1f ; témoin %.2f ms" % [
		nom, somme / images, durees[images / 2], durees[int(images * 0.95)], durees[images - 1], notres / float(images), vrais / float(images), (temoin + _temoin()) / 2.0])
	return somme / images


func _temoin() -> float:
	var debut := Time.get_ticks_usec()
	var x := 0.0
	for i in 100000:
		x += sqrt(float(i))
	return (Time.get_ticks_usec() - debut) / 1000.0 + x * 0.0


func _doser() -> void:
	var r: Dictionary = _nuit.reglages
	if _doses.has("hommes"):
		var d: Dictionary = r["defenseurs"]
		for quoi: String in ["places", "archers", "reserve", "porte"]:
			if d.has(quoi):
				d[quoi] = d[quoi].slice(0, roundi(d[quoi].size() * _doses["hommes"]))
	if _doses.has("vrais"):
		r["debout_max"] = int(_doses["vrais"])
	if _doses.has("pres") and r.has("flot"):
		r["flot"]["vrai_m"] = _doses["pres"]
