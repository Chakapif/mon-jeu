extends MeshInstance3D
## =============================================================================
## trainee.gd — Ce que laisse derrière elle une lame, une flèche, une esquive
## =============================================================================
## Un ruban refait à chaque image : Godot n'en a pas, et les traînées de ses
## particules ne marchent pas avec le rendu « compatibilité ».
##
## [member bords] dit où est l'objet suivi, dans le monde : [garde, pointe] pour une
## lame, [point] pour un tir (le ruban fait alors face à la caméra). Il renvoie [] quand
## plus rien ne bouge : la traînée s'efface, puis disparaît si [member seule] est vrai.
##     var t := Trainee.new()
##     t.bords = func() -> Array: return [fleche.global_position]
##     t.regler(fiche)      # une fiche de bdd/data/effets_heros.json
##     monde.add_child(t)

const MATIERE := preload("res://scripts/effets_heros/trainee.gdshader")
const COUPES := 6              # points ajoutés entre deux images : une courbe, pas des angles
const PAS_MIN := 0.02          # mètres

var bords := Callable()
var seule := true
var duree_s := 0.15
var largeur_m := 0.1

var _points: Array = []        # [garde, pointe, instant, distance]
var _temps := 0.0
var _coupee := true            # le prochain point ouvre un nouveau ruban
var _matiere := ShaderMaterial.new()


func _init() -> void:
	mesh = ImmediateMesh.new()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true  # les points sont donnés dans le monde
	_matiere.shader = MATIERE
	material_override = _matiere


func regler(fiche: Dictionary, bruit: Texture2D) -> void:
	duree_s = fiche["duree_s"]
	largeur_m = fiche.get("largeur_m", largeur_m)
	_matiere.set_shader_parameter("bruit", bruit)
	_matiere.set_shader_parameter("lame", not fiche.has("largeur_m"))
	_matiere.set_shader_parameter("couleur", Color(str(fiche["couleur"])))
	for cle in ["force", "voile", "finesse"]:
		if fiche.has(cle):
			_matiere.set_shader_parameter(cle, fiche[cle])


func _ready() -> void:
	global_transform = Transform3D.IDENTITY


## Nombre de points encore visibles.
func longueur() -> int:
	return _points.size()


func _process(delta: float) -> void:
	_temps += delta
	var ici: Array = bords.call() if bords.is_valid() else []
	if ici.is_empty():
		_coupee = true
	else:
		_ajouter(ici[0], ici[-1])
	while not _points.is_empty() and _temps - _points[0][2] > duree_s:
		_points.pop_front()
	_dessiner()
	if seule and _points.is_empty() and ici.is_empty():
		queue_free()


func _ajouter(garde: Vector3, pointe: Vector3) -> void:
	var loin := 0.0
	if _coupee:
		_points.clear()
	elif not _points.is_empty():
		var pas: float = pointe.distance_to(_points[-1][1])
		if pas < PAS_MIN:
			_points[-1][2] = _temps
			return
		loin = _points[-1][3] + pas
	_coupee = false
	_points.append([garde, pointe, _temps, loin])


func _dessiner() -> void:
	var maillage := mesh as ImmediateMesh
	maillage.clear_surfaces()
	if _points.size() < 2:
		return
	var camera := get_viewport().get_camera_3d()
	var oeil := camera.global_position if camera != null else Vector3.UP * 100.0
	maillage.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _points.size() - 1:
		for c in COUPES:
			_poser(maillage, i, float(c) / COUPES, oeil)
	_poser(maillage, _points.size() - 2, 1.0, oeil)
	maillage.surface_end()


func _poser(maillage: ImmediateMesh, i: int, part: float, oeil: Vector3) -> void:
	var a: Array = _points[maxi(i - 1, 0)]
	var b: Array = _points[i]
	var c: Array = _points[i + 1]
	var d: Array = _points[mini(i + 2, _points.size() - 1)]
	var garde: Vector3 = b[0].cubic_interpolate(c[0], a[0], d[0], part)
	# Une lame balaie jusqu'à un quart de tour entre deux images : elle tourne autour de la
	# main, au lieu de couper tout droit.
	var pointe: Vector3 = garde + (b[1] - b[0]).slerp(c[1] - c[0], part)
	var vieux := clampf((_temps - lerpf(b[2], c[2], part)) / duree_s, 0.0, 1.0)
	if garde.is_equal_approx(pointe):
		var cote: Vector3 = (c[1] - b[1]).cross(oeil - pointe).normalized() * largeur_m * 0.5
		garde -= cote
		pointe += cote
	var loin := lerpf(b[3], c[3], part)
	for bout in 2:
		maillage.surface_set_uv(Vector2(bout, vieux))
		maillage.surface_set_uv2(Vector2(loin, 0.0))
		maillage.surface_add_vertex(garde if bout == 0 else pointe)
