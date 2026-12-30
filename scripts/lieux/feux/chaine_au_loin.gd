extends MultiMeshInstance3D
## =============================================================================
## chaine_au_loin.gd — La chaîne continue seule, de sommet en sommet, jusqu'à l'horizon
## =============================================================================
## Le dernier feu de la carte vient de prendre : d'autres s'allument au loin, l'un après
## l'autre. Un seul dessin pour tous, douze triangles par feu, ni lampe ni ombre. Une fois
## tous pris, plus rien n'est calculé ici.
##     var au_loin := ChaineAuLoin.new()
##     au_loin.preparer([[x, hauteur, z, taille], ...], [2.0, 3.0])
##     au_loin.partir()        au_loin.eteindre()

const PEINTURE := preload("res://scripts/lieux/feux/feu_au_loin.gdshader")
const TRANCHES := 6
const FINI_S := 40.0  # après le dernier feu, la fumée a toute sa hauteur

signal prend(rang: int)

var _matiere := ShaderMaterial.new()
var _depuis := -1.0
var _quand := PackedFloat32Array()  # s : quand chacun prend
var _pris := 0


## [param places] : dans le monde, du plus proche au plus lointain. [param entre_s] : le délai
## entre les deux premiers, puis entre les deux derniers : plus c'est loin, plus c'est lent.
func preparer(places: Array, entre_s: Array) -> void:
	_quand.clear()
	name = "ChaineAuLoin"
	var bande := QuadMesh.new()
	bande.subdivide_depth = TRANCHES - 1
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = bande
	multimesh.instance_count = places.size()
	var etendue := AABB()
	for i in places.size():
		var part := (i - 1.0) / maxf(places.size() - 2.0, 1.0)
		_quand.append(0.0 if i == 0 else _quand[-1] + lerpf(entre_s[0], entre_s[1], part))
		var ici := Vector3(places[i][0], places[i][1], places[i][2])
		var taille := float(places[i][3]) if places[i].size() > 3 else 1.0
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, ici))
		multimesh.set_instance_custom_data(i, Color(_quand[i], taille, fposmod(i * 7.31, 40.0), 0.0))
		etendue = AABB(ici, Vector3.ZERO) if i == 0 else etendue.expand(ici)
	_matiere.shader = PEINTURE
	material_override = _matiere
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = etendue.grow(150.0)
	eteindre()


func partir() -> void:
	_depuis = 0.0
	_pris = 0
	visible = true
	set_process(true)


func eteindre() -> void:
	_depuis = -1.0
	visible = false
	set_process(false)


## Tous déjà pris, comme quand on relit une partie.
func tous_pris() -> void:
	visible = true
	_depuis = _quand[-1] + FINI_S
	_pris = multimesh.instance_count
	_matiere.set_shader_parameter("depuis", _depuis)
	set_process(false)


func _process(delta: float) -> void:
	_depuis += delta
	_matiere.set_shader_parameter("depuis", _depuis)
	while _pris < multimesh.instance_count and _depuis >= _quand[_pris]:
		prend.emit(_pris)
		_pris += 1
	if _depuis > _quand[-1] + FINI_S:
		set_process(false)  # la fumée continue de bouger dans son shader
