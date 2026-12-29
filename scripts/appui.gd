extends RefCounted
## =============================================================================
## appui.gd — Le bouton de la souris a-t-il été tenu, ou juste cliqué ?
## =============================================================================
## Si l'image se fige pendant un clic, le relâchement n'arrive qu'à l'image suivante :
## à la montre, le clic paraît long, et il serait perdu. On compte donc les images du
## jeu où le bouton était encore tenu, pas le temps qui passe. Godot borne la durée
## d'une image (0,13 s) : même très lentes, plusieurs images font un appui long.
## Un appui tenu pendant une seule image figée passe donc pour un clic. S'il tournait
## la vue, la souris le dit : elle a fait du chemin.
##
##   commencer()     à l'appui
##   avancer(delta)  dans _process, à chaque image
##   bouger(pixels)  quand la souris bouge (facultatif)
##   bref(ms, px)    au relâchement

var _tenu := INF   # secondes ; INF : aucun appui commencé
var _image := 0    # celle de l'appui
var _montre := 0   # ms, à l'appui
var _chemin := 0.0 # px, parcourus par la souris depuis


func commencer() -> void:
	_tenu = 0.0
	_image = Engine.get_process_frames()
	_montre = Time.get_ticks_msec()
	_chemin = 0.0


# Le delta de l'image de l'appui raconte l'image d'avant : il ne compte pas.
func avancer(delta: float) -> void:
	if Engine.get_process_frames() != _image:
		_tenu += delta


func bouger(pixels: float) -> void:
	_chemin += pixels


## Vrai si l'appui a duré moins de [param limite_ms]. Il est alors fini.
## [param chemin_max] ne sert que dans le doute : bref pour le jeu, long à la montre.
func bref(limite_ms: float, chemin_max := INF) -> bool:
	var court := _tenu * 1000.0 < limite_ms
	if Time.get_ticks_msec() - _montre >= limite_ms and _chemin > chemin_max:
		court = false
	_tenu = INF
	return court
