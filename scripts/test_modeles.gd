extends SceneTree
## =============================================================================
## test_modeles.gd — Les packs de modèles ajoutés se chargent
## =============================================================================
##   godot --headless --path . -s res://scripts/test_modeles.gd
##
## Charge chaque modèle des packs listés, puis affiche la taille d'un exemple
## par pack à côté de celle du chevalier, et ses os communs avec `Rig_Medium`.

const CHEVALIER := "res://assets/kaykit/adventurers/Characters/gltf/Knight.glb"

## dossier -> modèle pris comme exemple de taille.
const PACKS := {
	"res://assets/kaykit/halloween/Assets/gltf": "gravestone.gltf",
	"res://assets/kaykit/restaurant/Assets/gltf": "",
	"res://assets/kaykit/furniture/Assets/gltf": "",
	"res://assets/quaternius/creatures": "goblin.glb",
}
const CREATURES := "res://assets/quaternius/creatures"

var _nb_echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des modèles ===")
	var chevalier := _instancier(CHEVALIER)
	var os_chevalier := _os(chevalier)
	print("     chevalier : hauteur %.2f, %d os" % [_boite(chevalier).size.y, os_chevalier.size()])
	chevalier.free()

	for dossier in PACKS:
		var fichiers: Array = []
		for f in DirAccess.get_files_at(dossier):
			if f.get_extension() in ["gltf", "glb"]:
				fichiers.append(f)
		var rates: Array = []
		for f in fichiers:
			var n := _instancier(dossier.path_join(f))
			if n == null or n.find_children("*", "MeshInstance3D", true, false).is_empty():
				rates.append(f)
			elif dossier == CREATURES:
				_decrire_creature(f, n, os_chevalier)
			if n != null:
				n.free()
		_verifier(not fichiers.is_empty() and rates.is_empty(),
			"%s : %d modèles chargés %s" % [dossier, fichiers.size() - rates.size(), rates])
		var exemple: String = PACKS[dossier]
		if exemple.is_empty() or not fichiers.has(exemple):
			exemple = fichiers[0]
		var m := _instancier(dossier.path_join(exemple))
		print("     %s : %s" % [exemple, _boite(m).size.snapped(Vector3.ONE * 0.01)])
		m.free()

	quit(1 if _nb_echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	if not condition:
		_nb_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)


func _instancier(chemin: String) -> Node3D:
	var scene := load(chemin) as PackedScene
	if scene == null:
		return null
	var n := scene.instantiate() as Node3D
	root.add_child(n)
	return n


func _os(n: Node) -> PackedStringArray:
	var noms := PackedStringArray()
	for s: Skeleton3D in n.find_children("*", "Skeleton3D", true, false):
		for i in s.get_bone_count():
			noms.append(s.get_bone_name(i))
	return noms


func _decrire_creature(nom: String, n: Node3D, os_chevalier: PackedStringArray) -> void:
	var os_creature := _os(n)
	var communs := 0
	for o in os_chevalier:
		if os_creature.has(o):
			communs += 1
	var clips := 0
	for a: AnimationPlayer in n.find_children("*", "AnimationPlayer", true, false):
		clips += a.get_animation_list().size()
	_verifier(clips > 0, "%s : hauteur %.2f, %d animations, %d os dont %d/%d de Rig_Medium" % [
		nom, _boite(n).size.y, clips, os_creature.size(), communs, os_chevalier.size()])


## Boîte englobante en pose de repos. Un maillage à squelette est déformé par
## ses os : sa boîte brute peut être fausse d'un facteur 100.
func _boite(n: Node3D) -> AABB:
	var boite := AABB()
	var vide := true
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var squelette := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		var peau := mi.skin
		var points := PackedVector3Array()
		if squelette == null or peau == null:
			var a := mi.get_aabb()
			for i in 8:
				points.append(mi.global_transform * a.get_endpoint(i))
		else:
			var poses: Array[Transform3D] = []
			for b in peau.get_bind_count():
				var os := peau.get_bind_bone(b)
				if os < 0:
					os = squelette.find_bone(peau.get_bind_name(b))
				poses.append(squelette.get_bone_global_rest(os) * peau.get_bind_pose(b))
			for s in mi.mesh.get_surface_count():
				var t := mi.mesh.surface_get_arrays(s)
				var sommets: PackedVector3Array = t[Mesh.ARRAY_VERTEX]
				var os_lies: PackedInt32Array = t[Mesh.ARRAY_BONES]
				var poids: PackedFloat32Array = t[Mesh.ARRAY_WEIGHTS]
				var par_sommet := int(os_lies.size() / float(sommets.size()))
				for v in sommets.size():
					var p := Vector3.ZERO
					for k in par_sommet:
						var j := v * par_sommet + k
						if poids[j] > 0.0:
							p += (poses[os_lies[j]] * sommets[v]) * poids[j]
					points.append(squelette.global_transform * p)
		for p in points:
			if vide:
				boite = AABB(p, Vector3.ZERO)
				vide = false
			else:
				boite = boite.expand(p)
	return boite
