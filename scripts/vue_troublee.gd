extends CanvasLayer
## =============================================================================
## vue_troublee.gd — La vue du héros étourdi : brouillée, au rythme de son souffle
## =============================================================================
## Posé par etourdissement.gd, seulement avec « etourdi_sans_etoiles ». Réglages : « vue » de
## bdd/data/etourdi.json ; tout à 0, elle ne change plus rien à l'image.

const DESSIN := preload("res://scripts/vue_troublee.gdshader")
const NET_S := 0.5     # le temps que l'image redevienne nette, à la fin
const PREND_S := 0.12
const CREUX := 0.55    # entre deux souffles

var _matiere := ShaderMaterial.new()
var _souffle_s := 1.0


func _init(reglages: Dictionary) -> void:
	name = "VueTroublee"
	layer = 0  # sous le HUD : barres et sorts restent nets
	visible = false
	_souffle_s = reglages["souffle_toutes_s"]
	_matiere.shader = DESSIN
	for nom: String in reglages["vue"]:
		_matiere.set_shader_parameter(nom, reglages["vue"][nom])
	var ecran := ColorRect.new()
	ecran.set_anchors_preset(Control.PRESET_FULL_RECT)
	ecran.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ecran.material = _matiere
	add_child(ecran)


## [param passe], [param reste] : secondes depuis le début, et avant la fin.
func troubler(passe: float, reste: float) -> void:
	visible = reste > 0.0
	var souffle := lerpf(CREUX, 1.0, 0.5 + 0.5 * cos(TAU * passe / _souffle_s))
	_matiere.set_shader_parameter("force", souffle * smoothstep(0.0, PREND_S, passe) * smoothstep(0.0, NET_S, reste))
