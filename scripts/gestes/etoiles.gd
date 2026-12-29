extends RefCounted
## etoiles.gd — Des points blancs autour des gestes du Néant : sans eux, dans le
## noir, on ne verrait pas qu'on tourne.


static func creer(nombre: int, graine: int) -> MultiMeshInstance3D:
	var point := QuadMesh.new()
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	matiere.billboard_keep_scale = true
	point.material = matiere
	var etoiles := MultiMesh.new()
	etoiles.transform_format = MultiMesh.TRANSFORM_3D
	etoiles.mesh = point
	etoiles.instance_count = nombre
	var hasard := RandomNumberGenerator.new()
	hasard.seed = graine
	for i in nombre:
		var direction := Vector3(hasard.randfn(), hasard.randfn(), hasard.randfn()).normalized()
		etoiles.set_instance_transform(i, Transform3D(
			Basis.from_scale(Vector3.ONE * hasard.randf_range(0.4, 1.3)), direction * hasard.randf_range(150.0, 220.0)))
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = etoiles
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return noeud
