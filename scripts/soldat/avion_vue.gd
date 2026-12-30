extends Node3D
## =============================================================================
## avion_vue.gd — Le bord de l'avion : l'ouverture, le canon, ce qui part et ce qui revient
## =============================================================================
## Enfant de la caméra du soldat. PROVISOIRE : des formes simples, aucun avion réel. Obus,
## bombe et tirs reçus sont des formes faites d'avance : un tir n'en crée aucune.

const OBUS := 8
const TIRS := 6
const TIR_S := 0.4
const ECLAT_S := 0.45

var _avion: Node
var _bord: Node3D
var _tube: MeshInstance3D
var _recul := 0.0
var _eclat: ColorRect
var _reste_eclat := 0.0
var _obus: Array = []    # {"noeud", "de", "a", "duree", "age", "bombe"}
var _tirs: Array = []
var _bombe: MeshInstance3D


func _init(avion: Node) -> void:
	name = "BordDeLAvion"
	_avion = avion


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_bord = Node3D.new()
	add_child(_bord)
	var tole := _matiere(Color(0.05, 0.053, 0.055), 0.7, 0.4)
	# Le cadre de l'ouverture : au bord de l'image, jamais devant ce qu'on vise.
	for piece: Array in [[Vector3(2.4, 0.16, 0.2), Vector3(0, 0.62, -0.9), 4.0], [Vector3(2.4, 0.2, 0.2), Vector3(0, -0.62, -0.9), -2.0],
			[Vector3(0.18, 1.5, 0.2), Vector3(-1.06, 0, -0.9), 6.0], [Vector3(0.18, 1.5, 0.2), Vector3(1.06, 0, -0.9), -6.0]]:
		var boite := BoxMesh.new()
		boite.size = piece[0]
		_forme(boite, tole, piece[1], Vector3(0, 0, deg_to_rad(piece[2])))
	var tube := CylinderMesh.new()
	tube.top_radius = 0.035
	tube.bottom_radius = 0.05
	tube.height = 0.9
	tube.radial_segments = 16
	_tube = _forme(tube, _matiere(Color(0.08, 0.08, 0.085), 0.35, 0.8), Vector3(0.36, -0.42, -0.95), Vector3(deg_to_rad(-90), deg_to_rad(6), 0))
	for i in OBUS:
		_obus.append({"noeud": _libre(_capsule(0.16, 1.3), _lueur(Color(1.0, 0.72, 0.36))), "duree": 0.0, "age": 1.0, "bombe": false})
	for i in TIRS:
		_tirs.append({"noeud": _libre(_capsule(0.09, 1.6), _lueur(Color(1.0, 0.36, 0.2))), "duree": 0.0, "age": 1.0, "bombe": false})
	_bombe = _libre(_capsule(0.34, 2.1), _matiere_du_monde(Color(0.13, 0.14, 0.11)))
	var calque := CanvasLayer.new()
	calque.layer = 80
	_eclat = ColorRect.new()
	_eclat.set_anchors_preset(Control.PRESET_FULL_RECT)
	_eclat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_eclat.color = Color(1, 1, 1, 0)
	calque.add_child(_eclat)
	add_child(calque)
	_bord.visible = false
	_eclat.visible = false
	set_process(false)
	_avion.embarque.connect(_sur_bord.bind(true))
	_avion.debarque.connect(_sur_bord.bind(false))


# L'éclat dans lequel il disparaît du sol, et revient.
func _sur_bord(oui: bool) -> void:
	_bord.visible = oui
	_reste_eclat = ECLAT_S
	_eclat.visible = true
	set_process(true)
	if not oui:
		for vol: Dictionary in _obus + _tirs:
			vol["age"] = vol["duree"] + 1.0
			vol["noeud"].visible = false
		_bombe.visible = false


func envoyer(de: Vector3, a: Vector3, duree: float, bombe: bool) -> void:
	_recul = 1.0
	_lancer(_obus, de, a, duree, bombe)


## Un tir ennemi monte vers l'avion.
func riposte(de: Vector3, a: Vector3) -> void:
	_lancer(_tirs, de, a, TIR_S, false)


func _lancer(paquet: Array, de: Vector3, a: Vector3, duree: float, bombe: bool) -> void:
	for libre: Dictionary in paquet:
		if libre["age"] >= libre["duree"]:
			libre.merge({"de": de, "a": a, "duree": duree, "age": 0.0, "bombe": bombe}, true)
			return


func _process(delta: float) -> void:
	_reste_eclat = maxf(_reste_eclat - delta, 0.0)
	_eclat.color.a = pow(_reste_eclat / ECLAT_S, 1.5) * 0.9
	_eclat.visible = _reste_eclat > 0.0
	_recul = maxf(_recul - delta * 4.0, 0.0)
	_tube.position.z = -0.95 + 0.14 * _recul
	for vol: Dictionary in _obus + _tirs:
		_faire_voler(vol, delta)
	if not _bord.visible and _reste_eclat == 0.0:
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
	if vol["bombe"]:  # elle part à plat, puis tombe
		ici.y = lerpf(de.y, a.y, part * part)
	var vers := (a - ici).normalized()
	var base := Basis()
	if vers.length() > 0.5 and vers.dot(Vector3.UP) > -0.999:
		base = Basis(Quaternion(Vector3.UP, vers))
	noeud.global_transform = Transform3D(base, ici)


# --- Les formes ----------------------------------------------------------------------------

func _matiere(couleur: Color, rugueux: float, metal: float) -> StandardMaterial3D:
	var matiere := _matiere_du_monde(couleur)
	matiere.roughness = rugueux
	matiere.metallic = metal
	matiere.use_z_clip_scale = true
	matiere.z_clip_scale = 0.12
	matiere.use_fov_override = true
	matiere.fov_override = 62.0  # le zoom grossit le combat, pas le bord
	return matiere


func _matiere_du_monde(couleur: Color) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = couleur
	matiere.roughness = 0.7
	return matiere


func _lueur(couleur: Color) -> StandardMaterial3D:
	var matiere := _matiere_du_monde(couleur)
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return matiere


func _forme(maille: Mesh, matiere: Material, ou: Vector3, tour: Vector3) -> MeshInstance3D:
	var noeud := MeshInstance3D.new()
	noeud.mesh = maille
	noeud.material_override = matiere
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.position = ou
	noeud.rotation = tour
	_bord.add_child(noeud)
	return noeud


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
