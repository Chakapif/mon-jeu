extends RefCounted
## =============================================================================
## chairs_ver.gd — La matière du Ver : écailles, chair, os, grès ; et son ventre en relief
## =============================================================================
## Ce qu'on voit seulement. Les obstacles gardent les formes simples de pente_ventre.gd :
## ici, des parois plissées, des côtes et une nappe d'acide posées juste devant.
## Images et tailles : terre.json, « matieres ».

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const DOSSIER := "res://assets/boss_final/ver/"
const ACIDE := preload("res://scripts/boss_final/terre/acide.gdshader")
const TOUR := 96

static var _faites := {}


## La matière de ce nom : couleur, relief, et ombre + rugosité dans une image.
## [param sombre] : dans le ventre, seule la flamme des héros éclaire.
static func matiere(nom: String, sombre := false) -> StandardMaterial3D:
	var cle := nom + (" sombre" if sombre else "")
	if _faites.has(cle):
		return _faites[cle]
	var fiche: Dictionary = Formes.reglages()["matieres"][nom]
	var images := DOSSIER + str(fiche.get("images", nom))
	var habit := StandardMaterial3D.new()
	habit.albedo_texture = load(images + "_couleur.webp")
	habit.albedo_color = Color(str(fiche.get("teinte", "ffffff")))
	habit.normal_enabled = true
	habit.normal_texture = load(images + "_relief.webp")
	habit.normal_scale = float(fiche.get("relief", 1.0))
	var orm: Texture2D = load(images + "_orm.webp")
	habit.ao_enabled = true
	habit.ao_texture = orm
	habit.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	habit.ao_light_affect = 0.6
	habit.roughness_texture = orm
	habit.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	habit.roughness = float(fiche.get("rugosite", 1.0))
	habit.vertex_color_use_as_albedo = true
	habit.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if sombre:
		habit.disable_ambient_light = true
		habit.cull_mode = BaseMaterial3D.CULL_DISABLED
		# Loin des flammes, la chair se devine encore.
		habit.emission_enabled = true
		habit.emission_texture = habit.albedo_texture
		habit.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		habit.emission = Color(str(fiche.get("lueur", "000000")))
	_faites[cle] = habit
	return habit


## La même pour une forme sans UV : l'image vient des trois côtés à la fois.
static func a_plat(nom: String, sombre := false) -> StandardMaterial3D:
	var cle := nom + (" a_plat sombre" if sombre else " a_plat")
	if not _faites.has(cle):
		var habit: StandardMaterial3D = matiere(nom, sombre).duplicate()
		habit.uv1_triplanar = true
		habit.uv1_scale = Vector3.ONE * 0.22
		_faites[cle] = habit
	return _faites[cle]


## Ce qui luit dans son cœur, du muscle sombre aux artères : UV2 dit où (voir « coeur »).
## Le muscle garde ainsi sa chair ; allumé partout, ce ne serait qu'une tache plate.
static func lueur_du_coeur() -> Texture2D:
	if not _faites.has("lueur du coeur"):
		var pente := Gradient.new()
		pente.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		pente.colors = PackedColorArray([Color(0.05, 0.05, 0.05), Color(0.10, 0.10, 0.10), Color(0.50, 0.50, 0.50)])
		var image := GradientTexture1D.new()
		image.gradient = pente
		_faites["lueur du coeur"] = image
	return _faites["lueur du coeur"]


## L'os des côtes. Loin des flammes, il n'a que sa lueur : sans ombre dedans, il ferait une
## plaque. Le tour de l'os est la hauteur de l'image : claire devant, noire contre la chair.
static func os_rond() -> StandardMaterial3D:
	if not _faites.has("os rond"):
		var habit: StandardMaterial3D = matiere("os", true).duplicate()
		_faites["os rond"] = habit
		var image: Image = habit.albedo_texture.get_image()
		if image == null:  # sans écran, pas d'image à ombrer
			return habit
		if image.is_compressed():
			image.decompress()
		image.clear_mipmaps()
		image.resize(256, 64, Image.INTERPOLATE_LANCZOS)
		for y in 64:
			var devant := maxf(cos((y + 0.5) / 64.0 * TAU + 0.5), 0.0)  # un peu plus clair dessus
			for x in 256:
				image.set_pixel(x, y, image.get_pixel(x, y) * Color(devant, devant, devant))
		image.generate_mipmaps()
		habit.emission_texture = ImageTexture.create_from_image(image)
	return _faites["os rond"]


## Donne à chaque surface d'un modèle la matière qui porte son nom.
static func habiller(modele: Node3D, sombre := false) -> void:
	for morceau: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		for i in morceau.mesh.get_surface_count():
			var nom := str(morceau.mesh.surface_get_material(i).resource_name)
			if Formes.reglages()["matieres"].has(nom):  # un rocher garde ses propres images
				morceau.set_surface_override_material(i, matiere(nom, sombre))


## Sa queue, de la racine (z = 0) à la pointe (z = [param longueur]) : une seule peau, qui
## s'amincit et se courbe comme un fouet. Ses bourrelets se chevauchent, sans jamais s'ouvrir.
static func queue(rayon: float, longueur: float) -> ArrayMesh:
	const TOUR := 28
	const PLIS := 9
	const PAR_PLI := 8
	var bruit := FastNoiseLite.new()
	bruit.seed = 21
	bruit.frequency = 0.45
	var rangs := PLIS * PAR_PLI
	return _nappe(TOUR, rangs, func(i: int, j: int) -> Array:
		var part := float(j) / rangs
		var angle := float(i % TOUR) / TOUR * TAU
		# Serrés vers la pointe : chaque bourrelet est plus court que celui d'avant.
		var pli := fposmod(pow(part, 0.8) * PLIS, 1.0)
		var bord := smoothstep(0.0, 0.7, pli) * (1.0 - smoothstep(0.82, 1.0, pli))
		var gros := rayon * (pow(1.0 - part, 0.72) * 0.96 + 0.04 * (1.0 - part))
		var bosse := bruit.get_noise_3d(sin(angle) * 2.0, cos(angle) * 2.0, part * longueur * 1.4)
		var r := gros * (0.90 + 0.13 * bord + 0.10 * bosse)
		# Le ventre un peu plat, une crête dessus.
		r *= 1.0 + 0.10 * pow(maxf(cos(angle), 0.0), 6.0) - 0.08 * maxf(-cos(angle), 0.0)
		var courbe := Vector3(0.05 * sin(part * 5.5), 0.11 * sin(part * PI) - 0.10 * part * part, 0.0) * longueur
		var ombre := clampf(0.55 + 0.45 * bord + 0.2 * bosse, 0.25, 1.0) * lerpf(1.0, 0.6, smoothstep(0.8, 1.0, part))
		return [courbe + Vector3(sin(angle) * r, cos(angle) * r, part * longueur),
			Vector2(float(i) / TOUR * 2.0, -part * longueur / 5.0), Color(ombre, ombre, ombre)], true)


## La peau tendue sous ses anneaux : quand il se cambre, ils s'écartent, et c'est elle qu'on
## voit entre eux. L'os n° i est l'anneau n° i, tous les [param pas] mètres vers -Z.
static func fourreau(rayon: float, pas: float, anneaux: int, bout: float) -> ArrayMesh:
	const TOUR := 24
	const PAR_ANNEAU := 6
	var rangs := anneaux * PAR_ANNEAU
	# D'un demi-pas derrière le dernier anneau à un demi-pas devant le premier.
	var rang_de := func(j: int) -> float: return anneaux - 0.5 - float(j) / PAR_ANNEAU
	var tout := _tableaux(TOUR, rangs, func(i: int, j: int) -> Array:
		var rang: float = rang_de.call(j)
		var angle := float(i % TOUR) / TOUR * TAU
		var r := rayon * lerpf(1.0, bout, clampf(rang, 0.0, anneaux) / anneaux) * (0.88 + 0.02 * sin(rang * TAU * 3.0))
		return [Vector3(sin(angle) * r, cos(angle) * r, -rang * pas),
			Vector2(float(i) / TOUR * 3.0, -rang * pas / 5.0), Color(0.5, 0.5, 0.5)], true)
	var os := PackedInt32Array()
	var poids := PackedFloat32Array()
	for j in rangs + 1:
		var rang := clampf(rang_de.call(j), 0.0, anneaux - 1.0)
		var avant := mini(int(rang), anneaux - 2)
		for i in TOUR + 1:
			os.append_array([avant, avant + 1, 0, 0])
			poids.append_array([1.0 - (rang - avant), rang - avant, 0.0, 0.0])
	tout[Mesh.ARRAY_BONES] = os
	tout[Mesh.ARRAY_WEIGHTS] = poids
	var forme := ArrayMesh.new()
	forme.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tout)
	return forme


## Un bout de son dos, où l'on court : les mêmes côtés plats que l'obstacle, une plaque
## d'écailles qui s'évase vers la queue et recouvre la suivante. L'avant vers +Z.
static func dos(rayon: float, longueur: float) -> ArrayMesh:
	var bruit := FastNoiseLite.new()
	bruit.seed = 12
	bruit.frequency = 0.35
	var tour := Formes.COTES * 5
	var cote := TAU / Formes.COTES
	return _nappe(tour, 12, func(i: int, j: int) -> Array:
		var angle := float(i % tour) / tour * TAU
		var part := float(j) / 12.0
		var z := (part - 0.5) * longueur
		var r := rayon * cos(cote / 2.0) / cos(fposmod(angle + cote / 2.0, cote) - cote / 2.0)
		var bosse := bruit.get_noise_3d(sin(angle) * rayon, cos(angle) * rayon, z)
		var arriere := 1.0 - smoothstep(0.0, 0.45, part)
		r += 0.08 * arriere + 0.04 * bosse - 0.35 * (1.0 - smoothstep(0.0, 0.07, part)) - 0.06 * smoothstep(0.8, 1.0, part)
		z += 0.22 * bosse * arriere
		var ombre := clampf(lerpf(0.35, 1.0, smoothstep(0.02, 0.16, part)) * (1.0 - 0.5 * smoothstep(0.86, 1.0, part)) + 0.15 * bosse, 0.2, 1.0)
		return [Vector3(sin(angle) * r, cos(angle) * r, z), Vector2(float(i) / tour * 5.0, -z / 7.0), Color(ombre, ombre, ombre)], true)


## L'arrière de sa tête, vu du dos : un crâne bosselé qui s'élargit vers la gueule.
static func crane(rayon: float) -> ArrayMesh:
	var bruit := FastNoiseLite.new()
	bruit.seed = 21
	bruit.frequency = 0.25
	var tour := 40
	return _nappe(tour, 18, func(i: int, j: int) -> Array:
		var angle := float(i % tour) / tour * TAU
		var part := float(j) / 18.0
		var ouvre := sin(clampf(part, 0.02, 1.0) * PI * 0.62)
		var sens := Vector3(sin(angle), cos(angle), 0.0)
		var z := lerpf(-1.1, 0.9, part) * rayon
		var bosse := bruit.get_noise_3dv(sens * ouvre * rayon + Vector3.BACK * z)
		var pli := absf(sin(part * PI * 4.0 + bosse))
		var ombre := clampf(0.45 + 0.6 * pli + 0.2 * bosse, 0.25, 1.0)
		return [sens * ouvre * rayon * (0.95 + 0.06 * pli + 0.10 * bosse) + Vector3.BACK * z,
			Vector2(float(i) / tour * 5.0, -z / 7.0), Color(ombre, ombre, ombre)], true)


# --- Le ventre ----------------------------------------------------------------------------

## Une paroi de chair, ronde, plissée. [param creux] : de combien les plis avancent (+ vers
## l'axe). [param tire] : combien de grands plis montent le long de la paroi.
static func paroi(rayon: float, bas: float, haut: float, creux: float, tire: int, metres := 5.0) -> ArrayMesh:
	var bruit := FastNoiseLite.new()
	bruit.seed = 4
	bruit.frequency = 0.09
	bruit.fractal_octaves = 3
	var rangs := ceili((haut - bas) / 0.9)
	var fois := maxf(roundf(TAU * rayon / metres), 1.0)
	return _nappe(TOUR, rangs, func(i: int, j: int) -> Array:
		var part := float(i % TOUR) / TOUR
		var angle := part * TAU
		var y := lerpf(bas, haut, float(j) / rangs)
		var sens := Vector3(sin(angle), 0.0, cos(angle))
		var bosse := bruit.get_noise_3dv(sens * rayon + Vector3.UP * y)
		# Des bourrelets en travers, comme un boyau qui serre, tordus par le bruit.
		var pli := absf(sin(y * 0.95 + bosse * 4.0 + sin(angle * tire) * 0.5))
		var avance := creux * (0.62 * pli + 0.55 * bosse + 0.22 * maxf(sin(angle * tire + bosse * 3.0), 0.0))
		var ombre := clampf(0.35 + 0.75 * pli + 0.2 * bosse, 0.2, 1.0)
		return [sens * (rayon - avance) + Vector3.UP * y, Vector2(float(i) / TOUR * fois, -y / metres), Color(ombre, ombre, ombre)], true)


## Le haut du ventre : la chair se referme en dôme au-dessus de la salle du cœur.
static func voute(rayon: float, bas: float, metres := 5.0) -> ArrayMesh:
	var bruit := FastNoiseLite.new()
	bruit.seed = 6
	bruit.frequency = 0.09
	bruit.fractal_octaves = 3
	var rangs := 16
	var fois := roundf(TAU * rayon / metres)
	return _nappe(TOUR, rangs, func(i: int, j: int) -> Array:
		var part := float(j) / rangs * 0.99
		var angle := float(i % TOUR) / TOUR * TAU
		var loin := rayon * cos(part * PI / 2.0)
		var sens := Vector3(sin(angle), 0.0, cos(angle))
		var bosse := bruit.get_noise_3dv(sens * loin + Vector3.UP * part * 9.0)
		var pli := absf(sin(angle * 9.0 + bosse * 5.0))
		var haut := bas + 6.0 * sin(part * PI / 2.0) - (0.9 * pli + 1.2 * bosse) * smoothstep(0.0, 0.2, part) * (1.0 - part)
		var ombre := clampf(0.35 + 0.6 * pli + 0.2 * bosse, 0.2, 1.0)
		return [sens * loin + Vector3.UP * haut, Vector2(float(i) / TOUR * fois, -part * rayon * 1.4 / metres), Color(ombre, ombre, ombre)], true)


## Le sol de la pente et son dessous de chair : un os plat affleure à chaque côte.
## [param repere] : Callable(avance, ecart) -> Vector3.
static func sol(repere: Callable, de: float, jusqu_a: float, dedans: float, dehors: float, metres := 4.0) -> ArrayMesh:
	var bruit := FastNoiseLite.new()
	bruit.seed = 9
	bruit.frequency = 0.16
	var travers := 14
	var rangs := ceili((jusqu_a - de) / 0.5)
	return _nappe(travers, rangs, func(i: int, j: int) -> Array:
		var ecart := lerpf(dedans, dehors, float(i) / travers)
		var avance := lerpf(de, jusqu_a, float(j) / rangs)
		var bosse := bruit.get_noise_2d(ecart * 3.0, avance * 3.0)
		var cote := exp(-pow((fposmod(avance + bosse * 1.2, 5.0) - 2.5) / 0.45, 2.0))
		var haut := 0.05 * bosse + 0.09 * cote - 0.05
		var ombre := clampf(0.72 + 0.35 * bosse + 0.3 * cote, 0.3, 1.0)
		return [(repere.call(avance, ecart) as Vector3) + Vector3.UP * haut, Vector2(ecart, -avance) / metres, Color(ombre, ombre * lerpf(1.0, 1.12, cote), ombre * lerpf(1.0, 1.1, cote))], false)


## Une côte : un arc d'os à moitié pris dans la paroi, de [param de] à [param jusqu_a]
## (radians), plus fin aux deux bouts. [param chair] : sa gaine, qui le recouvre par
## endroits et s'enfonce dedans ailleurs.
static func cote(rayon: float, de: float, jusqu_a: float, hauteur: float, monte: float, gros: float, chair := false) -> ArrayMesh:
	var rangs := ceili((jusqu_a - de) * rayon / 0.7)
	var pans := 9
	var bruit := FastNoiseLite.new()
	bruit.frequency = 0.35
	return _nappe(pans, rangs, func(i: int, j: int) -> Array:
		var part := float(j) / rangs
		var angle := lerpf(de, jusqu_a, part)
		var sens := Vector3(sin(angle), 0.0, cos(angle))
		var tour := float(i % pans) / pans * TAU
		var rond := Vector2(cos(tour), sin(tour))
		var epais := gros * (0.25 + 0.75 * sqrt(sin(clampf(part, 0.02, 0.98) * PI)))
		epais *= 1.0 + 0.25 * bruit.get_noise_3d(part * 40.0, cos(tour) * 1.5, sin(tour) * 1.5 + hauteur)
		var recul := gros * 0.15
		if chair:
			# Le bord de la chair déborde en langues : jamais coupé droit.
			var ou := bruit.get_noise_2d(angle * rayon * 0.45, hauteur * 7.0 + 90.0)
			ou += 0.35 * bruit.get_noise_3d(angle * rayon * 0.9, rond.x * 2.5 + hauteur, rond.y * 2.5)
			var couvre := smoothstep(0.02, 0.3, ou)
			epais *= lerpf(0.5, 1.35, couvre) * (1.0 + 0.3 * bruit.get_noise_3d(part * 60.0, cos(tour) * 2.0 + 30.0, sin(tour) * 2.0))
			recul += 0.3 * (1.0 - couvre)
		var centre := sens * (rayon + recul) + Vector3.UP * (hauteur + monte * part + 0.5 * sin(part * PI))
		var ombre := clampf(0.62 + 0.42 * cos(tour), 0.2, 1.0)
		return [centre - sens * cos(tour) * epais * 0.8 + Vector3.UP * sin(tour) * epais, Vector2(part * (jusqu_a - de) * rayon / 5.0, float(i) / pans), Color(ombre, ombre, ombre * 0.96)], true)


static func acide(rayon: float) -> MeshInstance3D:
	var forme := PlaneMesh.new()
	forme.size = Vector2.ONE * rayon * 2.0
	forme.subdivide_width = 60
	forme.subdivide_depth = 60
	var habit := ShaderMaterial.new()
	habit.shader = ACIDE
	habit.set_shader_parameter("rayon", rayon)
	habit.set_shader_parameter("teinte", Formes.couleur("acide"))
	habit.set_shader_parameter("bruit", load("res://assets/effets/effets_zone/bruit.png"))
	var nappe := Formes.maille(forme, habit)
	nappe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Sa lueur verte monte avec lui sur la paroi : on le sent venir.
	var lueur := OmniLight3D.new()
	lueur.light_color = Formes.couleur("acide")
	lueur.light_energy = 1.1
	lueur.omni_range = rayon * 0.9
	lueur.position.y = 1.5
	nappe.add_child(lueur)
	return nappe


# --- Les racines ---------------------------------------------------------------------------

## Un nœud de racines : une souche tordue, et des brins qui en sortent, rampent et replongent.
## [param bras] : les deux longs, qui barrent la largeur ; les autres sont courts.
static func racines(rayon: float, bras: float) -> ArrayMesh:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 17
	var tout := SurfaceTool.new()
	tout.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 14:
		var long := bras if i < 2 else rayon * hasard.randf_range(1.5, 2.5)
		var cap := i * PI if i < 2 else i * TAU / 12.0 + hasard.randf_range(-0.25, 0.25)
		var gros := rayon * (0.34 if i < 2 else hasard.randf_range(0.16, 0.30))
		var monte := rayon * hasard.randf_range(0.7, 1.5)
		var tourne := hasard.randf_range(-1.0, 1.0)
		var vrille := hasard.randf_range(0.0, TAU)
		var chemin := func(part: float) -> Vector3:
			var sens := Vector3(cos(cap + tourne * 0.5 * (1.0 - part)), 0.0, sin(cap + tourne * 0.5 * (1.0 - part)))
			var ecart := Vector3(-sens.z, 0.0, sens.x) * sin(part * 7.0 + vrille) * rayon * 0.28 * part
			var haut := monte * sin(minf(part * 2.2, 1.0) * PI) + gros * 0.55 * sin(part * PI) + 0.12 * rayon * sin(part * 11.0 + vrille) * part
			return sens * (long * part + rayon * 0.12) + ecart + Vector3.UP * (haut - gros * 1.6 * smoothstep(0.75, 1.0, part))
		tout.append_from(_brin(chemin, gros, long, i), 0, Transform3D.IDENTITY)
	return tout.commit()


# Un brin (racine, vaisseau) le long de [param chemin] : noueux ; [param bout] : ce qui reste de sa grosseur au bout.
static func _brin(chemin: Callable, gros: float, long: float, graine: int, bout := 0.16, pans := 8) -> ArrayMesh:
	var bruit := FastNoiseLite.new()
	bruit.seed = graine
	bruit.frequency = 0.7
	return _nappe(pans, 18, func(i: int, j: int) -> Array:
		var part := float(j) / 18.0
		var ici: Vector3 = chemin.call(part)
		var suit: Vector3 = ((chemin.call(part + 0.02) as Vector3) - (chemin.call(part - 0.02) as Vector3)).normalized()
		var cote := suit.cross(Vector3.UP if absf(suit.y) < 0.95 else Vector3.RIGHT).normalized()
		var dessus := cote.cross(suit)
		var tour := float(i % pans) / pans * TAU + part * 2.5
		var noeud := bruit.get_noise_3d(part * long * 2.0, cos(tour) * 1.2, sin(tour) * 1.2)
		var r := gros * lerpf(1.0, bout, pow(part, 0.8)) * (1.0 + 0.55 * noeud + 0.14 * cos(tour * 3.0))
		var ombre := clampf(0.7 + 0.5 * noeud + 0.25 * sin(tour), 0.3, 1.0)
		return [ici + (cote * cos(tour) + dessus * sin(tour)) * r, Vector2(float(i) / pans, part * long * 0.6), Color(ombre, ombre, ombre),
			0.7 * pow(0.5 + 0.5 * cos(tour * 2.0 + noeud * 3.0), 9.0)], true)


## Son cœur : un vrai muscle, penché, la pointe en bas. Des artères courent dans ses sillons ;
## de gros vaisseaux en partent et le tiennent suspendu à la voûte, [param plafond] m plus haut.
static func coeur(rayon: float, plafond: float) -> ArrayMesh:
	var bruit := FastNoiseLite.new()
	bruit.seed = 33
	bruit.frequency = 0.22
	bruit.fractal_octaves = 3
	var tour := 112
	var rangs := 80
	var muscle := _nappe(tour, rangs, func(i: int, j: int) -> Array:
		var angle := float(i % tour) / tour * TAU
		var part := clampf(float(j) / rangs, 0.01, 0.99)
		var haut := -cos(part * PI)
		var sens := Vector3(sin(angle) * sin(part * PI), haut, cos(angle) * sin(part * PI))
		var bosse := bruit.get_noise_3dv(sens * rayon * 1.6)
		# Entre les deux ventricules, un sillon en biais ; au-dessus, celui des oreillettes.
		var biais := sens.x + 0.45 * haut - 0.12 + 0.10 * bosse
		var ceinture := haut - 0.34 - 0.10 * sin(angle * 2.0 + 0.6) - 0.10 * bosse
		var creux := maxf(exp(-pow(biais / 0.13, 2.0)), exp(-pow(ceinture / 0.11, 2.0)))
		# L'artère au fond du sillon, et ses branches sur le muscle.
		var artere := maxf(exp(-pow((biais - 0.03) / 0.045, 2.0)), exp(-pow((ceinture - 0.02) / 0.045, 2.0)))
		var branche := (1.0 - smoothstep(0.0, 0.07, absf(bruit.get_noise_3dv(sens * rayon * 1.9 + Vector3.ONE * 50.0)))) * smoothstep(0.45, 0.1, haut)
		var fibre := sin((angle * 1.5 + haut * 5.0 + bosse * 2.0) * 9.0) * smoothstep(0.35, 0.1, haut)
		var oreillettes := 0.20 * exp(-pow((haut - 0.68) / 0.22, 2.0)) * (0.55 + 0.45 * cos(2.0 * angle))
		var loin := rayon * (0.98 + 0.12 * bosse - 0.13 * creux + 0.085 * artere + 0.045 * branche + 0.012 * fibre + oreillettes)
		loin *= 1.0 - 0.34 * smoothstep(0.15, -1.0, haut)
		var ombre := clampf(0.62 + 0.45 * bosse - 0.42 * creux + 0.55 * artere + 0.28 * branche + 0.07 * fibre, 0.18, 1.0)
		var place := sens * loin * Vector3(1.0, 1.28, 0.86)
		place.x -= 0.38 * rayon * smoothstep(0.1, -1.0, haut)
		return [place, Vector2(float(i) / tour * 3.0, part * 1.8), Color(ombre, ombre, ombre),
			clampf(artere + 0.75 * branche * branche, 0.0, 1.0)], true)
	var tout := SurfaceTool.new()
	tout.begin(Mesh.PRIMITIVE_TRIANGLES)
	tout.append_from(muscle, 0, Transform3D.IDENTITY)
	# L'aorte et l'artère du poumon : elles sortent du haut, se courbent et montent à la voûte.
	for vaisseau: Array in [[Vector3(-0.10, 0.95, 0.05), Vector3(0.75, 0.9, -0.5), 0.36, 1], [Vector3(0.22, 0.95, 0.22), Vector3(-0.9, 0.55, 0.35), 0.29, 2],
			[Vector3(0.52, 0.80, -0.15), Vector3(0.35, 0.1, -0.9), 0.24, 3], [Vector3(-0.50, 0.75, -0.25), Vector3(-0.5, 0.2, -0.7), 0.20, 4]]:
		var depart: Vector3 = vaisseau[0] * rayon
		var penche: Vector3 = vaisseau[1] * rayon
		var chemin := func(part: float) -> Vector3:
			var monte := (smoothstep(0.0, 1.0, part) * 0.35 + part * 0.65) * plafond + penche.y * sin(minf(part * 3.0, 1.0) * PI)
			return depart + Vector3(penche.x, 0.0, penche.z) * (sin(part * 4.2) * 0.8 + part * 1.6) + Vector3.UP * monte
		tout.append_from(_brin(chemin, float(vaisseau[2]) * rayon, plafond, int(vaisseau[3]), 0.72, 14), 0, Transform3D.IDENTITY)
	return tout.commit()


# Une grille de points : [param point] (i, j) -> [place, uv, couleur], et ce qui y luit s'il y a
# lieu. [param boucle] : la dernière colonne rejoint la première, sans couture dans la lumière.
static func _nappe(tour: int, rangs: int, point: Callable, boucle: bool) -> ArrayMesh:
	var forme := ArrayMesh.new()
	forme.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _tableaux(tour, rangs, point, boucle))
	return forme


static func _tableaux(tour: int, rangs: int, point: Callable, boucle: bool) -> Array:
	var places := PackedVector3Array()
	var uvs := PackedVector2Array()
	var teintes := PackedColorArray()
	var lueurs := PackedVector2Array()
	for j in rangs + 1:
		for i in tour + 1:
			var ici: Array = point.call(i, j)
			places.append(ici[0])
			uvs.append(ici[1])
			teintes.append(ici[2])
			if ici.size() > 3:
				lueurs.append(Vector2(lerpf(0.02, 0.98, ici[3]), 0.5))  # pile au bord, l'image recommence
	var normales := PackedVector3Array()
	var tangentes := PackedFloat32Array()
	var large := tour + 1
	for j in rangs + 1:
		for i in tour + 1:
			var avant := posmod(i - 1, tour) if boucle else maxi(i - 1, 0)
			var apres := posmod(i + 1, tour) if boucle else mini(i + 1, tour)
			var u := places[j * large + apres] - places[j * large + avant]
			var v := places[mini(j + 1, rangs) * large + i] - places[maxi(j - 1, 0) * large + i]
			normales.append(v.cross(u).normalized())
			# Le relief suit les UV : la tangente longe U, l'autre axe remonte V.
			var de_u: Vector2 = uvs[j * large + mini(i + 1, tour)] - uvs[j * large + maxi(i - 1, 0)]
			var de_v: Vector2 = uvs[mini(j + 1, rangs) * large + i] - uvs[maxi(j - 1, 0) * large + i]
			var sens := signf(de_u.x * de_v.y - de_v.x * de_u.y)
			var tangente := ((u * de_v.y - v * de_u.y) * sens).normalized()
			tangentes.append_array([tangente.x, tangente.y, tangente.z, sens])
	var coins := PackedInt32Array()
	for j in rangs:
		for i in tour:
			var a := j * large + i
			coins.append_array([a, a + large + 1, a + large, a, a + 1, a + large + 1])
	var tout := []
	tout.resize(Mesh.ARRAY_MAX)
	tout[Mesh.ARRAY_VERTEX] = places
	tout[Mesh.ARRAY_NORMAL] = normales
	tout[Mesh.ARRAY_TANGENT] = tangentes
	tout[Mesh.ARRAY_TEX_UV] = uvs
	tout[Mesh.ARRAY_COLOR] = teintes
	if not lueurs.is_empty():
		tout[Mesh.ARRAY_TEX_UV2] = lueurs
	tout[Mesh.ARRAY_INDEX] = coins
	return tout
