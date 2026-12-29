extends CanvasLayer
## =============================================================================
## voile.gd — On entre dans un monde, ou on en sort, à travers sa matière
## =============================================================================
## Fumée, eau ou nuage : elle couvre l'écran et se déchire en une seconde, du centre vers
## les bords. Posé sur la racine : il survit à la plateforme qui l'a créé. Il ne prend ni
## clic ni touche, et ne retarde rien.

const Bruit := preload("res://scripts/boss_final/monde/bruit_de_monde.gd")
const DECHIRE := preload("res://scripts/boss_final/monde/voile.gdshader")


## [param reglages] : « couleur », « bord » et « duree_s ».
static func passer(noeud: Node, reglages: Dictionary) -> void:
	if noeud.is_inside_tree() and DisplayServer.get_name() != "headless":
		var voile: CanvasLayer = new()
		voile.layer = 5
		voile._preparer(reglages)
		noeud.get_tree().root.add_child.call_deferred(voile)


func _preparer(reglages: Dictionary) -> void:
	var matiere := ShaderMaterial.new()
	matiere.shader = DECHIRE
	matiere.set_shader_parameter("bruit", Bruit.creer())
	matiere.set_shader_parameter("couleur", Color(reglages["couleur"]))
	matiere.set_shader_parameter("bord", Color(reglages["bord"]))
	var ecran := ColorRect.new()
	ecran.material = matiere
	ecran.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ecran.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(ecran)
	ready.connect(func() -> void:
		var dechire := create_tween()
		dechire.tween_method(func(part: float) -> void: matiere.set_shader_parameter("part", part),
			0.0, 1.0, float(reglages["duree_s"])).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
		dechire.tween_callback(queue_free))
