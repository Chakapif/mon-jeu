extends RefCounted
## =============================================================================
## flammes.gd — De vraies flammes le long d'une ligne ou en rond, en un seul dessin
## =============================================================================
##   var feu := Flammes.ligne(parent, 0.0, 8.0, 0.8, 1.0, Color.TRANSPARENT)  # le long de +Z
##   var feu := Flammes.rond(parent, 60.0, 0.8, 1.2, Color("fff0c0"))
##   feu.matiere.set_shader_parameter("force", 0.5)   # et « rayon », pour un rond
## La couleur transparente donne un vrai feu, du rouge sombre au jaune ; une autre, un feu plus
## chaud, dont le cœur a cette couleur : pâle, il se voit même sur la lave.
## Images : Unity Labs (CC0), assets/effets/unity_labs.

const FEU := preload("res://scripts/boss_final/feu/feu.gdshader")
const FLAMME := preload("res://assets/effets/unity_labs/flamme_16x4.webp")
const EXPLOSION := preload("res://assets/effets/unity_labs/explosion_sombre_5x5.webp")
const FUMEE := preload("res://assets/effets/unity_labs/fumee_8x8.webp")
const EN_ROND := 520  # flammes d'un rond, au plus large


class Feu:
	var image: MultiMeshInstance3D
	var matiere: ShaderMaterial
	var etale := 0.95:
		set(valeur):
			etale = valeur
			matiere.set_shader_parameter("etale", valeur)


static func matiere(hauteur: float, couleur: Color) -> ShaderMaterial:
	var feu := ShaderMaterial.new()
	feu.shader = FEU
	feu.set_shader_parameter("planche", FLAMME)
	feu.set_shader_parameter("hauteur", hauteur)
	feu.set_shader_parameter("recolore", 1.0)
	if couleur.a > 0.0:
		feu.set_shader_parameter("sombre", Color("7a1c04"))
		feu.set_shader_parameter("milieu", Color("ff9a2e"))
		feu.set_shader_parameter("clair", couleur)
	return feu


## Une boule de feu qui éclate et noircit, à jouer une seule fois (« age » et « vie_s »).
static func explosion(hauteur: float) -> ShaderMaterial:
	var boule := matiere(hauteur, Color.TRANSPARENT)
	boule.set_shader_parameter("planche", EXPLOSION)
	boule.set_shader_parameter("cases", Vector2(5.0, 5.0))
	boule.set_shader_parameter("premiere", 2.0)
	# Orange au cœur, et déjà du charbon autour : une boule blanche ne ressemble pas à de la lave.
	boule.set_shader_parameter("recolore", 0.6)
	boule.set_shader_parameter("sombre", Color("140b08"))
	boule.set_shader_parameter("milieu", Color("d0480c"))
	boule.set_shader_parameter("clair", Color("ffb040"))
	boule.set_shader_parameter("etale", 1.0)
	return boule


static func fumee(hauteur: float) -> ShaderMaterial:
	var grise := matiere(hauteur, Color.TRANSPARENT)
	grise.set_shader_parameter("planche", FUMEE)
	grise.set_shader_parameter("cases", Vector2(8.0, 8.0))
	# La lave l'éclaire : noire, elle verdirait sur l'orange.
	grise.set_shader_parameter("sombre", Color("260f08"))
	grise.set_shader_parameter("milieu", Color("40261b"))
	grise.set_shader_parameter("clair", Color("5e4538"))
	grise.set_shader_parameter("etale", 1.0)
	grise.set_shader_parameter("opacite", 0.85)
	return grise


static func ligne(parent: Node3D, de: float, a: float, hauteur: float, epaisseur: float, couleur: Color) -> Feu:
	var places := []
	var pas := hauteur * 0.3
	for rang in 2:
		for i in ceili((a - de) / pas):
			places.append(Vector3((rang - 0.5) * epaisseur * 0.6 + randf_range(-0.15, 0.15) * epaisseur,
				0.0, minf(de + (i + randf()) * pas, a)))
	return semer(parent, matiere(hauteur, couleur), places)


static func rond(parent: Node3D, rayon_max: float, hauteur: float, epaisseur: float, couleur: Color) -> Feu:
	var places := []
	places.resize(EN_ROND)
	places.fill(Vector3.ZERO)
	var feu := semer(parent, matiere(hauteur, couleur), places)
	feu.matiere.set_shader_parameter("rayon", 0.0)
	feu.matiere.set_shader_parameter("rayon_max", rayon_max)
	feu.matiere.set_shader_parameter("epaisseur", epaisseur)
	feu.image.custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).grow(rayon_max)
	return feu


static func semer(parent: Node3D, matiere_du_feu: ShaderMaterial, places: Array) -> Feu:
	var feu := Feu.new()
	feu.matiere = matiere_du_feu
	feu.image = planter(parent, QuadMesh.new(), matiere_du_feu, places)
	return feu


static func planter(parent: Node3D, forme: Mesh, habit: Material, places: Array) -> MultiMeshInstance3D:
	var semis := MultiMesh.new()
	semis.transform_format = MultiMesh.TRANSFORM_3D
	semis.use_custom_data = true
	semis.mesh = forme
	semis.instance_count = places.size()
	var boite := AABB(places[0], Vector3.ZERO)
	for i in places.size():
		boite = boite.expand(places[i])
		semis.set_instance_transform(i, Transform3D(Basis.IDENTITY, places[i]))
		semis.set_instance_custom_data(i, Color((i + randf()) / places.size(), randf(), randf(), fposmod(i * 0.618034, 1.0)))
	var image := MultiMeshInstance3D.new()
	image.multimesh = semis
	image.material_override = habit
	image.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	image.custom_aabb = boite.grow(8.0)
	parent.add_child(image)
	return image
