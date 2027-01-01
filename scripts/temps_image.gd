extends Node
## =============================================================================
## temps_image.gd — Ce que coûte une image : carte graphique et processeur, séparés
## =============================================================================
## Posé par debug_log.gd, donc seulement avec --debug. Une fois par seconde, ligne() résume les
## images passées depuis la dernière, « moyenne/pire » en millisecondes :
##   carte    : la carte graphique, pour la vue du jeu (chronométrée par Godot)
##   dessin   : le processeur, pour préparer ce que la carte dessine
##   scripts  : le processeur, du début de l'image au dessin (scripts et gestes)
##   physique : le processeur, tous les pas de physique de cette image
##   retards  : les images qui ont manqué leur tour à l'écran, sur le total
##   vue      : la taille dessinée, en pixels
##   memoire  : ce que le jeu garde dans la mémoire de la carte (images et maillages)
## Avec la synchro de l'écran à 60 images par seconde, une image de 17 ms en prend 33 : la
## durée totale ne dit donc pas qui est trop lent, ces temps-là si.

const Lenteur := preload("res://scripts/lenteur.gd")
const NOMS := ["carte", "dessin", "scripts", "physique"]
const MANQUE := 1.4  # tours d'écran : au-delà, l'image a attendu le suivant

var _vue := RID()
var _sommes: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _pires: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _images := 0
var _retards := 0
var _tour := 1.0 / 60.0  # secondes entre deux images de l'écran
var _debut_physique := 0  # microsecondes ; 0 : pas de pas de physique dans cette image
var _debut_image := 0
var _scripts := 0.0
var _pas := 0             # pas de physique de cette image
var _debut_dessin := 0
var _affichage := 0.0     # de la fin des scripts à l'image rendue, à l'horloge
var _lenteur: Lenteur     # une ligne au journal quand une image traîne


func _ready() -> void:
	_vue = get_tree().root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vue, true)
	var frequence := DisplayServer.screen_get_refresh_rate()
	if frequence > 0.0:
		_tour = 1.0 / frequence
	get_tree().physics_frame.connect(_physique_commence)
	get_tree().process_frame.connect(_image_commence)
	RenderingServer.frame_pre_draw.connect(_dessin_commence)
	RenderingServer.frame_post_draw.connect(_dessin_fini)
	_lenteur = Lenteur.new()
	add_child(_lenteur)


func _exit_tree() -> void:
	RenderingServer.viewport_set_measure_render_time(_vue, false)


func _physique_commence() -> void:
	_pas += 1
	if _debut_physique == 0:
		_debut_physique = Time.get_ticks_usec()


# L'image d'avant est finie : ses temps sont connus.
func _image_commence() -> void:
	var ici := Time.get_ticks_usec()
	if _debut_image > 0:
		var physique := (ici - _debut_physique) / 1000.0 if _debut_physique > 0 else 0.0
		var temps := [RenderingServer.viewport_get_measured_render_time_gpu(_vue),
			RenderingServer.viewport_get_measured_render_time_cpu(_vue) + RenderingServer.get_frame_setup_time_cpu(),
			_scripts, physique]
		var duree := (ici - _debut_image) / 1000000.0
		_compter(temps, duree)
		_lenteur.regarder(temps, duree, _pas, _affichage)
	_debut_image = ici
	_debut_physique = 0
	_scripts = 0.0
	_affichage = 0.0
	_pas = 0


func _dessin_commence() -> void:
	_debut_dessin = Time.get_ticks_usec()
	_scripts = (_debut_dessin - _debut_image) / 1000.0
	_lenteur.scripts_finis()


# « carte » et « dessin », chronométrés par Godot, parlent de l'image d'il y a trois tours : une image
# figée par son dessin ne les montre pas. Ceci, oui.
func _dessin_fini() -> void:
	_affichage = (Time.get_ticks_usec() - _debut_dessin) / 1000.0


## [param temps] : une image, en millisecondes, dans l'ordre de NOMS. [param duree] : secondes.
func _compter(temps: Array, duree: float) -> void:
	for i in NOMS.size():
		_sommes[i] += temps[i]
		_pires[i] = maxf(_pires[i], temps[i])
	_images += 1
	_retards += int(duree > _tour * MANQUE)


## Les images depuis le dernier appel. Vide s'il n'y en a pas eu.
func ligne() -> String:
	if _images == 0:
		return ""
	var morceaux := PackedStringArray()
	for i in NOMS.size():
		morceaux.append("%s=%.1f/%.1fms" % [NOMS[i], _sommes[i] / _images, _pires[i]])
	var racine := get_tree().root
	var taille := Vector2i(Vector2(racine.size) * racine.scaling_3d_scale)
	morceaux.append("retards=%d/%d vue=%dx%d memoire=%.0fMio" % [_retards, _images, taille.x, taille.y,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	_sommes.fill(0.0)
	_pires.fill(0.0)
	_images = 0
	_retards = 0
	return " ".join(morceaux)
