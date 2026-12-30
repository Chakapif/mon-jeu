extends Node
## =============================================================================
## limite_rattrapage.gd — Trop lent, le jeu passe au ralenti au lieu de saccader
## =============================================================================
## La physique avance de 60 pas par seconde, quoi qu'il arrive. Quand une image dure
## trop longtemps, Godot rattrape : jusqu'à 8 pas dans l'image suivante, qui dure alors
## encore plus. Un ralentissement passager devient 5 images par seconde. Ici, moins de
## pas par image : le temps qui dépasse est perdu, le jeu ralentit.
## À 60 images par seconde, il y a un pas par image, et deux à 30 : rien ne change.
##
## Système « limite_rattrapage », posé par player.gd. Réglage : « physique_pas_par_image »
## dans reglages.json. Quand la limite joue, une ligne par seconde au plus au journal :
##   [fluidite] physique limitée : 6 images sur 8 en 1.1 s, 0.35 s de jeu perdues, pire image 162 ms

const SYSTEME := "limite_rattrapage"
const NOM := "LimiteRattrapage"
const BILAN_US := 1000000

var _d_origine := 0
var _pas := 0              # pas de physique depuis la dernière image
var _derniere := 0         # µs, à la dernière image
var _debut := 0            # µs, au début de ce bilan ; 0 : rien à dire
var _images := 0
var _limitees := 0
var _perdu_s := 0.0
var _pire_us := 0


## Sous [param heros] : la limite vaut tant que sa carte est ouverte.
static func poser(heros: Node) -> void:
	if not Catalogue.systeme_actif(SYSTEME):
		return
	var limite: Node = new()
	limite.name = NOM
	heros.add_child(limite)


func _init() -> void:
	process_mode = PROCESS_MODE_ALWAYS


func _enter_tree() -> void:
	_d_origine = Engine.max_physics_steps_per_frame
	# Un test qui accélère le jeu a déjà choisi le sien : on n'y touche pas.
	if _d_origine == int(ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame", 8)):
		Engine.max_physics_steps_per_frame = maxi(int(Catalogue.reglage("physique_pas_par_image")), 1)
	_derniere = Time.get_ticks_usec()
	_pas = 0


func _exit_tree() -> void:
	Engine.max_physics_steps_per_frame = _d_origine


func _physics_process(_delta: float) -> void:
	_pas += 1


# Une image passe après les pas de physique qu'elle a rattrapés.
func _process(_delta: float) -> void:
	var ici := Time.get_ticks_usec()
	var duree := ici - _derniere
	_derniere = ici
	var pas := _pas
	_pas = 0
	# Un pas de marge : Godot garde d'une image à l'autre le reste d'un pas.
	var perdu := duree / 1000000.0 - float(pas) / Engine.physics_ticks_per_second
	var limitee := pas >= Engine.max_physics_steps_per_frame and perdu > 1.0 / Engine.physics_ticks_per_second
	if _debut == 0 and not limitee:
		return
	if _debut == 0:
		_debut = ici - duree
	_images += 1
	_pire_us = maxi(_pire_us, duree)
	if limitee:
		_limitees += 1
		_perdu_s += perdu
	if ici - _debut >= BILAN_US:
		_faire_le_bilan(ici)


func _faire_le_bilan(ici: int) -> void:
	get_node("/root/Debug").noter("fluidite", "physique limitée : %d images sur %d en %.1f s, %.2f s de jeu perdues, pire image %d ms" % [
		_limitees, _images, (ici - _debut) / 1000000.0, _perdu_s, roundi(_pire_us / 1000.0)])
	_debut = 0
	_images = 0
	_limitees = 0
	_perdu_s = 0.0
	_pire_us = 0
