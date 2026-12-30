extends RefCounted
## =============================================================================
## tunnel.gd — Un bout de galerie de pierre, pour la gare et pour le voyage
## =============================================================================
## Le même des deux côtés du changement de carte (gare.gd, voyage.gd) : c'est ce qui
## cache le passage. Le long de Z, centré, le dessus du sol à y = 0.

const LARGEUR := 7.0
const HAUTEUR := 7.6
const EPAISSEUR := 0.8
const PAS_LAMPES := 12.0
const PIERRE := "res://assets/matieres/mur"
const ROCHE := "res://assets/matieres/roche"
const TERRE := "res://assets/matieres/terre"
const BOIS := Color(0.24, 0.16, 0.1)
const ACIER := Color(0.13, 0.12, 0.115)
const FLAMME := Color(1.0, 0.62, 0.28)

static var _matieres := {}


## Une matière de assets/matieres, posée sans déplier les volumes (« triplanar »).
static func matiere(chemin: String, metres := 3.0) -> StandardMaterial3D:
	var cle := "%s %s" % [chemin, metres]
	if not _matieres.has(cle):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(chemin + ".webp")
		m.normal_enabled = true
		m.normal_texture = load(chemin + "_relief.webp")
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE / metres
		m.roughness = 1.0
		_matieres[cle] = m
	return _matieres[cle]


static func bois() -> StandardMaterial3D:
	if not _matieres.has("bois"):
		var m := StandardMaterial3D.new()
		m.albedo_color = BOIS
		m.roughness = 0.9
		_matieres["bois"] = m
	return _matieres["bois"]


static func acier() -> StandardMaterial3D:
	if not _matieres.has("acier"):
		var m := StandardMaterial3D.new()
		m.albedo_color = ACIER
		m.metallic = 0.4
		m.roughness = 0.5
		_matieres["acier"] = m
	return _matieres["acier"]


static func boite(parent: Node3D, taille: Vector3, ou: Vector3, m: Material) -> MeshInstance3D:
	var forme := BoxMesh.new()
	forme.size = taille
	var piece := MeshInstance3D.new()
	piece.mesh = forme
	piece.material_override = m
	piece.position = ou
	parent.add_child(piece)
	return piece


## [param longueur] m de murs, de toit et de sol, avec un cadre de bois et deux
## lanternes tous les PAS_LAMPES mètres. [param toit_en_plus] : ce que les murs et le
## toit font de plus vers +Z (dehors, jusque dans la montagne).
static func troncon(longueur: float, toit_en_plus := 0.0) -> Node3D:
	var bout := Node3D.new()
	var pierre := matiere(PIERRE)
	var long := longueur + toit_en_plus
	var milieu := toit_en_plus / 2.0
	for cote: float in [-1.0, 1.0]:
		boite(bout, Vector3(EPAISSEUR, HAUTEUR + 3.0, long),
			Vector3(cote * (LARGEUR + EPAISSEUR) / 2.0, HAUTEUR / 2.0 - 1.5, milieu), pierre)
	boite(bout, Vector3(LARGEUR + EPAISSEUR * 2.0, EPAISSEUR, long),
		Vector3(0.0, HAUTEUR + EPAISSEUR / 2.0, milieu), pierre)
	boite(bout, Vector3(LARGEUR, 1.0, longueur), Vector3(0.0, -0.5, 0.0), matiere(TERRE))
	var cadres := Node3D.new()  # à part : la gare les cache quand sa galerie est fermée
	cadres.name = "Cadres"
	bout.add_child(cadres)
	for i in floori(longueur / PAS_LAMPES):
		_cadre(cadres, -longueur / 2.0 + PAS_LAMPES * (i + 0.5))
	return bout


static func _cadre(bout: Node3D, z: float) -> void:
	for cote: float in [-1.0, 1.0]:
		boite(bout, Vector3(0.35, HAUTEUR, 0.45), Vector3(cote * (LARGEUR / 2.0 - 0.18), HAUTEUR / 2.0, z), bois())
		lanterne(bout, Vector3(cote * (LARGEUR / 2.0 - 0.5), 3.6, z))
	boite(bout, Vector3(LARGEUR, 0.4, 0.45), Vector3(0.0, HAUTEUR - 0.2, z), bois())


static func lanterne(parent: Node3D, ou: Vector3) -> void:
	if not _matieres.has("flamme"):
		var m := StandardMaterial3D.new()
		m.albedo_color = FLAMME
		m.emission_enabled = true
		m.emission = FLAMME
		m.emission_energy_multiplier = 2.5
		_matieres["flamme"] = m
	boite(parent, Vector3(0.22, 0.32, 0.22), ou, _matieres["flamme"])
	boite(parent, Vector3(0.32, 0.08, 0.32), ou + Vector3.UP * 0.2, bois())
	lueur(parent, ou)


static func lueur(parent: Node3D, ou: Vector3) -> OmniLight3D:
	var feu := OmniLight3D.new()
	feu.light_color = FLAMME
	feu.light_energy = 1.6
	feu.omni_range = 9.0
	feu.position = ou
	parent.add_child(feu)
	return feu
