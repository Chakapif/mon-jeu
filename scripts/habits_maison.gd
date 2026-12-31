extends RefCounted
## =============================================================================
## habits_maison.gd — De quoi la maison à construire a l'air : pièces, matières, toit
## =============================================================================
## Système « maison_realiste », réservé à la carte d'essai ; éteint, maison.gd garde
## le kit de Quaternius. Rien ici ne décide : ni taille, ni collision, ni coût. Une
## maison déjà enregistrée change donc d'habits sans que sa partie change.
##
## Les pièces viennent de outils/maison/fabriquer.py. Le toit et le soubassement
## prennent la forme de la maison : maison.gd les calcule, on les épaissit et on les
## bosselle ici. Quel ensemble : scripts/bdd/data/habits_maison.json.

const Plan := preload("res://scripts/plan_maison.gd")
const REGLAGES := "res://scripts/bdd/data/habits_maison.json"
const SYSTEME := "maison_realiste"
const DOSSIER := "res://assets/maison/"
const COUPES_SOL := Vector2i(7, 3)  # finesse du soubassement : le long, dans la pente
const BOSSE_SOL := 0.055
const RANG := 20        # pailles qui pendent, par bord de toit
const PLAT := 0.02      # deux pans plus plats que ça ne font pas d'arête

## Sa fiche dans habits_maison.json.
var fiche: Dictionary
var toit: Dictionary
## Comment se montre une pièce avant d'être posée (construction.gd).
var apercu: Dictionary

var _lanterne: Dictionary
var _matieres := {}
var _maillages := {}
var _lignes := {}       # modèle -> MultiMeshInstance3D posés sur les lignes du toit
var _bruit := FastNoiseLite.new()


## Les habits en cours, ou null : le kit d'origine.
static func choisir() -> RefCounted:
	if not Catalogue.systeme_actif(SYSTEME):
		return null
	var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
	return new(reglages, reglages["ensemble"])


func _init(reglages: Dictionary, ensemble: String) -> void:
	fiche = reglages["ensembles"][ensemble]
	toit = fiche["toit"]
	apercu = reglages["apercu"]
	_lanterne = reglages["lanterne"]
	for nom: String in reglages["matieres"]:
		_matieres[nom] = _fabriquer(nom, reglages["matieres"][nom], fiche["teintes"].get(nom, [1.0, 1.0, 1.0]))
	_bruit.seed = 4
	_bruit.frequency = 1.0
	_bruit.fractal_type = FastNoiseLite.FRACTAL_NONE


# --- Matières et modèles ------------------------------------------------------

static func _fabriquer(nom: String, r: Dictionary, teinte: Array) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.resource_name = nom
	matiere.vertex_color_use_as_albedo = true
	matiere.roughness = r.get("rugueux", 0.95)
	matiere.metallic = r.get("metal", 0.0)
	matiere.metallic_specular = 0.25
	if r.has("couleur"):
		matiere.albedo_color = Color(r["couleur"][0], r["couleur"][1], r["couleur"][2]).linear_to_srgb()
		if r.has("lumiere"):
			matiere.emission_enabled = true
			matiere.emission = matiere.albedo_color
			matiere.emission_energy_multiplier = r["lumiere"]
		return matiere
	matiere.albedo_color = Color(teinte[0], teinte[1], teinte[2]).linear_to_srgb()
	matiere.albedo_texture = load(DOSSIER + r["image"] + ".webp")
	matiere.normal_enabled = true
	matiere.normal_texture = load(DOSSIER + r["image"] + "_relief.webp")
	matiere.normal_scale = r["relief"]
	matiere.uv1_scale = Vector3(1.0 / float(r["metres"][0]), 1.0 / float(r["metres"][1]), 1.0)
	matiere.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if r.get("deux_faces", false):
		matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	return matiere


func matiere(nom: String) -> StandardMaterial3D:
	return _matieres[nom]


## Une de ces matières, pour un autre objet (le plateau du canon).
static func matiere_seule(nom: String) -> StandardMaterial3D:
	var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
	return _fabriquer(nom, reglages["matieres"][nom], reglages["ensembles"][reglages["ensemble"]]["teintes"].get(nom, [1.0, 1.0, 1.0]))


## Un modèle de assets/maison/, habillé de ces matières.
func maillage(modele: String) -> Mesh:
	if not _maillages.has(modele):
		var scene: Node = (load(DOSSIER + modele + ".glb") as PackedScene).instantiate()
		var forme := (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.duplicate() as ArrayMesh
		for i in forme.get_surface_count():  # un modèle peint garde ses matières (la lanterne de bois)
			var peinte := forme.surface_get_material(i)
			forme.surface_set_material(i, _matieres.get(peinte.resource_name, peinte))
		_maillages[modele] = forme
		scene.free()
	return _maillages[modele]


## Tous les modèles que dessinent les pièces posées, une fois chacun.
func modeles() -> Array[String]:
	var tous: Array[String] = []
	for modele: String in fiche["mur"] + [fiche["porte"], fiche["poteau"], fiche["sol"]]:
		for vu: String in [modele] + (fiche["abimes"].get(modele, []) if Catalogue.systeme_actif("maison_attaquee") else []):
			if not vu in tous:
				tous.append(vu)
	return tous


## Le modèle de cette pièce à cette place. [param cran] : de combien elle s'est abîmée
## (maison_attaquee.gd), 0 pour intacte.
func modele_de(piece: String, ou: Vector3i, cran := 0) -> String:
	var choix: Variant = fiche[piece]
	return abime(choix[_tirage(ou) % choix.size()] if choix is Array else choix, cran)


func abime(modele: String, cran: int) -> String:
	var suite: Array = fiche["abimes"].get(modele, [])
	return modele if cran <= 0 or suite.is_empty() else suite[mini(cran, suite.size()) - 1]


## Une lanterne allumée, pour l'intérieur d'une porte : sans elle, on n'y voit rien. Sa
## lumière ne fait pas d'ombre et s'éteint de loin, pour les petites cartes graphiques.
func lanterne() -> Node3D:
	var vue := MeshInstance3D.new()
	vue.name = "Lanterne"
	vue.mesh = maillage(_lanterne["modele"])
	vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # un petit objet
	vue.position = Vector3(_lanterne["ou"][0], _lanterne["ou"][1], _lanterne["ou"][2])
	var feu := OmniLight3D.new()
	feu.position = Vector3(0.0, -0.25, -0.24)
	feu.light_color = Color(_lanterne["couleur"][0], _lanterne["couleur"][1], _lanterne["couleur"][2])
	feu.light_energy = _lanterne["force"]
	feu.omni_range = _lanterne["portee"]
	feu.distance_fade_enabled = true
	feu.distance_fade_begin = 30.0
	feu.distance_fade_length = 10.0
	vue.add_child(feu)
	return vue


# Au hasard, mais toujours pareil au même endroit.
static func _tirage(ou: Vector3i) -> int:
	return absi(hash(ou)) >> 3


## Le poteau de ce coin : un quart de tour au hasard, pour ne pas répéter le même.
static func repere_poteau(coin: Vector2i, y: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, (_tirage(Vector3i(coin.x, coin.y, 7)) % 4) * PI / 2.0),
		Vector3(coin.x * Plan.CASE, y, coin.y * Plan.CASE))


# --- Soubassement -------------------------------------------------------------

## Un côté du soubassement, en pierre bosselée. haut et bas : ses quatre coins, vus de
## dehors, de gauche à droite.
func pente(st: SurfaceTool, haut: Array, bas: Array) -> void:
	var points := []
	var long: Vector3 = (haut[1] - haut[0]).normalized()
	var normale: Vector3 = (haut[1] - haut[0]).cross(haut[0] - bas[0]).normalized()
	normale *= signf(normale.y)
	for j in COUPES_SOL.y + 1:
		var t := float(j) / COUPES_SOL.y
		for i in COUPES_SOL.x + 1:
			var s := float(i) / COUPES_SOL.x
			var p: Vector3 = (haut[0] as Vector3).lerp(haut[1], s).lerp((bas[0] as Vector3).lerp(bas[1], s), t)
			var ombre := 0.62 + 0.38 * smoothstep(0.0, 0.35, t)  # sous le mur
			var sale := 0.25 * t + 0.2 * _bosse(p, 0.8)
			var couleur := Color(ombre * (1.0 - sale * 0.8), ombre * (1.0 - sale * 0.6), ombre * (1.0 - sale))
			var uv := Vector2(p.dot(long), t * (haut[0] as Vector3).distance_to(bas[0]))
			points.append([p + normale * BOSSE_SOL * _bosse(p, 0.42) * minf(t * 3.0, 1.0), uv, couleur])
	_tisser(st, points, COUPES_SOL.x + 1, normale)


# Une grille de points [place, uv, couleur], rangée par lignes de [param large] points,
# vue du côté [param vers]. Les normales sont calculées à la fin (generate_normals).
static func _tisser(st: SurfaceTool, points: Array, large: int, vers: Vector3) -> void:
	for j in points.size() / large - 1:
		for i in large - 1:
			var a := j * large + i
			for trois: Array in [[a, a + 1, a + large + 1], [a, a + large + 1, a + large]]:
				_triangle(st, trois.map(func(k: int) -> Array: return points[k]), vers)


static func _triangle(st: SurfaceTool, trois: Array, vers: Vector3) -> void:
	if Plane(trois[0][0], trois[1][0], trois[2][0]).normal.dot(vers) < 0.0:
		trois = [trois[0], trois[2], trois[1]]
	for point: Array in trois:
		st.set_color(point[2])
		st.set_uv(point[1])
		st.add_vertex(point[0])


func _bosse(p: Vector3, taille: float) -> float:
	return _bruit.get_noise_3dv(p / taille)


# --- Toit ---------------------------------------------------------------------

## Le toit, d'après ses triangles en place (maison.gd). Rend ses surfaces, dans l'ordre
## de matieres_du_toit(), et pose le faîte et les perches sous [param maison].
func dessiner_le_toit(triangles: Array, maison: Node3D) -> Array[SurfaceTool]:
	var outils: Array[SurfaceTool] = []
	for i in 3:
		outils.append(SurfaceTool.new())
		outils[i].begin(Mesh.PRIMITIVE_TRIANGLES)
	var aretes := {}  # arête -> [normale vers le haut, milieu de sa case], une ou deux fois
	for t: Dictionary in triangles:
		var points: Array = t["points"]
		var haut := Plane(points[0], points[1], points[2]).normal
		haut *= signf(haut.y)
		_dessus(outils[0], points, haut)
		_dessous(outils[1], points, haut)
		for i in 3:
			var a: Vector3 = points[i]
			var b: Vector3 = points[(i + 1) % 3]
			var cle := [a, b] if a < b else [b, a]
			if not aretes.has(cle):
				aretes[cle] = []
			aretes[cle].append([haut, Plan.centre(Plan.sol(t["case"])), (points[0] + points[1] + points[2]) / 3.0])
	for arete: Array in aretes:
		if aretes[arete].size() == 1:
			_bord(outils[2], arete[0], arete[1], aretes[arete][0][1])
	_poser_les_lignes(aretes, maison)
	return outils


func matieres_du_toit() -> Array:
	return [matiere(toit["dessus"]), matiere(toit["dessous"]), matiere("chaume" if toit["dessus"] == "chaume" else "bois")]


# De combien la surface monte ici. Jamais plus haut que l'épaisseur d'une semelle : on
# marche sur le toit plat des collisions.
func _releve(p: Vector3) -> float:
	return float(toit["bosses"]) * (_bosse(p * Vector3(1, 0, 1), 0.95) + 0.45 * _bosse(p * Vector3(1, 0, 1), 0.33))


static func _pente_de(haut: Vector3) -> Vector2:
	var bas := Vector2(haut.x, haut.z)
	return bas.normalized() if bas.length() > 0.01 else Vector2.DOWN


# Le fil descend la pente.
static func _uv(p: Vector3, haut: Vector3) -> Vector2:
	var bas := _pente_de(haut)
	return Vector2(p.x * -bas.y + p.z * bas.x, (p.x * bas.x + p.z * bas.y) / maxf(haut.y, 0.3))


func _teinte(p: Vector3) -> Color:
	var clair := 0.86 + 0.24 * _bosse(p, 1.5)
	var mousse := clampf((_bosse(p + Vector3(40, 0, 0), 1.1) + 0.05) * 2.2, 0.0, 1.0) * float(toit["mousse"])
	return Color(clair, clair, clair) * Color.WHITE.lerp(Color(0.60, 0.68, 0.46), mousse)


func _dessus(st: SurfaceTool, points: Array, haut: Vector3) -> void:
	var n := int(toit["coupes"])
	var point := func(i: int, j: int) -> Array:
		var p: Vector3 = points[0] + (points[1] - points[0]) * i / n + (points[2] - points[0]) * j / n
		return [p + Vector3.UP * _releve(p), _uv(p, haut), _teinte(p)]
	for i in n:
		for j in n - i:
			_triangle(st, [point.call(i, j), point.call(i + 1, j), point.call(i, j + 1)], Vector3.UP)
			if i + j < n - 1:
				_triangle(st, [point.call(i + 1, j), point.call(i + 1, j + 1), point.call(i, j + 1)], Vector3.UP)


func _dessous(st: SurfaceTool, points: Array, haut: Vector3) -> void:
	_triangle(st, points.map(func(p: Vector3) -> Array:
		var uv := _uv(p, haut)
		return [p + Vector3.DOWN * float(toit["epaisseur"]), uv, Color(0.55, 0.53, 0.50)]), Vector3.DOWN)


# La tranche du toit, de a à b, puis les pailles qui en pendent.
func _bord(st: SurfaceTool, a: Vector3, b: Vector3, milieu: Vector3) -> void:
	var epais := float(toit["epaisseur"])
	var long := b - a
	var vers := Vector3(long.z, 0.0, -long.x).normalized()
	vers *= signf(vers.dot((a + b) / 2.0 - milieu))
	var n := int(toit["coupes"])
	var points := []
	for etage: Vector3 in [Vector3(0.0, 0.0, 0.85), Vector3(0.3, 0.025, 0.7), Vector3(1.0, -float(toit["rentre"]), 0.38)]:
		for i in n + 1:
			var p := a.lerp(b, float(i) / n)
			var bout := p + Vector3.UP * _releve(p) + Vector3.DOWN * epais * etage.x + vers * etage.y
			if etage.x > 0.9:
				bout.y += 0.05 * _bosse(p, 0.3) * signf(float(toit["frange"]))
			points.append([bout, Vector2(long.length() * i / n, etage.x * epais), Color(etage.z, etage.z, etage.z)])
	_tisser(st, points, n + 1, vers)
	if float(toit["frange"]) <= 0.0:
		return
	var h := RandomNumberGenerator.new()
	h.seed = hash(a) ^ hash(b)
	for i in RANG:
		var s := (i + h.randf()) / RANG
		var p := a.lerp(b, s) + Vector3.UP * _releve(a.lerp(b, s)) + vers * h.randf_range(-0.06, 0.02)
		p.y -= epais * h.randf_range(0.55, 0.92)
		var bout := p + Vector3.DOWN * float(toit["frange"]) * h.randf_range(0.7, 1.9) + long.normalized() * h.randf_range(-0.05, 0.05)
		var l := long.normalized() * h.randf_range(0.012, 0.035)
		var clair := h.randf_range(0.35, 0.75)
		var c := Color(clair, clair, clair)
		_triangle(st, [[p - l, Vector2(s, 0.0), c], [p + l, Vector2(s + 0.06, 0.0), c], [bout, Vector2(s + 0.03, 0.3), c]], vers)


# Le faîte (lignes hautes et plates), les pointes, et les perches des arêtes penchées.
func _poser_les_lignes(aretes: Dictionary, maison: Node3D) -> void:
	var reperes := {toit["faite"]: [], toit["pointe"]: [], toit["arete"]: []}
	var sommets := {}  # bout haut d'une arête -> vrai si rien ne monte plus haut
	for arete: Array in aretes:
		var cotes: Array = aretes[arete]
		if cotes.size() != 2:
			continue
		var a: Vector3 = arete[0]
		var b: Vector3 = arete[1]
		# Deux pans qui descendent de part et d'autre : le centre de l'un est sous l'autre.
		if (cotes[0][0] as Vector3).dot(cotes[1][2] - a) > -PLAT:
			continue
		if absf(a.y - b.y) < 0.01:
			reperes[toit["faite"]].append(_le_long(a, b, Vector3.ONE))
			sommets[a] = false
			sommets[b] = false
			continue
		reperes[toit["arete"]].append(_le_long(a, b, Vector3(a.distance_to(b), 1.0, 1.0)))
		var bas := a if a.y < b.y else b
		sommets[bas] = false
		var haut := b if a.y < b.y else a
		if not sommets.has(haut):
			sommets[haut] = true
	for p: Vector3 in sommets:
		if sommets[p]:
			reperes[toit["pointe"]].append(Transform3D(Basis(Vector3.UP, fposmod(p.x * 3.1 + p.z, TAU)), p))
	for modele: String in reperes:
		if modele.is_empty():
			continue
		if not _lignes.has(modele):
			_lignes[modele] = MultiMeshInstance3D.new()
			_lignes[modele].multimesh = MultiMesh.new()
			_lignes[modele].multimesh.transform_format = MultiMesh.TRANSFORM_3D
			_lignes[modele].multimesh.mesh = maillage(modele)
			maison.add_child(_lignes[modele])
		var paquet: MultiMesh = _lignes[modele].multimesh
		paquet.instance_count = reperes[modele].size()
		for i in reperes[modele].size():
			paquet.set_instance_transform(i, reperes[modele][i])


# Au milieu de a et b, x le long de la ligne.
static func _le_long(a: Vector3, b: Vector3, taille: Vector3) -> Transform3D:
	var x := (b - a).normalized()
	var z := x.cross(Vector3.UP).normalized()
	return Transform3D(Basis(x * taille.x, z.cross(x) * taille.y, z * taille.z), (a + b) / 2.0)
