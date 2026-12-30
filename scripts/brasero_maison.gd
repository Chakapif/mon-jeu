extends StaticBody3D
## Le brasero de la maison : le panier est vide dans le modèle, on y met des bûches
## noircies sur un lit de braise (scenes/meubles/brasero.tscn).

@export var charbon: StandardMaterial3D


func _ready() -> void:
	for buche: Node in [$Buche1, $Buche2, $Buche3]:
		for forme: MeshInstance3D in buche.find_children("*", "MeshInstance3D", true, false):
			forme.material_override = charbon
