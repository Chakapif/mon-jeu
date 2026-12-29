extends RefCounted
## =============================================================================
## souffle.gd — L'herbe couchée, les braises et la fumée au bord d'une explosion
## =============================================================================
## La zone se lit à ce que le souffle laisse, sans anneau de couleur : les brins
## s'arrêtent au bord exact qui blesse, et rien ne passe derrière un mur (relevé du
## sol fait par sol.gd). Le modèle est construit une fois ; chaque rayon le réutilise.

const Sol := preload("res://scripts/beaux_sorts/sol.gd")
const SOUFFLE := preload("res://scripts/beaux_sorts/souffle.gdshader")

## Rayon pour lequel une copie du modèle garnit bien le bord. Deux fois plus grand : deux copies.
const RAYON_D_UNE_COPIE := 2.5
const TOUFFES_AU_BORD := 170
const TOUFFES_DEDANS := 110
const BRINS_PAR_TOUFFE := 3
const MOTTES := 150
const COINS_D_UNE_MOTTE := 5
## Les brins de côté restent dans la zone jusqu'à ce rayon : plus petite, elle est plus courbe.
const PLUS_PETIT_RAYON := 1.0

static var _modele: ArrayMesh


## Pose le souffle sous [param racine] (au centre de l'explosion). [param sol] : le
## maillage de Sol.maille(). Renvoie sa matière, dont « age » est à faire avancer.
static func poser(racine: Node3D, sol: ArrayMesh, rayon: float, valeurs: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SOUFFLE
	m.set_shader_parameter("rayon", rayon)
	m.set_shader_parameter("pied", sol.get_meta("pied"))
	m.set_shader_parameter("releve", sol.get_meta("releve"))
	m.set_shader_parameter("brins", 1.0 if sol.get_meta("herbe") else 0.0)
	for nom in valeurs:
		m.set_shader_parameter(nom, valeurs[nom])
	var copies := MultiMesh.new()
	copies.transform_format = MultiMesh.TRANSFORM_3D
	copies.use_custom_data = true
	copies.mesh = modele()
	copies.instance_count = clampi(roundi(rayon / RAYON_D_UNE_COPIE), 1, 4)
	for i in copies.instance_count:
		copies.set_instance_transform(i, Transform3D.IDENTITY)
		copies.set_instance_custom_data(i, Color(randf() * TAU, 0, 0))
	copies.custom_aabb = AABB(Vector3(-rayon, -Sol.DESCENTE, -rayon), Vector3(rayon, Sol.DESCENTE, rayon) * 2.0)
	var souffle := MultiMeshInstance3D.new()
	souffle.name = "Souffle"
	souffle.multimesh = copies
	souffle.material_override = m
	souffle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	racine.add_child(souffle)
	return m


## Points du sol au bord de la zone, là où le souffle arrive : d'où monte la fumée basse.
static func points_du_bord(sol: ArrayMesh, rayon: float, retrait: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	var releve: PackedVector4Array = sol.get_meta("releve")
	for i in releve.size():
		if releve[i].w >= Sol.ANNEAUX:
			points.append(Vector3.FORWARD.rotated(Vector3.UP, i * TAU / releve.size()) * maxf(rayon - retrait, 0.0)
				+ Vector3.UP * (releve[i].z + 0.15))
	return points


static func modele() -> ArrayMesh:
	if _modele != null:
		return _modele
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 7
	var f := {"points": PackedVector3Array(), "normales": PackedVector3Array(), "uv": PackedVector2Array(),
		"uv2": PackedVector2Array(), "couleurs": PackedColorArray(), "indices": PackedInt32Array()}
	for i in TOUFFES_AU_BORD + TOUFFES_DEDANS:
		var au_bord := i < TOUFFES_AU_BORD
		var angle := (i + hasard.randf()) * TAU / TOUFFES_AU_BORD if au_bord else hasard.randf() * TAU
		# Beaucoup de pointes sur le bord même ; dedans, de moins en moins vers le centre.
		var ecart := pow(hasard.randf(), 3.0) * 0.4 if au_bord else sqrt(hasard.randf()) * 1.8
		for k in BRINS_PAR_TOUFFE:
			_brin(f, hasard, angle + hasard.randf_range(-0.02, 0.02), ecart)
	for i in MOTTES:
		_motte(f, hasard, hasard.randf() * TAU, pow(hasard.randf(), 2.0) * 0.7)
	var donnees := []
	donnees.resize(Mesh.ARRAY_MAX)
	donnees[Mesh.ARRAY_VERTEX] = f["points"]
	donnees[Mesh.ARRAY_NORMAL] = f["normales"]
	donnees[Mesh.ARRAY_TEX_UV] = f["uv"]
	donnees[Mesh.ARRAY_TEX_UV2] = f["uv2"]
	donnees[Mesh.ARRAY_COLOR] = f["couleurs"]
	donnees[Mesh.ARRAY_INDEX] = f["indices"]
	_modele = ArrayMesh.new()
	_modele.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, donnees)
	return _modele


# Un brin couché vers le bord, un peu bombé. Sa pointe s'arrête à [param ecart] du bord.
static func _brin(f: Dictionary, hasard: RandomNumberGenerator, angle: float, ecart: float) -> void:
	var long := hasard.randf_range(0.25, 0.6)
	var demi := hasard.randf_range(0.013, 0.026)
	var penche := hasard.randf_range(-0.6, 0.6)
	var vers := Vector3(cos(penche), 0, sin(penche))
	var travers := Vector3(-vers.z, 0, vers.x)
	var haut := long * hasard.randf_range(0.18, 0.5)
	var pointe := vers * long
	var recul := pointe.x + pointe.z * pointe.z / (2.0 * PLUS_PETIT_RAYON) + ecart
	var teinte := Color(hasard.randf(), hasard.randf(), hasard.randf())
	var debut: int = f["points"].size()
	for etape: Array in [[0.0, 1.0], [0.55, 0.8], [1.0, 0.0]]:
		var t: float = etape[0]
		var milieu := vers * long * t + Vector3.UP * (haut * sin(t * 2.2) - 0.02)
		for cote: float in ([-1.0, 1.0] if etape[1] > 0.0 else [0.0]):
			f["points"].append(milieu + travers * demi * etape[1] * cote)
			f["normales"].append((Vector3.UP + travers * cote * 0.5 - vers * 0.3).normalized())
			f["uv"].append(Vector2(angle, recul))
			f["uv2"].append(Vector2(t, 0.0))
			f["couleurs"].append(teinte)
	for n in [0, 1, 2, 1, 3, 2, 2, 3, 4]:
		f["indices"].append(debut + n)


# Une motte cabossée, à arêtes vives, posée de travers : dix faces, quelques-unes en braise.
# Beaucoup de miettes, peu de grosses.
static func _motte(f: Dictionary, hasard: RandomNumberGenerator, angle: float, ecart: float) -> void:
	var taille := 0.018 + 0.065 * pow(hasard.randf(), 3.0)
	var pose := Basis(Vector3(hasard.randf() - 0.5, 0.3, hasard.randf() - 0.5).normalized(), hasard.randf() * TAU)
	var coins := []
	for n in COINS_D_UNE_MOTTE:
		var tour := TAU * (n + hasard.randf_range(-0.3, 0.3)) / COINS_D_UNE_MOTTE
		coins.append(pose * Vector3(cos(tour), hasard.randf_range(-0.25, 0.25), sin(tour)) * taille * hasard.randf_range(0.55, 0.95))
	for bout: float in [0.6, -0.5]:
		coins.append(pose * Vector3(hasard.randf_range(-0.3, 0.3), bout, hasard.randf_range(-0.3, 0.3)) * taille)
	var alea := Color(hasard.randf(), hasard.randf(), hasard.randf())
	for i in COINS_D_UNE_MOTTE:
		for pole in [COINS_D_UNE_MOTTE, COINS_D_UNE_MOTTE + 1]:
			var face := [coins[i], coins[(i + 1) % COINS_D_UNE_MOTTE], coins[pole]]
			var normale := ((face[1] - face[0]) as Vector3).cross(face[2] - face[0]).normalized()
			normale *= signf(normale.dot(face[0] + face[1] + face[2]))
			var feu := hasard.randf()
			for coin: Vector3 in face:
				f["indices"].append(f["points"].size())
				f["points"].append(coin + Vector3.UP * taille * 0.35)
				f["normales"].append(normale)
				f["uv"].append(Vector2(angle, taille * 1.05 + ecart))
				f["uv2"].append(Vector2(feu, 1.0))
				f["couleurs"].append(alea)
