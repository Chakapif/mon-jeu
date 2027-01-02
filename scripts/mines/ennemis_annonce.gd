extends Node
## =============================================================================
## ennemis_annonce.gd — L'annonce d'un troll, visible au milieu de la foule
## =============================================================================
## Enfant d'un troll. La zone rouge au sol (coup_de_brute.gd) et le couloir de charge
## (elephant.gd) disparaissent sous les pieds des gobelins. En plus, tant que le coup se
## prépare : un rideau de lumière rouge debout sur le bord exact de la zone, plus haut que
## la foule, un « ! » sur sa poitrine, vu à travers tout, et le troll qui rougit.
## Affichage et son seulement : délais, zones et dégâts restent ceux des deux scripts.

const CoupDeBrute := preload("res://scripts/coup_de_brute.gd")
const Elephant := preload("res://scripts/elephant.gd")
const Effets := preload("res://scripts/effets_danger.gd")
const ROUGE := Color(1.0, 0.16, 0.06)
const RIDEAU_M := 2.6       # un gobelin en fait 1,5
const DEVANT_M := 0.6       # le rideau d'une charge commence devant ses pieds
const JAUNE := Color(1.0, 0.88, 0.25)
const SIGNE_M := Vector2(1.0, 3.0)  # devant lui, et au-dessus du sol : plus haut, il sort de l'écran

var _rideau: MeshInstance3D
var _signe: Label3D
var _rouge: StandardMaterial3D
var _duree := 0.0
var _depuis := 0.0

@onready var _troll: CharacterBody3D = get_parent()


func _ready() -> void:
	_troll.ready.connect(func() -> void: _troll.coup_donne.connect(_sur_coup), CONNECT_ONE_SHOT)


func _process(delta: float) -> void:
	var prepare := _se_prepare()
	if prepare and _rideau == null:
		_annoncer()
	elif not prepare and _rideau != null:
		_finir()
	if _rideau == null:
		return
	_depuis += delta
	var part := clampf(_depuis / _duree, 0.0, 1.0)
	_rideau.scale.y = lerpf(0.35, 1.0, ease(part, 0.4))
	_rideau.global_position.y = _troll.global_position.y
	_rouge.albedo_color.a = 0.55 * part
	var battement := 1.0 + 0.18 * absf(sin(_depuis * 9.0))
	_signe.scale = Vector3.ONE * battement * lerpf(0.8, 1.25, part)


func _se_prepare() -> bool:
	if not _troll.est_vivant():
		return false
	if _troll is Elephant:
		return _troll.charge == Elephant.Charge.ANNONCE
	return _troll.coup_leve is CoupDeBrute and _troll.coup_leve.leve()


func _annoncer() -> void:
	_depuis = 0.0
	var bord: PackedVector3Array
	if _troll is Elephant:
		_duree = float(_troll.reglages["charge"]["annonce_s"])
		bord = _bord_du_couloir(_troll.avant(), _troll._museau() + _troll._longueur, _troll._demi_couloir())
	else:
		var fiche: Dictionary = _troll.coup_leve._fiche
		_duree = float(fiche["leve_s"])
		bord = _bord_du_cone(_troll.coup_leve._devant, float(fiche["rayon_m"]), deg_to_rad(float(fiche["demi_angle"])))
	_rideau = _dresser(bord)
	_signe = _poser_le_signe(bord[bord.size() / 2].normalized())
	_rouge = StandardMaterial3D.new()
	_rouge.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rouge.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rouge.albedo_color = Color(ROUGE, 0.0)
	_rougir(_rouge)
	get_node("/root/Sons").jouer("coup_annonce", _troll.global_position + Vector3.UP * 2.0)


func _finir() -> void:
	var rideau := _rideau
	var disparait := rideau.create_tween()
	disparait.tween_property(rideau, "transparency", 1.0, 0.15)
	disparait.tween_callback(rideau.queue_free)
	_signe.queue_free()
	_rideau = null
	_signe = null
	_rougir(null)


# La massue frappe le sol. Une charge a déjà ses effets (elephant_sauvage_vue.gd).
func _sur_coup() -> void:
	if _troll is Elephant or not _troll.coup_leve is CoupDeBrute:
		return
	var rayon := float(_troll.coup_leve._fiche["rayon_m"])
	Effets.poussiere_ronde(_troll, 1.0, rayon)
	get_node("/root/Sons").jouer("coup_annonce_impact", _troll.global_position)


func _rougir(matiere: Material) -> void:
	for maille: MeshInstance3D in _troll.modele_racine.find_children("*", "MeshInstance3D", true, false):
		maille.material_overlay = matiere


func _poser_le_signe(devant: Vector3) -> Label3D:
	var signe := Label3D.new()
	signe.name = "SigneDuTroll"
	signe.text = "!"
	signe.font_size = 256
	signe.outline_size = 48
	signe.pixel_size = 0.008
	signe.modulate = JAUNE
	signe.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	signe.no_depth_test = true
	signe.render_priority = 10
	signe.outline_render_priority = 9
	_troll.add_child(signe)
	signe.position = devant * SIGNE_M.x + Vector3.UP * SIGNE_M.y
	return signe


# --- Le rideau, autour de la zone -----------------------------------------------------

static func _bord_du_cone(devant: Vector3, rayon: float, demi_angle: float) -> PackedVector3Array:
	var bord := PackedVector3Array([Vector3.ZERO])
	for i in 17:
		bord.append(devant.rotated(Vector3.UP, lerpf(-demi_angle, demi_angle, i / 16.0)) * rayon)
	bord.append(Vector3.ZERO)
	return bord


static func _bord_du_couloir(devant: Vector3, longueur: float, demi: float) -> PackedVector3Array:
	var cote := devant.cross(Vector3.UP).normalized() * demi
	var pres := devant * DEVANT_M
	var loin := devant * longueur
	return PackedVector3Array([pres - cote, loin - cote, loin + cote, pres + cote])


func _dresser(bord: PackedVector3Array) -> MeshInstance3D:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plein := Color(ROUGE, 0.75)
	var vide := Color(ROUGE, 0.0)
	var haut := Vector3.UP * RIDEAU_M
	for i in bord.size() - 1:
		for sommet: Array in [[bord[i], plein], [bord[i + 1], plein], [bord[i + 1] + haut, vide],
				[bord[i], plein], [bord[i + 1] + haut, vide], [bord[i] + haut, vide]]:
			outil.set_color(sommet[1])
			outil.add_vertex(sommet[0])
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	matiere.vertex_color_use_as_albedo = true
	var rideau := MeshInstance3D.new()
	rideau.name = "RideauDuTroll"
	rideau.mesh = outil.commit()
	rideau.material_override = matiere
	rideau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rideau.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	rideau.top_level = true
	_troll.add_child(rideau)
	rideau.global_position = _troll.global_position
	return rideau
