extends BoneAttachment3D
## =============================================================================
## fumee_du_casque.gd — La fumée bleu glacé qui sort des yeux d'un draugr
## =============================================================================
## Deux filets partent des yeux et montent, un troisième, plus maigre, coule sous le
## casque. Ils suivent la tête et traînent derrière elle quand il court ou frappe. Les
## yeux restent la partie la plus claire. Planche d'images et shader : ceux des beaux
## sorts (Unity Labs, CC0).
##
##   FumeeDuCasque.poser(modele)                 # le chef
##   FumeeDuCasque.poser(modele, 0.6, lecteur)   # plus petit, et tout seul : la fumée
##                                               # suit les gestes que joue ce lecteur
##   fumee.aviver(0.65)      juste avant un coup
##   fumee.couper()          à sa mort : plus rien ne sort (rallumer() : il se relève)
##
## Un ennemi l'a par sa clé « fumee » (pnjs.json ou apparences_ennemis.json).

const NOM := "FumeeDuCasque"
const SHADER := preload("res://scripts/beaux_sorts/planche.gdshader")
const PLANCHE := preload("res://assets/effets/unity_labs/fumee_8x8.webp")

## Couleurs, force et tailles : tout ce qui se règle est ici.
const REGLAGES := {
	"sombre": Color(0.02, 0.06, 0.12),
	"milieu": Color(0.35, 0.65, 1.0),
	"clair": Color(0.85, 0.95, 1.0),
	"opacite": 0.26,
	"energie": 1.25,
	"energie_vive": 2.6,
	"grains_oeil": 18,
	"grains_bas": 6,
	"duree": 0.9,
	"taille_min": 0.10,
	"taille_max": 0.20,
	"halo": 0.16,
	"devant": 0.06,  # m : elle sort devant l'œil, sinon le casque la cache
	"suit": 0.7,  # part de sa vitesse de course qu'elle garde : à 0, elle se coupe en petits nuages
	"souffle": 1.6,  # un coup de tête la disperse plus vite : à 0, elle traîne loin derrière lui
	"souffle_max": 7.0,
}

var _fumee: ShaderMaterial
var _lueur: ShaderMaterial
var _elan: Tween
var _lecteur: AnimationPlayer
var _filets: Array[CPUParticles3D] = []
var _avant := Vector3.INF  # où était le corps à l'image précédente
var _vitesse := Vector3.ZERO
var _tete_avant := Vector3.INF
var _souffle := 1.0


## Pose la fumée sur la tête de [param modele]. [param force] : 1 pour le chef, moins
## pour les autres. Avec [param lecteur], elle suit ses gestes. Renvoie null si le modèle
## n'a pas de tête ou pas de maillage « Eyes ».
static func poser(modele: Node, force := 1.0, lecteur: AnimationPlayer = null) -> BoneAttachment3D:
	var squelettes := modele.find_children("*", "Skeleton3D", true, false)
	var yeux := modele.find_children("*Eyes*", "MeshInstance3D", true, false)
	if squelettes.is_empty() or yeux.is_empty():
		return null
	var os: Skeleton3D = squelettes[0]
	var tete := os.find_bone("head")
	if tete < 0:
		return null
	var fumee: BoneAttachment3D = load("res://scripts/fumee_du_casque.gd").new()
	fumee.name = NOM
	os.add_child(fumee)
	fumee.bone_name = "head"
	fumee._monter(_places_des_yeux(yeux[0].mesh, os.get_bone_global_rest(tete)), force)
	if lecteur != null:
		fumee._lecteur = lecteur
		lecteur.animation_started.connect(fumee._sur_geste)
	return fumee


# Le milieu de chaque œil, vu depuis l'os de la tête.
static func _places_des_yeux(maillage: Mesh, tete: Transform3D) -> Array[Vector3]:
	var sommes := [Vector3.ZERO, Vector3.ZERO]
	var nombres := [0, 0]
	for point: Vector3 in maillage.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var cote := 0 if point.x < 0.0 else 1
		sommes[cote] += point
		nombres[cote] += 1
	var places: Array[Vector3] = []
	for cote in 2:
		if nombres[cote] > 0:
			places.append(tete.affine_inverse() * (sommes[cote] / nombres[cote]))
	return places


func _monter(yeux: Array[Vector3], force: float) -> void:
	_fumee = _matiere(REGLAGES["opacite"], 0.0)
	_lueur = _matiere(0.0, 1.0)
	var milieu := Vector3.ZERO
	for oeil in yeux:
		milieu += oeil / yeux.size()
		var grains := maxi(4, roundi(REGLAGES["grains_oeil"] * lerpf(0.5, 1.0, force)))
		_filet(oeil + Vector3.BACK * REGLAGES["devant"], grains, Vector3.UP * 0.9, force)
		_halo(oeil + Vector3.BACK * 0.015, force)
	if force > 0.5:
		_filet(milieu + Vector3(0.0, -0.20, -0.02), REGLAGES["grains_bas"], Vector3.DOWN * 0.35, force * 0.8)


func _matiere(opacite: float, halo: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("planche", PLANCHE)
	m.set_shader_parameter("cases", Vector2(8, 8))
	m.set_shader_parameter("recolore", 1.0)
	for teinte in ["sombre", "milieu", "clair"]:
		m.set_shader_parameter(teinte, REGLAGES[teinte])
	m.set_shader_parameter("opacite", opacite)
	m.set_shader_parameter("halo", halo)
	m.set_shader_parameter("energie", REGLAGES["energie"])
	return m


func _filet(place: Vector3, grains: int, poussee: Vector3, force: float) -> void:
	var f := CPUParticles3D.new()
	f.mesh = QuadMesh.new()
	f.material_override = _fumee
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.local_coords = false  # la fumée reste où elle est née : elle traîne quand il court
	f.amount = grains
	f.lifetime = REGLAGES["duree"]
	f.position = place
	f.set_meta("depart", Vector3.BACK if poussee.y > 0.0 else Vector3.DOWN)
	_souffler(f, Vector3.ZERO)
	f.gravity = poussee
	f.angle_max = 360.0
	f.anim_speed_min = 1.0
	f.anim_speed_max = 1.0
	f.scale_amount_min = REGLAGES["taille_min"] * lerpf(0.7, 1.0, force)
	f.scale_amount_max = REGLAGES["taille_max"] * lerpf(0.7, 1.0, force)
	var courbe := Curve.new()
	courbe.max_value = 1.5
	courbe.add_point(Vector2(0.0, 0.45))
	courbe.add_point(Vector2(1.0, 1.4))
	f.scale_amount_curve = courbe
	var fondu := Gradient.new()
	fondu.offsets = PackedFloat32Array([0.0, 0.12, 0.5, 1.0])
	fondu.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	f.color_ramp = fondu
	add_child(f)
	_filets.append(f)


# Un grain garde une part de la vitesse du corps : quand il court, la traînée reste d'un
# seul tenant. Un coup de tête (il frappe) use les grains plus vite : la fumée reste
# courte et serrée au lieu de le suivre de loin.
func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	var ici := (get_parent() as Node3D).global_position
	if _avant != Vector3.INF:
		var vitesse := (ici - _avant) / delta
		if vitesse.length() > 25.0:  # déplacé d'un coup : ce n'est pas une course
			vitesse = Vector3.ZERO
		_vitesse = _vitesse.lerp(vitesse, minf(1.0, delta * 15.0))
		var elan: Vector3 = global_basis.inverse() * _vitesse * REGLAGES["suit"]
		var tete := ((global_position - _tete_avant) / delta - vitesse).length()
		if tete > 25.0:
			tete = 0.0
		var voulu: float = clampf(1.0 + tete * REGLAGES["souffle"], 1.0, REGLAGES["souffle_max"])
		_souffle = maxf(voulu, lerpf(_souffle, voulu, minf(1.0, delta * 6.0)))
		for f in _filets:
			_souffler(f, elan)
			f.speed_scale = _souffle
	_avant = ici
	_tete_avant = global_position


func _souffler(f: CPUParticles3D, elan: Vector3) -> void:
	var depart: Vector3 = f.get_meta("depart") * 0.22 + elan
	var force := maxf(depart.length(), 0.01)
	f.direction = depart / force
	f.spread = 25.0 * minf(1.0, 0.22 / force)
	f.initial_velocity_min = maxf(0.0, force - 0.10)
	f.initial_velocity_max = force + 0.10


# La lueur ronde devant l'œil : il reste la partie la plus claire.
func _halo(place: Vector3, force: float) -> void:
	var h := MeshInstance3D.new()
	h.mesh = QuadMesh.new()
	h.mesh.size = Vector2.ONE * REGLAGES["halo"] * lerpf(0.6, 1.0, force)
	h.material_override = _lueur
	h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.position = place
	add_child(h)


## Plus vive pendant [param duree] secondes, puis elle retombe.
func aviver(duree := 0.6) -> void:
	if _elan:
		_elan.kill()
	_elan = create_tween()
	_elan.tween_method(_energie, float(REGLAGES["energie"]), float(REGLAGES["energie_vive"]), duree * 0.6)
	_elan.tween_interval(duree * 0.4)
	_elan.tween_method(_energie, float(REGLAGES["energie_vive"]), float(REGLAGES["energie"]), 0.5)


func _energie(valeur: float) -> void:
	_fumee.set_shader_parameter("energie", valeur)
	_lueur.set_shader_parameter("energie", valeur)


## Plus rien ne sort ; ce qui flotte déjà s'efface tout seul.
func couper() -> void:
	for enfant in get_children():
		if enfant is CPUParticles3D:
			enfant.emitting = false
		else:
			enfant.visible = false


## Il se relève : la fumée ressort.
func rallumer() -> void:
	for enfant in get_children():
		if enfant is CPUParticles3D:
			enfant.emitting = true
		else:
			enfant.visible = true


# Vive pendant la première moitié d'un coup ou d'un sort, coupée à la mort.
func _sur_geste(nom: StringName) -> void:
	var geste := String(nom).get_slice("/", String(nom).get_slice_count("/") - 1)
	if geste.begins_with("Death"):
		couper()
		return
	rallumer()
	if "Attack" in geste or geste.begins_with("Spellcast"):
		aviver(_lecteur.get_animation(nom).length * 0.5)
