extends Node3D
## =============================================================================
## terrain_monde.gd — Le sol, l'eau et les bords d'un monde, d'après ses données
## =============================================================================
## Construit sous n'importe quel nœud, dans son repère à lui :
##
##     TerrainMonde.construire(self, "temoin")
##
## Tout vient de Godot : HeightMapShape3D pour ce qui bloque, et un maillage par
## morceau dont Godot fabrique et choisit seul les niveaux de détail
## (ImporterMesh.generate_lods, qui garde les bords : aucune fente entre deux morceaux).
##
## Le nœud s'appelle Terrain, avec Sol, Sol/Collision, Eau et MursInvisibles comme le
## terrain des anciennes cartes. Pour le poser pendant qu'on joue (pays_voisin.gd) : neuf(),
## preparer() dans un autre fil, puis etapes(), une par une. Le sol est en plusieurs morceaux : qui veut les hauteurs
## les demande à monde.gd, qui veut habiller le sol appelle habiller().

const Monde := preload("res://scripts/monde/monde.gd")
const SOL := preload("res://scripts/monde/sol_monde.gdshader")
const EAU := preload("res://scripts/eau.gdshader")
const MORCEAU := 32       # carrés de grille par côté d'un morceau, au moins
const PAR_COTE := 8       # morceaux par côté, au plus : chacun est un dessin de plus à chaque image
const CARREAU_EAU := 4.0  # m
const PROFONDEUR_MAX := 4.0  # m
## Dans l'ordre des couleurs de matieres.png ; « base » est là où elle est noire.
const MATIERES := ["base", "terre", "roche", "vegetation", "speciale"]
const HAUTEUR_MURS := 400.0
const HAUT_DU_PASSAGE := 12.0

var nom := ""
var relief: Monde.Relief
var morceaux: Array[MeshInstance3D] = []
var matiere: ShaderMaterial
var duree_ms := 0
## Le côté sud s'ouvre ici : [x du milieu, largeur] ; vide, il est fermé.
var passage_sud := []
var _carres := MORCEAU
var _maillages: Array = []
var _images := {}            # nom de fichier -> Image, prête pour la carte graphique
var _tableaux_eau: Array = []
var _sol: StaticBody3D


static func construire(parent: Node, nom_du_monde: String) -> Node3D:
	var terrain := neuf(nom_du_monde)
	terrain._construire()
	parent.add_child(terrain)
	return terrain


## Un terrain vide, à préparer puis à poser étape par étape.
static func neuf(nom_du_monde: String) -> Node3D:
	var terrain := (load("res://scripts/monde/terrain_monde.gd") as GDScript).new() as Node3D
	terrain.name = "Terrain"
	terrain.nom = nom_du_monde
	return terrain


## La hauteur du sol en ce point du monde (m).
func hauteur(x: float, z: float) -> float:
	return relief.hauteur(x, z)


## Donne une autre matière à tout le sol.
func habiller(nouvelle: Material) -> void:
	for morceau in morceaux:
		morceau.material_override = nouvelle


func _construire() -> void:
	var debut := Time.get_ticks_msec()
	preparer(Monde.relief(nom))
	for etape: Callable in etapes():
		etape.call()
	duree_ms = Time.get_ticks_msec() - debut


## Tout ce qui se calcule sans toucher à la carte graphique ni aux nœuds. Peut tourner dans un
## autre fil, avec [param seul] : un fil du pool n'attend pas les autres.
func preparer(relief_lu: Monde.Relief, seul := false) -> void:
	relief = relief_lu
	_carres = maxi(MORCEAU, ceili((relief.cote - 1) / float(PAR_COTE)))
	var par_cote := ceili((relief.cote - 1) / float(_carres))
	_maillages.resize(par_cote * par_cote)
	@warning_ignore("integer_division")
	var un := func(i: int) -> void: _maillages[i] = _maillage(i % par_cote, i / par_cote)
	if seul:
		for i in _maillages.size():
			un.call(i)
	else:
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(un, _maillages.size()))
	for fichier: String in ["matieres.png", "teintes.png", "chemins.png"]:
		var image := Monde.image(nom, fichier)
		if image != null:
			if fichier != "teintes.png":
				image.generate_mipmaps()
			_images[fichier] = image
	_tableaux_eau = _calculer_l_eau(Monde.reglages(nom).get("terrain", {}).get("niveau_eau"))


## Ce qui reste à faire dans le fil du jeu, en petits morceaux et dans l'ordre.
func etapes() -> Array[Callable]:
	var terrain: Dictionary = Monde.reglages(nom).get("terrain", {})
	var liste: Array[Callable] = [_commencer_le_sol]
	for i in _maillages.size():
		liste.append(_poser_un_morceau.bind(i))
	liste.append(_poser_ce_qui_bloque)
	liste.append(_poser_l_eau.bind(Monde.reglages(nom).get("eau", {})))
	if terrain.get("murs", true):
		liste.append(_poser_les_bords.bind(terrain.get("marge_m", 4.0)))
	return liste


func _commencer_le_sol() -> void:
	_sol = StaticBody3D.new()
	_sol.name = "Sol"
	add_child(_sol)
	matiere = _matiere_du_sol()


func _poser_un_morceau(i: int) -> void:
	var par_cote := roundi(sqrt(_maillages.size()))
	var morceau := MeshInstance3D.new()
	@warning_ignore("integer_division")
	morceau.name = "Morceau_%d_%d" % [i % par_cote, i / par_cote]
	morceau.mesh = _maillages[i].get_mesh()
	morceau.material_override = matiere
	morceau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sol.add_child(morceau)
	morceaux.append(morceau)
	_maillages[i] = null


# Une case de HeightMapShape3D mesure 1 m : on agrandit le nœud, du même nombre dans
# les trois sens (Godot l'exige), donc les hauteurs sont divisées d'avance.
func _poser_ce_qui_bloque() -> void:
	var forme := HeightMapShape3D.new()
	forme.map_width = relief.cote
	forme.map_depth = relief.cote
	forme.map_data = relief.reduites()
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = forme
	collision.scale = Vector3.ONE * relief.pas
	var milieu := relief.coin + Vector2.ONE * relief.largeur() / 2.0
	collision.position = Vector3(milieu.x, 0.0, milieu.y)
	_sol.add_child(collision)


# Un morceau du sol, avec ses niveaux de détail. Appelé hors du fil principal.
func _maillage(mx: int, mz: int) -> ImporterMesh:
	var cote := relief.cote
	var h := relief.hauteurs
	var x0 := mx * _carres
	var z0 := mz * _carres
	var nx := mini(_carres, cote - 1 - x0) + 1
	var nz := mini(_carres, cote - 1 - z0) + 1
	var points := PackedVector3Array()
	var normales := PackedVector3Array()
	points.resize(nx * nz)
	normales.resize(nx * nz)
	var i := 0
	for z in range(z0, z0 + nz):
		var haut := maxi(z - 1, 0) * cote
		var bas := mini(z + 1, cote - 1) * cote
		var ligne := z * cote
		for x in range(x0, x0 + nx):
			points[i] = Vector3(relief.coin.x + x * relief.pas, h[ligne + x], relief.coin.y + z * relief.pas)
			normales[i] = Vector3(h[ligne + maxi(x - 1, 0)] - h[ligne + mini(x + 1, cote - 1)],
				2.0 * relief.pas, h[haut + x] - h[bas + x]).normalized()
			i += 1
	var triangles := PackedInt32Array()
	triangles.resize((nx - 1) * (nz - 1) * 6)
	i = 0
	for z in nz - 1:
		for x in nx - 1:
			var a := z * nx + x
			for sommet: int in [a, a + 1, a + nx, a + 1, a + nx + 1, a + nx]:
				triangles[i] = sommet
				i += 1
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = points
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_INDEX] = triangles
	var maillage := ImporterMesh.new()
	maillage.add_surface(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	maillage.generate_lods(60.0, 25.0, [])
	return maillage


# Les images d'une matière se citent par leur chemin ; une teinte est rouge, vert, bleu,
# puis la part de couleur gardée (0 : gris, 1 : celle de l'image).
func _matiere_du_sol() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SOL
	var r: Dictionary = Monde.reglages(nom).get("matieres", {})
	for cle: String in MATIERES:
		var une: Dictionary = r.get(cle, r.get("base", {}))
		if une.has("image"):
			m.set_shader_parameter(cle, load(une["image"]))
		if une.has("relief"):
			m.set_shader_parameter(cle + "_relief", load(une["relief"]))
		m.set_shader_parameter(cle + "_taille", une.get("taille_m", 4.0))
		var t: Array = une.get("teinte", [1.0, 1.0, 1.0, 1.0])
		m.set_shader_parameter(cle + "_teinte", Vector4(t[0], t[1], t[2], t[3] if t.size() > 3 else 1.0))
	for cle: String in r:
		if not cle in MATIERES and not cle.begins_with("_"):
			m.set_shader_parameter(cle, r[cle])
	m.set_shader_parameter("coin", relief.coin)
	m.set_shader_parameter("largeur", relief.largeur())
	if _images.has("matieres.png"):
		m.set_shader_parameter("masque", ImageTexture.create_from_image(_images["matieres.png"]))
	if _images.has("teintes.png"):
		m.set_shader_parameter("teintes", ImageTexture.create_from_image(_images["teintes.png"]))
		m.set_shader_parameter("force_teintes", 1.0)
	if _images.has("chemins.png"):
		m.set_shader_parameter("chemins", ImageTexture.create_from_image(_images["chemins.png"]))
		m.set_shader_parameter("chemins_zone", Vector4(relief.coin.x, relief.coin.y, relief.largeur(), relief.largeur()))
	_images.clear()
	_poser_la_brume(m)
	return m


# Sa couleur suit celle du ciel : elle se règle avec la lumière, dans l'ambiance.json du monde.
func _poser_la_brume(m: ShaderMaterial) -> void:
	var r: Dictionary = Monde.lire(nom, "ambiance.json", {}).get("lumiere", {}).get("brume_au_pied", {})
	if r.is_empty():
		return
	var c := Color(r["couleur"][0], r["couleur"][1], r["couleur"][2]).srgb_to_linear()
	m.set_shader_parameter("brume", Vector4(c.r, c.g, c.b, r["force"]))
	m.set_shader_parameter("brume_ou", Vector4(r["debut_m"], r["fin_m"], r["pleine_sous_m"], r["nulle_a_m"]))


# L'eau ne se dessine que là où le sol passe dessous. La couleur de ses sommets sert à son
# shader : rouge et vert, la direction du courant (courant.png ; 0,5 : immobile) ; bleu, la
# profondeur, de 0 à PROFONDEUR_MAX.
func _calculer_l_eau(niveau: Variant) -> Array:
	if niveau == null:
		return []
	var carreau := maxf(CARREAU_EAU, relief.pas)
	var n := ceili(relief.largeur() / carreau)
	var mouilles := PackedByteArray()
	mouilles.resize(n * n)
	for i in relief.hauteurs.size():
		if relief.hauteurs[i] < float(niveau) + 0.1:
			var x := (i % relief.cote) * relief.pas / carreau
			@warning_ignore("integer_division")
			var z := (i / relief.cote) * relief.pas / carreau
			# Un point sur un bord de carreau mouille ses deux voisins.
			for cx: int in [ceili(x) - 1, floori(x)]:
				for cz: int in [ceili(z) - 1, floori(z)]:
					if cx >= 0 and cz >= 0 and cx < n and cz < n:
						mouilles[cz * n + cx] = 1
	var points := PackedVector3Array()
	var teintes := PackedColorArray()
	var triangles := PackedInt32Array()
	var courant := Monde.image(nom, "courant.png")
	var rangs := {}  # coin de carreau -> sommet
	for c in mouilles.size():
		if mouilles[c] == 0:
			continue
		var coins: Array[int] = []
		for d: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			@warning_ignore("integer_division")
			var coin := Vector2i(c % n, c / n) + d
			if not rangs.has(coin):
				rangs[coin] = points.size()
				var x := relief.coin.x + minf(coin.x * carreau, relief.largeur())
				var z := relief.coin.y + minf(coin.y * carreau, relief.largeur())
				points.append(Vector3(x, niveau, z))
				var teinte := Color(0.5, 0.5, 0.0)
				if courant != null:
					teinte = courant.get_pixelv(((Vector2(x, z) - relief.coin) / relief.largeur()
						* Vector2(courant.get_size() - Vector2i.ONE)).round())
				teinte.b = clampf((float(niveau) - relief.hauteur(x, z)) / PROFONDEUR_MAX, 0.0, 1.0)
				teintes.append(teinte)
			coins.append(rangs[coin])
		triangles.append_array(PackedInt32Array([coins[0], coins[1], coins[2], coins[1], coins[3], coins[2]]))
	if points.is_empty():
		return []
	var normales := PackedVector3Array()
	normales.resize(points.size())
	normales.fill(Vector3.UP)
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = points
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_COLOR] = teintes
	tableaux[Mesh.ARRAY_INDEX] = triangles
	return tableaux


func _poser_l_eau(couleurs: Dictionary) -> void:
	if _tableaux_eau.is_empty():
		return
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _tableaux_eau)
	_tableaux_eau = []
	var eau := MeshInstance3D.new()
	eau.name = "Eau"
	eau.mesh = maillage
	eau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var surface := ShaderMaterial.new()
	surface.shader = EAU
	for cle: String in couleurs:
		var v: Variant = couleurs[cle]
		if not cle.begins_with("_"):
			surface.set_shader_parameter(cle, Color(v[0], v[1], v[2], v[3] if v.size() > 3 else 1.0) if v is Array else v)
	eau.material_override = surface
	add_child(eau)


func _poser_les_bords(marge: float) -> void:
	var murs := StaticBody3D.new()
	murs.name = "MursInvisibles"
	add_child(murs)
	var demi := relief.largeur() / 2.0
	var milieu := relief.coin + Vector2.ONE * demi
	for cote: Array in [["Nord", 0, -1], ["Sud", 0, 1], ["Ouest", -1, 0], ["Est", 1, 0]]:
		if cote[0] == "Sud" and not passage_sud.is_empty():
			_poser_le_bord_ouvert(murs, milieu, demi, marge)
			continue
		var forme := BoxShape3D.new()
		forme.size = Vector3(2.0 if cote[1] != 0 else 2.0 * demi, HAUTEUR_MURS, 2.0 if cote[2] != 0 else 2.0 * demi)
		var mur := CollisionShape3D.new()
		mur.name = "Mur_" + cote[0]
		mur.shape = forme
		mur.position = Vector3(milieu.x + cote[1] * (demi - marge), HAUTEUR_MURS / 2.0 - 50.0,
			milieu.y + cote[2] * (demi - marge))
		murs.add_child(mur)


# Deux murs, de part et d'autre du passage, et un troisième au-dessus : on n'y passe qu'à
# hauteur d'homme, jamais en planant par-dessus.
func _poser_le_bord_ouvert(murs: StaticBody3D, milieu: Vector2, demi: float, marge: float) -> void:
	var x: float = passage_sud[0]
	var trou: float = passage_sud[1] / 2.0
	var z := milieu.y + demi - marge
	var sol := relief.hauteur(x, z)
	for bord: Array in [["Ouest", milieu.x - demi, x - trou, -50.0, 350.0], ["Est", x + trou, milieu.x + demi, -50.0, 350.0],
			["Dessus", x - trou, x + trou, sol + HAUT_DU_PASSAGE, 350.0]]:
		var forme := BoxShape3D.new()
		forme.size = Vector3(bord[2] - bord[1], bord[4] - bord[3], 2.0)
		var mur := CollisionShape3D.new()
		mur.name = "Mur_Sud_" + bord[0]
		mur.shape = forme
		mur.position = Vector3((bord[1] + bord[2]) / 2.0, (bord[3] + bord[4]) / 2.0, z)
		murs.add_child(mur)
