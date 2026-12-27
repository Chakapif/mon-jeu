extends SceneTree
## Dessine la carte du monde vue de dessus (relief, eau, rochers, forêts,
## château) à partir des données du monde, sans caméra ni rendu : marche
## en --headless. L'image est versionnée.
##
##   Godot --headless --path . --script res://outils/generer_carte.gd
##   ... puis Godot --headless --path . --import   (pour que le jeu la relise)
##
## Vérifier seulement (code de sortie 1 si la carte est périmée) :
##   Godot --headless --path . --script res://outils/generer_carte.gd -- --verifier
##
## Repère de l'image : x vers la droite, z vers le bas (le nord est -z).

const TerrainLib = preload("res://outils/terrain_lib.gd")
const TerrainModifs = preload("res://outils/terrain_modifs.gd")
const CarteLib = preload("res://outils/carte_lib.gd")

const TAILLE := 1500  # pixels de côté, soit 3 pixels par mètre
const PAR_METRE := TAILLE / (2.0 * TerrainLib.HALF)

const COULEUR_EAU_CLAIRE := Color(0.27, 0.62, 0.78)
const COULEUR_EAU_PROFONDE := Color(0.10, 0.36, 0.58)
const COULEUR_ARBRE := Color(0.11, 0.30, 0.13)
const COULEUR_ARBRE_CLAIR := Color(0.17, 0.41, 0.18)
const COULEUR_ROCHER := Color(0.52, 0.52, 0.50)
const COULEUR_PIERRE := Color(0.78, 0.74, 0.68)
const COULEUR_CONTOUR := Color(0.22, 0.20, 0.19)
const LUMIERE := Vector3(-0.55, 0.70, -0.45)  # vient du nord-ouest

var _image: Image


func _init() -> void:
	if "--verifier" in OS.get_cmdline_user_args():
		var liste := CarteLib.perimes()
		if liste.is_empty():
			print("CARTE A JOUR")
			quit(0)
		else:
			printerr("CARTE PERIMEE, fichiers changés : ", ", ".join(liste))
			printerr("Relance : --script res://outils/generer_carte.gd")
			quit(1)
		return

	var debut := Time.get_ticks_msec()
	if not _dessiner_terrain():
		quit(1)
		return
	for chemin in ["res://scenes/decors_collines.tscn", "res://scenes/decors.tscn",
			"res://scenes/decors_forest.tscn", "res://scenes/forest_far.tscn"]:
		_dessiner_decor(chemin)
	_dessiner_chateau("res://scenes/chateau.tscn")

	DirAccess.make_dir_recursive_absolute(CarteLib.IMAGE.get_base_dir())
	var erreur := _image.save_png(CarteLib.IMAGE)
	if erreur != OK:
		printerr("écriture impossible : ", CarteLib.IMAGE, " (", erreur, ")")
		quit(1)
		return
	var fichier := FileAccess.open(CarteLib.CHECKSUM, FileAccess.WRITE)
	fichier.store_string(JSON.stringify(CarteLib.sommes_actuelles(), "  ") + "\n")
	fichier.close()
	print("carte écrite : ", CarteLib.IMAGE, " (", TAILLE, "x", TAILLE, ") en ",
		(Time.get_ticks_msec() - debut) / 1000.0, " s")
	quit(0)


# --- Relief et eau ----------------------------------------------------------

func _dessiner_terrain() -> bool:
	var source := TerrainLib.charger_source("res://outils/terrain_source.csv")
	var donnees = JSON.parse_string(
		FileAccess.get_file_as_string("res://outils/terrain_modifications.json"))
	if not source.ok or not (donnees is Dictionary):
		printerr("données du terrain illisibles")
		return false
	var r := TerrainModifs.appliquer(source.hauteurs, source.couleurs, donnees)
	var h: PackedFloat32Array = r["h"]
	var couleurs: PackedColorArray = r["couleurs"]
	var normales: PackedVector3Array = r["normales"]
	var eau: bool = r["a_de_leau"]
	var niveau: float = r["niveau_eau"]
	var lumiere := LUMIERE.normalized()
	var n := TerrainLib.N
	var octets := PackedByteArray()
	octets.resize(TAILLE * TAILLE * 3)
	var o := 0
	for py in TAILLE:
		var gz := (py + 0.5) / PAR_METRE / TerrainLib.STEP
		var iz := mini(int(gz), TerrainLib.NC - 1)
		var fz := gz - iz
		for px in TAILLE:
			var gx := (px + 0.5) / PAR_METRE / TerrainLib.STEP
			var ix := mini(int(gx), TerrainLib.NC - 1)
			var fx := gx - ix
			var a := iz * n + ix
			var b := a + 1
			var c := a + n
			var d := c + 1
			# Mêmes triangles que le maillage : (a, b, d) et (a, d, c).
			var i1 := b if fx >= fz else d
			var i2 := d if fx >= fz else c
			var p0 := 1.0 - maxf(fx, fz)
			var p1 := absf(fx - fz)
			var p2 := minf(fx, fz)
			var y := h[a] * p0 + h[i1] * p1 + h[i2] * p2
			var couleur: Color
			if eau and y < niveau:
				couleur = COULEUR_EAU_CLAIRE.lerp(COULEUR_EAU_PROFONDE,
					clampf((niveau - y) / 2.0, 0.0, 1.0))
			else:
				couleur = (couleurs[a] * p0 + couleurs[i1] * p1 + couleurs[i2] * p2).linear_to_srgb()
				var normale := (normales[a] * p0 + normales[i1] * p1 + normales[i2] * p2).normalized()
				# Ombrage accentué et sommets éclaircis pour lire le relief.
				var ombre := 1.0 + (normale.dot(lumiere) - lumiere.y) * 0.9
				couleur = Color(couleur.r * ombre, couleur.g * ombre, couleur.b * ombre)
				couleur = couleur.lerp(Color(0.93, 0.91, 0.84), clampf(y / 60.0, 0.0, 0.45))
			octets[o] = clampi(int(couleur.r * 255.0), 0, 255)
			octets[o + 1] = clampi(int(couleur.g * 255.0), 0, 255)
			octets[o + 2] = clampi(int(couleur.b * 255.0), 0, 255)
			o += 3
	_image = Image.create_from_data(TAILLE, TAILLE, false, Image.FORMAT_RGB8, octets)
	return true


# --- Arbres et rochers ------------------------------------------------------

func _dessiner_decor(chemin: String) -> void:
	var racine: Node = (load(chemin) as PackedScene).instantiate()
	var emprises: Array = []  # [genre, centre (x, z), rayon]
	_relever(racine, Transform3D.IDENTITY, "", emprises)
	racine.free()
	for e in emprises:
		var centre: Vector2 = e[1]
		var rayon: float = e[2]
		if e[0] == "arbre":
			_disque(centre, rayon, COULEUR_ARBRE)
			_disque(centre - Vector2(0.25, 0.25) * rayon, rayon * 0.55, COULEUR_ARBRE_CLAIR)
		else:
			_disque(centre, rayon, COULEUR_ROCHER)


## Parcourt une scène et note l'emprise au sol des arbres et des rochers
## (les buissons sont trop petits pour la carte).
func _relever(noeud: Node, parent: Transform3D, genre: String, emprises: Array) -> void:
	var t := parent
	if noeud is Node3D:
		t = parent * (noeud as Node3D).transform
	var nom := String(noeud.name)
	if genre == "":
		if "Tree" in nom or "Arbres" in nom:
			genre = "arbre"
		elif "Rock" in nom:
			genre = "rocher"
	if genre != "" and noeud is MultiMeshInstance3D:
		var mm: MultiMesh = (noeud as MultiMeshInstance3D).multimesh
		var tampon := mm.buffer  # get_instance_transform() est vide en --headless
		var pas := tampon.size() / mm.instance_count
		for i in mm.instance_count:
			var o := i * pas
			var local := Transform3D(
				Basis(Vector3(tampon[o], tampon[o + 4], tampon[o + 8]),
					Vector3(tampon[o + 1], tampon[o + 5], tampon[o + 9]),
					Vector3(tampon[o + 2], tampon[o + 6], tampon[o + 10])),
				Vector3(tampon[o + 3], tampon[o + 7], tampon[o + 11]))
			_noter(t * local, mm.mesh.get_aabb(), genre, emprises)
	elif genre != "" and noeud is MeshInstance3D and (noeud as MeshInstance3D).mesh != null:
		_noter(t, (noeud as MeshInstance3D).mesh.get_aabb(), genre, emprises)
	for enfant in noeud.get_children():
		_relever(enfant, t, genre, emprises)


func _noter(t: Transform3D, boite: AABB, genre: String, emprises: Array) -> void:
	var monde := t * boite
	var centre := monde.get_center()
	var rayon := (monde.size.x + monde.size.z) / 4.0
	emprises.append([genre, Vector2(centre.x, centre.z), clampf(rayon, 0.5, 6.0)])


# --- Château ----------------------------------------------------------------

## Le plan du château est celui de ses collisions (boîtes et cylindres).
func _dessiner_chateau(chemin: String) -> void:
	var racine: Node3D = (load(chemin) as PackedScene).instantiate()
	for corps in racine.get_children():
		for forme in corps.get_children():
			if not forme is CollisionShape3D:
				continue
			var t: Transform3D = racine.transform * (corps as Node3D).transform * forme.transform
			if forme.shape is BoxShape3D:
				_boite(t, (forme.shape as BoxShape3D).size)
			elif forme.shape is CylinderShape3D:
				var centre := Vector2(t.origin.x, t.origin.z)
				var rayon: float = (forme.shape as CylinderShape3D).radius
				_disque(centre, rayon, COULEUR_CONTOUR)
				_disque(centre, rayon - 0.7, COULEUR_PIERRE)
	racine.free()


func _boite(t: Transform3D, taille: Vector3) -> void:
	var inverse := t.affine_inverse()
	var monde := t * AABB(-taille / 2.0, taille)
	var demi := Vector2(taille.x, taille.z) / 2.0
	var bord := 0.7  # épaisseur du contour, en mètres
	for py in range(_pixel(monde.position.z), _pixel(monde.end.z) + 1):
		for px in range(_pixel(monde.position.x), _pixel(monde.end.x) + 1):
			var local := inverse * Vector3(_metre(px), t.origin.y, _metre(py))
			var dx := demi.x - absf(local.x)
			var dz := demi.y - absf(local.z)
			if dx >= 0.0 and dz >= 0.0:
				_image.set_pixel(px, py, COULEUR_CONTOUR if minf(dx, dz) < bord else COULEUR_PIERRE)


# --- Outils -----------------------------------------------------------------

func _pixel(metre: float) -> int:
	return clampi(int((metre + TerrainLib.HALF) * PAR_METRE), 0, TAILLE - 1)


func _metre(pixel: int) -> float:
	return (pixel + 0.5) / PAR_METRE - TerrainLib.HALF


func _disque(centre: Vector2, rayon: float, couleur: Color) -> void:
	for py in range(_pixel(centre.y - rayon), _pixel(centre.y + rayon) + 1):
		for px in range(_pixel(centre.x - rayon), _pixel(centre.x + rayon) + 1):
			if centre.distance_to(Vector2(_metre(px), _metre(py))) <= rayon:
				_image.set_pixel(px, py, couleur)
