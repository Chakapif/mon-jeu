extends SubViewport
## =============================================================================
## carte_parchemin.gd — La carte du monde, dessinée à l'encre d'après le vrai monde
## =============================================================================
## Posé par main.gd avec le système « themes_interface ». Quand le style en place veut
## une carte en parchemin, il lit la carte ouverte (le relief, l'eau, les arbres
## debout, les murs du château, la muraille du bord et les chemins s'il y en a) et la
## dessine une seule fois, hors de l'écran. vue_carte.gd montre ensuite ce dessin à
## la place de carte_monde.png : même coût par image, pour la minimap comme pour la
## grande carte. Un décor changé donne donc une carte changée, sans rien relancer.
##
## Réglages : data/carte_parchemin.json. Petits dessins : outils/textures_carte.py.

const Arbres := preload("res://scripts/arbres.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const MarcheVersLeNord := preload("res://scripts/marche_vers_le_nord.gd")
const CHEMIN := "res://scripts/bdd/data/carte_parchemin.json"
const ENCRE := preload("res://assets/carte/parchemin/encre.png")
const PAPIER := preload("res://assets/carte/parchemin/papier.png")
const CASE := 128  # le côté d'une case de encre.png, et leur nombre par ligne (textures_carte.py)
const COLONNES := 8
const DEMI := 250.0  # la moitié du côté de la carte (m)

## La carte dessinée ; null tant qu'elle ne l'est pas.
static var image: ImageTexture
static var _reglages := {}

var _monde: Node3D
var _hauteurs := PackedFloat32Array()
var _cote := 0
var _pas := 0.0


static func reglages() -> Dictionary:
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _reglages


static func couleur(nom: String) -> Color:
	return Color(reglages()["couleurs"][nom])


## Vrai quand le style de l'interface en place demande cette carte. Un monde (monde.gd) garde
## l'image de son relief : ce dessin ne sait lire que le terrain de la carte d'essai.
static func voulue() -> bool:
	return Monde.ouvert == "" and ThemeInterface.carte_voulue() == "parchemin"


func _init(monde: Node3D) -> void:
	name = "CarteParchemin"
	_monde = monde
	render_target_update_mode = UPDATE_DISABLED
	disable_3d = true
	image = null


func _ready() -> void:
	_monde.get_node("ThemeInterface").change.connect(func(_id: String) -> void: _dessiner_si_voulue())
	# Une image plus tard : tout ce que la carte ajoute au départ est posé.
	await get_tree().process_frame
	_dessiner_si_voulue()


func _exit_tree() -> void:
	image = null


func _dessiner_si_voulue() -> void:
	if voulue() and image == null and get_child_count() == 0:
		dessiner()


## Relit le monde et refait la carte.
func dessiner() -> void:
	var debut := Time.get_ticks_msec()
	var releve := relever()
	if DisplayServer.get_name() != "headless":  # sans écran, rien ne se dessine jamais
		await _encrer(releve)
	get_node("/root/Debug").noter("carte", "parchemin dessiné : %d arbres et rochers, %d montagnes, %d tours, %d ms" % [
		releve["decor"], releve["montagnes"], releve["tours"], Time.get_ticks_msec() - debut])


func _encrer(releve: Dictionary) -> void:
	var feuille := Feuille.new(releve, reglages())
	size = Vector2i.ONE * int(reglages()["cote_px"])
	add_child(feuille)
	render_target_update_mode = UPDATE_ONCE
	await RenderingServer.frame_post_draw
	# Une vraie image, avec ses réductions : lue de loin sur la grande carte, une
	# texture de SubViewport scintille.
	var prise := get_texture().get_image()
	prise.convert(Image.FORMAT_RGB8)
	prise.generate_mipmaps()
	image = ImageTexture.create_from_image(prise)
	feuille.queue_free()
	size = Vector2i(2, 2)  # rend la mémoire de l'écran caché


# --- Lire le monde ------------------------------------------------------------------

## Tout ce qu'il y a à dessiner, en mètres : « eau » (morceaux de surface), « rives »
## (segments par profondeur), « hachures » (segments), « murs » (polygones),
## « chemins » (lignes) et « poses » ([pied, taille, rang du dessin], du fond vers
## l'avant), avec le compte de chaque sorte.
func relever() -> Dictionary:
	_lire_le_relief(_monde.get_node("Terrain/Sol/Mesh"))
	var releve := {"eau": [], "rives": [], "hachures": PackedVector2Array(), "murs": [], "chemins": [], "poses": [],
		"decor": 0, "montagnes": 0, "tours": 0}
	_relever_l_eau(releve)
	_relever_les_pentes(releve)
	_relever_le_decor(releve)
	_relever_le_chateau(releve)
	_relever_la_muraille(releve)
	releve["chemins"].append_array(MarcheVersLeNord.routes())
	releve["poses"].sort_custom(func(a: Array, b: Array) -> bool: return a[0].y < b[0].y)
	return releve


func _lire_le_relief(sol: MeshInstance3D) -> void:
	var points: PackedVector3Array = sol.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_cote = roundi(sqrt(points.size()))
	_pas = 2.0 * DEMI / (_cote - 1)
	_hauteurs.resize(points.size())
	for i in points.size():
		_hauteurs[i] = points[i].y


func _hauteur(ou: Vector2) -> float:
	var u := clampf((ou.x + DEMI) / _pas, 0.0, _cote - 1.01)
	var v := clampf((ou.y + DEMI) / _pas, 0.0, _cote - 1.01)
	var i := int(v) * _cote + int(u)
	return lerpf(lerpf(_hauteurs[i], _hauteurs[i + 1], u - int(u)),
		lerpf(_hauteurs[i + _cote], _hauteurs[i + _cote + 1], u - int(u)), v - int(v))


func _relever_l_eau(releve: Dictionary) -> void:
	var eau := _monde.get_node_or_null("Terrain/Eau") as MeshInstance3D
	if eau == null:
		return
	var niveau := eau.global_position.y + eau.mesh.get_aabb().position.y
	var mouillees := PackedInt32Array()
	for j in _cote - 1:
		for i in _cote - 1:
			var k := j * _cote + i
			if _hauteurs[k] < niveau or _hauteurs[k + 1] < niveau \
					or _hauteurs[k + _cote] < niveau or _hauteurs[k + _cote + 1] < niveau:
				mouillees.append(k)
	for courbe: Array in reglages()["eau"]:
		var segments := PackedVector2Array()
		for k in mouillees:
			var sous := _couper(k, niveau - float(courbe[0]), segments)
			if courbe[0] == 0.0 and sous.size() > 2:
				releve["eau"].append(sous)
		releve["rives"].append([segments, float(courbe[1])])


# La part de cette case du relief sous [param niveau] ; la ligne qui la borde va dans
# [param segments].
func _couper(k: int, niveau: float, segments: PackedVector2Array) -> PackedVector2Array:
	var sous := PackedVector2Array()
	var bord := PackedVector2Array()
	@warning_ignore("integer_division")
	var ici := Vector2(k % _cote, k / _cote) * _pas - Vector2.ONE * DEMI
	var coins := [ici, ici + Vector2(_pas, 0), ici + Vector2(_pas, _pas), ici + Vector2(0, _pas)]
	var h := [_hauteurs[k] - niveau, _hauteurs[k + 1] - niveau, _hauteurs[k + _cote + 1] - niveau, _hauteurs[k + _cote] - niveau]
	for a in 4:
		var b := (a + 1) % 4
		if h[a] < 0.0:
			sous.append(coins[a])
		if (h[a] < 0.0) != (h[b] < 0.0):
			var p: Vector2 = coins[a].lerp(coins[b], h[a] / (h[a] - h[b]))
			sous.append(p)
			bord.append(p)
	if bord.size() == 2:
		segments.append_array(bord)
	return sous


func _relever_les_pentes(releve: Dictionary) -> void:
	var m: Dictionary = reglages()["montagnes"]
	for ou in _semer(float(m["ecart"])):
		var y := _hauteur(ou)
		if y < float(m["haut"]) or _dans_la_rose(ou):
			continue
		var part := clampf((y - float(m["haut"])) / (float(m["plus_haut"]) - float(m["haut"])), 0.0, 1.0)
		var taille := lerpf(m["taille"][0], m["taille"][1], part)
		if not _dans_la_rose(ou - Vector2(0.0, taille / 2.0)):  # son pied peut être plus bas que la rose
			_poser(releve, "montagnes", ou, taille, m["dessins"])
	var r: Dictionary = reglages()["hachures"]
	var traits: PackedVector2Array = releve["hachures"]
	for ou in _semer(float(r["ecart"])):
		if _hauteur(ou) >= float(m["haut"]) or _dans_la_rose(ou):
			continue
		var pente := Vector2(_hauteur(ou + Vector2(_pas, 0)) - _hauteur(ou - Vector2(_pas, 0)),
			_hauteur(ou + Vector2(0, _pas)) - _hauteur(ou - Vector2(0, _pas))) / (2.0 * _pas)
		if pente.length() >= float(r["pente"]):
			var long := clampf(pente.length() * 8.0, r["long"][0], r["long"][1])
			var bas := -pente.normalized() * long / 2.0
			traits.append_array([ou - bas, ou + bas])
	releve["hachures"] = traits


# Des places tous les [param ecart] mètres, un peu bougées : toujours les mêmes.
func _semer(ecart: float) -> PackedVector2Array:
	var places := PackedVector2Array()
	var rangs := int(2.0 * DEMI / ecart)
	for j in rangs:
		for i in rangs:
			var ou := Vector2(i + 0.5 + 0.5 * (j % 2), j + 0.5) * ecart
			var bouge := Vector2(_hasard(i, j), _hasard(j + 91, i)) - Vector2.ONE * 0.5
			places.append(ou + bouge * ecart * 0.6 - Vector2.ONE * DEMI)
	return places


static func _hasard(a: int, b: int) -> float:
	return (hash(Vector2i(a, b)) & 0xffff) / 65536.0


func _dans_la_rose(ou: Vector2) -> bool:
	var rose: Dictionary = reglages()["rose"]
	return ou.distance_to(Vector2(rose["x"], rose["z"])) < float(rose["taille"]) * 0.65


func _poser(releve: Dictionary, sorte: String, pied: Vector2, taille: float, dessins: Array) -> void:
	var rang := int(dessins[int(_hasard(int(pied.x * 7.0), int(pied.y * 7.0)) * dessins.size())])
	releve["poses"].append([pied, taille, rang])
	releve[sorte] += 1


func _relever_le_decor(releve: Dictionary) -> void:
	for sorte: Dictionary in reglages()["decor"]:
		var ecart := float(sorte["ecart"])
		var pris := {}  # case de « ecart » mètres -> les pieds déjà posés là
		for corps: StaticBody3D in _monde.find_children(sorte["noms"], "StaticBody3D", true, false):
			if corps.has_node("Collision") and not Arbres.est_debout(corps):
				continue
			var ou := Vector2(corps.global_position.x, corps.global_position.z)
			var case := Vector2i((ou / ecart).floor())
			if _trop_pres(pris, case, ou, ecart):
				continue
			pris.get_or_add(case, []).append(ou)
			_poser(releve, "decor", ou, lerpf(sorte["taille"][0], sorte["taille"][1], _hasard(case.x, case.y)), sorte["dessins"])


static func _trop_pres(pris: Dictionary, case: Vector2i, ou: Vector2, ecart: float) -> bool:
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			for autre: Vector2 in pris.get(case + Vector2i(dx, dy), []):
				if autre.distance_to(ou) < ecart:
					return true
	return false


func _relever_le_chateau(releve: Dictionary) -> void:
	var b: Dictionary = reglages()["batiments"]
	for corps: Node in _monde.get_node("Chateau").get_children():
		if not corps is StaticBody3D:
			continue
		var a_part: Array = b["a_part"].get(String(corps.name), [])
		var haut := -INF
		for forme: Node in corps.get_children():
			if not forme is CollisionShape3D:
				continue
			var plan := _plan(forme)
			haut = maxf(haut, plan["haut"])
			if a_part.is_empty() and plan["haut"] >= float(b["mur"]) and plan["contour"].size() > 2:
				releve["murs"].append(plan["contour"])
		var dessin: Array = a_part if not a_part.is_empty() else b["tour"]
		if haut >= float(b["haut"]):
			# Le pied du dessin un peu plus bas que le milieu : la tour est posée sur son plan.
			var ou := Vector2(corps.global_position.x, corps.global_position.z) + Vector2(0.0, float(dessin[1]) * 0.35)
			_poser(releve, "tours", ou, float(dessin[1]), [dessin[0]])


# Une collision vue de dessus : son contour, et la hauteur où elle monte.
static func _plan(forme: CollisionShape3D) -> Dictionary:
	var points := PackedVector3Array()
	if forme.shape is BoxShape3D:
		var cotes: Vector3 = forme.shape.size
		var boite := AABB(-cotes / 2.0, cotes)
		for i in 8:
			points.append(boite.get_endpoint(i))
	elif forme.shape is CylinderShape3D:
		var cylindre: CylinderShape3D = forme.shape
		for i in 12:
			var bord := Vector2.from_angle(TAU * i / 12.0) * cylindre.radius
			for y: float in [-0.5, 0.5]:
				points.append(Vector3(bord.x, y * cylindre.height, bord.y))
	elif forme.shape is ConvexPolygonShape3D:
		points = forme.shape.points
	var plat := PackedVector2Array()
	var haut := -INF
	for p in points:
		var monde := forme.global_transform * p
		plat.append(Vector2(monde.x, monde.z))
		haut = maxf(haut, monde.y)
	if plat.size() > 2:
		plat = Geometry2D.convex_hull(plat)
		plat.resize(plat.size() - 1)  # Godot répète le premier point à la fin
	return {"contour": plat, "haut": haut}


# La muraille du bord et ses chemins (carte d'essai) : seulement s'ils sont là.
func _relever_la_muraille(releve: Dictionary) -> void:
	var r: Dictionary = reglages()["muraille"]
	var muraille := _monde.get_node_or_null(NodePath(r["noeud"]))
	if muraille == null or not muraille.get("pieces") is Dictionary:
		return
	for piece: String in muraille.pieces:
		for ou: Transform3D in muraille.pieces[piece]:
			var ici := Vector2(ou.origin.x, ou.origin.z)
			if piece.begins_with(r["pan"]):
				var long := Vector2(ou.basis.x.x, ou.basis.x.z) * float(r["long"]) / 2.0
				var large := long.normalized().orthogonal() * float(r["epais"]) / 2.0
				releve["murs"].append(PackedVector2Array([ici - long - large, ici + long - large, ici + long + large, ici - long + large]))
			elif r["dessins"].has(piece):
				var dessin: Array = r["dessins"][piece]
				_poser(releve, "tours", ici + Vector2(0.0, float(dessin[1]) * 0.35), float(dessin[1]), [dessin[0]])
	if muraille.get("reglages") is Dictionary:
		for chemin: Dictionary in muraille.reglages.get("relief", {}).get("chemins", []):
			releve["chemins"].append(PackedVector2Array(chemin["points"].map(func(p: Array) -> Vector2: return Vector2(p[0], p[1]))))


# --- Dessiner -----------------------------------------------------------------------

## La feuille : une unité de dessin = un mètre sur le terrain.
class Feuille extends Node2D:
	const COTE := 2.0 * DEMI

	var _releve: Dictionary
	var _reglages: Dictionary
	# Gardé ici : libéré à la fin de _draw, il serait affiché en blanc plein, par-dessus tout.
	var _usure := GradientTexture2D.new()

	func _init(releve: Dictionary, reglages_carte: Dictionary) -> void:
		_releve = releve
		_reglages = reglages_carte
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func _draw() -> void:
		var r := _reglages
		var encre := _couleur("encre")
		var trait_m := float(r["trait_m"])
		draw_set_transform(Vector2.ONE * float(r["cote_px"]) / 2.0, 0.0, Vector2.ONE * float(r["cote_px"]) / COTE)
		var tout := Rect2(-COTE / 2.0, -COTE / 2.0, COTE, COTE)
		draw_texture_rect_region(PAPIER, tout, Rect2(0.0, 0.0, 1024.0, 1024.0))
		_remplir(_releve["eau"], _couleur("eau"))
		_user_les_bords(tout)
		for rive: Array in _releve["rives"]:
			if rive[0].size() > 1:
				draw_multiline(rive[0], _couleur("rive") if rive[1] < 0.5 else encre, rive[1], true)
		if _releve["hachures"].size() > 1:
			draw_multiline(_releve["hachures"], Color(encre, 0.75), float(r["hachures"]["trait"]), true)
		for chemin: PackedVector2Array in _releve["chemins"]:
			for i in chemin.size() - 1:
				draw_dashed_line(chemin[i], chemin[i + 1], encre, trait_m * 0.9, 2.4, false, true)
		# Les contours d'abord, les murs par-dessus : il ne reste que le bord de l'ensemble.
		for mur: PackedVector2Array in _releve["murs"]:
			var ferme := mur.duplicate()
			ferme.append(mur[0])
			draw_polyline(ferme, encre, trait_m * 2.0, true)
		_remplir(_releve["murs"], _couleur("papier"))
		for pose: Array in _releve["poses"]:
			_poser(pose[0], pose[1], _case(pose[2], 1))
		var rose: Dictionary = r["rose"]
		_poser(Vector2(rose["x"], float(rose["z"]) + float(rose["taille"]) / 2.0), rose["taille"], _case(16, 2))
		for filet: Array in r["cadre"]:
			draw_rect(tout.grow(-float(filet[0])), encre, false, float(filet[1]))

	func _couleur(nom: String) -> Color:
		return Color(_reglages["couleurs"][nom])

	# Des morceaux convexes, tous d'un coup : draw_colored_polygon refuserait les plus minces.
	func _remplir(morceaux: Array, teinte: Color) -> void:
		var points := PackedVector2Array()
		var triangles := PackedInt32Array()
		for morceau: PackedVector2Array in morceaux:
			for i in range(1, morceau.size() - 1):
				triangles.append_array([points.size(), points.size() + i, points.size() + i + 1])
			points.append_array(morceau)
		if not triangles.is_empty():
			RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), triangles, points, PackedColorArray([teinte]))

	# Le pied du dessin est au milieu du bas de sa case.
	func _poser(pied: Vector2, taille: float, case: Rect2) -> void:
		draw_texture_rect_region(ENCRE, Rect2(pied - Vector2(taille / 2.0, taille), Vector2.ONE * taille), case)

	func _case(rang: int, cases: int) -> Rect2:
		@warning_ignore("integer_division")
		return Rect2(Vector2(rang % COLONNES, rang / COLONNES) * CASE, Vector2.ONE * CASE * cases)

	# Un vieux papier est plus sombre vers ses bords.
	func _user_les_bords(tout: Rect2) -> void:
		_usure.fill = GradientTexture2D.FILL_RADIAL
		_usure.fill_from = Vector2(0.5, 0.5)
		_usure.fill_to = Vector2(1.08, 1.08)
		_usure.gradient = Gradient.new()
		_usure.gradient.offsets = PackedFloat32Array([0.45, 1.0])
		_usure.gradient.colors = PackedColorArray([Color(_couleur("usure"), 0.0), Color(_couleur("usure"), 0.6)])
		draw_texture_rect(_usure, tout, false)
