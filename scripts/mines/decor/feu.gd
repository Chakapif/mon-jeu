extends StaticBody3D
## Un feu des mines (vasque, braseros). Cacher « Feu » l'éteint : ses braises se cachent avec,
## et il se tait. Les charbons noirs restent.

@onready var feu: OmniLight3D = $Feu
@onready var _braises: MeshInstance3D = $Modele/Braises
@onready var _bruit: AudioStreamPlayer3D = get_node("/root/Sons").attacher("feu_qui_brule", feu)


func _ready() -> void:
	feu.visibility_changed.connect(_suivre)
	_suivre()


func _suivre() -> void:
	_braises.visible = feu.visible
	if _bruit != null:  # muet là où aucun son n'est prévu
		_bruit.playing = feu.visible
