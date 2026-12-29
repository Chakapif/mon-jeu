extends Node
## =============================================================================
## particules_hors_de_vue.gd — Un feu que personne ne voit ne coûte plus rien
## =============================================================================
## Torches, brasiers, brume des cascades : même derrière le joueur ou trop loin pour être
## dessinés, Godot calcule leurs particules et les envoie à la carte graphique à chaque
## image. Hors de l'image ou au-delà de leur distance d'affichage, ils sont donc cachés.
## Seulement ceux du décor qui brûlent sans fin : ni un effet de combat, ni un personnage.
##
## Le moteur dit lui-même qui est à l'image (VisibleOnScreenNotifier3D), avec un mètre
## d'avance. Système « particules_hors_de_vue » (data/systemes.json), posé par main.gd.

const SYSTEME := "particules_hors_de_vue"
const AU_CALME := 1.0       # secondes : la carte est en place, les feux brûlent
const MARGE := 1.0          # mètres autour du feu
const ENTRE_DEUX := 0.5     # secondes entre deux regards à la distance
const AVANCE := 5.0         # mètres : montré un peu avant d'être assez près

## Sans écran, rien n'est jamais « à l'image » : le système ne touche à rien.
var sans_ecran := DisplayServer.get_name() == "headless"

var _feux := []             # [particules, son guetteur, distance d'affichage ou INF]
var _attente := ENTRE_DEUX


func _ready() -> void:
	name = "ParticulesHorsDeVue"
	set_process(false)
	await get_tree().create_timer(AU_CALME, false).timeout
	if is_inside_tree() and not sans_ecran:
		guetter()


## Pose un guetteur sur chaque feu permanent de la carte.
func guetter() -> void:
	for feu: CPUParticles3D in get_parent().find_children("*", "CPUParticles3D", true, false):
		if feu.one_shot or not feu.emitting or not feu.visible or _porte_par_quelqu_un(feu):
			continue
		var guetteur := VisibleOnScreenNotifier3D.new()
		guetteur.aabb = feu.capture_aabb().grow(MARGE)
		add_child(guetteur)
		guetteur.global_transform = feu.global_transform
		var f := [feu, guetteur, feu.visibility_range_end + AVANCE if feu.visibility_range_end > 0.0 else INF]
		guetteur.screen_entered.connect(_montrer.bind(f, true))
		guetteur.screen_exited.connect(_montrer.bind(f, false))
		_feux.append(f)
	# Deux images : le moteur a eu le temps de dire qui est à l'image.
	for i in 2:
		await get_tree().process_frame
	_attente = 0.0
	set_process(true)


func _process(delta: float) -> void:
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = ENTRE_DEUX
	for f: Array in _feux:
		if is_instance_valid(f[0]):
			_montrer(f, f[1].is_on_screen())


func _exit_tree() -> void:
	for f: Array in _feux:
		if is_instance_valid(f[0]):
			f[0].visible = true


func _montrer(f: Array, a_l_image: bool) -> void:
	if not is_instance_valid(f[0]):
		return
	var camera := get_viewport().get_camera_3d()
	f[0].visible = a_l_image and (camera == null
		or camera.global_position.distance_to(f[1].global_position) < f[2])


static func _porte_par_quelqu_un(noeud: Node) -> bool:
	while noeud != null:
		if noeud is CharacterBody3D:
			return true
		noeud = noeud.get_parent()
	return false
