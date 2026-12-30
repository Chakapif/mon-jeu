extends Node3D
## =============================================================================
## forme_en_attente.gd — La place d'un modèle pas encore choisi : rien ne s'y voit, rien n'y arrête
## =============================================================================
## Posée par lieux.json (« scene »: scenes/mondes/forme_en_attente.tscn) avec ses « reglages » :
## « taille » [largeur, hauteur, profondeur] en mètres, « rond » pour un fût. Une forme simple là
## où l'on attend un vrai objet serait laide : la place reste vide. Le vrai modèle, une fois pris
## dans la galerie, la remplace dans la même ligne. Une ligne au journal : « [paysage] en attente ».

@export var taille := Vector3(2, 3, 2)
@export var rond := false
@export var vu_m := 600.0


func _ready() -> void:
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("paysage", "en attente : place vide de %s m en (%.0f ; %.0f)" % [taille, global_position.x, global_position.z])
