extends Node3D
## =============================================================================
## torche.gd — L'image de la torche : une flamme vive, ou plus rien
## =============================================================================
## Rien à l'écran ne dit si elle brûle encore : c'est elle qu'on regarde.

const Flamme := preload("res://scripts/lieux/flamme.gd")
const Bucher := preload("res://scripts/lieux/feux/bucher.gd")
const LONG := 0.85
const VENT := 0.09       # penchée vers l'arrière, par m/s
const VENT_MAX := 1.0    # 45 degrés
const LISSE_S := 0.12

var flamme: Node3D

var _vitesse := Vector3.ZERO
var _avant := Vector3.INF


func _init() -> void:
	var manche := MeshInstance3D.new()
	var bois := CylinderMesh.new()
	bois.top_radius = 0.032
	bois.bottom_radius = 0.022
	bois.height = LONG
	bois.radial_segments = 8
	manche.mesh = bois
	manche.material_override = Bucher.bois()
	manche.position.y = LONG * 0.2
	add_child(manche)
	var tete := MeshInstance3D.new()
	var etoupe := CylinderMesh.new()
	etoupe.top_radius = 0.062
	etoupe.bottom_radius = 0.045
	etoupe.height = 0.2
	etoupe.radial_segments = 10
	tete.mesh = etoupe
	var charbon := StandardMaterial3D.new()
	charbon.albedo_color = Color(0.05, 0.043, 0.04)
	charbon.roughness = 1.0
	tete.material_override = charbon
	tete.position.y = LONG * 0.66
	add_child(tete)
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
