extends OmniLight3D
## =============================================================================
## lueur_du_coffre.gd — La lueur violette au fond du coffre du Néant
## =============================================================================
## Une seule lampe, sans particules. Elle dérive lentement entre les crocs : leurs ombres
## bougent sur le dessous du couvercle. Le coffre se voit ainsi de loin dans le noir.
## À poser dans le modèle du coffre (échelle 1) ; [method s_ouvrir] quand le couvercle se lève.

const TEINTE := Color(0.55, 0.28, 1.0)
const REPOS := Vector3(0.0, 0.72, 0.05)      # juste au-dessus des volutes, sous les crocs
const DERIVE := Vector3(0.36, 0.03, 0.16)    # jusqu'où elle s'écarte, en mètres
const ENTROUVERT := 6.0                      # sa force quand le coffre attend
const OUVERT := 12.0                         # puis quand il est grand ouvert
const PORTEE := 9.0
const LENTEUR := 0.16                        # un aller et retour toutes les six secondes environ

var force := ENTROUVERT

var _bruit := FastNoiseLite.new()
var _t := randf() * 100.0


func _init() -> void:
	name = "Lueur"
	light_color = TEINTE
	light_specular = 0.6
	omni_range = PORTEE
	omni_attenuation = 1.2
	shadow_enabled = true  # sinon elle traverserait les planches et éclairerait le sol tout autour
	shadow_bias = 0.05
	_bruit.frequency = 1.0
	position = REPOS


func _process(delta: float) -> void:
	_t += delta * LENTEUR
	position = REPOS + DERIVE * 1.6 * Vector3(_bruit.get_noise_2d(_t, 0.0), _bruit.get_noise_2d(_t, 50.0), _bruit.get_noise_2d(_t, 100.0))
	light_energy = force * (1.0 + 0.35 * _bruit.get_noise_2d(_t * 1.7, 150.0))


## Le couvercle se lève en [param duree] secondes : la lueur monte avec lui.
func s_ouvrir(duree: float) -> void:
	create_tween().tween_property(self, "force", OUVERT, duree)
