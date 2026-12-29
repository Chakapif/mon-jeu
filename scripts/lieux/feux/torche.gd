extends Node3D
## =============================================================================
## torche.gd — L'image de la torche : elle dit elle-même le temps qui lui reste
## =============================================================================
## Pas de compteur à l'écran : la flamme rapetisse, sa lumière aussi, puis plus rien.

const Flamme := preload("res://scripts/lieux/flamme.gd")
const Bucher := preload("res://scripts/lieux/feux/bucher.gd")
const LONG := 0.85

var flamme: Node3D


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


## [param part] : 1, elle vient d'être allumée ; 0, elle est morte.
func montrer(part: float) -> void:
	if part <= 0.0:
		if flamme.allumee:
			flamme.eteindre(0.25)
		return
	if not flamme.allumee:
		flamme.allumer(0.2)
	flamme.scale = Vector3.ONE * lerpf(0.4, 1.15, part)
	flamme.energie = lerpf(0.35, 1.7, part)
