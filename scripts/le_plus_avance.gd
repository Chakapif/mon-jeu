extends RefCounted
## =============================================================================
## le_plus_avance.gd — Jusqu'où va ce qu'on voit d'un personnage, son corps et son arme
## =============================================================================
##     var bout := LePlusAvance.mesurer(ennemi, Vector3.BACK)   # {"loin": m, "ou": Vector3}
## Pour les tests et les photos : la boîte d'un maillage déformé ne bouge pas avec ses os,
## elle ne dit rien d'un bras levé. Ici, chaque sommet est déplacé par ses os, comme à l'écran,
## et le plus avancé le long de [param sens] est rendu (« loin » : sa place sur cet axe).
## Les versions simples (lointain, ombre seule) et les morceaux cachés ne comptent pas.

const CorpsReuni := preload("res://scripts/corps_reuni.gd")

static var _lus := {}  # maillage -> [[sommets, os, poids, os par sommet], …] par surface


static func mesurer(qui: Node3D, sens: Vector3) -> Dictionary:
	var sens_n := sens.normalized()
	var bout := {"loin": -INF, "ou": Vector3.ZERO, "morceau": ""}
	for vue: MeshInstance3D in qui.find_children("*", "MeshInstance3D", true, false):
		if vue.mesh == null or not vue.is_visible_in_tree() or CorpsReuni.version_simple(vue):
			continue
		var os: Skeleton3D = vue.get_node_or_null(vue.skeleton) as Skeleton3D if vue.skin != null else null
		var poses: Array[Transform3D] = []
		if os != null:
			for b in vue.skin.get_bind_count():
				var numero := vue.skin.get_bind_bone(b)
				if numero < 0:
					numero = os.find_bone(vue.skin.get_bind_name(b))
				poses.append(vue.global_transform * os.get_bone_global_pose(maxi(numero, 0)) * vue.skin.get_bind_pose(b))
		for surface: Array in _surfaces(vue.mesh):
			var points: PackedVector3Array = surface[0]
			var lies: PackedInt32Array = surface[1]
			var poids: PackedFloat32Array = surface[2]
			var par: int = surface[3]
			for i in points.size():
				var p := points[i]
				var g := Vector3.ZERO
				if os == null or par == 0:
					g = vue.global_transform * p
				else:
					for k in par:
						var w := poids[i * par + k]
						if w > 0.0:
							g += (poses[lies[i * par + k]] * p) * w
				var loin := g.dot(sens_n)
				if loin > bout["loin"]:
					bout["loin"] = loin
					bout["ou"] = g
					bout["morceau"] = String(vue.name)
	return bout


static func _surfaces(maillage: Mesh) -> Array:
	if _lus.has(maillage):
		return _lus[maillage]
	var surfaces := []
	for s in maillage.get_surface_count():
		var a := maillage.surface_get_arrays(s)
		var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var lies := PackedInt32Array(a[Mesh.ARRAY_BONES]) if a[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var poids := PackedFloat32Array(a[Mesh.ARRAY_WEIGHTS]) if a[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
		var par := lies.size() / points.size() if points.size() > 0 and poids.size() == lies.size() else 0
		surfaces.append([points, lies, poids, par])
	_lus[maillage] = surfaces
	return surfaces
