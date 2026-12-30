extends Node3D
## =============================================================================
## avion_vue.gd — L'avion qu'on suit de derrière, ce qui en part, ce qui revient
## =============================================================================
## Enfant de la caméra du soldat. L'écran de visée est dans interface_soldat.gd. L'avion est
## provisoire, fait de formes simples, en métal gris usé, en attendant son vrai modèle. Obus,
## bombe et tirs reçus sont des formes faites d'avance : un tir n'en crée aucune.

const OBUS := 14
const TIRS := 6
const TIR_S := 0.4
const ECLAT_S := 0.45
## D'où sortent les obus et la bombe, sur l'avion : sous le nez.
const BOUT_DU_CANON := Vector3(0.0, -0.45, -7.2)
const METAL := Color(0.40, 0.42, 0.41)

var _avion: Node
var _a_bord := false
var _eclat: ColorRect
var _reste_eclat := 0.0
var _obus: Array = []    # {"noeud", "de", "a", "duree", "age", "bombe"}
var _tirs: Array = []
var _bombe: MeshInstance3D
var _appareil: Node3D


func _init(avion: Node) -> void:
	name = "BordDeLAvion"
	_avion = avion


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for i in OBUS:
		_obus.append({"noeud": _libre(_capsule(0.07, 5.0), _lueur(Color(1.0, 0.72, 0.36))), "duree": 0.0, "age": 1.0, "bombe": false})
	for i in TIRS:
		_tirs.append({"noeud": _libre(_capsule(0.09, 1.6), _lueur(Color(1.0, 0.36, 0.2))), "duree": 0.0, "age": 1.0, "bombe": false})
	_bombe = _libre(_capsule(0.34, 2.1), _matiere_du_monde(Color(0.13, 0.14, 0.11)))
	_appareil = _construire_l_appareil()
	var calque := CanvasLayer.new()
	calque.layer = 80
	_eclat = ColorRect.new()
	_eclat.set_anchors_preset(Control.PRESET_FULL_RECT)
	_eclat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_eclat.color = Color(1, 1, 1, 0)
	calque.add_child(_eclat)
	add_child(calque)
	_eclat.visible = false
	set_process(false)
	_avion.embarque.connect(_sur_bord.bind(true))
	_avion.debarque.connect(_sur_bord.bind(false))


# L'éclat dans lequel il disparaît du sol, et revient.
func _sur_bord(oui: bool) -> void:
	_a_bord = oui
	_reste_eclat = ECLAT_S
	_eclat.visible = true
	set_process(true)
	_appareil.visible = oui
	if not oui:
		for vol: Dictionary in _obus + _tirs:
			vol["age"] = vol["duree"] + 1.0
			vol["noeud"].visible = false
		_bombe.visible = false


## Là où il vole, couché comme il l'est : chaque image, par avion.gd.
func placer_l_appareil(ou: Transform3D) -> void:
	_appareil.global_transform = ou


## [param montee] : la vitesse verticale de l'avion, que la bombe garde.
func envoyer(de: Vector3, a: Vector3, duree: float, bombe: bool, montee: float) -> void:
	_lancer(_obus, de, a, duree, bombe, true, montee)


## Un tir ennemi monte vers l'avion.
func riposte(de: Vector3, a: Vector3) -> void:
	_lancer(_tirs, de, a, TIR_S, false, false, 0.0)


func _lancer(paquet: Array, de: Vector3, a: Vector3, duree: float, bombe: bool, du_bord: bool, montee: float) -> void:
	for libre: Dictionary in paquet:
		if libre["age"] >= libre["duree"]:
			libre.merge({"de": de, "a": a, "duree": duree, "age": 0.0, "bombe": bombe, "du_bord": du_bord, "montee": montee}, true)
			return


func _process(delta: float) -> void:
	_reste_eclat = maxf(_reste_eclat - delta, 0.0)
	_eclat.color.a = pow(_reste_eclat / ECLAT_S, 1.5) * 0.9
	_eclat.visible = _reste_eclat > 0.0
	for vol: Dictionary in _obus + _tirs:
		_faire_voler(vol, delta)
	if not _a_bord and _reste_eclat == 0.0:
		set_process(false)


func _faire_voler(vol: Dictionary, delta: float) -> void:
	if vol["age"] >= vol["duree"]:
		return
	vol["age"] += delta
	var noeud: MeshInstance3D = _bombe if vol["bombe"] else vol["noeud"]
	noeud.visible = vol["age"] < vol["duree"]
	var part: float = clampf(vol["age"] / vol["duree"], 0.0, 1.0)
	var de: Vector3 = vol["de"]
	var a: Vector3 = vol["a"]
	var ici := de.lerp(a, part)
	if vol["du_bord"]:  # l'avion avance : l'obus part toujours de sous son nez
		ici += (_appareil.global_transform * BOUT_DU_CANON - de) * (1.0 - part)
	if vol["bombe"]:  # elle garde la vitesse de l'avion, puis tombe de plus en plus vite
		var elan: float = vol["montee"] * vol["duree"]
		ici.y = de.y + elan * part + (a.y - de.y - elan) * part * part
	var vers := (a - ici).normalized()
	var base := Basis()
	if vers.length() > 0.5 and vers.dot(Vector3.UP) > -0.999:
		base = Basis(Quaternion(Vector3.UP, vers))
	noeud.global_transform = Transform3D(base, ici)


# --- Les formes ----------------------------------------------------------------------------

# Un avion d'attaque bimoteur, nez vers -Z, une quinzaine de mètres : fuselage, verrière, ailes,
# deux réacteurs sur le dos, double dérive. Provisoire, sans marque ni insigne.
func _construire_l_appareil() -> Node3D:
	var appareil := Node3D.new()
	appareil.name = "Appareil"
	appareil.top_level = true
	appareil.visible = false
	add_child(appareil)
	var metal := _matiere_du_monde(METAL)
	metal.metallic = 0.55
	metal.roughness = 0.62
	var sombre := _matiere_du_monde(METAL * 0.55)
	sombre.metallic = 0.4
	var verre := _matiere_du_monde(Color(0.08, 0.1, 0.12))
	verre.metallic = 0.8
	verre.roughness = 0.12
	var a_plat := Vector3(90, 0, 0)
	for piece: Array in [
			[_capsule(0.8, 14.0), metal, Vector3.ZERO, a_plat, Vector3.ONE],
			[_cone(0.05, 0.8, 2.6), sombre, Vector3(0, 0, -8.0), Vector3(-90, 0, 0), Vector3.ONE],
			[_sphere(), verre, Vector3(0, 0.62, -3.6), Vector3.ZERO, Vector3(0.62, 0.55, 1.7)],
			[_boite(Vector3(6.2, 0.2, 2.6)), metal, Vector3(-3.4, -0.15, 0.6), Vector3(0, -12, 2), Vector3.ONE],
			[_boite(Vector3(6.2, 0.2, 2.6)), metal, Vector3(3.4, -0.15, 0.6), Vector3(0, 12, -2), Vector3.ONE],
			[_boite(Vector3(5.2, 0.14, 1.5)), metal, Vector3(0, 0.25, 6.0), Vector3.ZERO, Vector3.ONE],
			[_boite(Vector3(0.14, 2.1, 1.7)), metal, Vector3(-1.4, 1.2, 6.1), Vector3(0, 0, 8), Vector3.ONE],
			[_boite(Vector3(0.14, 2.1, 1.7)), metal, Vector3(1.4, 1.2, 6.1), Vector3(0, 0, -8), Vector3.ONE],
			[_cone(0.5, 0.6, 3.4), sombre, Vector3(-1.05, 0.95, 3.0), a_plat, Vector3.ONE],
			[_cone(0.5, 0.6, 3.4), sombre, Vector3(1.05, 0.95, 3.0), a_plat, Vector3.ONE],
			[_cone(0.42, 0.42, 0.1), _lueur(Color(1.0, 0.55, 0.22)), Vector3(-1.05, 0.95, 4.72), a_plat, Vector3.ONE],
			[_cone(0.42, 0.42, 0.1), _lueur(Color(1.0, 0.55, 0.22)), Vector3(1.05, 0.95, 4.72), a_plat, Vector3.ONE]]:
		var forme := MeshInstance3D.new()
		forme.mesh = piece[0]
		forme.material_override = piece[1]
		forme.position = piece[2]
		forme.rotation_degrees = piece[3]
		forme.scale = piece[4]
		appareil.add_child(forme)
	return appareil


static func _boite(taille: Vector3) -> Mesh:
	var maille := BoxMesh.new()
	maille.size = taille
	return maille


static func _cone(haut: float, bas: float, longueur: float) -> Mesh:
	var maille := CylinderMesh.new()
	maille.top_radius = haut
	maille.bottom_radius = bas
	maille.height = longueur
	maille.radial_segments = 16
	maille.rings = 1
	return maille


static func _sphere() -> Mesh:
	var maille := SphereMesh.new()
	maille.radius = 1.0
	maille.height = 2.0
	maille.radial_segments = 16
	maille.rings = 8
	return maille


func _matiere_du_monde(couleur: Color) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = couleur
	matiere.roughness = 0.7
	return matiere


func _lueur(couleur: Color) -> StandardMaterial3D:
	var matiere := _matiere_du_monde(couleur)
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return matiere


# Dans le monde, pas à bord.
func _libre(maille: Mesh, matiere: Material) -> MeshInstance3D:
	var noeud := MeshInstance3D.new()
	noeud.mesh = maille
	noeud.material_override = matiere
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.top_level = true
	noeud.visible = false
	add_child(noeud)
	return noeud


static func _capsule(rayon: float, longueur: float) -> Mesh:
	var maille := CapsuleMesh.new()
	maille.radius = rayon
	maille.height = longueur
	maille.radial_segments = 8
	maille.rings = 2
	return maille
