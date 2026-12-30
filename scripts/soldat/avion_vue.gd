extends Node3D
## =============================================================================
## avion_vue.gd — Ce qui part de l'avion, ce qui revient, et l'éclat du départ
## =============================================================================
## Enfant de la caméra du soldat. L'écran de visée est dans interface_soldat.gd : du bord, on
## ne voit que lui. Obus, bombe et tirs reçus sont des formes faites d'avance : un tir n'en
## crée aucune.

const OBUS := 14
const TIRS := 6
const TIR_S := 0.4
const ECLAT_S := 0.45
## D'où sortent les obus et la bombe, dans la vue : sous l'image, un peu de côté. On les voit
## donc en long, comme un trait, et non par la pointe.
const SOUS_LE_VISEUR := Vector3(3.0, -9.0, -6.0)

var _avion: Node
var _a_bord := false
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
	for i in OBUS:
		_obus.append({"noeud": _libre(_capsule(0.07, 5.0), _lueur(Color(1.0, 0.72, 0.36))), "duree": 0.0, "age": 1.0, "bombe": false})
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
	if not oui:
		for vol: Dictionary in _obus + _tirs:
			vol["age"] = vol["duree"] + 1.0
			vol["noeud"].visible = false
		_bombe.visible = false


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
	if vol["du_bord"]:  # l'avion avance : sans cela, l'obus partirait d'à côté du viseur
		ici += (_avion.place() + global_basis * SOUS_LE_VISEUR - de) * (1.0 - part)
	if vol["bombe"]:  # elle garde la vitesse de l'avion, puis tombe de plus en plus vite
		var elan: float = vol["montee"] * vol["duree"]
		ici.y = de.y + elan * part + (a.y - de.y - elan) * part * part
	var vers := (a - ici).normalized()
	var base := Basis()
	if vers.length() > 0.5 and vers.dot(Vector3.UP) > -0.999:
		base = Basis(Quaternion(Vector3.UP, vers))
	noeud.global_transform = Transform3D(base, ici)


# --- Les formes ----------------------------------------------------------------------------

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
