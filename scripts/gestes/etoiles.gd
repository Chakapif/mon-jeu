extends RefCounted
## etoiles.gd — Des étoiles, rondes et fines, autour des gestes du Néant : sans elles, dans le
## noir, on ne verrait pas qu'on tourne. Leur dessin : etoiles.gdshader.

const DESSIN := preload("res://scripts/gestes/etoiles.gdshader")
const LOIN_M := [150.0, 220.0]
const ECLAT_MIN := 0.18  # la plus pâle se voit encore


static func creer(nombre: int, graine: int) -> MultiMeshInstance3D:
	var point := QuadMesh.new()
	var matiere := ShaderMaterial.new()
	matiere.shader = DESSIN
	point.material = matiere
	var etoiles := MultiMesh.new()
	etoiles.transform_format = MultiMesh.TRANSFORM_3D
	etoiles.use_custom_data = true
	etoiles.mesh = point
	etoiles.instance_count = nombre
	var hasard := RandomNumberGenerator.new()
	hasard.seed = graine
	for i in nombre:
		var direction := Vector3(hasard.randfn(), hasard.randfn(), hasard.randfn()).normalized()
		etoiles.set_instance_transform(i, Transform3D(Basis.IDENTITY, direction * hasard.randf_range(LOIN_M[0], LOIN_M[1])))
		# Beaucoup de faibles, très peu de vives.
		var eclat := lerpf(ECLAT_MIN, 1.0, pow(hasard.randf(), 4.0))
		etoiles.set_instance_custom_data(i, Color(eclat, hasard.randf(), 0.0, 0.0))
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = etoiles
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return noeud
