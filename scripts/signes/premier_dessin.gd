extends Node
## =============================================================================
## premier_dessin.gd — Montre une fois chaque matière des signes pendant le chargement
## =============================================================================
## gl_compatibility compile une matière à son premier dessin : sans ce tour, le premier
## « ! » ou la première météorite figerait l'image. Tout est posé devant la caméra derrière
## l'écran « Chargement… » (prechauffage.gd), puis ce nœud s'en va. Une matière que la
## lumière éclaire se compile à part selon qu'une lampe l'atteint : elle est montrée deux fois.

const Signes := preload("res://scripts/signes/signes.gd")
const MeteoriteRelief := preload("res://scripts/signes/meteorite_relief.gd")
const NIVEAU := preload("res://scenes/effets/montee_niveau_volutes.tscn")
const SANS_LAMPE := 1 << 19  # calque d'affichage qu'aucune lampe n'éclaire
const IMAGES := 8


func _init() -> void:
	name = "PremierDessin"


func _ready() -> void:
	get_node("/root/Debug").noter("signes", "allure : %s" % Signes.style())
	if DisplayServer.get_name() == "headless":
		queue_free()
		return
	if get_tree().get_first_node_in_group("prechauffage") == null:
		await get_tree().process_frame
	while is_inside_tree() and get_viewport().disable_3d:
		await get_tree().process_frame
	if not is_inside_tree():
		return  # la carte s'est refermée pendant l'attente
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		queue_free()
		return
	var temoin := Node3D.new()
	add_child(temoin)
	temoin.global_transform = camera.global_transform
	for devant in [false, true]:
		_carre(temoin, Signes.matiere("appel", Color.WHITE, devant), 1)
	for filet: Mesh in [Signes.goutte(), Signes.trait_de_vent(), Signes.eclat(Color.WHITE)]:
		_carre(temoin, filet.surface_get_material(0), 1)
	var annonce: Node3D
	if MeteoriteRelief.possible(get_tree()):
		var niveau := NIVEAU.instantiate()
		temoin.add_child(niveau)
		niveau.position = Vector3(0, -1.0, -5.0)
		var lampe := OmniLight3D.new()
		lampe.light_energy = 0.01
		lampe.omni_range = 30.0
		lampe.light_cull_mask = ~SANS_LAMPE
		temoin.add_child(lampe)
		for calque in [1, SANS_LAMPE]:
			_carre(temoin, MeteoriteRelief._roche(1.0), calque)
			_carre(temoin, MeteoriteRelief.terre(), calque)
		annonce = MeteoriteRelief.DALLES.instantiate()
		annonce.forme = "cratere"
		annonce.boss = MeteoriteRelief.MATIERE
		temoin.add_child(annonce)
		var zone: Array = annonce.rond(1.5)
		var ici := camera.global_transform * Vector3(0, -0.6, -5.0)
		annonce.annoncer(Transform3D(Basis.IDENTITY, ici), zone[0], zone[1], ici)
		annonce.suivre(0.5)
	for i in IMAGES:
		if annonce != null and i == IMAGES / 2:
			annonce.frapper()  # les dalles et la poussière du choc, vues elles aussi
		if not is_instance_valid(camera):
			break
		temoin.global_transform = camera.global_transform  # elle fait un tour pendant ce temps
		await get_tree().process_frame
	queue_free()


func _carre(parent: Node3D, matiere: Material, calque: int) -> void:
	var carre := MeshInstance3D.new()
	carre.mesh = Signes.quad()
	carre.material_override = matiere
	carre.layers = calque
	carre.scale = Vector3.ONE * 0.2
	parent.add_child(carre)
	carre.position = Vector3(parent.get_child_count() * 0.15 - 0.6, 0.0, -3.0)
