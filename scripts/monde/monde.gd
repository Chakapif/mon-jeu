extends RefCounted
## =============================================================================
## monde.gd — Lire un monde décrit par des données : relief, lieux, réglages
## =============================================================================
## Un monde est un dossier de scripts/bdd/data/mondes/ (mode d'emploi : LISEZMOI.md,
## même dossier), et ses images dans assets/mondes/. Ce fichier lit ; terrain_monde.gd
## et poser_lieux.gd construisent. Plusieurs mondes peuvent exister en même temps :
## tout prend donc le nom du monde, et parle en mètres dans son repère à lui.
##
##     const Monde := preload("res://scripts/monde/monde.gd")
##     var y := Monde.hauteur("temoin", 12.0, -8.0)
##     var camp := Monde.lieu("temoin", "camp")

const DONNEES := "res://scripts/bdd/data/mondes/"
const IMAGES := "res://assets/mondes/"
## Le début du nom d'un sous-dossier de réglages, dans cartes.gd : « essai+mondes/temoin ».
const PREFIXE := "mondes/"
## Ce qu'un dossier de monde contient en plus des réglages.
const FICHIERS := ["monde.json", "relief.json", "lieux.json", "decor.json"]
const GENRES := ["depart", "groupe", "lieu", "portail", "camp", "recolte", "repere", "gare", "vide"]


## Les hauteurs d'un monde : une grille, un point tous les [member pas] mètres.
class Relief:
	var hauteurs := PackedFloat32Array()  # ligne par ligne, du nord au sud
	var cote := 0          # points par côté
	var pas := 1.0         # m
	var coin := Vector2()  # x, z du premier point (nord-ouest)

	func largeur() -> float:
		return (cote - 1) * pas

	## La hauteur du sol, en mètres. Hors du monde : celle du bord.
	func hauteur(x: float, z: float) -> float:
		var u := clampf((x - coin.x) / pas, 0.0, cote - 1.001)
		var v := clampf((z - coin.y) / pas, 0.0, cote - 1.001)
		var i := int(v) * cote + int(u)
		var du := u - int(u)
		return lerpf(lerpf(hauteurs[i], hauteurs[i + 1], du),
			lerpf(hauteurs[i + cote], hauteurs[i + cote + 1], du), v - int(v))

	## Les hauteurs pour HeightMapShape3D, dont une case mesure 1 m.
	func reduites() -> PackedFloat32Array:
		var h := hauteurs.duplicate()
		for i in h.size():
			h[i] /= pas
		return h

	## La pente en ce point, en degrés.
	func pente(x: float, z: float) -> float:
		var de := (hauteur(x + pas, z) - hauteur(x - pas, z)) / (2.0 * pas)
		var ds := (hauteur(x, z + pas) - hauteur(x, z - pas)) / (2.0 * pas)
		return rad_to_deg(atan(Vector2(de, ds).length()))


## Le monde de la carte ouverte ; "" sur les anciennes cartes. Posé par carte_monde.gd.
static var ouvert := ""

static var _reglages := {}
static var _lieux := {}
static var _reliefs := {}


## Les mondes qui ont un monde.json.
static func liste() -> PackedStringArray:
	var noms := PackedStringArray()
	for nom in DirAccess.get_directories_at(DONNEES):
		if FileAccess.file_exists(DONNEES + nom + "/monde.json"):
			noms.append(nom)
	return noms


static func reglages(nom: String) -> Dictionary:
	if not _reglages.has(nom):
		_reglages[nom] = lire(nom, "monde.json", {})
	return _reglages[nom]


## Tous les lieux du monde, dans l'ordre du fichier.
static func lieux(nom: String) -> Array:
	if not _lieux.has(nom):
		_lieux[nom] = lire(nom, "lieux.json", [])
	return _lieux[nom]


## Le lieu [param id], ou {} s'il n'existe pas.
static func lieu(nom: String, id: String) -> Dictionary:
	for l: Dictionary in lieux(nom):
		if l["id"] == id:
			return l
	return {}


## Traduit un point écrit pour la carte d'essai (données, scènes) vers sa place sur la
## carte ouverte : il suit le lieu de genre « groupe » dont l'ancienne emprise le contient,
## le premier du fichier. Ailleurs, et sur les anciennes cartes, le point ne change pas.
static func ici(point: Vector3) -> Vector3:
	return point if ouvert == "" else point + ecart(ouvert, Vector2(point.x, point.z))


## De combien se déplace ce qui était en [param ancien] (x, z) sur la carte d'essai.
static func ecart(nom: String, ancien: Vector2) -> Vector3:
	for l: Dictionary in lieux(nom):
		if l["genre"] == "groupe" and _dans_l_emprise(l, ancien):
			return ecart_du_groupe(nom, l)
	return Vector3.ZERO


## Le déplacement d'un groupe. En hauteur : « y », sinon celle de son nouveau sol (l'ancien
## est à zéro à peu près partout) ; rien s'il reste où il était, ou s'il est sur l'eau.
static func ecart_du_groupe(nom: String, l: Dictionary) -> Vector3:
	var d := Vector3(l["x"] - l["ancre"][0], 0.0, l["z"] - l["ancre"][1])
	if l.has("y"):
		d.y = l["y"]
	elif d != Vector3.ZERO and l.get("sol", "suivre") != "eau":
		d.y = hauteur(nom, l["x"], l["z"])
	return d


static func _dans_l_emprise(l: Dictionary, ancien: Vector2) -> bool:
	if l.has("emprise"):  # x et z du coin nord-ouest, puis du coin sud-est
		var e: Array = l["emprise"]
		return ancien.x >= e[0] and ancien.y >= e[1] and ancien.x <= e[2] and ancien.y <= e[3]
	return ancien.distance_to(Vector2(l["ancre"][0], l["ancre"][1])) <= float(l["rayon_m"])


## Les fautes d'un monde, en français ; vide si tout va bien.
static func controler(nom: String) -> PackedStringArray:
	var fautes := PackedStringArray()
	var r := relief(nom)
	var bords := Rect2(r.coin, Vector2.ONE * r.largeur())
	var vus := {}
	for l: Dictionary in lieux(nom):
		var id: String = l.get("id", "?")
		for champ: String in ["id", "genre", "x", "z"]:
			if not l.has(champ):
				fautes.append("%s : il manque « %s »" % [id, champ])
		if fautes.size() > 0 and not (l.has("x") and l.has("z") and l.has("genre")):
			continue
		if vus.has(id):
			fautes.append("%s : deux lieux portent ce nom" % id)
		vus[id] = l
		if not l["genre"] in GENRES:
			fautes.append("%s : genre inconnu « %s »" % [id, l["genre"]])
		if l["genre"] == "groupe" and not l.has("ancre"):
			fautes.append("%s : un groupe a besoin de son ancre" % id)
		# Une montagne ou un volcan au loin ferme l'horizon : dans l'air, il peut être dehors.
		if l.get("sol", "") != "air" and not bords.has_point(Vector2(l["x"], l["z"])):
			fautes.append("%s : hors du monde" % id)
		for champ: String in ["scene", "modele", "loin", "corps", "decor"]:
			if l.has(champ) and not l.has("systeme") and not ResourceLoader.exists(l[champ]):
				fautes.append("%s : fichier absent %s" % [id, l[champ]])
		if l.has("loin") and l.has("cercle"):
			fautes.append("%s : « loin » ne sait pas remplacer un cercle" % id)
	var places := lieux(nom).filter(func(l: Dictionary) -> bool:
		return l.has("rayon_m") and l.has("x") and l.has("z") and not l.get("genre") in ["portail", "vide"] and l.get("sol", "") != "air")
	for i in places.size():
		for j in i:
			var a: Dictionary = places[i]
			var b: Dictionary = places[j]
			if a.get("dans", "") == b["id"] or b.get("dans", "") == a["id"]:
				continue  # posé exprès dans l'autre
			var loin := Vector2(a["x"], a["z"]).distance_to(Vector2(b["x"], b["z"]))
			if loin < float(a["rayon_m"]) + float(b["rayon_m"]):
				fautes.append("%s et %s se chevauchent de %.0f m" % [b["id"], a["id"], float(a["rayon_m"]) + float(b["rayon_m"]) - loin])
	return fautes


static func hauteur(nom: String, x: float, z: float) -> float:
	return relief(nom).hauteur(x, z)


static func relief(nom: String) -> Relief:
	if not _reliefs.has(nom):
		_reliefs[nom] = _lire_le_relief(nom)
	return _reliefs[nom]


## Le relief lu à part, dans un autre fil : à donner ensuite à garder_le_relief(). Demander
## d'abord reglages(nom) dans le fil du jeu.
static func lire_le_relief(nom: String) -> Relief:
	return _lire_le_relief(nom)


static func garder_le_relief(nom: String, lu: Relief) -> void:
	_reliefs[nom] = lu


## La carte dont ce monde reçoit aussi les systèmes réservés (systemes_reserves.json).
static func comme(nom: String) -> String:
	return reglages(nom).get("carte", {}).get("comme", "")


## Une image du monde (matieres.png, carte.webp), lue sans import. null : absente.
static func image(nom: String, fichier: String) -> Image:
	var chemin := IMAGES + nom + "/" + fichier
	if not FileAccess.file_exists(chemin):
		return null
	var octets := FileAccess.get_file_as_bytes(chemin)
	var lue := Image.new()
	var erreur := ERR_FILE_UNRECOGNIZED
	match fichier.get_extension():
		"exr": erreur = lue.load_exr_from_buffer(octets)
		"png": erreur = lue.load_png_from_buffer(octets)
		"webp": erreur = lue.load_webp_from_buffer(octets)
	if erreur != OK:
		push_error("monde.gd : %s ne se lit pas (erreur %d)" % [chemin, erreur])
		return null
	return lue


## Pour un système qui lit ses données sans passer par le Catalogue : celles de
## [param chemin], plus les différences du monde ouvert (même nom de fichier, dans son dossier).
static func donnees(chemin: String) -> Dictionary:
	var communes = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	if not communes is Dictionary:
		return {}
	var ici := DONNEES + ouvert + "/" + chemin.get_file()
	if ouvert != "" and FileAccess.file_exists(ici):
		superposer(communes, lire(ouvert, chemin.get_file(), {}))
	return communes


## Le fichier du monde ouvert qui remplace [param chemin] en entier (une liste de places),
## ou [param chemin] s'il n'en a pas.
static func fichier(chemin: String) -> String:
	var ici := DONNEES + ouvert + "/" + chemin.get_file()
	return ici if ouvert != "" and FileAccess.file_exists(ici) else chemin


## Le carré que couvre la carte ouverte (x, z) ; [param sinon] sur les anciennes cartes.
static func etendue(sinon: Rect2) -> Rect2:
	if ouvert == "":
		return sinon
	var r := relief(ouvert)
	return Rect2(r.coin, Vector2.ONE * r.largeur())


## Ajoute [param dessus] à [param sous], champ par champ, aussi loin que vont les fiches.
static func superposer(sous: Dictionary, dessus: Dictionary) -> void:
	for cle in dessus:
		if sous.get(cle) is Dictionary and dessus[cle] is Dictionary:
			superposer(sous[cle], dessus[cle])
		else:
			sous[cle] = dessus[cle]


## Pour les tests, et après un changement de fichier.
static func oublier() -> void:
	_reglages.clear()
	_lieux.clear()
	_reliefs.clear()


## Un fichier de données de ce monde ; [param vide] s'il n'existe pas.
static func lire(nom: String, fichier: String, vide: Variant) -> Variant:
	var chemin := DONNEES + nom + "/" + fichier
	if not FileAccess.file_exists(chemin):
		return vide
	var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	if typeof(lu) != typeof(vide):
		push_error("monde.gd : %s ne se lit pas" % chemin)
		return vide
	return lu


static func _lire_le_relief(nom: String) -> Relief:
	var r := Relief.new()
	var terrain: Dictionary = reglages(nom).get("terrain", {})
	r.pas = terrain.get("pas_m", 2.0)
	r.cote = roundi(float(terrain.get("cote_m", 64.0)) / r.pas) + 1
	var centre: Array = terrain.get("centre", [0.0, 0.0])
	r.coin = Vector2(centre[0], centre[1]) - Vector2.ONE * r.largeur() / 2.0
	var lue := image(nom, "relief.exr")
	if lue != null and lue.get_size() != Vector2i(r.cote, r.cote):
		push_error("monde.gd : relief.exr de « %s » fait %s, monde.json demande %d x %d (cote_m / pas_m + 1)" % [
			nom, lue.get_size(), r.cote, r.cote])
		lue = null
	if lue == null:
		push_error("monde.gd : « %s » n'a pas de relief, le sol sera plat" % nom)
		r.hauteurs.resize(r.cote * r.cote)
		return r
	lue.convert(Image.FORMAT_RF)
	r.hauteurs = lue.get_data().to_float32_array()
	return r
