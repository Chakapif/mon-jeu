extends Node3D
## =============================================================================
## phenix.gd — Un grand oiseau de feu : son corps, son reflet, sa lueur
## =============================================================================
## Le même oiseau sert au vrai Phénix, à ses mirages et au fantôme. Il ne décide rien :
## plateforme_feu.gd et attaques_feu.gd le déplacent.
## Deux corps possibles : l'aigle brûlé (corps_phenix.gd, système « phenix_aigle »), ou des
## formes simples, corps(), là où ce système est éteint.
##
## « reflet » : seul le vrai en a un, posé à plat sur la lave.
## Ses ailes, son inclinaison et sa traînée de feu viennent de sa vraie vitesse : on n'a
## rien à lui dire de plus que sa place.

## SONNE : paré, il a perdu l'équilibre et tangue au ras de la lave.
enum Pose { PLANE, FLECHE, A_TERRE, SONNE }

const SYSTEME := "phenix_aigle"
const AIGLE := "res://scripts/boss_final/feu/corps_phenix.gd"  # chargé seulement s'il sert
const LUEUR := "shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never;
uniform vec4 couleur : source_color;
void fragment() {
	float r = distance(UV, vec2(0.5)) * 2.0;
	float bat = 0.85 + 0.15 * sin(TIME * 4.0);
	ALBEDO = mix(vec3(1.0), couleur.rgb, smoothstep(0.0, 0.5, r));
	ALPHA = (1.0 - smoothstep(0.35, 1.0, r / bat)) * 0.95;
}"

var pose := Pose.PLANE
var sous_la_lave := false
var a_un_reflet := true:
	set(oui):
		a_un_reflet = oui
		if _aigle != null:
			_aigle.porter_une_ombre(oui)
## Hauteur de la surface de la lave, dans le repère du parent.
var surface := 0.0

var _corps: Node3D
var _aigle: Node3D           # le même, quand c'est l'aigle brûlé
var _ailes: Array[Node3D] = []
var _reflet: Node3D
var _lueur: MeshInstance3D
var _matieres: Array[StandardMaterial3D] = []
var _temps := 0.0
var _trainee: GPUParticles3D
var _avant := Vector3.INF
var _allure := Vector3.ZERO  # m/s, lissée
var _penche := 0.0           # rad, dans les virages
var _bat := 0.0              # où en sont ses battements d'ailes


## [param bord] : la couleur de ses longues plumes ; sans elle, on ne voit qu'une tache.
func preparer(envergure: float, couleur: Color, bord: Color, opacite := 1.0) -> void:
	# Le reflet : le même oiseau, écrasé sur la lave.
	if Catalogue.systeme_actif(SYSTEME):
		_aigle = load(AIGLE).new()
		_corps = _aigle
		add_child(_corps)
		_aigle.preparer(envergure, couleur, bord, opacite)
		_reflet = _aigle.reflet()
	else:
		_corps = corps(envergure, _matieres, _ailes)
		add_child(_corps)
		_reflet = _reflet_simple(envergure)
	_reflet.scale.y = 0.01
	_reflet.top_level = true
	add_child(_reflet)
	var plan := PlaneMesh.new()
	plan.size = Vector2.ONE * envergure * 0.6
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = LUEUR
	plan.material = m
	_lueur = MeshInstance3D.new()
	_lueur.mesh = plan
	_lueur.top_level = true
	_lueur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lueur)
	_colorer(couleur, bord, opacite)
	if _aigle == null:  # l'aigle a ses propres braises
		_trainee = _faire_la_trainee(couleur, bord, envergure)
		add_child(_trainee)
	_placer_au_sol()


func _reflet_simple(envergure: float) -> Node3D:
	var reflets: Array[StandardMaterial3D] = []
	var rien: Array[Node3D] = []
	var image := corps(envergure, reflets, rien)
	for m in reflets:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(1.0, 0.95, 0.75, 0.55)
		m.emission_enabled = false
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return image


## Un mouvement joué une fois, dont le moment fort tombe dans [param dans_s] secondes
## (0 : à sa propre allure). Il ne change que son allure. Sans effet sur les formes simples.
func geste(nom: String, dans_s := 0.0) -> void:
	if _aigle != null:
		_aigle.geste(nom, dans_s)


## Un coup reçu, qui lui prend [param part] de sa vie (0 à 1).
func encaisser(part: float) -> void:
	if _aigle != null:
		_aigle.encaisser(part)


## Il est cloué au sol, [param hauteur] mètres plus bas qu'à l'instant : on le voit tomber.
func lacher(hauteur: float) -> void:
	if _aigle != null:
		_aigle.lacher(hauteur)


## Il s'en va tout de suite. L'aigle, lui, laisse son corps se consumer là où il était :
## « tombe » (sa vie est finie) ou « echappe » (il s'arrache du piège).
func quitter(comment: String) -> void:
	if _aigle != null and not sous_la_lave and is_visible_in_tree():
		_aigle.reparent(get_parent())
		_aigle.partir(comment)
	queue_free()


# De la braise qui reste derrière lui, d'autant plus longue qu'il va vite.
func _faire_la_trainee(couleur: Color, bord: Color, envergure: float) -> GPUParticles3D:
	var fondu := Gradient.new()
	fondu.set_color(0, Color(couleur.lightened(0.4), 0.9))
	fondu.set_color(1, Color(bord, 0.0))
	var degrade := GradientTexture1D.new()
	degrade.gradient = fondu
	var retrecit := Curve.new()
	retrecit.add_point(Vector2(0.0, 1.0))
	retrecit.add_point(Vector2(1.0, 0.15))
	var tailles := CurveTexture.new()
	tailles.curve = retrecit
	var regles := ParticleProcessMaterial.new()
	regles.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	regles.emission_box_extents = Vector3(envergure * 0.22, 0.2, 0.4)
	regles.gravity = Vector3(0.0, 1.5, 0.0)
	regles.spread = 180.0
	regles.initial_velocity_min = 0.2
	regles.initial_velocity_max = 1.4
	regles.scale_min = 0.5
	regles.scale_max = 1.3
	regles.scale_curve = tailles
	regles.color_ramp = degrade
	var langue := QuadMesh.new()
	langue.size = Vector2.ONE * envergure * 0.12
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.vertex_color_use_as_albedo = true
	var rond := GradientTexture2D.new()
	rond.fill = GradientTexture2D.FILL_RADIAL
	rond.fill_from = Vector2(0.5, 0.5)
	rond.fill_to = Vector2(0.5, 0.0)
	rond.gradient = Gradient.new()
	rond.gradient.set_color(0, Color.WHITE)
	rond.gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	matiere.albedo_texture = rond
	langue.material = matiere
	var feu := GPUParticles3D.new()
	feu.process_material = regles
	feu.draw_pass_1 = langue
	feu.amount = 90
	feu.lifetime = 0.55
	feu.local_coords = false
	feu.position.z = envergure * 0.25  # derrière lui
	feu.visibility_aabb = AABB(Vector3.ONE * -60.0, Vector3.ONE * 120.0)
	feu.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return feu


func _colorer(couleur: Color, bord: Color, opacite: float) -> void:
	for n in _matieres.size():
		var m := _matieres[n]
		var teinte := couleur if n == 0 else bord
		m.albedo_color = Color(teinte.darkened(0.5 if n == 0 else 0.3), opacite)
		m.emission = teinte
		m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if opacite >= 1.0 \
			else BaseMaterial3D.TRANSPARENCY_ALPHA
	((_lueur.mesh as PlaneMesh).material as ShaderMaterial).set_shader_parameter("couleur", couleur)


func _process(delta: float) -> void:
	if _corps == null:
		return
	_temps += delta
	var vite := clampf(_allure.length() / 24.0, 0.0, 1.0)
	_bat += delta * lerpf(5.0, 15.0, vite)
	var battement := sin(_bat) * lerpf(0.45, 0.8, vite)
	if pose == Pose.FLECHE:
		battement = -0.9
	elif pose == Pose.A_TERRE:
		battement = -0.35 + sin(_temps * 11.0) * 0.06
	elif pose == Pose.SONNE:
		battement = 0.5 + sin(_temps * 13.0) * 0.25
	var roule := 0.0
	var pique := 0.0
	if pose == Pose.SONNE:
		roule = sin(_temps * 4.5) * 0.45
	elif pose != Pose.A_TERRE:
		roule = _penche
		pique = clampf(_allure.y * 0.05, -0.7, 0.7)
	_corps.rotation.z = lerp_angle(_corps.rotation.z, roule, clampf(8.0 * delta, 0.0, 1.0))
	_corps.rotation.x = lerp_angle(_corps.rotation.x, pique, clampf(8.0 * delta, 0.0, 1.0))
	if _aigle != null:
		_aigle.vivre(delta, pose, _allure, sous_la_lave)
	else:
		_trainee.emitting = not sous_la_lave and pose != Pose.A_TERRE and _allure.length() > 3.0
		_trainee.amount_ratio = lerpf(0.25, 1.0, vite)
	for i in _ailes.size():
		_ailes[i].rotation.z = lerp_angle(_ailes[i].rotation.z,
			battement if i == 0 else -battement, clampf(12.0 * delta, 0.0, 1.0))
	_corps.visible = not sous_la_lave
	_lueur.visible = sous_la_lave and visible
	_reflet.visible = a_un_reflet and not sous_la_lave and pose != Pose.A_TERRE and visible
	_placer_au_sol()


# Sa vitesse et ses virages, mesurés sur ce qu'il fait vraiment. Reposé ailleurs d'un
# coup, il n'a pas « volé » jusque-là.
func _physics_process(delta: float) -> void:
	var ici := global_position
	var fait := (ici - _avant) / delta if _avant != Vector3.INF else Vector3.ZERO
	_avant = ici
	if fait.length() > 200.0:
		fait = Vector3.ZERO
	var a_plat := Vector2(fait.x, fait.z)
	var mene := Vector2(_allure.x, _allure.z)
	var virage := mene.angle_to(a_plat) if a_plat.length() > 2.0 and mene.length() > 2.0 else 0.0
	_penche = lerpf(_penche, clampf(-virage * 9.0, -1.0, 1.0), clampf(6.0 * delta, 0.0, 1.0))
	_allure = _allure.lerp(fait, clampf(10.0 * delta, 0.0, 1.0))


func _placer_au_sol() -> void:
	var parent := get_parent() as Node3D
	var haut := (parent.global_position.y if parent != null else 0.0) + surface
	var ici := global_position
	_lueur.global_position = Vector3(ici.x, haut - 0.05, ici.z)
	_reflet.global_transform = Transform3D(
		global_basis.scaled(Vector3(1.0, 0.01, 1.0)), Vector3(ici.x, haut + 0.05, ici.z))


## Regarde vers [param direction] (à plat).
func se_tourner(direction: Vector3) -> void:
	if Vector2(direction.x, direction.z).length() > 0.01:
		global_basis = Basis.looking_at(Vector3(direction.x, 0.0, direction.z).normalized())


# Le bec vers -Z. Deux pivots pour les ailes. Deux matières : le duvet, puis les
# longues plumes. Elles brillent peu : c'est la lumière du décor qui donne le relief.
static func corps(envergure: float, matieres: Array[StandardMaterial3D], ailes: Array[Node3D]) -> Node3D:
	var racine := Node3D.new()
	for n in 2:
		var m := StandardMaterial3D.new()
		m.emission_enabled = true
		m.emission_energy_multiplier = 0.1 if n == 0 else 0.25
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		matieres.append(m)
	var duvet := matieres[0]
	var plume := matieres[1]
	var e := envergure / 9.0
	var ventre := CapsuleMesh.new()
	ventre.radius = 0.7 * e
	ventre.height = 3.4 * e
	_maille(racine, ventre, duvet, Vector3.ZERO, Vector3(PI / 2.0, 0.0, 0.0))
	var tete := SphereMesh.new()
	tete.radius = 0.5 * e
	tete.height = 1.0 * e
	_maille(racine, tete, duvet, Vector3(0.0, 0.55, -1.9) * e)
	var bec := CylinderMesh.new()
	bec.top_radius = 0.0
	bec.bottom_radius = 0.22 * e
	bec.height = 0.8 * e
	_maille(racine, bec, plume, Vector3(0.0, 0.5, -2.6) * e, Vector3(-PI / 2.0, 0.0, 0.0))
	# Une huppe, et trois longues plumes de queue.
	for i in 3:
		_maille(racine, _plume(0.22 * e, 1.1 * e), plume, Vector3((i - 1) * 0.2, 1.0, -1.5) * e,
			Vector3(0.9, 0.0, (1 - i) * 0.4))
		_maille(racine, _plume(0.7 * e, 3.6 * e), plume, Vector3((i - 1) * 0.6, 0.0, 3.0) * e,
			Vector3(PI / 2.0, (i - 1) * 0.3, 0.0))
	for cote: float in [1.0, -1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(cote * 0.5, 0.3, -0.4) * e
		racine.add_child(pivot)
		ailes.append(pivot)
		# Le bras de l'aile, à facettes, puis sept plumes en éventail jusqu'au bout.
		var points: Array[Vector3] = [Vector3(0.0, 0.0, -0.3), Vector3(cote * 1.9, 0.25, -1.0),
			Vector3(cote * 3.3, 0.0, -0.4), Vector3(cote * 2.0, -0.1, 0.5), Vector3(0.0, -0.1, 1.2)]
		var facettes := SurfaceTool.new()
		facettes.begin(Mesh.PRIMITIVE_TRIANGLES)
		facettes.set_smooth_group(-1)
		for n: int in [0, 1, 4, 1, 3, 4, 1, 2, 3]:
			facettes.add_vertex(points[n] * e)
		facettes.generate_normals()
		_maille(pivot, facettes.commit(), duvet, Vector3.ZERO)
		for n in 7:
			var part := n / 6.0
			var angle := cote * lerpf(0.05, 1.25, part)
			var longueur := lerpf(1.2, 1.7, part)
			var racine_plume := Vector3(cote * lerpf(0.4, 2.8, part), -0.05 * (n % 2), lerpf(0.7, -0.3, part))
			_maille(pivot, _plume(0.62 * e, longueur * e), plume,
				(racine_plume + Vector3(sin(angle), 0.0, cos(angle)) * longueur * 0.5) * e,
				Vector3(PI / 2.0, angle, 0.25 if n % 2 == 0 else -0.25))
	return racine


static func _plume(largeur: float, longueur: float) -> PrismMesh:
	var forme := PrismMesh.new()
	forme.size = Vector3(largeur, longueur, largeur * 0.14)
	return forme


static func _maille(parent: Node3D, forme: Mesh, matiere: Material, place: Vector3,
		tour := Vector3.ZERO) -> void:
	var visuel := MeshInstance3D.new()
	visuel.mesh = forme
	visuel.material_override = matiere
	visuel.position = place
	visuel.rotation = tour
	visuel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(visuel)
