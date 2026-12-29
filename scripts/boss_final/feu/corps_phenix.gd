extends Node3D
## =============================================================================
## corps_phenix.gd — L'aigle brûlé : le corps du Phénix, ses braises et ses gestes
## =============================================================================
## Système « phenix_aigle » (carte d'essai). phenix.gd le place et l'incline ; ici, il vit :
##   vivre()    : à chaque image, sa pose et sa vraie vitesse choisissent s'il bat des
##                ailes, plane, pique, tangue ou reste cloué au sol ;
##   geste()    : un mouvement joué une fois (« souffle », « frappe », « renait »...) ;
##   encaisser(): un coup reçu le secoue ;
##   partir()   : il se consume, puis disparaît.
## Rien ici ne touche au combat. Réglages et gestes : data/boss_final/corps_phenix.json ;
## les gestes sont préparés par outils/gestes_phenix.gd.

const Phenix := preload("res://scripts/boss_final/feu/phenix.gd")
const PLUMES := preload("res://scripts/boss_final/feu/plumes_brulees.gdshader")
const PLUMES_FANTOME := preload("res://scripts/boss_final/feu/plumes_fantome.gdshader")
const REFLET := preload("res://scripts/boss_final/feu/reflet_de_braise.gdshader")

var _fiche: Dictionary = ReglagesBossFinal.lire("corps_phenix")
var _envergure := 9.0
var _tenue: Node3D        # il se redresse et tressaute, sans toucher à sa vraie place
var _modele: Node3D
var _squelette: Skeleton3D
var _peau: MeshInstance3D
var _lecteur: AnimationPlayer
var _matiere: ShaderMaterial
var _etincelles: GPUParticles3D
var _bec: GPUParticles3D
var _geste := ""
var _impact := -1.0       # secondes avant le moment fort du geste en cours
var _pose := Phenix.Pose.PLANE
var _vol := 0.0           # où il en est : il bat des ailes, puis il plane
var _haut := 0.0          # ce qu'il lui reste à tomber, en mètres
var _tombe := 0.0         # secondes depuis le début de sa chute
var _debout := 0.0        # de combien il se redresse, sur place
var _elan := Vector2.ZERO
var _recul := Vector2.ZERO
var _sursaut := 0.0       # secondes avant qu'un coup le fasse encore sursauter
var _attise := 0.0
var _part := ""           # « tombe » ou « echappe » : il quitte le combat
var _reste := 0.0
var _descend := 0.0       # sa vitesse, quand il tombe mort du ciel
# Le sien : tirer dans le hasard du jeu changerait le combat selon le corps affiché.
var _hasard := RandomNumberGenerator.new()


func preparer(envergure: float, couleur: Color, bord: Color, opacite: float) -> void:
	_envergure = envergure
	_tenue = Node3D.new()
	add_child(_tenue)
	_modele = (load(_fiche["modele"]) as PackedScene).instantiate()
	var centre: Array = _fiche["centre"]
	var echelle := envergure * float(_fiche["taille"])
	var du_modele := echelle / float(_fiche["envergure_du_modele"])
	_modele.scale = Vector3.ONE * du_modele
	_modele.position = -Vector3(centre[0], centre[1], centre[2]) * echelle
	_tenue.add_child(_modele)
	_squelette = _modele.find_children("*", "Skeleton3D", true, false)[0]
	_peau = _modele.find_children("*", "MeshInstance3D", true, false)[0]
	porter_une_ombre(opacite >= 1.0)
	var d_origine: BaseMaterial3D = _peau.mesh.surface_get_material(0)
	_matiere = ShaderMaterial.new()
	_matiere.shader = PLUMES if opacite >= 1.0 else PLUMES_FANTOME
	_matiere.set_shader_parameter("plumage", d_origine.albedo_texture)
	_matiere.set_shader_parameter("braises", d_origine.emission_texture)
	_matiere.set_shader_parameter("couleur", couleur)
	_matiere.set_shader_parameter("bord", bord)
	_matiere.set_shader_parameter("force", float(_fiche["force_des_braises"]))
	_matiere.set_shader_parameter("opacite", opacite)
	_peau.set_surface_override_material(0, _matiere)
	_lecteur = _modele.find_children("*", "AnimationPlayer", true, false)[0]
	_lecteur.add_animation_library("gestes", load(_fiche["gestes_prets"]))
	_etincelles = _faire_les_etincelles(couleur, bord, 110, 0.9)
	(_etincelles.process_material as ParticleProcessMaterial).emission_box_extents = Vector3(0.36, 0.03, 0.12) * envergure
	_tenue.add_child(_etincelles)
	var attache := BoneAttachment3D.new()
	attache.bone_name = _fiche["attaches"]["bec"]["os"]
	_squelette.add_child(attache)
	_bec = _faire_les_etincelles(couleur, bord, 70, 0.6)
	_bec.one_shot = true
	_bec.emitting = false
	_bec.explosiveness = 0.35
	var jet: ParticleProcessMaterial = _bec.process_material
	jet.emission_box_extents = Vector3.ONE * 0.01 * envergure
	jet.direction = Vector3.FORWARD
	jet.spread = 16.0
	jet.initial_velocity_min = envergure * 0.5
	jet.initial_velocity_max = envergure * 1.1
	_bec.top_level = true
	attache.add_child(_bec)
	_jouer("plane")


## Son reflet : une lueur sans forme, plus large que longue. phenix.gd la tient sur la lave.
func reflet() -> Node3D:
	var braise := ShaderMaterial.new()
	braise.shader = REFLET
	for nom in ["couleur", "bord"]:
		braise.set_shader_parameter(nom, _matiere.get_shader_parameter(nom))
	for nom in ["force", "battements_s"]:
		braise.set_shader_parameter(nom, float(_fiche["reflet"][nom]))
	var plan := PlaneMesh.new()
	plan.size = Vector2(_fiche["reflet"]["large"], _fiche["reflet"]["long"]) * _envergure
	plan.material = braise
	var tache := MeshInstance3D.new()
	tache.mesh = plan
	tache.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return tache


## Le vrai porte une ombre ; ses mirages et son fantôme, non.
func porter_une_ombre(oui: bool) -> void:
	_peau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if oui else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## [param allure] : sa vitesse, en m/s.
func vivre(delta: float, pose: int, allure: Vector3, sous_la_lave: bool) -> void:
	if pose != _pose:
		_changer_de_pose(pose)
	var vol: Dictionary = _fiche["vol"]
	var vite := Vector2(allure.x, allure.z).length()
	var part := clampf(allure.length() / float(vol["vite_m_s"]), 0.0, 1.0)
	if _geste == "" or _geste_presque_fini():
		_geste = ""
		_jouer(_de_fond(delta, vite, allure.y, part))
	if _impact > 0.0:
		_impact -= delta
		if _impact <= 0.0:
			_lecteur.speed_scale = 1.0
			if _geste == "souffle":
				_attise = 1.0
				_bec.global_transform = Transform3D(global_basis.orthonormalized(), _place_du_bec())
				_bec.restart()
	# Presque sur place, il se redresse et bat des ailes ; lancé, il s'allonge.
	var lent := 0.0
	if pose == Phenix.Pose.PLANE and _geste == "":
		lent = 1.0 - clampf(vite / float(vol["surplace_m_s"]), 0.0, 1.0)
	var debout := deg_to_rad(float(vol["surplace_deg"])) * lent
	var ressort: Dictionary = _fiche["coup_recu"]
	var pas := minf(delta, 0.05)  # après un à-coup du jeu, le ressort ne s'emballe pas
	_elan += (-_recul * float(ressort["raideur"]) - _elan * float(ressort["frein"])) * pas
	_recul += _elan * pas
	_sursaut -= delta
	_debout = lerpf(_debout, debout, clampf(4.0 * delta, 0.0, 1.0))
	_tenue.rotation.x = _debout + _recul.x
	_tenue.rotation.z = _recul.y
	_tenue.position.y = _tomber(delta) if _pose == Phenix.Pose.A_TERRE else move_toward(_tenue.position.y, 0.0, 3.0 * delta)
	_attise = move_toward(_attise, 0.0, delta * 1.6)
	_matiere.set_shader_parameter("attise", 1.0 + _attise)
	_etincelles.emitting = not sous_la_lave
	_etincelles.amount_ratio = clampf(0.25 + part + _attise * 0.5, 0.0, 1.0)


# Un peu avant la fin : le geste suivant se fond ainsi dans celui-ci, sans à-coup.
func _geste_presque_fini() -> bool:
	return not _lecteur.is_playing() \
		or _lecteur.current_animation_position >= _lecteur.current_animation_length - 0.2


func _changer_de_pose(pose: int) -> void:
	_pose = pose as Phenix.Pose
	_geste = ""
	_impact = -1.0
	if _pose == Phenix.Pose.A_TERRE:
		geste("chute")


# Ce qu'il fait quand rien ne l'occupe.
func _de_fond(delta: float, vite: float, monte: float, part: float) -> String:
	match _pose:
		Phenix.Pose.FLECHE:
			return "pique"
		Phenix.Pose.SONNE:
			return "sonne"
		Phenix.Pose.A_TERRE:
			return "a_terre"
	var vol: Dictionary = _fiche["vol"]
	var cadence := lerpf(vol["bat_par_s"][0], vol["bat_par_s"][1], part)
	var bat_s := float(vol["battements"]) / cadence
	_vol = fposmod(_vol + delta, bat_s + float(vol["plane_s"]))
	if vite < float(vol["surplace_m_s"]) or monte > float(vol["grimpe_m_s"]):
		_vol = 0.0
	if _vol > bat_s:
		return "plane"
	_lecteur.speed_scale = cadence
	return "bat"


func _jouer(nom: String) -> void:
	if nom != "bat":
		_lecteur.speed_scale = 1.0
	if _lecteur.current_animation != "gestes/" + nom:
		_lecteur.play("gestes/" + nom, float(_fiche["gestes"][nom]["fondu_s"]))


## [param dans_s] : son moment fort tombe dans tant de secondes ; 0, à sa propre allure.
func geste(nom: String, dans_s := 0.0) -> void:
	var reglage: Dictionary = _fiche["gestes"][nom]
	_geste = nom
	if _lecteur.current_animation == "gestes/" + nom:
		_lecteur.seek(0.0)
	else:
		_lecteur.play("gestes/" + nom, float(reglage["fondu_s"]))
	_impact = float(reglage.get("impact_s", -1.0))
	_lecteur.speed_scale = 1.0
	if dans_s > 0.0 and _impact > 0.0:
		_lecteur.speed_scale = _impact / dans_s
		_impact = dans_s


## Il était à [param hauteur] mètres au-dessus de là où il est cloué maintenant.
func lacher(hauteur: float) -> void:
	_haut = maxf(hauteur, 0.0)
	_tombe = 0.0


# Il tombe de plus en plus vite, et touche le sol au moment fort de sa chute.
func _tomber(delta: float) -> float:
	_tombe += delta
	var part := minf(_tombe / float(_fiche["gestes"]["chute"]["impact_s"]), 1.0)
	return _haut * (1.0 - part * part) + float(_fiche["a_terre_m"]) * part


## [param part] : la part de sa vie que ce coup lui prend.
func encaisser(part: float) -> void:
	var reglage: Dictionary = _fiche["coup_recu"]
	var fort := clampf(part / float(reglage["part_forte"]), 0.25, 1.0)
	_elan += Vector2(1.0, _hasard.randf_range(-1.0, 1.0)) * deg_to_rad(float(reglage["deg"])) * fort * sqrt(float(reglage["raideur"]))
	_attise = maxf(_attise, 0.5 * fort)
	if _sursaut <= 0.0 and _geste == "" and _pose in [Phenix.Pose.PLANE, Phenix.Pose.A_TERRE]:
		_sursaut = float(reglage["entre_s"])
		geste("touche")


## Il quitte le combat : « tombe » (sa vie est finie) ou « echappe » (il s'arrache du sol).
## Il continue seul, le temps de se consumer.
func partir(comment: String) -> void:
	_part = comment
	_reste = float(_fiche["depart"][comment + "_s"])
	_attise = 0.6
	if comment == "tombe":
		geste("tombe")
	else:
		_geste = ""
		_lecteur.play("gestes/bat", 0.1)
		_lecteur.speed_scale = float(_fiche["vol"]["bat_par_s"][1]) * 1.4


func _process(delta: float) -> void:
	if _part == "":
		return
	_reste -= delta
	var fini := 1.0 - _reste / float(_fiche["depart"][_part + "_s"])
	if _part == "echappe":
		position.y += float(_fiche["depart"]["echappe_m_s"]) * delta
	elif position.y > float(_fiche["depart"]["sol_m"]):
		_descend += 20.0 * delta
		position.y = maxf(position.y - _descend * delta, float(_fiche["depart"]["sol_m"]))
	_matiere.set_shader_parameter("consume", smoothstep(0.25, 1.0, fini))
	if _reste <= 0.0:
		_etincelles.emitting = false
		_peau.visible = false
	if _reste <= -_etincelles.lifetime:
		queue_free()


func _place_du_bec() -> Vector3:
	var attache: Dictionary = _fiche["attaches"]["bec"]
	var os := _squelette.global_transform * _squelette.get_bone_global_pose(_squelette.find_bone(attache["os"]))
	return os.origin + global_basis.orthonormalized() * Vector3(attache["droite"], attache["haut"], -float(attache["devant"])) * _envergure


# Des braises fines, étirées par leur vitesse, qui rougissent et s'éteignent.
func _faire_les_etincelles(couleur: Color, bord: Color, nombre: int, duree: float) -> GPUParticles3D:
	var fondu := Gradient.new()
	fondu.set_color(0, couleur.lightened(0.35))
	fondu.add_point(0.45, bord)
	fondu.set_color(fondu.get_point_count() - 1, Color(bord.darkened(0.6), 0.0))
	var degrade := GradientTexture1D.new()
	degrade.gradient = fondu
	var regles := ParticleProcessMaterial.new()
	regles.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	regles.gravity = Vector3(0.0, 1.2, 0.0)
	regles.spread = 180.0
	regles.initial_velocity_min = 0.3
	regles.initial_velocity_max = 1.8
	regles.scale_min = 0.4
	regles.scale_max = 1.2
	regles.turbulence_enabled = true
	regles.turbulence_noise_strength = 1.2
	regles.turbulence_noise_scale = 3.0
	regles.color_ramp = degrade
	var grain := QuadMesh.new()
	grain.size = Vector2(0.006, 0.02) * _envergure
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = _grain()
	grain.material = matiere
	var feu := GPUParticles3D.new()
	feu.process_material = regles
	feu.draw_pass_1 = grain
	feu.amount = nombre
	feu.lifetime = duree
	feu.local_coords = false
	feu.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	feu.visibility_aabb = AABB(Vector3.ONE * -40.0, Vector3.ONE * 80.0)
	feu.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return feu


# Une braise : un point chaud qui fond vers son bord. Le grain, étiré, en fait une goutte de feu.
static func _grain() -> Texture2D:
	var fondu := Gradient.new()
	fondu.set_color(0, Color.WHITE)
	fondu.add_point(0.35, Color(1.0, 1.0, 1.0, 0.85))
	fondu.set_color(fondu.get_point_count() - 1, Color(1.0, 1.0, 1.0, 0.0))
	var rond := GradientTexture2D.new()
	rond.width = 32
	rond.height = 32
	rond.fill = GradientTexture2D.FILL_RADIAL
	rond.fill_from = Vector2(0.5, 0.5)
	rond.fill_to = Vector2(1.0, 0.5)
	rond.gradient = fondu
	return rond
