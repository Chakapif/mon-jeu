extends MultiMeshInstance3D
## =============================================================================
## eboulement.gd — Une tour ou un bout de mur qui s'écroule en blocs
## =============================================================================
##     Eboulement.poser(mur, zone, bloc, pierre, graine, direction)  # il tombe
##     Eboulement.poser(mur, zone, bloc, pierre, graine)             # il est déjà par terre
## Les blocs partent de [param zone], là où était la pierre, tombent, rebondissent une fois et
## restent au sol. Les petits dans le passage, les gros sur les côtés. Rien n'arrête ni ne
## blesse personne : pas de RigidBody3D de Godot, cent corps pousseraient les héros et les
## ennemis ; ici une seule image pour tous les blocs, et plus aucun calcul une fois tombés.

const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const Calques := preload("res://scripts/calques.gd")
const GRAVITE := 17.0
const REBOND_S := 0.38
const PAR_M3 := 0.75      # blocs par mètre cube de pierre
const PETITS := 0.6       # part des blocs qui restent dans le passage

var _blocs: Array[Dictionary] = []
var _temps := 0.0
var _duree := 0.0


## Tout est dans le repère de [param mur]. [param elan] : le sens du coup, ou null.
static func poser(mur: Node3D, zone: AABB, bloc: Mesh, pierre: Material, graine: int, elan: Variant = null) -> Node3D:
	var tas: MultiMeshInstance3D = (load("res://scripts/eboulement.gd") as GDScript).new()
	tas.name = "Eboulement"
	tas.material_override = pierre
	tas.multimesh = MultiMesh.new()
	tas.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	tas.multimesh.mesh = bloc
	mur.add_child(tas)
	tas._preparer(zone, graine, elan if elan != null else Vector3.ZERO)
	if elan == null:
		tas._temps = tas._duree
	else:
		tas._soulever_la_poussiere(zone, elan)
	tas._montrer()
	return tas


func _preparer(zone: AABB, graine: int, elan: Vector3) -> void:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = graine
	var nombre := clampi(roundi(zone.get_volume() * PAR_M3), 14, 130)
	multimesh.instance_count = nombre
	var centre := zone.get_center()
	var demi := zone.size / 2.0
	for i in nombre:
		var petit := hasard.randf() < PETITS
		var taille := hasard.randf_range(0.14, 0.36) if petit else hasard.randf_range(0.5, 1.05)
		var depart := zone.position + zone.size * Vector3(hasard.randf(), (i + hasard.randf()) / nombre, hasard.randf())
		var loin := 1.0 + depart.y / 9.0  # plus il vient de haut, plus il roule loin
		var devant := 1.0 if hasard.randf() < 0.5 + 0.35 * signf(elan.z) else -1.0
		var arrivee := Vector3(centre.x + hasard.randf_range(-1.0, 1.0) * (demi.x + 0.4), 0.0,
			centre.z + devant * hasard.randf_range(0.0, demi.z + 1.4 * loin))
		if not petit:
			arrivee.x = centre.x + (1.0 if hasard.randf() < 0.5 else -1.0) * (demi.x + hasard.randf_range(0.1, 1.5))
			arrivee.z = centre.z + devant * (demi.z + hasard.randf_range(0.3, 1.5 * loin))
		arrivee.y = _sol(arrivee) + taille * hasard.randf_range(0.12, 0.3)
		var chute := sqrt(maxf(depart.y - arrivee.y, 0.05) * 2.0 / GRAVITE)
		var attente := depart.y / maxf(zone.size.y, 0.1) * 0.35 + hasard.randf_range(0.0, 0.12)  # le pied lâche d'abord
		_blocs.append({"depart": depart, "arrivee": arrivee, "attente": attente, "chute": chute,
			"saut": minf(depart.y * 0.06, 0.6) * hasard.randf(),
			"taille": Vector3(hasard.randf_range(0.8, 1.2), hasard.randf_range(0.55, 0.85), hasard.randf_range(0.7, 1.05)) * taille,
			"debout": Quaternion.IDENTITY if not petit else Quaternion(Vector3.UP, hasard.randf() * TAU),
			"couche": Quaternion.from_euler(Vector3(hasard.randf_range(-0.45, 0.45), hasard.randf() * TAU, hasard.randf_range(-0.45, 0.45))),
			"axe": Vector3(hasard.randf_range(0.2, 1.0), hasard.randf_range(-0.3, 0.3), hasard.randf_range(-1.0, 1.0)).normalized(),
			"tours": hasard.randf_range(-1.6, 1.6)})
		_duree = maxf(_duree, attente + chute + REBOND_S)


# Le terrain sous ce point, dans le repère du mur ; 0 si la carte n'est pas encore posée.
func _sol(point: Vector3) -> float:
	var mur := get_parent() as Node3D
	var ici := mur.to_global(point)
	var demande := PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 1.5, ici + Vector3.DOWN * 3.0, Calques.DECOR)
	var pan := mur.get_parent() as CollisionObject3D
	if pan != null:
		demande.exclude = [pan.get_rid()]
	var touche := get_world_3d().direct_space_state.intersect_ray(demande)
	return mur.to_local(touche["position"]).y if not touche.is_empty() else 0.0


func _process(delta: float) -> void:
	_temps += delta
	_montrer()


func _montrer() -> void:
	for i in _blocs.size():
		multimesh.set_instance_transform(i, _place(_blocs[i]))
	if _temps >= _duree:
		set_process(false)


func _place(bloc: Dictionary) -> Transform3D:
	var depart: Vector3 = bloc["depart"]
	var arrivee: Vector3 = bloc["arrivee"]
	var chute: float = bloc["chute"]
	var depuis := maxf(_temps - float(bloc["attente"]), 0.0)
	var part := clampf(depuis / (chute + REBOND_S), 0.0, 1.0)
	var ou := depart.lerp(arrivee, 1.0 - pow(1.0 - part, 1.6))
	if depuis < chute:
		ou.y = depart.y - GRAVITE * depuis * depuis / 2.0
	else:
		var rebond := clampf((depuis - chute) / REBOND_S, 0.0, 1.0)
		ou.y = arrivee.y + float(bloc["saut"]) * 4.0 * rebond * (1.0 - rebond)
	var tourne: Quaternion = (bloc["debout"] as Quaternion).slerp(bloc["couche"], part) \
		* Quaternion(bloc["axe"], float(bloc["tours"]) * TAU * part * (1.0 - part))
	return Transform3D(Basis(tourne) * Basis.from_scale(bloc["taille"]), ou)


# Un nuage là où il tenait, puis un autre qui roule au sol quand le haut arrive.
func _soulever_la_poussiere(zone: AABB, elan: Vector3) -> void:
	var demi := zone.size / 2.0
	var grains := clampi(roundi(zone.size.y * 3.0), 10, 40)
	Poussiere.souffler(self, zone.get_center(), demi * Vector3(1.0, 0.85, 1.0), grains, 2.6, elan * 2.0)
	var au_sol := Poussiere.preparer(Vector3(demi.x + 0.8, 0.3, demi.z + 1.2), grains, 2.8, elan * 1.5, 3.6)
	au_sol.position = Vector3(zone.get_center().x, 0.6, zone.get_center().z)
	add_child(au_sol)
	au_sol.finished.connect(au_sol.queue_free)
	create_tween().tween_callback(au_sol.set_emitting.bind(true)).set_delay(sqrt(zone.size.y * 2.0 / GRAVITE) * 0.8)
