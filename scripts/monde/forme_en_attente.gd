extends StaticBody3D
## =============================================================================
## forme_en_attente.gd — Une forme simple de pierre, à la place d'un modèle pas encore choisi
## =============================================================================
## Posée par lieux.json (« scene »: scenes/mondes/forme_en_attente.tscn) avec ses « reglages » :
## « taille » [largeur, hauteur, profondeur] en mètres, « rond » pour un fût. Elle a sa taille,
## sa place et son corps, pour que le reste se règle autour ; le vrai modèle, une fois pris dans
## la galerie, la remplace dans la même ligne. Une ligne au journal : « [paysage] en attente ».

@export var taille := Vector3(2, 3, 2)
@export var rond := false
@export var vu_m := 600.0


func _ready() -> void:
	var dessin := MeshInstance3D.new()
	var forme: Shape3D
	if rond:
		var fut := CylinderMesh.new()
		fut.top_radius = taille.x * 0.4
		fut.bottom_radius = taille.x / 2.0
		fut.height = taille.y
		dessin.mesh = fut
		var cylindre := CylinderShape3D.new()
		cylindre.radius = taille.x / 2.0
		cylindre.height = taille.y
		forme = cylindre
	else:
		var boite := BoxMesh.new()
		boite.size = taille
		dessin.mesh = boite
		var plein := BoxShape3D.new()
		plein.size = taille
		forme = plein
	var pierre := StandardMaterial3D.new()
	pierre.albedo_color = Color(0.42, 0.41, 0.39)
	pierre.roughness = 0.95
	dessin.material_override = pierre
	dessin.position.y = taille.y / 2.0
	dessin.visibility_range_end = vu_m
	add_child(dessin)
	var corps := CollisionShape3D.new()
	corps.shape = forme
	corps.position.y = taille.y / 2.0
	add_child(corps)
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("paysage", "en attente : forme simple de %s m en (%.0f ; %.0f)" % [taille, global_position.x, global_position.z])
