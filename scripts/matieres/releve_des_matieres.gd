extends RefCounted
## =============================================================================
## releve_des_matieres.gd — Toutes les matières qui se montrent, dans l'ordre où elles arrivent
## =============================================================================
## Pour l'outil qui écrit la liste (outils/fluidite/relever_matieres.gd) et pour ce qui reste à préparer sur la carte ouverte.
##     regarder(scene, camera, 150.0)   ajoute ce qui est montré à moins de 150 m
## Chaque ligne d'« ordre » est un programme à fabriquer : [fiche, ambiance, lampes, en nombre].

const Fiche := preload("res://scripts/matieres/fiche_matiere.gd")
const Ambiance := preload("res://scripts/matieres/ambiance_matiere.gd")

var fiches := []       # {"m": ...}, dans l'ordre d'arrivée
var ambiances := []
var ordre := []        # [rang de la fiche, rang de l'ambiance, lampes, 0 ou 1]
var _rangs := {}       # clé -> rang de la fiche
var _rangs_ambiance := {}
var _vues := {}
var _par_matiere := {} # la matière elle-même -> rang : écrire sa fiche prend du temps


## Renvoie combien de programmes nouveaux. [param loin] : en mètres de la caméra. Ce qui est caché est sauté, sauf [param tout].
func regarder(scene: Node, camera: Camera3D, loin: float, tout := false) -> int:
	var avant := ordre.size()
	var air := camera.environment
	if air == null and camera.get_world_3d() != null:
		air = camera.get_world_3d().environment
	var ambiance := _rang_de_l_ambiance(Ambiance.de(air, scene.find_children("*", "DirectionalLight3D", true, false)))
	var lampes := (scene.find_children("*", "OmniLight3D", true, false) + scene.find_children("*", "SpotLight3D", true, false)).filter(
		func(l: Light3D) -> bool: return l.is_visible_in_tree())
	var ici := camera.global_position
	var trouvees := []
	for dessin: GeometryInstance3D in scene.find_children("*", "GeometryInstance3D", true, false):
		if not tout and not dessin.is_visible_in_tree():
			continue
		var boite := dessin.global_transform * dessin.get_aabb()
		var distance := ici.distance_to(ici.clamp(boite.position, boite.end))
		if distance > loin:
			continue
		var rangs := _rangs_de(dessin)
		if rangs.is_empty():
			continue
		var autour := Ambiance.lampes(boite, lampes)
		var nombre := int(dessin is MultiMeshInstance3D or dessin is CPUParticles3D or dessin is GPUParticles3D)
		for rang: int in rangs:
			trouvees.append([distance, [rang, ambiance, autour, nombre]])
	trouvees.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for t: Array in trouvees:
		if not _vues.has(t[1]):
			_vues[t[1]] = true
			ordre.append(t[1])
	return ordre.size() - avant


func _rang_de_l_ambiance(a: Dictionary) -> int:
	var cle := JSON.stringify(a, "", true)
	if not _rangs_ambiance.has(cle):
		_rangs_ambiance[cle] = ambiances.size()
		ambiances.append(a)
	return _rangs_ambiance[cle]


func _rangs_de(dessin: GeometryInstance3D) -> Array[int]:
	var rangs: Array[int] = []
	var fiche := Fiche.de_dessin(dessin)
	if not fiche.is_empty():
		rangs.append(_rang(fiche))
		return rangs
	for matiere in matieres_de(dessin):
		while matiere != null:
			if not _par_matiere.has(matiere):
				var sienne := Fiche.de(matiere)
				_par_matiere[matiere] = -1 if sienne.is_empty() else _rang(sienne)
			if _par_matiere[matiere] >= 0 and not _par_matiere[matiere] in rangs:
				rangs.append(_par_matiere[matiere])
			matiere = matiere.next_pass
	return rangs


func _rang(fiche: Dictionary) -> int:
	var cle := Fiche.cle(fiche)
	if not _rangs.has(cle):
		_rangs[cle] = fiches.size()
		fiches.append(fiche)
	return _rangs[cle]


static func matieres_de(dessin: GeometryInstance3D) -> Array[Material]:
	var liste: Array[Material] = [dessin.material_overlay]
	var mailles: Array[Mesh] = []
	if dessin is MeshInstance3D or dessin is CPUParticles3D:
		mailles.append(dessin.mesh)
	elif dessin is MultiMeshInstance3D:
		mailles.append(dessin.multimesh.mesh if dessin.multimesh != null else null)
	elif dessin is GPUParticles3D:
		for passe in dessin.draw_passes:
			mailles.append(dessin.get_draw_pass_mesh(passe))
	else:
		return []
	if dessin.material_override != null:
		liste.append(dessin.material_override)
		return liste
	for maille in mailles:
		if maille == null:
			continue
		for s in maille.get_surface_count():
			liste.append(dessin.get_active_material(s) if dessin is MeshInstance3D else maille.surface_get_material(s))
	return liste
