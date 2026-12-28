extends RefCounted
## =============================================================================
## appui.gd — Le bouton de la souris a-t-il été tenu, ou juste cliqué ?
## =============================================================================
## Si l'image se fige pendant un clic, le relâchement n'arrive qu'à l'image suivante :
## à la montre, le clic paraît long, et il serait perdu. On compte donc les images du
## jeu où le bouton était encore tenu, pas le temps qui passe. Godot borne la durée
## d'une image (0,13 s) : même très lentes, plusieurs images font un appui long.
##
##   commencer()     à l'appui
##   avancer(delta)  dans _process, à chaque image
##   bref(ms)        au relâchement

var _tenu := INF   # secondes ; INF : aucun appui commencé
var _image := 0    # celle de l'appui


func commencer() -> void:
	_tenu = 0.0
	_image = Engine.get_process_frames()


# Le delta de l'image de l'appui raconte l'image d'avant : il ne compte pas.
func avancer(delta: float) -> void:
	if Engine.get_process_frames() != _image:
		_tenu += delta


## Vrai si l'appui a duré moins de [param limite_ms]. Il est alors fini.
func bref(limite_ms: float) -> bool:
	var court := _tenu * 1000.0 < limite_ms
	_tenu = INF
	return court
