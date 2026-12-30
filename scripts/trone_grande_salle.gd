extends StaticBody3D
## =============================================================================
## trone_grande_salle.gd — Le trône au fond de la grande salle de la Forteresse du Nord
## =============================================================================
## Le trône, son estrade et leurs collisions sont dans scenes/chateau_nord/grande_salle.tscn ;
## le modèle sort d'outils/chateau_nord/objets.py. Ce script n'écrit qu'une ligne au journal
## de partie, la première fois que le héros arrive devant : « [salle] devant le trône ».

var _vu := false


func _ready() -> void:
	$Devant.body_entered.connect(_arrivee)


func _arrivee(corps: Node3D) -> void:
	if _vu or not corps.is_in_group("joueur"):
		return
	_vu = true
	get_node("/root/Debug").noter("salle", "devant le trône de la grande salle")
