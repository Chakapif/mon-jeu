extends SceneTree
## Photos du Soldat du futur : à la hanche, à l'œil sur un coup doré, grenade, recharge, habitant.
const Cartes := preload("res://scripts/cartes.gd")
class FausseSouris extends RefCounted:
	var mouse_mode := Input.MOUSE_MODE_VISIBLE
	func warp_mouse(_ou: Vector2) -> void:
		pass
var carte: Node
var joueur: CharacterBody3D
var soldat: Node

func _initialize() -> void:
	_lancer.call_deferred()

func _images(n: int) -> void:
	for i in n:
		await process_frame

func _photo(nom: String) -> void:
	RenderingServer.render_loop_enabled = true
	await _images(5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("photos_soldat/%s.jpg" % nom, 0.72)
	print("photo ", nom, " camera du soldat : ", soldat.vue.current)
	RenderingServer.render_loop_enabled = false

func _viser(point: Vector3) -> void:
	var vers: Vector3 = point - soldat.vue.global_position
	joueur.camera_rig.rotation.y = atan2(-vers.x, -vers.z)
	joueur.camera_rig.pitch_pivot.rotation.x = atan2(vers.y, Vector2(vers.x, vers.z).length())
	joueur.camera_rig.aligner_le_heros()

func _ennemi(id: String, ou: Vector3) -> Node3D:
	var e: Node3D = load("res://scenes/mannequin.tscn" if id == "mannequin" else "res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = id
	e.position = ou
	carte.add_child(e)
	return e

func _lancer() -> void:
	RenderingServer.render_loop_enabled = false
	DirAccess.make_dir_recursive_absolute("photos_soldat")
	root.get_node("Sauvegarde").actif = false
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 1500:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready() and current_scene.has_node("Player"):
			break
	carte = current_scene
	joueur = carte.get_node("Player")
	joueur.camera_rig.souris = FausseSouris.new()
	await _images(40)
	root.get_node("Joueur").personnage.immortel = true
	carte.get_node("FaconsDeJouer").prendre("soldat")
	soldat = carte.get_node("FaconsDeJouer/SoldatDuFutur")
	await _images(4)
	var scene: String = OS.get_cmdline_user_args()[0]
	await call("_scene_" + scene)
	print("fini")
	quit()



func _rangee() -> Array:
	var ici := _clairiere()
	joueur.global_position = ici + Vector3.UP * 0.3
	joueur.reset_physics_interpolation()
	await _images(3)
	var devant: Vector3 = joueur.devant()
	var cote := devant.cross(Vector3.UP)
	var tous: Array = []
	for k in 5:
		var e := _ennemi(["mannequin", "squelette_guerrier", "squelette_chevalier", "squelette_golem", "squelette_mage_feu"][k], ici + devant * 7.0 + cote * (k * 2.3 - 4.6) + Vector3.UP * 0.2)
		tous.append(e)
	await _images(20)
	for e: Node3D in tous:
		e.set_physics_process(false)
	return tous


# Les boites que touchent les balles, en fil : rouges a la tete. En jaune, la capsule d'avant.
func _montrer_les_boites(e: Node3D) -> void:
	var fil := ImmediateMesh.new()
	var noeud := MeshInstance3D.new()
	noeud.mesh = fil
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.no_depth_test = true
	carte.add_child(noeud)
	fil.surface_begin(Mesh.PRIMITIVE_LINES, m)
	for p: Dictionary in soldat.corps_vise._pieces(e):
		fil.surface_set_color(Color.RED if p["tete"] else Color.CYAN)
		var b: AABB = p["boite"]
		var place: Transform3D = soldat.corps_vise._place(p)
		for i in 8:
			for j in [1, 2, 4]:
				if i & j == 0:
					for c in [i, i | j]:
						fil.surface_add_vertex(place * (b.position + b.size * Vector3(c & 1, (c >> 1) & 1, (c >> 2) & 1)))
	fil.surface_end()
	var forme := MeshInstance3D.new()
	forme.mesh = e.collision.shape.get_debug_mesh()
	var j := StandardMaterial3D.new()
	j.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	j.albedo_color = Color.YELLOW
	forme.material_override = j
	carte.add_child(forme)
	forme.global_transform = e.collision.global_transform


func _scene_corps() -> void:
	var tous := await _rangee()
	soldat.fusil.visible = false
	_viser(tous[1].global_position.lerp(tous[2].global_position, 0.5) + Vector3.UP * 1.3)
	await _photo("corps-sans")
	for e: Node3D in tous:
		_montrer_les_boites(e)
	await _photo("corps-boites")


func _scene_tete() -> void:
	var tous := await _rangee()
	_viser(soldat.corps_vise.tete(tous[1]))
	await _images(30)
	soldat.ecart = 0.0
	soldat._envoyer(soldat.vue.global_position, -soldat.vue.global_basis.z, false)
	soldat._interface._touche = 99.0
	await _photo("tete-touchee")


func _scene_lunette() -> void:
	var tous := await _rangee()
	joueur.global_position -= joueur.devant() * 9.0
	joueur.reset_physics_interpolation()
	await _images(3)
	_viser(soldat.corps_vise.tete(tous[2]) if soldat.get("corps_vise") != null else tous[2].global_position + Vector3.UP * 1.9)
	soldat.fusil.position = soldat.fusil.HANCHE
	await _photo("lunette-hanche")
	soldat._vise = true
	soldat.part_visee = 0.45
	await _images(1)
	await _photo("lunette-passage")
	soldat._vise = true
	await _images(60)
	soldat._vise = true
	await _photo("lunette-dedans")


# Arme en main, en visant, viseur en deçà et au-delà de la portée, à la hanche et dans la lunette.
func _scene_armes() -> void:
	var tous := await _rangee()
	var portee: float = soldat.reglages["fusil"]["portee_m"]
	soldat.fusil.position = soldat.fusil.HANCHE if "HANCHE" in soldat.fusil else soldat.fusil.position
	_viser(tous[1].global_position + Vector3.UP * 1.2)
	await _images(40)
	await _photo("a-main")
	soldat._vise = true
	soldat.part_visee = 0.55
	await _images(1)
	soldat.set_process(false)
	await _photo("b-epaule")
	soldat.set_process(true)
	soldat._vise = true
	await _images(40)
	soldat._vise = true
	await _photo("c-lunette-pres")
	soldat._vise = false
	soldat.recharger() if soldat.balles < 30 else soldat.set("balles", 5)
	soldat.recharger()
	for i in 4:
		await _images(24)
		await _photo("e-recharge%d" % i)
	await _images(60)
	var devant: Vector3 = joueur.devant()
	joueur.global_position -= devant * (portee + 6.0)
	joueur.global_position.y += 14.0
	joueur.set_physics_process(false)
	joueur.reset_physics_interpolation()
	soldat.set_process(true)
	await _images(10)
	_viser(tous[2].global_position + Vector3.UP * 1.3)
	soldat._vise = true
	await _images(50)
	soldat._vise = true
	await _photo("d-lunette-loin")

# Un endroit sans arbre ni mur à moins de 17 m, au plus près du départ.
func _clairiere() -> Vector3:
	var espace := joueur.get_world_3d().direct_space_state
	var boule := SphereShape3D.new()
	boule.radius = 17.0
	for rayon in range(0, 200, 12):
		for k in 16:
			var x := sin(TAU * k / 16.0) * rayon
			var z := cos(TAU * k / 16.0) * rayon
			var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 80, z), Vector3(x, -30, z), 1 << 19))
			if sol.is_empty() or absf(sol["normal"].y) < 0.96 or sol["position"].y < -0.5:
				continue
			var r := PhysicsShapeQueryParameters3D.new()
			r.shape = boule
			r.transform.origin = sol["position"] + Vector3.UP * 17.6
			r.collision_mask = 5
			var bas := PhysicsShapeQueryParameters3D.new()
			var disque := CylinderShape3D.new()
			disque.radius = 16.0
			disque.height = 3.0
			bas.shape = disque
			bas.transform.origin = sol["position"] + Vector3.UP * 3.4
			bas.collision_mask = 5
			if espace.intersect_shape(r, 1).is_empty() and espace.intersect_shape(bas, 1).is_empty():
				print("clairiere ", sol["position"])
				return sol["position"]
	print("aucune clairiere")
	return joueur.global_position


