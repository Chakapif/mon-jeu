extends Node3D
## =============================================================================
## corps_duelliste.gd — Le corps que l'on voit du chevalier du pont
## =============================================================================
## Seulement son allure : ni vie, ni coup. Celui qui se bat (duelliste.gd) lui dit :
##     corps.jouer("taille", 0.9)   lève l'épée, la retient, et l'abat dans 0,9 s pile
##     corps.briller(couleur, 1.0)  la lame prend la couleur de ce qu'il faut faire
##     corps.rester(1.6)            le geste reste où il en est : l'épée est prise dans la pierre
##     corps.marquer(0.66)          ses défaites se voient : fer fendu, braise, yeux, fumée
## Il regarde vers +Z. Réglages : corps_duelliste.json ; gestes : outils/recopier_gestes.gd.
## Même façon de jouer un coup que le corps du Sorcier (boss_final/sorcier/corps_sorcier.gd).

const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const LAME := preload("res://scripts/lieux/lame_duel.gdshader")
const MARQUES := preload("res://scripts/lieux/marques_duel.gdshader")
const DOUCE := preload("res://scripts/particule_douce.gdshader")
const FUMEE := preload("res://assets/effets/particules/smoke_07.png")
const JAMBES := ["hips", "upperleg.l", "lowerleg.l", "foot.l", "toes.l", "upperleg.r", "lowerleg.r", "foot.r", "toes.r"]
const FONDU := 0.14         # secondes entre deux gestes
const RETENUE := 0.05       # l'épée levée bouge à peine, le temps que le coup parte
const TROP_VITE := 30.0     # m/s : au-delà il n'a pas marché, il a changé de place
const VU_M := 130.0         # plus loin, il ne se dessine plus
const ALLURE := 0.4         # m/s : à partir de là, il marche
## Ce que la cape ne traverse pas : [os, os, rayon].
const CORPS := [["hips", "head", 0.21], ["upperleg.l", "lowerleg.l", 0.16], ["upperleg.r", "lowerleg.r", 0.16],
	["lowerleg.l", "foot.l", 0.1], ["lowerleg.r", "foot.r", 0.1]]

var _ombre_simple: MeshInstance3D  # de loin, à la place de la sienne
var fiche: Dictionary = LieuVivant.lire("corps_duelliste")

var _gestes: AnimationLibrary
var _arbre: AnimationTree
var _corps: Skeleton3D
var _cape: SpringBoneSimulator3D
var _repere: Node3D          # l'endroit d'où Godot calcule la cape
var _lame: ShaderMaterial
var _epee: MeshInstance3D
var _marques: ShaderMaterial
var _fumee: CPUParticles3D
var _main := -1
var _bout: Vector3           # la pointe de l'épée, dans le repère de la main
var _garde: Vector3          # et le bas de la lame

var _geste := "attente"
var _fait := 0.0             # secondes du geste déjà jouées
var _depuis := 0.0           # secondes depuis son début
var _coup_dans := 0.0        # secondes entre son début et le coup ; 0 : à son rythme
var _tenue := -1.0           # il s'arrête à cette part ; moins de 0 : jamais
var _reste := 0.0            # secondes encore figé
var _au_repos := "attente"   # ce qu'il fait quand il ne fait rien
var _marche := 0.0           # 0 : immobile, 1 : il marche
var _recule := false
var _avant: Vector3


func _ready() -> void:
	var modele: Node3D = (load(fiche["modele"]) as PackedScene).instantiate()
	add_child(modele)
	modele.scale = Vector3.ONE * float(fiche["taille_m"]) / float(fiche["hauteur_m"])
	_corps = modele.find_children("*", "Skeleton3D", true, false)[0]
	_gestes = load(fiche["gestes_prets"])
	_habiller(modele)
	_assouplir_la_cape(modele)
	_animer(modele)
	_avant = global_position
	_reposer_la_cape()
	_preparer_le_loin()


# --- Ce qu'on lui demande ---------------------------------------------------------

## Un geste de sa fiche. [param coup_dans] : secondes avant que le coup touche ; il garde
## l'arme levée jusque-là. 0 : à son rythme. Fini, il se remet en garde.
func jouer(geste: String, coup_dans := 0.0) -> void:
	_commencer(geste, coup_dans, float(fiche["gestes"][geste].get("tenue", -1.0)))


## Il garde la pose où il est, [param secondes] de temps.
func rester(secondes: float) -> void:
	_reste = secondes


## « attente » : en garde. « repos » : droit, l'épée basse.
func se_tenir(comment: String) -> void:
	_au_repos = comment
	if fiche["gestes"][_geste].get("boucle", false) and _geste != comment:
		_commencer(comment, 0.0, -1.0)


## Il laisse son épée derrière lui.
func poser_l_epee() -> void:
	_epee.visible = false


func briller(couleur: Color, force: float) -> void:
	_lame.set_shader_parameter("couleur", couleur)
	_lame.set_shader_parameter("force", force)


## [param part] : de 0 (jamais battu) à 1 (sa dernière rencontre). Il n'est plus le même.
func marquer(part: float) -> void:
	_marques.set_shader_parameter("part", part)
	_fumee.emitting = part > 0.5
	_fumee.visible = _fumee.emitting


## De loin, une ombre simple à la place de la sienne ; plus loin encore, il disparaît.
func alleger(loin: bool) -> void:
	for maille: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if maille == _ombre_simple:
			continue
		maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if loin else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if _ombre_simple != null:
		_ombre_simple.visible = loin


# Sa version lointaine : Godot simplifie déjà ses mailles en s'éloignant (« generate_lods » à
# l'import) ; au-delà de « loin.cache_au_dela_m », il ne se dessine plus. Son ombre simple : un
# cylindre qui ne fait que de l'ombre, allumé par alleger().
func _preparer_le_loin() -> void:
	var loin: Dictionary = fiche["loin"]
	for maille: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		maille.visibility_range_end = float(loin["cache_au_dela_m"])
		maille.visibility_range_end_margin = 10.0
		maille.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	var forme := CylinderMesh.new()
	forme.top_radius = float(loin["ombre_rayon_m"])
	forme.bottom_radius = float(loin["ombre_rayon_m"])
	forme.height = float(fiche["taille_m"])
	forme.radial_segments = 8
	forme.rings = 0
	_ombre_simple = MeshInstance3D.new()
	_ombre_simple.name = "OmbreSimple"
	_ombre_simple.mesh = forme
	_ombre_simple.position = Vector3.UP * float(fiche["taille_m"]) * 0.5
	_ombre_simple.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_ombre_simple.visibility_range_end = float(loin["cache_au_dela_m"])
	_ombre_simple.visible = false
	add_child(_ombre_simple)


## La pointe et la garde de son épée, dans le monde.
func pointe() -> Vector3:
	return _de_la_main(_bout)


func garde() -> Vector3:
	return _de_la_main(_garde)


func geste() -> String:
	return _geste


# --- Les gestes -------------------------------------------------------------------

func _de_la_main(point: Vector3) -> Vector3:
	return _corps.global_transform * (_corps.get_bone_global_pose(_main) * point)


func _longueur(geste_voulu: String) -> float:
	return _gestes.get_animation(geste_voulu).length


func _commencer(geste_voulu: String, coup_dans: float, tenue: float) -> void:
	_geste = geste_voulu
	_fait = 0.0
	_depuis = 0.0
	_reste = 0.0
	_coup_dans = coup_dans
	_tenue = tenue
	_arbre["parameters/gestes/transition_request"] = geste_voulu


func _process(delta: float) -> void:
	_suivre_ses_pas(delta)
	var boucle: bool = fiche["gestes"][_geste].get("boucle", false)
	var vitesse := 1.0 if boucle else _vitesse_du_geste()
	if _reste > 0.0:
		_reste -= delta
		vitesse = 0.0
	_arbre["parameters/tempo/scale"] = vitesse
	_depuis += delta
	_fait += delta * vitesse
	if not boucle and _tenue < 0.0 and _fait >= _longueur(_geste) - FONDU:
		_commencer(_au_repos, 0.0, -1.0)


# À quelle vitesse jouer le geste maintenant.
func _vitesse_du_geste() -> float:
	var ici: Dictionary = fiche["gestes"][_geste]
	var long := _longueur(_geste)
	if _tenue >= 0.0 and _fait >= long * _tenue - 0.02:
		return 0.0
	var vitesse := float(ici.get("vitesse", 1.0))
	if _coup_dans <= 0.0 or not ici.has("impact") or _fait >= long * float(ici["impact"]):
		return vitesse
	var au_coup := long * float(ici["impact"])
	var reste := maxf(_coup_dans - _depuis, 0.001)
	if au_coup - _fait >= reste * vitesse:
		return (au_coup - _fait) / reste  # pressé : il accélère pour tomber juste
	return vitesse if _fait < long * float(ici["leve"]) else RETENUE


# Il marche s'il avance, quel que soit son geste ; ses jambes vont à sa vitesse.
func _suivre_ses_pas(delta: float) -> void:
	var pas := (global_position - _avant) * Vector3(1, 0, 1)
	_avant = global_position
	if delta <= 0.0:
		return
	var vitesse := pas.length() / delta
	if vitesse > TROP_VITE:
		_reposer_la_cape()
		return
	var marche: bool = vitesse > ALLURE and not fiche["gestes"][_geste].get("jambes", false)
	_marche = move_toward(_marche, 1.0 if marche else 0.0, delta * 6.0)
	if marche:
		var recule := pas.dot(global_basis.z) < -0.2 * pas.length()
		if recule != _recule:
			_recule = recule
			_arbre["parameters/pas/transition_request"] = "recule" if recule else "marche"
		_arbre["parameters/allure/scale"] = clampf(
			vitesse / float(fiche["recule_m_s" if _recule else "marche_m_s"]), 0.5, float(fiche["pas_max"]))
	_arbre["parameters/jambes/blend_amount"] = _marche


# gestes -> tempo -> jambes (il marche : seules ses jambes changent).
func _animer(modele: Node3D) -> void:
	var lecteur := AnimationPlayer.new()
	modele.add_child(lecteur)
	lecteur.add_animation_library("", _gestes)
	var plan := AnimationNodeBlendTree.new()
	var suite := AnimationNodeTransition.new()
	suite.xfade_time = FONDU
	suite.allow_transition_to_self = true
	plan.add_node("gestes", suite)
	var pas := AnimationNodeTransition.new()
	pas.xfade_time = 0.2
	plan.add_node("pas", pas)
	for nom: String in _gestes.get_animation_list():
		var clip := AnimationNodeAnimation.new()
		clip.animation = nom
		plan.add_node(nom, clip)
		var vers := "pas" if nom in ["marche", "recule"] else "gestes"
		var ou := pas if vers == "pas" else suite
		ou.add_input(nom)
		plan.connect_node(vers, ou.get_input_count() - 1, nom)
	plan.add_node("tempo", AnimationNodeTimeScale.new())
	plan.connect_node("tempo", 0, "gestes")
	plan.add_node("allure", AnimationNodeTimeScale.new())
	plan.connect_node("allure", 0, "pas")
	var jambes := AnimationNodeBlend2.new()
	jambes.sync = true
	jambes.filter_enabled = true
	for os: String in JAMBES:
		jambes.set_filter_path(NodePath("%s:%s" % [modele.get_path_to(_corps), os]), true)
	plan.add_node("jambes", jambes)
	plan.connect_node("jambes", 0, "tempo")
	plan.connect_node("jambes", 1, "allure")
	plan.connect_node("output", 0, "jambes")
	_arbre = AnimationTree.new()
	_arbre.tree_root = plan
	modele.add_child(_arbre)
	_arbre.anim_player = _arbre.get_path_to(lecteur)
	_arbre.active = true
	_commencer("attente", 0.0, -1.0)


# --- Son allure -------------------------------------------------------------------

# L'armure garde ses vraies matières, assombries ; la cape devient un drap noir.
func _habiller(modele: Node3D) -> void:
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		maille.visibility_range_end = VU_M
		maille.extra_cull_margin = 2.0  # l'épée et la cape sortent de la boîte du repos
		var matiere := maille.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
		var nom := maille.mesh.surface_get_material(0).resource_name
		var voulue: Dictionary = fiche["matieres"].get(nom, {})
		matiere.albedo_color = Color(voulue.get("teinte", "ffffff"))
		matiere.roughness = float(voulue.get("rugueux", matiere.roughness))
		if voulue.has("metal"):
			matiere.metallic = float(voulue["metal"])
		if voulue.has("arete"):  # les arêtes prennent la lumière : on lit l'armure noire de loin
			matiere.rim_enabled = true
			matiere.rim = float(voulue["arete"])
			matiere.rim_tint = 0.3
		matiere.cull_mode = BaseMaterial3D.CULL_DISABLED if voulue.get("deux_faces", false) else matiere.cull_mode
		maille.set_surface_override_material(0, matiere)
		if nom == "weapons":
			_epee = maille
			_lame = ShaderMaterial.new()
			_lame.shader = LAME
			_lame.set_shader_parameter("force", 0.0)
			maille.material_overlay = _lame
			_mesurer_l_epee(maille)
		elif nom == "paladin":
			_marques = ShaderMaterial.new()
			_marques.shader = MARQUES
			_marques.set_shader_parameter("bruit", _bruit())
			maille.material_overlay = _marques
			# Loin devant ses yeux, seulement : l'arrière du casque n'en a pas.
			_noter_au_repos(maille, func(p: Vector3) -> Vector2: return Vector2(p.x, p.y) if p.z > 0.12 else Vector2(9, 9))
	_fumer()


# Godot donne aux shaders la place du point une fois le corps en mouvement : ce qu'il faut
# savoir de sa place au repos est donc écrit d'avance dans UV2.
static func _noter_au_repos(maille: MeshInstance3D, quoi: Callable) -> void:
	var formes := maille.mesh.surface_get_arrays(0)
	var places := PackedVector2Array()
	for point: Vector3 in formes[Mesh.ARRAY_VERTEX]:
		places.append(quoi.call(point))
	formes[Mesh.ARRAY_TEX_UV2] = places
	var neuve := ArrayMesh.new()
	neuve.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, formes)
	var matiere := maille.get_surface_override_material(0)
	neuve.surface_set_material(0, maille.mesh.surface_get_material(0))
	maille.mesh = neuve
	maille.set_surface_override_material(0, matiere)


static func _bruit() -> NoiseTexture2D:
	var grain := FastNoiseLite.new()
	grain.frequency = 0.012
	grain.fractal_octaves = 4
	var image := NoiseTexture2D.new()
	image.width = 256
	image.height = 256
	image.seamless = true
	image.generate_mipmaps = true
	image.noise = grain
	return image


# Une fumée noire et basse qui quitte ses épaules.
func _fumer() -> void:
	var dos := BoneAttachment3D.new()
	_corps.add_child(dos)
	dos.bone_name = "chest"
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * 0.55
	var matiere := ShaderMaterial.new()
	matiere.shader = DOUCE
	matiere.set_shader_parameter("image", FUMEE)
	carre.material = matiere
	_fumee = CPUParticles3D.new()
	_fumee.mesh = carre
	_fumee.amount = 22
	_fumee.lifetime = 1.9
	_fumee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fumee.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_fumee.emission_box_extents = Vector3(0.3, 0.12, 0.12)
	_fumee.direction = Vector3.UP
	_fumee.spread = 20.0
	_fumee.gravity = Vector3(0.1, 0.25, 0.0)
	_fumee.initial_velocity_min = 0.15
	_fumee.initial_velocity_max = 0.5
	_fumee.angle_max = 360.0
	_fumee.scale_amount_min = 0.6
	_fumee.scale_amount_max = 1.3
	var fondu := Gradient.new()
	fondu.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	fondu.colors = PackedColorArray([Color(0.03, 0.026, 0.024, 0.0), Color(0.03, 0.026, 0.024, 0.55), Color(0.05, 0.045, 0.04, 0.0)])
	_fumee.color_ramp = fondu
	_fumee.emitting = false
	_fumee.visible = false
	dos.add_child(_fumee)


# Au repos, l'épée pointe devant lui (+Z).
func _mesurer_l_epee(lame: MeshInstance3D) -> void:
	var boite := lame.get_aabb()
	var milieu := boite.get_center()
	_main = _corps.find_bone("hand.r")
	var repos := _corps.get_bone_global_rest(_main).affine_inverse()
	_bout = repos * Vector3(milieu.x, milieu.y, boite.end.z)
	_garde = repos * Vector3(milieu.x, milieu.y, lerpf(boite.position.z, boite.end.z, 0.25))
	var bas := lerpf(boite.position.z, boite.end.z, 0.2)
	_noter_au_repos(lame, func(p: Vector3) -> Vector2: return Vector2((p.z - bas) / (boite.end.z - bas), 0.0))


# Trois chaînes de quatre os pendent de ses épaules : Godot les fait flotter.
func _assouplir_la_cape(modele: Node3D) -> void:
	_repere = Node3D.new()
	_repere.top_level = true
	add_child(_repere)
	_repere.scale = modele.scale
	_cape = SpringBoneSimulator3D.new()
	_corps.add_child(_cape)
	_cape.setting_count = 3
	for i in 3:
		_cape.set_root_bone_name(i, "cape_%d_0" % i)
		_cape.set_end_bone_name(i, "cape_%d_3" % i)
		_cape.set_extend_end_bone(i, true)
		_cape.set_end_bone_direction(i, SkeletonModifier3D.BONE_DIRECTION_FROM_PARENT)
		_cape.set_end_bone_length(i, 0.3)
		_cape.set_stiffness(i, 0.9)
		_cape.set_drag(i, 0.45)
		_cape.set_gravity(i, 2.2)
		_cape.set_radius(i, 0.03)
		_cape.set_enable_all_child_collisions(i, true)
		_cape.set_center_from(i, SpringBoneSimulator3D.CENTER_FROM_NODE)
		_cape.set_center_node(i, _cape.get_path_to(_repere))
	for piece: Array in CORPS:
		var ici := _corps.get_bone_global_rest(_corps.find_bone(piece[0]))
		var la := _corps.get_bone_global_rest(_corps.find_bone(piece[1])).origin
		var capsule := SpringBoneCollisionCapsule3D.new()
		capsule.radius = piece[2]
		capsule.height = ici.origin.distance_to(la) + 2.0 * float(piece[2])
		_cape.add_child(capsule)
		capsule.bone_name = piece[0]
		var axe := ici.basis.orthonormalized().inverse() * (la - ici.origin).normalized()
		capsule.position_offset = axe * ici.origin.distance_to(la) / 2.0
		capsule.rotation_offset = Quaternion(Vector3.UP, axe)


# Il a changé de place d'un coup : la cape repart de sa forme de repos, sans être traînée.
func _reposer_la_cape() -> void:
	_repere.global_position = global_position
	_cape.reset()
