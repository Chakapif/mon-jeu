extends Node3D
## =============================================================================
## debris.gd — Les morceaux d'un objet qui éclate : ils volent, rebondissent, disparaissent
## =============================================================================
##     Debris.lancer(scene, morceaux, zone, vers, matiere, reglages)
## [param morceaux] : les vrais modèles de l'objet, {"maillage", "repere", "matieres"}, et
## "boite" si le modèle ne dessine qu'une partie de ses points.
## [param zone] : ce qu'il occupait, dans le monde. S'y ajoutent des éclats de sa matière.
## Rien n'arrête ni ne blesse personne : pas de RigidBody3D de Godot, trente corps
## pousseraient les héros. Une fois tout au sol, plus aucun calcul ; ensuite ils s'enfoncent.

const BOIS := preload("res://assets/enchanteresse/lutrin/matieres/bois_sombre_c.jpg")
const GRAVITE := 15.0
const ENFONCE_S := 1.5
const GROUPE := &"debris"
const DUREE_MAX := 6.0  # s : passé ce temps, ce qui bouge encore est posé d'office

var _corps: Array[Dictionary] = []  # noeud OU rang d'éclat ; place, vitesse, base, axe, tour, sol, rayon
var _eclats: MultiMesh
var _reste := 0.0
var _vole := 0.0
var _poses := false


static func lancer(scene: Node3D, morceaux: Array, zone: AABB, vers: Vector3, matiere: String, reglages: Dictionary) -> Node3D:
	var anciens := scene.get_tree().get_nodes_in_group(GROUPE)
	for i in anciens.size() - int(reglages["tas_a_la_fois"]) + 1:
		anciens[i].queue_free()
	var tas: Node3D = (load("res://scripts/debris.gd") as GDScript).new()
	tas.name = "Debris"
	tas.top_level = true
	scene.add_child(tas, true)
	tas.global_transform = Transform3D.IDENTITY
	tas.add_to_group(GROUPE)
	tas._reste = float(reglages["restent_s"])
	var elan := (vers * Vector3(1.0, 0.0, 1.0)).normalized()
	for morceau: Dictionary in morceaux:
		tas._ajouter_un_modele(morceau, zone, elan)
	if matiere != "feuilles":
		tas._ajouter_des_eclats(zone, elan, matiere, int(reglages["eclats"]), morceaux)
	return tas


func _ajouter_un_modele(morceau: Dictionary, zone: AABB, elan: Vector3) -> void:
	var maillage: Mesh = morceau["maillage"]
	var repere: Transform3D = morceau["repere"]
	var vue := MeshInstance3D.new()
	vue.mesh = maillage
	for s in mini(maillage.get_surface_count(), morceau["matieres"].size()):
		vue.set_surface_override_material(s, morceau["matieres"][s])
	add_child(vue)
	vue.global_transform = repere
	var boite: AABB = morceau.get("boite", maillage.get_aabb())
	var taille := repere.basis.get_scale() * boite.size
	var corps := _lance(repere * boite.get_center(), zone, elan, 1.0)
	corps.merge({"noeud": vue, "milieu": boite.get_center(), "base": repere.basis,
		"rayon": maxf(minf(taille.x, minf(taille.y, taille.z)) / 2.0, 0.05)})
	_corps.append(corps)


func _ajouter_des_eclats(zone: AABB, elan: Vector3, matiere: String, combien: int, morceaux: Array) -> void:
	var bloc := BoxMesh.new()
	bloc.size = Vector3(0.09, 0.035, 0.6) if matiere == "bois" else Vector3(0.2, 0.15, 0.17)
	_eclats = MultiMesh.new()
	_eclats.transform_format = MultiMesh.TRANSFORM_3D
	_eclats.mesh = bloc
	_eclats.instance_count = combien
	var vue := MultiMeshInstance3D.new()
	vue.multimesh = _eclats
	vue.material_override = _matiere_des_eclats(matiere, morceaux)
	vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(vue)
	for i in combien:
		var place := zone.position + zone.size * Vector3(randf(), randf_range(0.2, 0.9), randf())
		var corps := _lance(place, zone, elan, 1.5)
		corps.merge({"rang": i, "milieu": Vector3.ZERO, "rayon": bloc.size.y / 2.0,
			"base": Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU).scaled_local(Vector3.ONE * randf_range(0.5, 1.4))})
		_corps.append(corps)
	_montrer()


# La pierre a l'image de la pierre qui vient de casser ; le bois, celle d'une vieille planche.
static func _matiere_des_eclats(matiere: String, morceaux: Array) -> Material:
	if matiere == "pierre" and not morceaux.is_empty():
		var sienne: Material = morceaux[0]["matieres"][0] if not morceaux[0]["matieres"].is_empty() else null
		if sienne == null:
			sienne = (morceaux[0]["maillage"] as Mesh).surface_get_material(0)
		if sienne != null:
			return sienne
	var neuve := StandardMaterial3D.new()
	neuve.roughness = 0.95
	if matiere == "bois":
		neuve.albedo_texture = BOIS
		neuve.uv1_scale = Vector3(0.6, 0.6, 1.0)
	else:
		neuve.albedo_color = Color(0.36, 0.35, 0.33)
	return neuve


# Du milieu vers dehors, et surtout dans le sens du choc.
func _lance(place: Vector3, zone: AABB, elan: Vector3, force: float) -> Dictionary:
	var ecart := ((place - zone.get_center()) * Vector3(1.0, 0.0, 1.0)).limit_length(1.0)
	return {"place": place, "vitesse": (elan * randf_range(1.5, 4.5) + ecart * randf_range(0.8, 2.6)
			+ Vector3.UP * randf_range(1.6, 4.2)) * force,
		"axe": Vector3(randf_range(-1.0, 1.0), randf_range(-0.4, 0.4), randf_range(-1.0, 1.0)).normalized(),
		"tourne": randf_range(-6.0, 6.0) * force, "angle": 0.0, "sol": INF, "pose": false}


func _physics_process(delta: float) -> void:
	if _poses:
		_reste -= delta
		if _reste > 0.0:
			return
		position.y -= delta * 0.5
		if _reste < -ENFONCE_S:
			queue_free()
		return
	_vole += delta
	_poses = true
	for corps in _corps:
		if not corps["pose"]:
			_avancer(corps, delta)
			_poses = _poses and corps["pose"]
	_montrer()


func _avancer(corps: Dictionary, delta: float) -> void:
	var vitesse: Vector3 = corps["vitesse"]
	var place: Vector3 = corps["place"]
	vitesse.y -= GRAVITE * delta
	place += vitesse * delta
	corps["angle"] += float(corps["tourne"]) * delta
	if vitesse.y < 0.0 and corps["sol"] == INF:
		corps["sol"] = _sol_sous(place, vitesse)
	var bas: float = corps["sol"] + corps["rayon"]
	if corps["sol"] != INF and place.y <= bas:
		place.y = bas
		vitesse = Vector3(vitesse.x * 0.4, -vitesse.y * 0.25 if vitesse.y < -1.5 else 0.0, vitesse.z * 0.4)
		corps["tourne"] *= 0.35
		corps["pose"] = vitesse.length() < 0.35
	corps["place"] = place
	corps["vitesse"] = vitesse
	corps["pose"] = corps["pose"] or _vole > DUREE_MAX


# Cherché une fois, au sommet de la chute, à peu près là où il retombera.
func _sol_sous(place: Vector3, vitesse: Vector3) -> float:
	var la := place + Vector3(vitesse.x, 0.0, vitesse.z) * 0.35
	var touche := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(la + Vector3.UP * 0.3, la + Vector3.DOWN * 12.0, 1))
	return touche["position"].y if not touche.is_empty() else place.y - 12.0


func _montrer() -> void:
	for corps in _corps:
		var base: Basis = Basis(corps["axe"], corps["angle"]) * (corps["base"] as Basis)
		var ou := Transform3D(base, corps["place"] - base * (corps["milieu"] as Vector3))
		if corps.has("noeud"):
			(corps["noeud"] as Node3D).transform = ou
		else:
			_eclats.set_instance_transform(corps["rang"], ou)
