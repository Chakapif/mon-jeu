extends Node3D
## =============================================================================
## sceau_de_runes.gd — Le sort de la gardienne du grimoire : un cercle qui se ferme
## =============================================================================
## Deux cercles d'or au sol et des runes entre eux, qui s'allument l'une après l'autre :
## la dernière allumée, le sceau se ferme et une lumière monte. Brisé avant, il s'éteint.
## Il ne fait que se montrer : qui est dedans et ce qu'il subit, c'est compagnie.gd.
## Les runes sont tracées ici : aucune police du jeu ne les a.

const EffetsDanger := preload("res://scripts/effets_danger.gd")
const OR := Color(1.0, 0.76, 0.32)
const ETEINT := 0.22         # clarté de ce qui n'est pas encore allumé
const TRAIT := 0.07          # m
const BORDS := 48
## Le vieux futhark, en traits droits dans une boîte d'un sur deux, l'origine en bas.
const RUNES := [
	[[0, 0, 0, 2], [0, 2, 1, 1.5], [0, 1.4, 1, 0.9]],              # ansuz
	[[0, 0, 0, 2], [0, 2, 0.8, 1.5], [0.8, 1.5, 0, 1], [0, 1, 0.9, 0]],  # raido
	[[1, 2, 0.2, 1], [0.2, 1, 1, 0]],                             # kaunan
	[[0, 0, 1, 2], [0, 2, 1, 0]],                                 # gebo
	[[0, 0, 0, 2], [1, 0, 1, 2], [0, 1.3, 1, 0.8]],               # hagalaz
	[[0.5, 0, 0.5, 2], [0.1, 1.3, 0.9, 0.8]],                     # naudiz
	[[0.5, 0, 0.5, 2], [0.5, 2, 0, 1.4], [0.5, 2, 1, 1.4]],       # tiwaz
	[[0, 0, 0, 2], [1, 0, 1, 2], [0, 2, 1, 1], [1, 2, 0, 1]],     # mannaz
]

var couleur := OR
var rayon := 3.0
var duree := 2.0

var _age := 0.0
var _fini := false
var _cercles: MeshInstance3D
var _runes: Array[MeshInstance3D] = []


## Le pose sur le sol, à [param ou]. Il se ferme quand on le dit : fermer().
static func poser(parent: Node3D, ou: Vector3, rayon_: float, duree_: float, couleur_ := OR) -> Node3D:
	var sceau: Node3D = (load("res://scripts/sceau_de_runes.gd") as GDScript).new()
	sceau.rayon = rayon_
	sceau.couleur = couleur_
	sceau.duree = maxf(duree_, 0.1)
	parent.add_child(sceau)
	sceau.global_position = ou
	sceau._tracer()
	return sceau


func _tracer() -> void:
	var traits: Array[PackedVector3Array] = []
	for r: float in [rayon, rayon * 0.72]:
		for i in BORDS:
			traits.append(PackedVector3Array([_du_cercle(r, i), _du_cercle(r, i + 1)]))
	_cercles = _maillage(traits)
	var haut := rayon * 0.2
	for i in RUNES.size():
		var angle := TAU * i / RUNES.size()
		var dehors := Vector3(sin(angle), 0.0, cos(angle))
		var cote := dehors.cross(Vector3.UP)
		traits = []
		for t: Array in RUNES[i]:
			traits.append(PackedVector3Array([_de_la_rune(t[0], t[1], haut, dehors, cote), _de_la_rune(t[2], t[3], haut, dehors, cote)]))
		_runes.append(_maillage(traits))


func _du_cercle(r: float, i: int) -> Vector3:
	return Vector3(sin(TAU * i / BORDS), 0.0, cos(TAU * i / BORDS)) * r


func _de_la_rune(x: float, y: float, haut: float, dehors: Vector3, cote: Vector3) -> Vector3:
	return dehors * (rayon * 0.76 + y / 2.0 * haut) + cote * (x - 0.5) * haut * 0.6


# Des traits plats, posés sur le sol point par point.
func _maillage(traits: Array[PackedVector3Array]) -> MeshInstance3D:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for bouts in traits:
		var a := EffetsDanger._au_sol(self, global_position + bouts[0]) - global_position
		var b := EffetsDanger._au_sol(self, global_position + bouts[1]) - global_position
		var travers := (b - a).cross(Vector3.UP).normalized() * TRAIT / 2.0
		for sommet: Vector3 in [a - travers, a + travers, b + travers, a - travers, b + travers, b - travers]:
			outil.add_vertex(sommet)
	var vue := MeshInstance3D.new()
	vue.mesh = outil.commit()
	vue.material_override = _lumiere(ETEINT)
	vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(vue)
	return vue


func _lumiere(clarte: float) -> StandardMaterial3D:
	var matiere := EffetsDanger._matiere(Color(couleur, clarte))
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	return matiere


func allumees() -> int:
	return clampi(floori(_age / duree * RUNES.size()), 0, RUNES.size())


func _process(delta: float) -> void:
	if _fini:
		return
	_age += delta
	for i in allumees():
		(_runes[i].material_override as StandardMaterial3D).albedo_color.a = 1.0


## Les runes montent d'un coup avec un mur de lumière, puis tout s'efface.
func fermer() -> void:
	if _fini:
		return
	_fini = true
	var tour := PackedVector3Array()
	for i in BORDS:
		tour.append(global_position + _du_cercle(rayon, i))
	var mur := EffetsDanger.lisere(self, tour, 1.6, Color(couleur, 0.5))
	(mur.material_override as StandardMaterial3D).blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var fin := create_tween().set_parallel()
	for vue: MeshInstance3D in [_cercles] + _runes:
		vue.material_override.albedo_color.a = 1.0
		fin.tween_property(vue.material_override, "albedo_color:a", 0.0, 1.2).set_ease(Tween.EASE_IN)
	for rune in _runes:
		fin.tween_property(rune, "position:y", 1.8, 1.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	fin.tween_property(mur.material_override, "albedo_color:a", 0.0, 0.7)
	fin.chain().tween_callback(queue_free)


## On l'a frappée pendant qu'elle traçait : rien ne se passe.
func briser() -> void:
	if _fini:
		return
	_fini = true
	var fin := create_tween().set_parallel()
	for vue: MeshInstance3D in [_cercles] + _runes:
		fin.tween_property(vue.material_override, "albedo_color:a", 0.0, 0.25)
	fin.chain().tween_callback(queue_free)
