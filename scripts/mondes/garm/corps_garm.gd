extends Node3D
## =============================================================================
## corps_garm.gd — Le corps de Garm : un grand loup noir, un collier de fer
## =============================================================================
## Son modèle porte les gestes d'un vrai loup, et ceux que outils/gestes_garm.py en a tirés
## (ramasse, bond, tire, etrangle, essouffle, mort). garm.gd ne connaît que ces fonctions :
##     se_lever(2.4)     il dormait
##     tenir("debout")   une posture de GESTES ; debout, il marche ou galope tout seul
##     hauteur(1.0)      un mètre plus haut : le bond
##     collier()         où s'accroche sa chaîne, dans le monde
## Il regarde vers +Z.

const MODELE := preload("res://assets/creatures/garm/garm.glb")
const GARROT_DU_MODELE := 0.853
## posture -> [geste, fondu en secondes, tourne en boucle]
const GESTES := {
	"couche": ["lie", 0.5, true],
	"debout": ["idle", 0.25, true],
	"gronde": ["snarl", 0.3, true],
	"ramasse": ["ramasse", 0.12, false],
	"bond": ["bond", 0.06, false],
	"mord": ["bite", 0.08, false],
	"tire": ["tire", 0.18, true],
	"hurle": ["howl", 0.3, false],
	"etrangle": ["etrangle", 0.15, true],
	"essouffle": ["essouffle", 0.25, true],
	"mort": ["mort", 0.12, false],
}
const MORD_A := 0.5           # part de « bite » où la gueule se referme
const HURLE_A := 2.6          # s dans « howl » : la tête est déjà levée
## Debout, d'après son allure : [au-delà de, geste, allure du geste], en m/s pour le modèle.
const ALLURES := [[1.7, "gallop", 5.26], [0.75, "trot", 1.89], [0.12, "walk", 0.82]]
## Son pelage est gris sur l'image. Sous la lune il virait au bleu, surtout de loin : très sombre,
## un peu chaud, et sans reflet.
const PELAGE := Color(0.2, 0.18, 0.165)
## Ses yeux, et le halo qui les fait voir de loin : assez petit pour rester deux points.
const OEIL := Color(1.0, 0.52, 0.16)
const HALO_M := 0.13  # pour un loup de taille ordinaire
const TELEPORTE_M_S := 45.0
const TOMBE_S := 0.7

var posture := "couche"

var _corps: Node3D
var _lecteur: AnimationPlayer
var _os: Skeleton3D
var _cou := -1
var _echelle := 1.0
var _saut := 0.0
var _avant: Vector3
var _allure := 0.0
var _joue := ""


## [param garrot_m] : sa taille à l'épaule.
func grandir(garrot_m: float) -> void:
	_echelle = garrot_m / GARROT_DU_MODELE
	_corps = MODELE.instantiate()
	_corps.scale = Vector3.ONE * _echelle
	add_child(_corps)
	_lecteur = _corps.find_children("*", "AnimationPlayer", true, false)[0]
	_os = _corps.find_children("*", "Skeleton3D", true, false)[0]
	_cou = _os.find_bone("neck_02")
	for maille: MeshInstance3D in _corps.find_children("*", "MeshInstance3D", true, false):
		for i in maille.mesh.get_surface_count():
			var matiere := maille.mesh.surface_get_material(i).duplicate() as BaseMaterial3D
			if matiere.resource_name == "Garm":
				matiere.albedo_color = PELAGE
				matiere.metallic = 0.0
				matiere.metallic_specular = 0.06
			elif matiere.resource_name == "poil":
				matiere.metallic_specular = 0.06
			elif matiere.resource_name == "yeux":
				matiere.emission_enabled = true
				matiere.emission = OEIL
				matiere.emission_energy_multiplier = 3.0
			else:
				continue
			maille.set_surface_override_material(i, matiere)
	for nom in ["eye_L", "eye_R"]:
		_allumer_l_oeil(nom)
	for fiche: Array in GESTES.values():
		_lecteur.get_animation(fiche[0]).loop_mode = Animation.LOOP_LINEAR if fiche[2] else Animation.LOOP_NONE
	for fiche: Array in ALLURES:
		_lecteur.get_animation(fiche[1]).loop_mode = Animation.LOOP_LINEAR
	_jouer("lie", 0.0)


# Un halo doux au-devant de l'œil ; sa tête le cache quand il regarde ailleurs.
func _allumer_l_oeil(nom: String) -> void:
	var attache := BoneAttachment3D.new()
	attache.bone_name = nom
	_os.add_child(attache)
	var halo := MeshInstance3D.new()
	halo.name = "Halo"
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * HALO_M
	var fondu := GradientTexture2D.new()
	fondu.fill = GradientTexture2D.FILL_RADIAL
	fondu.fill_from = Vector2(0.5, 0.5)
	fondu.fill_to = Vector2(1.0, 0.5)
	fondu.gradient = Gradient.new()
	fondu.gradient.offsets = PackedFloat32Array([0.0, 0.16, 0.45, 1.0])
	fondu.gradient.colors = PackedColorArray([Color.WHITE, Color(0.55, 0.55, 0.55), Color(0.12, 0.12, 0.12), Color.BLACK])
	var lueur := StandardMaterial3D.new()
	lueur.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lueur.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	lueur.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lueur.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	lueur.billboard_keep_scale = true
	lueur.albedo_color = OEIL
	lueur.albedo_texture = fondu
	lueur.disable_fog = true
	carre.material = lueur
	halo.mesh = carre
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	attache.add_child(halo)


func _ready() -> void:
	_avant = global_position


## Il lève la tête et gronde, puis se dresse.
func se_lever(duree: float) -> void:
	await get_tree().create_timer(duree * 0.3, false).timeout
	if posture != "couche":
		return
	posture = "gronde"
	_jouer("snarl", duree * 0.4)
	await get_tree().create_timer(duree * 0.6, false).timeout
	if posture == "gronde":
		tenir("debout")


func tenir(nouvelle: String) -> void:
	if nouvelle == posture and nouvelle != "ramasse":
		return
	posture = nouvelle
	var fiche: Array = GESTES[nouvelle]
	_jouer(fiche[0], fiche[1], 1.0, true)
	if nouvelle == "hurle":
		_lecteur.seek(HURLE_A, true)
	if nouvelle == "mort":
		# Ses pattes plient, puis il verse sur le flanc.
		var chute := create_tween().set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		chute.tween_interval(0.35)
		chute.tween_property(_corps, "rotation:z", deg_to_rad(82.0), TOMBE_S)
		chute.parallel().tween_property(_corps, "position:y", 0.17 * _echelle, TOMBE_S)


## La gueule se referme dans [param dans_s] secondes.
func mordre(dans_s: float) -> void:
	tenir("mord")
	_lecteur.speed_scale = _lecteur.current_animation_length * MORD_A / maxf(dans_s, 0.05)


func hauteur(de_plus: float) -> void:
	_saut = de_plus
	if posture != "mort":
		_corps.position.y = de_plus


func collier() -> Vector3:
	return _os.global_transform * _os.get_bone_global_pose(_cou).origin


func _jouer(geste: String, fondu: float, vitesse := 1.0, du_debut := false) -> void:
	if geste == _joue and not du_debut:
		_lecteur.speed_scale = vitesse
		return
	_joue = geste
	_lecteur.speed_scale = vitesse
	_lecteur.play(geste, fondu)
	if du_debut:
		_lecteur.seek(0.0)


# Debout, ses pattes suivent le chemin qu'il fait vraiment : rien ne glisse.
func _process(delta: float) -> void:
	var pas := (global_position - _avant) * Vector3(1, 0, 1)
	_avant = global_position
	var vite := pas.length() / maxf(delta, 0.001)
	if vite < TELEPORTE_M_S:
		_allure = lerpf(_allure, vite / _echelle, minf(delta * 10.0, 1.0))
	if posture != "debout":
		return
	for fiche: Array in ALLURES:
		if _allure > fiche[0]:
			_jouer(fiche[1], 0.2, clampf(_allure / fiche[2], 0.6, 1.8))
			return
	_jouer("idle", 0.25)
