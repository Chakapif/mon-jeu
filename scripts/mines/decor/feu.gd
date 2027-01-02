extends StaticBody3D
## Un feu des mines (vasque, braseros). Cacher « Feu » l'éteint : ses braises se cachent avec.
## Les charbons noirs restent.

@onready var feu: OmniLight3D = $Feu
@onready var _braises: MeshInstance3D = $Modele/Braises


func _ready() -> void:
	feu.visibility_changed.connect(_suivre)
	_suivre()


func _suivre() -> void:
	_braises.visible = feu.visible
