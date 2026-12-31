extends Node3D
## =============================================================================
## trou_de_bombe.gd — Ce que laisse la bombe : la terre soulevée, le trou, les mottes, la fumée
## =============================================================================
## Ne fait que montrer ; la boule de feu et les dégâts sont dans explosion.gd.
## Le trou est celui du plongeon, la gerbe et la fumée celles d'une météorite. Leur taille est
## donnée à chaque grain : ils vivent dans le monde, où l'échelle du nœud ne les agrandit pas.
##     TrouDeBombe.poser(carte, point, 12.0, reglages["avion"]["bombe"]["trou"])

const Calques := preload("res://scripts/calques.gd")
const Trou := preload("res://scripts/trou_de_terre.gd")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const CHOC := preload("res://scenes/effets/meteorite_choc.tscn")
const FUMEE := preload("res://scenes/effets/meteorite_fumee.tscn")
const TERRE := preload("res://assets/matieres/terre.webp")
const RAYON_DES_SCENES := 4.0


static func poser(monde: Node3D, point: Vector3, rayon: float, fiche: Dictionary) -> Node3D:
	var ici: Node3D = (load("res://scripts/soldat/trou_de_bombe.gd") as GDScript).new()
	ici.name = "TrouDeBombe"
	ici.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	monde.add_child(ici, true)
	ici.global_position = point
	Trou.poser(monde, point, rayon * float(fiche["part_du_rayon"]), fiche["reste_s"], fiche["relief"])
	ici._soulever(rayon / RAYON_DES_SCENES, fiche)
	ici._semer_les_mottes(rayon, fiche)
	var fin := ici.create_tween()
	fin.tween_interval(fiche["reste_s"])
	fin.tween_callback(ici.queue_free)
	return ici


func _soulever(fois: float, fiche: Dictionary) -> void:
	var choc: Node3D = CHOC.instantiate()
	choc.get_node("Pierres").free()  # la météorite taille les siennes elle-même
	Poussiere.au_lieu_des_taches([choc.get_node("Anneau"), choc.get_node("Colonne"), choc.get_node("Terre")])
	add_child(choc)
	for gerbe: CPUParticles3D in choc.find_children("*", "CPUParticles3D"):
		_agrandir(gerbe, fois, fois * float(fiche["elan"]))
		gerbe.emitting = true
	var eclair: OmniLight3D = choc.get_node("Eclair")
	eclair.omni_range *= fois
	eclair.create_tween().tween_property(eclair, "light_energy", 0.0, 1.0)
	var fumee: CPUParticles3D = FUMEE.instantiate()
	_agrandir(fumee, fois * float(fiche["fumee_large"]), fois)
	fumee.amount = int(fiche["fumees"])
	fumee.lifetime = fiche["fumee_vit_s"]
	fumee.color_ramp = _teinte(Color(fiche["fumee_couleur"]))
	Poussiere.au_lieu_des_taches([fumee], Color(fiche["fumee_couleur"]))
	add_child(fumee)
	fumee.create_tween().tween_callback(fumee.set_emitting.bind(false)).set_delay(fiche["fumee_s"])


static func _agrandir(gerbe: CPUParticles3D, taille: float, elan: float) -> void:
	gerbe.scale_amount_min *= taille
	gerbe.scale_amount_max *= taille
	gerbe.initial_velocity_min *= elan
	gerbe.initial_velocity_max *= elan
	gerbe.emission_sphere_radius *= taille
	gerbe.emission_ring_radius *= taille
	gerbe.emission_ring_inner_radius *= taille


# Rousse au ras du feu, puis de la couleur donnée, puis plus rien.
static func _teinte(couleur: Color) -> Gradient:
	var teinte := Gradient.new()
	teinte.offsets = PackedFloat32Array([0.0, 0.12, 0.6, 1.0])
	teinte.colors = PackedColorArray([Color(0.55, 0.27, 0.1, 0.0), couleur, Color(couleur * 0.9, couleur.a * 0.7), Color(couleur, 0.0)])
	return teinte


# De la terre jetée autour du trou, plus serrée près du bord, en un seul dessin.
func _semer_les_mottes(rayon: float, fiche: Dictionary) -> void:
	var boule := SphereMesh.new()
	boule.radius = 0.5
	boule.height = 0.75
	boule.radial_segments = 6
	boule.rings = 3
	var matiere := StandardMaterial3D.new()
	matiere.albedo_texture = TERRE
	matiere.albedo_color = Color(0.5, 0.43, 0.36)
	matiere.roughness = 1.0
	var mottes := MultiMesh.new()
	mottes.transform_format = MultiMesh.TRANSFORM_3D
	mottes.mesh = boule
	mottes.instance_count = int(fiche["mottes"])
	var bord: float = rayon * float(fiche["part_du_rayon"])
	for i in mottes.instance_count:
		var loin := bord * 0.75 + (rayon * 1.1 - bord * 0.75) * pow(randf(), 1.8)
		var taille := randf_range(0.25, 1.0) * lerpf(1.0, 0.45, clampf((loin - bord) / rayon, 0.0, 1.0))
		var place := _au_sol(Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * loin)
		var tournee := Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU)
		mottes.set_instance_transform(i, Transform3D(tournee.scaled(Vector3(1.0, 0.65, 1.2) * taille), place + Vector3.UP * taille * 0.12))
	var dessin := MultiMeshInstance3D.new()
	dessin.name = "Mottes"
	dessin.multimesh = mottes
	dessin.material_override = matiere
	add_child(dessin)


func _au_sol(ecart: Vector3) -> Vector3:
	var ici := global_position + ecart
	var requete := PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 4.0, ici + Vector3.DOWN * 6.0, Calques.DECOR)
	for heros: CollisionObject3D in get_tree().get_nodes_in_group("joueur"):
		requete.exclude += [heros.get_rid()]
	var sol := get_world_3d().direct_space_state.intersect_ray(requete)
	return ecart if sol.is_empty() else sol["position"] - global_position
