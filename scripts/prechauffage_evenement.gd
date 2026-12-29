extends Node3D
## =============================================================================
## prechauffage_evenement.gd — Dessine une première fois, hors de vue, ce qui va paraître
## =============================================================================
## Complète prechauffage.gd (écran de chargement), qui ne voit pas ce qui
## n'existe pas encore. Une matière se compile et une texture se charge à leur premier dessin : d'où
## une saccade. Des échantillons minuscules sont dessinés quelques images sous
## le sol, devant la caméra (rien ne masque leur dessin, le sol les cache), puis
## cachés. Ils restent en mémoire : les matières ne sont pas recompilées.

const Arc := preload("res://scripts/arc_de_feu.gd")
const Cascades := preload("res://scripts/cascades.gd")
const Danger := preload("res://scripts/effets_danger.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const Portail := preload("res://scripts/portail_foudre.gd")
const PortailCrocs := preload("res://scripts/portail_crocs/portail_crocs.gd")
const Sorcier := preload("res://scripts/sorcier.gd")
const MiseEnScene := preload("res://scripts/mise_en_scene.gd")

const IMAGES := 12
const DISTANCE := 40.0
const SOUS_LE_JOUEUR := 8.0


## "modeles" : les acteurs dont les formes et les matières sont à préparer. "montrer" : qui
## dessine les témoins, par petits lots (premiere_vue.gd) ; sinon, la caméra du jeu.
func preparer(modeles: Array, montrer := Callable()) -> void:
	await get_tree().process_frame
	var camera := get_viewport().get_camera_3d()
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	if camera == null or joueur == null:
		return
	top_level = true
	var lieu := camera.global_position - camera.global_basis.z * DISTANCE
	lieu.y = minf(lieu.y, joueur.global_position.y - SOUS_LE_JOUEUR)
	global_position = lieu
	_lumiere()
	for modele: Node in modeles:
		_formes(modele)
	_matieres()
	Cascades.temoins(self)
	_feu()
	_portails()
	var sorcier := Sorcier.creer()
	add_child(sorcier)
	sorcier.scale = Vector3.ONE * 0.1
	EffetsSorts.eclair(self, lieu, lieu + Vector3.RIGHT * 0.3)
	if montrer.is_valid():
		await montrer.call(self)
	else:
		for i in IMAGES:
			await get_tree().process_frame
	# Les matières sont prêtes ; les lumières, elles, n'ont plus à exister.
	for lampe in find_children("*", "OmniLight3D", true, false):
		lampe.free()
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED


# Une lumière : les matières éclairées ont leur propre version.
func _lumiere() -> void:
	var lampe := OmniLight3D.new()
	lampe.omni_range = 3.0
	lampe.position = Vector3.UP
	add_child(lampe)


func _formes(modele: Node) -> void:
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		if maille.mesh == null:
			continue
		var copie := MeshInstance3D.new()
		copie.mesh = maille.mesh
		copie.material_override = maille.material_override
		for i in maille.mesh.get_surface_count():
			copie.set_surface_override_material(i, maille.get_surface_override_material(i))
		var taille := maille.mesh.get_aabb().get_longest_axis_size()
		copie.scale = Vector3.ONE * (0.3 / maxf(taille, 0.01))
		add_child(copie)
		# La coupe du portail, sur les textures du boss.
		for i in maille.mesh.get_surface_count():
			var origine := maille.get_active_material(i) as BaseMaterial3D
			if origine != null and origine.albedo_texture != null:
				_boite(MiseEnScene.matiere_de_coupe(origine, lieu_de_coupe(), Vector3.BACK))


func lieu_de_coupe() -> Vector3:
	return global_position + Vector3.FORWARD


# Les effets sans texture : pleins ou transparents, seuls ou en nuée.
func _matieres() -> void:
	var transparente := Danger._matiere(Color(1.0, 0.45, 0.05, 0.85))
	var deux_faces := Danger._matiere(Color(0.9, 0.1, 0.1, 0.35))
	deux_faces.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pleine := StandardMaterial3D.new()
	pleine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for matiere: Material in [transparente, deux_faces, pleine]:
		_boite(matiere)
		var forme := BoxMesh.new()
		forme.size = Vector3.ONE * 0.1
		forme.material = matiere
		var nuee := CPUParticles3D.new()
		nuee.mesh = forme
		nuee.amount = 4
		nuee.lifetime = 0.2
		add_child(nuee)


func _boite(matiere: Material) -> void:
	var forme := BoxMesh.new()
	forme.size = Vector3.ONE * 0.2
	var boite := MeshInstance3D.new()
	boite.mesh = forme
	boite.material_override = matiere
	add_child(boite)


# Un tout petit arc : le ruban, les flammes et la fumée.
func _feu() -> void:
	var arc := Arc.new()
	add_child(arc)
	arc.global_transform = Transform3D(Basis().scaled(Vector3.ONE * 0.02), global_position)
	arc.poser(PackedVector3Array([Vector3.ZERO, Vector3.RIGHT]),
			PackedVector3Array([Vector3.FORWARD, Vector3.BACK,
				Vector3.RIGHT + Vector3.FORWARD, Vector3.RIGHT + Vector3.BACK]),
			PackedFloat32Array([0.0, 0.0]), {}, PackedByteArray([1, 1]))
	arc.avancer(1.0)


func _portails() -> void:
	for sorte: Array in [["vide", Color(0.45, 0.65, 1.0)], ["braise", Color(1.0, 0.35, 0.3)]]:
		var porte: Portail = PortailCrocs.nouveau(sorte[0])
		porte.couleur = sorte[1]
		porte.sons_crepitement = [] as Array[String]
		add_child(porte)
		porte.scale = Vector3.ONE * 0.05
		porte.visible = true
		porte.set_process(true)
		if porte is PortailCrocs:
			porte.poser()
