extends SceneTree
## =============================================================================
## partie.gd — Une partie seule, dans un endroit donné, pour savoir où passe le temps
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/fluidite/partie.gd -- <endroit> <secondes> [sans]
## Endroits : siege (la brèche en pleine bataille), cour (32 ennemis autour du héros), lande (le héros court).
## Trois passages d'affilée. Chaque image est chronométrée : le moniteur de physique de Godot se trompe.
## « sans » : dans la même partie, on éteint une chose à la fois et on la rallume, avec le témoin avant et après.
## « témoin » : un calcul fixe. S'il bouge de plus d'un dixième entre deux passages, la machine était dérangée.
## coeurs.py lance ce script pour compter les cœurs ; profil.sh, pour savoir quels scripts coûtent.

const ENDROITS := {
	"siege": {"scene": "res://scenes/mondes/grand_siege.tscn", "ou": Vector3(0, 7.1, 60), "attente_s": 100},
	"cour": {"scene": "res://scenes/essai.tscn", "ou": Vector3(88, 0.3, 5), "attente_s": 8},
	"lande": {"scene": "res://scenes/essai.tscn", "ou": Vector3(-60, 3, 40), "attente_s": 8},
}
const VAGUE := ["squelette_guerrier", "squelette_hache", "squelette_bretteur", "squelette_arbaletrier"]
const LOIN := 12.0

var _endroit := ""
var _heros: CharacterBody3D
var _ou := Vector3.ZERO


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if mots.size() < 2 or not ENDROITS.has(mots[0]):
		print("partie.gd : <siege|cour|lande> <secondes> [sans]")
		quit(2)
		return
	seed(3)
	_endroit = mots[0]
	var endroit: Dictionary = ENDROITS[_endroit]
	_ou = endroit["ou"]
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(endroit["scene"])
	for i in 3600:
		await physics_frame
		if current_scene != null and current_scene.scene_file_path == endroit["scene"] and current_scene.is_node_ready():
			break
	await _pas(400)
	_heros = get_first_node_in_group("joueur")
	root.get_node("Joueur").personnage.immortel = true
	if _endroit == "siege":
		current_scene.nuit.aller_au_moment(PackedStringArray(["breche"]))
	elif _endroit == "cour":
		_poser_la_vague()
	await _pas(int(endroit["attente_s"]) * 60)
	print("MOTEUR physique : %s" % ProjectSettings.get_setting("physics/3d/physics_engine"))
	var images := int(float(mots[1]) * 60.0)
	print("DEBUT")
	for tour in 3:
		await _mesurer("tour %d" % (tour + 1), images)
	print("FIN")
	if "sans" in mots:
		await _une_chose_a_la_fois(images)
	quit()


# Le héros reste en vie et à sa place ; dans la lande, il court en rond.
func _pas(n: int) -> void:
	for i in n:
		if _heros != null:
			root.get_node("Joueur").personnage.restaurer_tout()
			if _endroit == "lande":
				_heros.tourner(0.06)
			if _heros.global_position.distance_to(_ou) > (LOIN if _endroit == "lande" else 1.5):
				_heros.global_position = _ou
		await physics_frame


func _mesurer(nom: String, images: int) -> float:
	if _endroit == "lande":
		Input.action_press("avancer")
	var temps: Array[float] = []
	var avant := Time.get_ticks_usec()
	for i in images:
		await _pas(1)
		var ici := Time.get_ticks_usec()
		temps.append((ici - avant) / 1000.0)
		avant = ici
	Input.action_release("avancer")
	temps.sort()
	var somme := 0.0
	for t in temps:
		somme += t
	var milieu := temps[images / 2]
	print("RES %s, %s : une image %.2f ms (moyenne), %.2f (médiane), %.2f (95 %%), %.1f (pire) ; ennemis %d ; témoin %.1f ms" % [_endroit, nom,
		somme / images, milieu, temps[int(images * 0.95)], temps[-1], _ennemis().size(), _temoin()])
	return milieu


func _temoin() -> float:
	var depart := Time.get_ticks_usec()
	var x := 0.0
	for i in 400000:
		x += sqrt(float(i))
	return (Time.get_ticks_usec() - depart) / 1000.0


func _ennemis() -> Array:
	return current_scene.nuit.vivants().duplicate() if _endroit == "siege" else get_nodes_in_group("ennemis")


func _poser_la_vague() -> void:
	for i in 32:
		var e: Node3D = load("res://scenes/ennemi.tscn").instantiate()
		e.id_pnj = VAGUE[i % VAGUE.size()]
		current_scene.add_child(e)
		e.global_position = _ou + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 32.0) * (6.0 + i % 3 * 2.0)


# Ce que coûte chaque morceau : éteint puis rallumé, avec un passage entier entre deux.
func _une_chose_a_la_fois(images: int) -> void:
	for chose: String in ["les gestes (AnimationPlayer)", "les os (Skeleton3D)", "la pensée des ennemis", "la pensée et le pas des nôtres"]:
		var avant := await _mesurer("tout, avant", images)
		var rallumer := _eteindre(chose)
		var sans := await _mesurer("sans " + chose, images)
		rallumer.call()
		var apres := await _mesurer("tout, après", images)
		print("COUT %s, %s : %.2f ms (tout : %.2f avant, %.2f après)" % [_endroit, chose, (avant + apres) / 2.0 - sans, avant, apres])


# Rend de quoi rallumer.
func _eteindre(chose: String) -> Callable:
	var eteints: Array[Node] = []
	if chose.begins_with("les gestes"):
		for a: AnimationPlayer in current_scene.find_children("*", "AnimationPlayer", true, false):
			if a.active:
				a.active = false
				eteints.append(a)
		return func() -> void:
			for a in eteints:
				if is_instance_valid(a):
					a.active = true
	if chose.begins_with("les os"):
		eteints.assign(current_scene.find_children("*", "Skeleton3D", true, false))
	elif chose.begins_with("la pensée des ennemis"):
		eteints.assign(_ennemis())
	elif _endroit == "siege":
		eteints.assign(current_scene.nuit.defenseurs.filter(func(d: Variant) -> bool: return is_instance_valid(d)))
	eteints = eteints.filter(func(n: Node) -> bool: return n.can_process())
	for n in eteints:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	return func() -> void:
		for n in eteints:
			if is_instance_valid(n):
				n.process_mode = Node.PROCESS_MODE_INHERIT
