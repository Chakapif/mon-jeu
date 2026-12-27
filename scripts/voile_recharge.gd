extends TextureProgressBar
## Voile sombre qui se retire en tournant sur une case pendant sa recharge, avec
## le temps restant par-dessus. Commun aux sorts (emplacement_sort.gd) et aux
## objets (case_objet.gd).

var etiquette := Label.new()


func _init(taille_texte := 18) -> void:
	name = "Voile"
	var noir := GradientTexture2D.new()
	noir.gradient = Gradient.new()
	noir.gradient.colors = PackedColorArray([Color.WHITE, Color.WHITE])
	noir.gradient.offsets = PackedFloat32Array([0.0, 1.0])
	texture_progress = noir
	tint_progress = Color(0, 0, 0, 0.7)
	fill_mode = TextureProgressBar.FILL_COUNTER_CLOCKWISE
	nine_patch_stretch = true
	step = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	etiquette.name = "EtiquetteRecharge"
	etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiquette.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	etiquette.add_theme_font_size_override("font_size", taille_texte)
	etiquette.add_theme_color_override("font_outline_color", Color.BLACK)
	etiquette.add_theme_constant_override("outline_size", 5)
	add_child(etiquette)
	definir(0.0, 0.0)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	etiquette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## [param restant] secondes sur [param duree] ; 0 : prête, plus de voile.
func definir(restant: float, duree: float) -> void:
	max_value = maxf(duree, restant)
	value = restant
	visible = restant > 0.0
	# Arrondi au-dessus : jamais « 0s » tant que la case n'est pas prête.
	etiquette.text = "%ds" % ceili(restant) if restant > 0.0 else ""
