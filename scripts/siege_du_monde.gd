extends Node3D
## =============================================================================
## siege_du_monde.gd — Le grand siège vient tout seul, que le héros y aille ou non
## =============================================================================
## Sur la carte d'essai, à l'heure de horloge_du_monde.gd. Rien à l'écran : une cendre froide
## tombe du ciel, de plus en plus serrée, une lueur bleue monte au nord, et un messager attend devant la porte du château. Le
## suivre, c'est partir avec sa partie (Sauvegarde.partir_en_visite()) : avant l'assaut, le
## siège l'attend ; après, il arrive en retard, la nuit déjà commencée (nuit.gd, entrer_a()).
##
## La nuit se joue aussi sans lui. Les feux d'alarme allumés quand l'assaut commence disent ce
## qu'il en reste : les morts qui passent frappent le château (chateau_frappe.gd), et cela se
## répare comme le reste. S'il y va et la tient, rien ne passe. Un jeu coupé net ne compte pas :
## la nuit reprend sans lui, là où elle en était.
## Réglages : data/horloge_du_monde.json, clé « siege ».

const Horloge := preload("res://scripts/horloge_du_monde.gd")
const ChateauFrappe := preload("res://scripts/chateau_frappe.gd")
const Defenseur := preload("res://scripts/grand_siege/defenseur.gd")
const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const Feux := preload("res://scripts/lieux/feux/feux.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const ID := "grand_siege"
const SYSTEME := "siege_du_monde"
const CARTE := "grand_siege"
const HAUT_M := 60.0  # plus haut que tout relief, pour chercher le sol

var reglages: Dictionary = Catalogue.reglages_horloge()["siege"]
var messager: Node3D

var _horloge: Node
var _garde: Dictionary
var _lueur: MeshInstance3D
var _cendre: GPUParticles3D
var _a_l_abri := false


func _init() -> void:
	name = "SiegeDuMonde"


func _ready() -> void:
	_horloge = Horloge.de(self)
	# Le sol n'a sa collision qu'après une image de physique.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	_garde = _horloge.garde(ID)
	_horloge.signes_commencent.connect(func(id: String, _rang: int) -> void:
		if id == ID:
			_garde.clear()  # ce qui ne valait que pour la nuit d'avant
			_montrer())
	_horloge.est_la.connect(func(id: String, _rang: int) -> void:
		if id == ID:
			_commencer())
	_horloge.pas.connect(_sur_pas)
	_horloge.fini.connect(func(id: String, _rang: int) -> void:
		if id == ID:
			_ranger())
	Commandes.ajouter("siege", "fait commencer les signes du grand siège, le vrai : ton héros y joue sa vie",
		func(_mots: PackedStringArray) -> String:
			var refus: String = _horloge.appeler(ID)
			return refus if refus != "" else "Une cendre froide se met à tomber. Un messager t'attend devant la porte du château.")
	_reprendre()


func _exit_tree() -> void:
	Commandes.oublier("siege")


# La partie rouverte, ou le héros de retour du siège.
func _reprendre() -> void:
	if _horloge.etat(ID) == Horloge.ATTENTE:
		return
	var fin: String = _garde.get("resultat", "")
	if fin != "":
		_noter("il en revient : nuit %s" % fin)
		_finir_la_nuit(0 if fin == "tenue" else _coups_sans_lui())
		return
	_montrer()


# --- Les signes ------------------------------------------------------------------------

func _montrer() -> void:
	if _lueur != null:
		return
	_lueur = _une_lueur()
	_cendre = _une_cendre()
	_appeler_le_messager()
	_eclairer()
	_noter("une cendre froide tombe, une lueur monte au nord, un messager attend")


func _une_lueur() -> MeshInstance3D:
	var l: Dictionary = reglages["lueur"]
	var forme := QuadMesh.new()
	forme.size = Vector2(l["large_m"], l["haut_m"])
	forme.center_offset.y = forme.size.y * 0.42
	var matiere := ShaderMaterial.new()
	matiere.shader = preload("res://scripts/lueur_lointaine.gdshader")
	matiere.set_shader_parameter("teinte", Color(l["teinte"]))
	matiere.set_shader_parameter("coeur", Color(l["coeur"]))
	var vue := MeshInstance3D.new()
	vue.name = "LueurDuNord"
	vue.mesh = forme
	vue.material_override = matiere
	vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vue.custom_aabb = AABB(Vector3(-forme.size.x, -5.0, -forme.size.x), Vector3(forme.size.x * 2.0, forme.size.y + 5.0, forme.size.x * 2.0))
	vue.position = Vector3(l["ou"][0], l["ou"][1], l["ou"][2])
	add_child(vue)
	return vue


# De plus en plus claire pendant les signes, puis pleine toute la nuit.
func _eclairer() -> void:
	if _lueur == null:
		return
	var signes := float(_horloge.reglages["evenements"][ID]["signes_s"])
	var part := 1.0 if _horloge.etat(ID) == Horloge.LA else clampf(_horloge.depuis(ID) / signes, 0.0, 1.0)
	(_lueur.material_override as ShaderMaterial).set_shader_parameter("force", lerpf(0.15, 1.0, part))
	_cendre.amount_ratio = lerpf(float(reglages["cendre"]["au_debut"]), 1.0, part)
	# Sous un toit, rien ne tombe.
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var ici := camera.global_position
		_a_l_abri = not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ici, ici + Vector3.UP * 14.0, 1)).is_empty()
	_cendre.emitting = not _a_l_abri


# Elle se voit de partout, en forêt comme au château : elle tombe autour de l'œil.
func _une_cendre() -> GPUParticles3D:
	var c: Dictionary = reglages["cendre"]
	var chute := ParticleProcessMaterial.new()
	chute.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	chute.emission_box_extents = Vector3(11.0, 1.0, 11.0)
	chute.direction = Vector3(0.35, -1.0, 0.15)
	chute.spread = 14.0
	chute.initial_velocity_min = 0.9
	chute.initial_velocity_max = 1.7
	chute.gravity = Vector3.ZERO
	chute.turbulence_enabled = false
	chute.scale_min = 0.5
	chute.scale_max = 1.6
	chute.angle_max = 360.0
	var grain := QuadMesh.new()
	grain.size = Vector2.ONE * float(c["grain_m"])
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = Color(c["couleur"])
	matiere.albedo_texture = _un_flocon()
	grain.material = matiere
	var vue := GPUParticles3D.new()
	vue.name = "CendreFroide"
	vue.amount = int(c["grains"])
	vue.lifetime = 8.0
	vue.preprocess = 6.0
	vue.local_coords = false
	vue.process_material = chute
	vue.draw_pass_1 = grain
	vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vue.visibility_aabb = AABB(Vector3(-24, -16, -24), Vector3(48, 20, 48))
	add_child(vue)
	return vue


# Rond et fondu sur ses bords : un grain carré passerait pour une étoile.
static func _un_flocon() -> GradientTexture2D:
	var fondu := Gradient.new()
	fondu.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	fondu.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.75), Color(1, 1, 1, 0)])
	var image := GradientTexture2D.new()
	image.gradient = fondu
	image.width = 32
	image.height = 32
	image.fill = GradientTexture2D.FILL_RADIAL
	image.fill_from = Vector2(0.5, 0.5)
	image.fill_to = Vector2(1.0, 0.5)
	return image


func _process(_delta: float) -> void:
	if _cendre == null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		_cendre.global_position = camera.global_position + Vector3.UP * 7.0


func _appeler_le_messager() -> void:
	var fiche: Dictionary = reglages["messager"]
	var pres := get_tree().current_scene.get_node_or_null(NodePath(fiche["noeud"])) as Node3D
	if pres == null:
		push_warning("siege_du_monde.gd : %s n'est pas sur cette carte" % fiche["noeud"])
		return
	messager = Node3D.new()
	messager.name = "Messager"
	messager.position = _au_sol(pres.global_position + Vector3(fiche["decale"][0], 0.0, fiche["decale"][1]))
	messager.rotation_degrees.y = float(fiche["angle"])
	add_child(messager)
	Defenseur.un_garde(messager)
	ZoneACliquer.poser(messager, Vector3(1.6, 2.0, 1.6), 3.5, _ce_qu_il_dit, _partir)


func _ce_qu_il_dit() -> String:
	return "le suivre au Verrou" if _horloge.etat(ID) != Horloge.ATTENTE and not get_node("/root/Sauvegarde").quitter_tue else ""


func _au_sol(ici: Vector3) -> Vector3:
	var touche := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(ici.x, HAUT_M, ici.z), Vector3(ici.x, -HAUT_M, ici.z), 1))
	return touche["position"] if not touche.is_empty() else ici


# --- Y aller ---------------------------------------------------------------------------

func _partir() -> bool:
	# Lu par la nuit, à l'ouverture de l'autre carte : elle a déjà commencé, ou non.
	_garde["entree_s"] = _horloge.depuis(ID) + float(reglages["attente_s"]) if _horloge.etat(ID) == Horloge.LA else 0.0
	var debug := get_node("/root/Debug")  # partir quitte la carte sur-le-champ
	if not get_node("/root/Sauvegarde").partir_en_visite(CARTE):
		return false
	debug.noter("siege", "il suit le messager, à %d s de la nuit" % roundi(_garde["entree_s"]))
	return true


# --- Sans lui --------------------------------------------------------------------------

func _commencer() -> void:
	_garde["feux"] = _feux_allumes()
	_garde["coups"] = 0
	_montrer()
	_noter("l'assaut commence sans lui, %d feu(x) d'alarme brûlent" % _garde["feux"])


func _feux_allumes() -> int:
	return int(Feux.resultat_dans({"partie": {"lieux": get_node("/root/Sauvegarde").lieux}})["feux"])


## Combien de coups le château reçoit d'une nuit jouée sans le héros.
func _coups_sans_lui() -> int:
	var coups := 0
	for ligne: Dictionary in reglages["sans_lui"]:
		if int(_garde.get("feux", _feux_allumes())) >= int(ligne["feux_au_moins"]):
			coups = int(ligne["coups"])
	return coups


# Les coups tombent au fil de la seconde moitié de la nuit, pas tous à la fin.
func _sur_pas(_secondes: float) -> void:
	_eclairer()
	if _horloge.etat(ID) != Horloge.LA:
		return
	var dure := float(_horloge.reglages["evenements"][ID]["reste_s"])
	var part: float = _horloge.depuis(ID) / dure
	var voulus := floori(_coups_sans_lui() * clampf(part * 2.0 - 1.0, 0.0, 1.0))
	_frapper(voulus - int(_garde.get("coups", 0)))
	if part >= 1.0:
		_finir_la_nuit(_coups_sans_lui())


func _frapper(combien: int) -> void:
	if combien <= 0:
		return
	var l: Array = reglages["lueur"]["ou"]
	_garde["coups"] = int(_garde.get("coups", 0)) + combien
	var touche := ChateauFrappe.frapper(get_tree(), Vector3(l[0], 0.0, l[2]), combien)
	_noter("des morts ont passé le mur : %d coup(s) au château, %s" % [combien, touche if touche != "" else "tout est déjà à terre"])


## [param coups] : ce que le château doit avoir reçu en tout quand la nuit finit.
func _finir_la_nuit(coups: int) -> void:
	_frapper(coups - int(_garde.get("coups", 0)))
	_noter("la nuit est finie, %d coup(s) au château" % int(_garde.get("coups", 0)))
	_horloge.finir(ID)


# Fini, ou arrêté par /stop : plus rien n'en reste ici.
func _ranger() -> void:
	for vue: Node in [_lueur, _cendre, messager]:
		if vue != null:
			vue.queue_free()
	_lueur = null
	_cendre = null
	messager = null


func _noter(quoi: String) -> void:
	get_node("/root/Debug").noter("siege", quoi)
