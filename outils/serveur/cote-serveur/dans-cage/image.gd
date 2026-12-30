extends SceneTree
## Ouvre une scène du jeu, laisse passer quelques images, enregistre la vue. Lancé par jeu-image.
var _n := 0
var _a: PackedStringArray
var _t := Time.get_ticks_msec()
func _initialize() -> void:
	_a = OS.get_cmdline_user_args()
	if change_scene_to_file(_a[0]) != OK:
		printerr("jeu-image : scène introuvable ", _a[0]); quit(2)
func _process(_d: float) -> bool:
	_n += 1
	if _n == 2: print("jeu-image : scène ouverte en ", (Time.get_ticks_msec() - _t) / 1000.0, " s")
	if _n < int(_a[2]): return false
	var i := root.get_texture().get_image()
	var e := i.save_jpg(_a[1], 0.92) if _a[1].ends_with(".jpg") else i.save_png(_a[1])
	print("jeu-image : ", _a[1], " ", i.get_size(), " après ", _n, " images, ", (Time.get_ticks_msec() - _t) / 1000.0, " s")
	quit(0 if e == OK else 1)
	return false
