extends Node3D
## =============================================================================
## torche.gd — L'image de la torche : une flamme vive, ou plus rien
## =============================================================================
## Rien à l'écran ne dit si elle brûle encore : c'est elle qu'on regarde.

const Flamme := preload("res://scripts/lieux/flamme.gd")
const MODELE := preload("res://assets/objets/torche_a_main.glb")
const LONG := 0.85
const LOIN_M := 60.0   # le bois ne se dessine plus au-delà
const VENT := 0.09       # penchée vers l'arrière, par m/s
const VENT_MAX := 1.0    # 45 degrés
const LISSE_S := 0.12

var flamme: Node3D

var _vitesse := Vector3.ZERO
var _avant := Vector3.INF


func _init() -> void:
	var bois: Node3D = MODELE.instantiate()  # sa flamme est à l'origine
	bois.position.y = LONG * 0.72
	for vue: GeometryInstance3D in bois.find_children("*", "GeometryInstance3D", true, false):
		vue.visibility_range_end = LOIN_M  # au-delà, la flamme seule : le bois et son ombre ne font plus que quelques points
		vue.visibility_range_end_margin = 5.0
		vue.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(bois)
	flamme = Flamme.poser(self, Vector3.UP * LONG * 0.72, 0.55, 9.0)
	flamme.scale = Vector3.ONE * 1.15
	flamme.energie = 1.7
	flamme.suivre_son_porteur()


# Elle monte toujours, et se couche derrière celui qui court.
func _process(delta: float) -> void:
	var ici := global_position
	if delta <= 0.0 or not visible:
		return
	if _avant.is_finite() and _avant.distance_to(ici) < 3.0:  # au-delà, il a été déplacé
		_vitesse = _vitesse.lerp((ici - _avant) / delta, minf(delta / LISSE_S, 1.0))
	_avant = ici
	var recul := (-_vitesse * Vector3(1.0, 0.0, 1.0) * VENT).limit_length(VENT_MAX)
	var vers := global_basis.inverse() * (Vector3.UP + recul)
	flamme.quaternion = Quaternion(Vector3.UP, vers.normalized())


func montrer(vive: bool) -> void:
	if vive and not flamme.allumee:
		flamme.allumer(0.2)
	elif flamme.allumee and not vive:
		flamme.eteindre(0.25)
