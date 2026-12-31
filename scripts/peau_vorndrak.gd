extends RefCounted
## =============================================================================
## peau_vorndrak.gd — Quelle peau porte Vorndrak : l'actuelle, ou un peu de rouge sombre
## =============================================================================
## Réglages : data/peau_vorndrak.json (« choisie » : celle du jeu). dragon.gd l'habille quand il
## le construit, montrer.gd aussi (chez Aldric, une ligne par peau : « Peaux de Vorndrak »).
## Seule la peau du corps change : ses yeux gardent leur matière, son corps sa forme.
## Journal : [vorndrak] peau …, à chaque fois qu'il est habillé.

const CHEMIN := "res://scripts/bdd/data/peau_vorndrak.json"
const NUANCIER := "res://scripts/peau_vorndrak.gdshader"
const ORIGINE := "res://assets/dragons/vorndrak/peau.tres"
const ACTUELLE := "charbon"
const OS_MAX := 64  # la taille des tableaux du nuancier
## Les réglages de la fiche qui vont tels quels au nuancier.
const VALEURS := ["clarte", "entre_plaques", "ventre", "flancs", "ailes", "bord_des_ailes", "transparence",
	"tranche", "contour", "lueur_contour", "rugosite", "reflet"]
## Ceux qu'une peau peut taire : le nuancier garde alors les siens.
const FACULTATIVES := ["teinte_contour", "braises"]

static var _fiche := {}
static var _matieres := {}  # peau -> ShaderMaterial, la même pour tous ceux qui la portent


static func fiche() -> Dictionary:
	if _fiche.is_empty():
		_fiche = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _fiche


## Celle que le jeu lui met.
static func choisie() -> String:
	return fiche().get("choisie", ACTUELLE)


static func existe(peau: String) -> bool:
	return fiche()["peaux"].has(peau)


## Habille ce corps de Vorndrak (vorndrak.tscn) de [param peau] ; vide : celle du jeu. Rend la peau
## mise. [param ou] : ce qu'il faut en dire au journal.
static func habiller(corps: Node3D, peau := "", ou := "") -> String:
	var voulue := peau if peau != "" else choisie()
	if not existe(voulue):
		_noter("peau « %s » inconnue, il garde « %s »%s" % [voulue, ACTUELLE, _ou(ou)])
		voulue = ACTUELLE
	var habilles := 0
	for maille: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		for surface in (maille.mesh.get_surface_count() if maille.mesh != null else 0):
			if not _est_sa_peau(maille.mesh.surface_get_material(surface)):
				continue
			maille.set_surface_override_material(surface, null if voulue == ACTUELLE else _matiere(voulue, maille))
			habilles += 1
	var sienne: Dictionary = fiche()["peaux"][voulue]
	_noter("peau : %s (%s)%s%s" % [sienne["nom"], voulue, _ou(ou),
		"" if habilles > 0 else ", mais aucune peau d'origine trouvée sur ce corps"])
	return voulue


static func _est_sa_peau(matiere: Material) -> bool:
	return matiere != null and (matiere.resource_path == ORIGINE or matiere.resource_name == "peau")


static func _matiere(peau: String, maille: MeshInstance3D) -> ShaderMaterial:
	if _matieres.has(peau):
		return _matieres[peau]
	var reglage: Dictionary = fiche()["peaux"][peau]
	var origine: StandardMaterial3D = load(ORIGINE)
	var matiere := ShaderMaterial.new()
	matiere.resource_name = "peau_" + peau
	matiere.shader = load(NUANCIER)
	matiere.set_shader_parameter("couleur", origine.albedo_texture)
	matiere.set_shader_parameter("relief", origine.normal_texture)
	matiere.set_shader_parameter("rouge", Color(reglage["rouge"]))
	for cle: String in VALEURS:
		matiere.set_shader_parameter(cle, float(reglage[cle]))
	for cle: String in FACULTATIVES:
		if reglage.has(cle):
			matiere.set_shader_parameter(cle, float(reglage[cle]))
	var noms := noms_des_os(maille)
	matiere.set_shader_parameter("os_aile", poids_des_os(noms, fiche()["os"]["aile"]))
	matiere.set_shader_parameter("os_bord", poids_des_os(noms, fiche()["os"]["bord"]))
	_matieres[peau] = matiere
	return matiere


## Le nom de l'os derrière chaque numéro que la maille connaît (celui que le nuancier reçoit).
static func noms_des_os(maille: MeshInstance3D) -> PackedStringArray:
	var noms := PackedStringArray()
	var squelette := maille.get_node_or_null(maille.skeleton) as Skeleton3D
	if maille.skin != null:
		for i in maille.skin.get_bind_count():
			var nom := String(maille.skin.get_bind_name(i))
			if nom == "" and squelette != null and maille.skin.get_bind_bone(i) >= 0:
				nom = squelette.get_bone_name(maille.skin.get_bind_bone(i))
			noms.append(nom)
	elif squelette != null:
		for i in squelette.get_bone_count():
			noms.append(squelette.get_bone_name(i))
	return noms


## Pour chaque numéro d'os, le poids du premier motif qui va à son nom (0 sinon).
static func poids_des_os(noms: PackedStringArray, motifs: Dictionary) -> PackedFloat32Array:
	var poids := PackedFloat32Array()
	poids.resize(OS_MAX)
	for i in mini(noms.size(), OS_MAX):
		for motif: String in motifs:
			if noms[i].match(motif):
				poids[i] = float(motifs[motif])
				break
	return poids


static func _ou(ou: String) -> String:
	return ", " + ou if ou != "" else ""


static func _noter(texte: String) -> void:
	var arbre := Engine.get_main_loop() as SceneTree
	var journal := arbre.root.get_node_or_null("Debug") if arbre != null else null
	if journal != null:
		journal.noter("vorndrak", texte)
	else:
		print("[vorndrak] " + texte)
