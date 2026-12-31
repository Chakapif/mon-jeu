extends StaticBody3D
## =============================================================================
## trone_grande_salle.gd — Le trône au fond de la grande salle de la Forteresse du Nord
## =============================================================================
## Le trône, son estrade et leurs collisions sont dans scenes/chateau_nord/grande_salle.tscn ;
## le trône et ses tentures sortent d'outils/chateau_nord/trone_de_pierre.py, sans image : ce script
## leur pose les matières choisies dans la scène (la pierre des murs de la salle, à l'échelle ; la
## toile teinte des tentures). Il écrit une ligne au journal de partie, la première fois que le
## héros arrive devant : « [salle] devant le trône ».

## Au-delà, on est dehors : le trône ne se dessine plus (m).
const VU_M := 28.0

@export var pierre: Material
@export var tenture: Material

var _vu := false


func _ready() -> void:
	for maille: MeshInstance3D in $Siege.find_children("*", "MeshInstance3D", true, false):
		maille.material_override = pierre
	for maille: MeshInstance3D in $Tentures.find_children("*", "MeshInstance3D", true, false):
		maille.material_override = tenture
	for dessin: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		dessin.visibility_range_end = VU_M
	$Devant.body_entered.connect(_arrivee)


func _arrivee(corps: Node3D) -> void:
	if _vu or not corps.is_in_group("joueur"):
		return
	_vu = true
	get_node("/root/Debug").noter("salle", "devant le trône de la grande salle")
