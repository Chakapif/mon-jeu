extends Node3D
## =============================================================================
## vieille_bete_vue.gd — Ce qu'on voit et entend de la vieille bête (enfant de vieille_bete.gd)
## =============================================================================
## La terre qui saute, l'empreinte qui reste, l'écran qui tremble : à terre surtout, à
## peine sur son dos. Affichage seulement.

const CHOC := preload("res://scenes/effets/choc_de_terre.tscn")
const PIERRE := preload("res://assets/matieres/roche.webp")
const Trou := preload("res://scripts/trou_de_terre.gd")
const PORTEE_SECOUSSE := 45.0
const LOIN := 110.0  # m : au-delà, ni poussière ni empreinte
const OMBRE_M := 80.0  # m : au-delà, elle ne se calcule plus (le soleil n'en dessine que jusqu'à 70)

static var _caillou: SphereMesh

@onready var _bete: Node3D = get_parent()

var _regard := 0.0
var _entiere := false


func _ready() -> void:
	_bete.pas.connect(_sur_un_pas)
	_bete.humeur_change.connect(_sur_une_humeur)


# De loin, Godot réduit déjà ses triangles (niveaux de détail de l'import). L'ombre : celle de
# sa peau tout près, puis celle de son « Ombre » (3 000 triangles, sur le même squelette), puis aucune.
func _process(delta: float) -> void:
	_regard -= delta
	var camera := get_viewport().get_camera_3d()
	if _regard > 0.0 or camera == null:
		return
	_regard = 0.5
	var loin := camera.global_position.distance_to(_bete.global_position)
	var entiere := loin < float(_bete.reglages["ombre_entiere_m"])
	_bete.mailles[0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if entiere else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bete.ombre.visible = not entiere and loin < OMBRE_M
	if entiere != _entiere:
		_entiere = entiere
		_bete._noter("caméra à %.0f m : %s" % [loin, "ombre de sa peau" if entiere else "ombre simple" if loin < OMBRE_M else "sans ombre"])


func _sur_un_pas(point: Vector3, _touches: Array) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.global_position.distance_to(point) > LOIN:
		return
	get_node("/root/Sons").jouer("choc", point)
	_secouer(camera, point)
	var choc: Node3D = CHOC.instantiate()
	choc.top_level = true
	choc.position = point
	choc.scale = Vector3.ONE * _bete.echelle * 0.4
	choc.get_node("Eclats").mesh = _un_caillou()
	add_child(choc)
	for gerbe: CPUParticles3D in choc.get_children():
		gerbe.emitting = true
	choc.create_tween().tween_callback(choc.queue_free).set_delay(2.5)
	Trou.poser(self, point, float(_bete.reglages["pied_m"]) * _bete.echelle, float(_bete.reglages["empreinte_s"]))


# Elle gronde avant de se secouer ; en mourant, tout son poids tombe d'un coup.
func _sur_une_humeur(humeur: int) -> void:
	var la: Vector3 = _bete.point_du_corps(Vector3(0.0, 3.6, 3.0))
	match humeur:
		_bete.Humeur.RAIDIE, _bete.Humeur.FUIT:
			get_node("/root/Sons").jouer("rugissement", la)
		_bete.Humeur.MORTE:
			if not _bete.visible:
				return
			get_node("/root/Sons").jouer("rugissement", la)
			await get_tree().create_timer(1.6 / float(_bete.reglages["chute_allure"]), false, true).timeout
			for long: float in [-1.6, 1.6]:  # là où son flanc touche terre
				_sur_un_pas(_bete.point_du_corps(Vector3(_bete.FLANC_DE_CHUTE + 2.3, 0.0, long)), [])


func _secouer(camera: Camera3D, point: Vector3) -> void:
	var ampleur := 0.22 * clampf(1.0 - camera.global_position.distance_to(point) / PORTEE_SECOUSSE, 0.0, 1.0)
	if get_tree().get_nodes_in_group("joueur").any(func(h: Node3D) -> bool: return _bete.porte(h)):
		ampleur *= 0.25  # là-haut, son corps amortit
	if ampleur < 0.01:
		return
	var secousse := camera.create_tween()
	for i in 6:
		var reste := ampleur * (1.0 - i / 6.0) * (1.0 if i % 2 == 0 else -1.0)
		secousse.tween_property(camera, "v_offset", -reste, 0.045)
	secousse.tween_property(camera, "v_offset", 0.0, 0.045)


static func _un_caillou() -> SphereMesh:
	if _caillou == null:
		_caillou = SphereMesh.new()
		_caillou.radial_segments = 5
		_caillou.rings = 2
		var matiere := StandardMaterial3D.new()
		matiere.albedo_texture = PIERRE
		matiere.albedo_color = Color(0.4, 0.37, 0.34)
		matiere.uv1_triplanar = true
		_caillou.material = matiere
	return _caillou
