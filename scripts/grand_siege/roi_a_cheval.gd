extends Node3D
## =============================================================================
## roi_a_cheval.gd — Le roi : debout devant la grande salle, puis en selle, toujours devant
## =============================================================================
## Son corps est celui du trône (data/essai/osric.json), sur un grand cheval clair que personne
## d'autre n'a : on le reconnaît de loin. derniere_charge.gd le place à chaque image ; il ne combat
## que ceux qui arrivent contre lui (« roi » dans derniere_charge.json).

const Troupe := preload("res://scripts/grand_siege/troupe_a_cheval.gd")
const Jambes := preload("res://scripts/grand_siege/jambes_en_selle.gd")
const CAPE := preload("res://scripts/grand_siege/roi.gdshader")

var nuit: Node3D
var reglages: Dictionary
var en_selle := false

var _corps: Node3D
var _squelette: Skeleton3D
var _jambes: SkeletonModifier3D
var _cheval: MultiMeshInstance3D
var _etoffe: ShaderMaterial


func _init() -> void:
	name = "Roi"


func _ready() -> void:
	var chemin := str(reglages["modele"])
	if ResourceLoader.exists(chemin):
		_corps = (load(chemin) as PackedScene).instantiate()
		_corps.scale = Vector3.ONE * float(reglages["taille"])
		add_child(_corps)
		for dessin: GeometryInstance3D in _corps.find_children("*", "GeometryInstance3D", true, false):
			dessin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if dessin is MeshInstance3D:
				_habiller(dessin)
		var squelettes := _corps.find_children("*", "Skeleton3D", true, false)
		_squelette = squelettes[0] if not squelettes.is_empty() else null
		var lecteur := _corps.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if lecteur != null and lecteur.has_animation("debout"):
			lecteur.play("debout")
	else:
		nuit.noter("le roi n'a pas son corps : %s" % chemin)
	_cheval = Troupe.new()
	add_child(_cheval)
	_cheval.top_level = true
	_cheval.preparer(nuit, 1, true, _couleur("robe"), _couleur("housse"))


# Les images de son corps, dans une matière où sa cape bouge.
func _habiller(dessin: MeshInstance3D) -> void:
	var avant := dessin.get_active_material(0) as BaseMaterial3D
	if avant == null or _etoffe != null:
		return
	_etoffe = ShaderMaterial.new()
	_etoffe.shader = CAPE
	_etoffe.set_shader_parameter("couleur", avant.albedo_texture)
	_etoffe.set_shader_parameter("relief", avant.normal_texture)
	_etoffe.set_shader_parameter("metal", avant.metallic_texture if avant.metallic_texture != null else avant.roughness_texture)
	_etoffe.set_shader_parameter("croupe", 0.0)  # debout, elle pend jusqu'au sol
	dessin.set_surface_override_material(0, _etoffe)


func _couleur(nom: String) -> Color:
	var c: Array = reglages[nom]
	return Color(c[0], c[1], c[2])


func debout(ou: Vector3, cap: float) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, cap), ou)


func monter() -> void:
	if en_selle:
		return
	en_selle = true
	if _etoffe != null:
		_etoffe.set_shader_parameter("croupe", float(reglages["croupe_m"]))
	if _squelette == null:
		return
	_jambes = Jambes.new()
	_jambes.tenus = reglages["bras"]
	_squelette.add_child(_jambes)


## Une image en selle : [param place] est celle du cheval, au sol.
func chevaucher(place: Transform3D, quoi: String, vitesse: float, delta: float, vent: float) -> void:
	global_transform = place
	_cheval.souffler(vent)
	if _etoffe != null:
		_etoffe.set_shader_parameter("vent", vent)
		_etoffe.set_shader_parameter("horloge", Time.get_ticks_msec() / 1000.0)
	_cheval.poser(0, Transform3D(place.basis.scaled(Vector3.ONE * float(reglages["cheval_taille"])), place.origin), quoi, vitesse, delta)
	if _corps != null:
		var s: Array = reglages["selle_m"]
		var bond := sin(Time.get_ticks_msec() * 0.0145) * 0.06 * vent
		_corps.position = Vector3(s[0], s[1] + bond, s[2])
