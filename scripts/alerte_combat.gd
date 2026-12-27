extends CanvasLayer
## =========================================================================
## alerte_combat.gd — Le combat au bord de l'écran
## =========================================================================
## Créé par combat_action.gd, sous l'interface.
##   cadre sombre et discret   quelqu'un te poursuit
##   cadre rouge, bref         tu viens d'être blessé
##   flèche                    un ennemi hors du champ prépare un coup, de la
##                             couleur dont il brille

const MAX_FLECHES := 4
const MARGE := 48.0
const DUREE_AMBIANCE := 0.6
const CODE := "shader_type canvas_item;
uniform float blessure = 0.0;
uniform float ambiance = 0.0;
void fragment() {
	vec2 bord = abs(UV - 0.5) * 2.0;
	float d = max(pow(bord.x, 3.0), pow(bord.y, 3.0));
	float rouge = smoothstep(0.25, 1.0, d) * blessure * 0.85;
	float sombre = smoothstep(0.55, 1.15, d) * ambiance * 0.5;
	COLOR = vec4(mix(vec3(0.16, 0.02, 0.02), vec3(0.75, 0.0, 0.0), step(sombre, rouge)), max(rouge, sombre));
}"

var _effets: Node
var _melee: Node
var _bord := ShaderMaterial.new()
var _ambiance := 0.0
var _fleches: Array[Polygon2D] = []


func _ready() -> void:
	name = "AlerteCombat"
	layer = 0
	_effets = get_tree().get_first_node_in_group("effets_combat")
	_melee = get_tree().get_first_node_in_group("melee_ennemis")
	_bord.shader = Shader.new()
	_bord.shader.code = CODE
	var cadre := ColorRect.new()
	cadre.name = "Cadre"
	cadre.material = _bord
	cadre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cadre)
	cadre.set_anchors_preset(Control.PRESET_FULL_RECT)
	for i in MAX_FLECHES:
		var fleche := Polygon2D.new()
		fleche.polygon = PackedVector2Array([Vector2(26, 0), Vector2(-14, 20), Vector2(-5, 0), Vector2(-14, -20)])
		fleche.visible = false
		add_child(fleche)
		_fleches.append(fleche)


func _process(delta: float) -> void:
	_ambiance = move_toward(_ambiance, 1.0 if _melee.en_combat() else 0.0, delta / DUREE_AMBIANCE)
	_bord.set_shader_parameter("ambiance", _ambiance)
	_bord.set_shader_parameter("blessure", _effets.rouge)
	_montrer_les_fleches()


func _montrer_les_fleches() -> void:
	var camera := get_viewport().get_camera_3d()
	var hors_champ := []
	if camera != null:
		hors_champ = _melee.en_preparation().filter(func(ennemi): return not _a_l_ecran(camera, ennemi))
	for i in MAX_FLECHES:
		_fleches[i].visible = i < hors_champ.size()
		if i < hors_champ.size():
			_pointer(_fleches[i], camera, hors_champ[i])


func _a_l_ecran(camera: Camera3D, ennemi: Node3D) -> bool:
	var corps := ennemi.global_position + Vector3.UP
	return not camera.is_position_behind(corps) \
		and get_viewport().get_visible_rect().has_point(camera.unproject_position(corps))


# Comme vue du dessus : ce qui est derrière la caméra est en bas de l'écran.
func _pointer(fleche: Polygon2D, camera: Camera3D, ennemi: Node3D) -> void:
	var ici := camera.global_transform.affine_inverse() * ennemi.global_position
	var sens := Vector2(ici.x, ici.z).normalized()
	var demi := get_viewport().get_visible_rect().size / 2.0
	var portee := minf((demi.x - MARGE) / maxf(absf(sens.x), 0.001), (demi.y - MARGE) / maxf(absf(sens.y), 0.001))
	fleche.position = demi + sens * portee
	fleche.rotation = sens.angle()
	fleche.color = ennemi.COULEUR_FRAPPE if ennemi.va_frapper() else ennemi.COULEUR_VISE
