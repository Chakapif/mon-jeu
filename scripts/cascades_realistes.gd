extends RefCounted
## =============================================================================
## cascades_realistes.gd — L'eau des îles se déchire en filets, puis en embruns
## =============================================================================
## Même usage, mêmes places et mêmes noms de nœuds que cascades.gd, dont il reprend les
## calculs, la brume et le bruit ; seul le dessin change (système iles_realistes).

const Anciennes := preload("res://scripts/cascades.gd")
const EAU := preload("res://scripts/iles_eau.gdshader")
const ECUME := preload("res://scripts/iles_ecume.gdshader")
const TRONCONS := 14
const COLONNES := 4
const COTES_BASSIN := 14
const VITESSE := 2.2     # l'eau du ruisseau (m/s)
const PESANTEUR := 9.8
const BOUFFEES := 11      # d'embruns, au pied de chaque chute
## Les nappes d'une chute : [largeur, avancée, départ dans l'image, force].
const NAPPES := [[1.0, 0.0, 0.1, 1.0], [0.82, 0.28, 0.45, 0.8], [1.18, -0.22, 0.75, 0.55]]

static var _matieres := {}


static func preparer(reglages: Dictionary) -> void:
	var filets: Texture2D = load(reglages["dossier"] + "filets.webp")
	var r: Dictionary = reglages["eau"]
	var eau := ShaderMaterial.new()
	eau.shader = EAU
	eau.set_shader_parameter("filets", filets)
	eau.set_shader_parameter("eau", _rvb(r["eau"]))
	eau.set_shader_parameter("blanche", _rvb(r["blanche"]))
	eau.set_shader_parameter("lueur", r["lueur"])
	var ecume := ShaderMaterial.new()
	ecume.shader = ECUME
	ecume.set_shader_parameter("filets", filets)
	ecume.set_shader_parameter("blanche", _rvb(r["blanche"]))
	ecume.set_shader_parameter("lueur", r["lueur"])
	ecume.set_shader_parameter("embruns", r["bouffees"])
	ecume.render_priority = 1  # devant la nappe
	_matieres = {"eau": eau, "ecume": ecume, "embruns": _embruns(reglages["embruns"], filets)}


static func _rvb(v: Array) -> Vector3:
	return Vector3(v[0], v[1], v[2])


## Une bouffée : le nuage de filets.webp, fondu sur ses bords.
static func _embruns(r: Dictionary, filets: Texture2D) -> StandardMaterial3D:
	var source := filets.get_image()
	if source.is_compressed():
		source.decompress()
	var image := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var bord := 1.0 - smoothstep(0.1, 1.0, Vector2(x - 31.5, y - 31.5).length() / 31.5)
			image.set_pixel(x, y, Color(1, 1, 1, bord * smoothstep(0.2, 0.8, source.get_pixel(x * 4, y * 4).b * 0.7 + bord * 0.35)))
	image.generate_mipmaps()
	var matiere := StandardMaterial3D.new()
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = ImageTexture.create_from_image(image)
	matiere.albedo_color = Color(r["teinte"][0], r["teinte"][1], r["teinte"][2], r["teinte"][3])
	matiere.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	matiere.distance_fade_min_distance = 1.5
	matiere.distance_fade_max_distance = 8.0
	return matiere


static func temoins(parent: Node3D) -> void:
	for nom: String in _matieres:
		var noeud := MeshInstance3D.new()
		noeud.mesh = QuadMesh.new()
		noeud.material_override = _matieres[nom]
		noeud.scale = Vector3.ONE * 0.001
		parent.add_child(noeud)


static func construire(iles: Node3D, liste: Array[Vector4], niveau: float) -> void:
	var par_ile := {}
	for c in liste:
		par_ile.get_or_add(int(c.x), []).append(c)
	for i: int in par_ile:
		var ile := iles.get_node("Ile%d" % (i + 1))
		var eau := SurfaceTool.new()
		eau.begin(Mesh.PRIMITIVE_TRIANGLES)
		var ecume := SurfaceTool.new()
		ecume.begin(Mesh.PRIMITIVE_TRIANGLES)
		for c: Vector4 in par_ile[i]:
			_ruisseau(eau, iles, c)
			for nappe: Array in NAPPES:
				_nappe(eau, iles, c, niveau, nappe)
			var p := Anciennes.arrivee(iles, c, niveau)
			var r := c.z * 2.1
			ecume.set_color(Color.BLACK)
			Anciennes._quad(ecume, [p + Vector3(-r, 0, -r), p + Vector3(r, 0, -r), p + Vector3(r, 0, r), p + Vector3(-r, 0, r)],
				[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], iles.bord(i, Anciennes._direction(c)).y)
			_bouffees(ecume, p, c.z, iles.bord(i, Anciennes._direction(c)).y)
		Anciennes._ajouter(ile, "Eau", eau, _matieres["eau"])
		Anciennes._ajouter(ile, "Ecume", ecume, _matieres["ecume"])
		(ile.get_node("Eau") as MeshInstance3D).material_override.set_shader_parameter("niveau", niveau)
		(ile.get_node("Ecume") as MeshInstance3D).material_override.set_shader_parameter("niveau", niveau)


## Des embruns que la carte graphique fait monter seule (iles_ecume.gdshader).
static func _bouffees(st: SurfaceTool, pied: Vector3, largeur: float, bord: float) -> void:
	var alea := RandomNumberGenerator.new()
	alea.seed = int(pied.x * 10.0)
	for k in BOUFFEES:
		var ou := pied + Vector3(alea.randf_range(-1, 1), 0, alea.randf_range(-1, 1)) * largeur * 0.4
		st.set_color(Color((k + alea.randf() * 0.6) / BOUFFEES, alea.randf_range(0.15, 0.55), alea.randf()))
		var taille := largeur * alea.randf_range(0.9, 1.7) + 0.6
		for coin: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_uv(coin)
			st.set_uv2(Vector2(bord, taille))
			st.add_vertex(ou)


static func _point(st: SurfaceTool, p: Vector3, uv: Vector2, chute: float, largeur: float, depart: float, force: float) -> void:
	st.set_color(Color(depart, force, 0))
	st.set_uv(uv)
	st.set_uv2(Vector2(chute, largeur))
	st.add_vertex(p)


## Le bassin et le ruisseau, dans le lit creusé de l'île (0,2 m).
static func _ruisseau(st: SurfaceTool, iles: Node3D, c: Vector4) -> void:
	var trajet := Anciennes.ruisseau(iles, c)
	var direction := Anciennes._direction(c)
	var cote := direction.cross(Vector3.UP).normalized() * c.z * 0.5
	var source: Vector3 = trajet[0] + Vector3.UP * 0.035
	for k in COTES_BASSIN:
		_point(st, source, Vector2(0.5, 0), 0, c.z, 0.2, 1)
		for s in [k, k + 1]:
			var a: float = TAU * s / COTES_BASSIN
			var ecart := Vector3(cos(a), 0, sin(a)) * c.z * 0.8
			_point(st, source + ecart, Vector2(0.02, ecart.dot(direction) / VITESSE), 0, c.z, 0.2, 1)
	var bas: Vector3 = trajet[1] + Vector3.UP * 0.035
	var duree := Anciennes.RUISSEAU / VITESSE
	var coins := [source - cote * 0.75, source + cote * 0.75, bas + cote * 1.05, bas - cote * 1.05]
	var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, duree), Vector2(0, duree)]
	for k in [0, 1, 2, 0, 2, 3]:
		_point(st, coins[k] + Vector3.UP * 0.01, uv[k], 0, c.z, 0.1, 1)


## Une nappe bombée, de la lèvre au lac. L'eau y va de plus en plus vite.
static func _nappe(st: SurfaceTool, iles: Node3D, c: Vector4, niveau: float, reglage: Array) -> void:
	var direction := Anciennes._direction(c)
	var cote := direction.cross(Vector3.UP).normalized() * c.z * 0.5
	var haut: Vector3 = Anciennes.ruisseau(iles, c)[1] + Vector3.UP * 0.035
	var hauteur := haut.y - niveau + 0.5
	var debut := Anciennes.RUISSEAU / VITESSE
	var rangs := []
	for k in TRONCONS + 1:
		var part := pow(float(k) / TRONCONS, 1.35)
		var milieu := haut + direction * (c.w * sqrt(part) + float(reglage[1]) * minf(part * 6.0, 1.0)) + Vector3.DOWN * hauteur * part
		var temps := debut + sqrt(2.0 * hauteur * part / PESANTEUR)
		var rang := []
		for j in COLONNES + 1:
			var x := float(j) / COLONNES
			var bombe := direction * (1.0 - pow(2.0 * x - 1.0, 2.0)) * 0.35 * minf(part * 5.0, 1.0)
			rang.append([milieu + cote * (2.0 * x - 1.0) * (1.05 + 0.65 * part) * lerpf(1.0, reglage[0], minf(part * 5.0, 1.0)) + bombe,
				Vector2(x, temps), part])
		rangs.append(rang)
	for k in TRONCONS:
		for j in COLONNES:
			for coin in [[k, j], [k, j + 1], [k + 1, j + 1], [k, j], [k + 1, j + 1], [k + 1, j]]:
				var v: Array = rangs[coin[0]][coin[1]]
				_point(st, v[0], v[1], maxf(v[2], 0.001), c.z, reglage[2], reglage[3])


## La même nuée et le même bruit que cascades.gd ; de vraies bouffées d'embruns.
static func animer(iles: Node3D, liste: Array[Vector4], niveau: float, reglages: Dictionary) -> void:
	Anciennes.animer(iles, liste, niveau)
	var r: Dictionary = reglages["embruns"]
	var nuee: CPUParticles3D = iles.get_node("BrumeCascades")
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * float(r["taille"])
	carre.material = _matieres["embruns"]
	nuee.mesh = carre
	nuee.lifetime = 3.4
	nuee.preprocess = 3.4
	nuee.scale_amount_min = 0.6
	nuee.scale_amount_max = 1.5
	nuee.angle_min = -180.0
	nuee.angle_max = 180.0
	nuee.visibility_range_end = r["loin"]
	var fondu := Gradient.new()
	fondu.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	fondu.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	nuee.color_ramp = fondu
