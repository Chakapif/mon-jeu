extends Node3D
## =============================================================================
## corps_sorcier.gd — Le corps que l'on voit du Sorcier : le roi déchu
## =============================================================================
## Seulement son allure : ni vie, ni coup, ni place. Celui qui se bat (sorcier_combat.gd)
## lui dit quel geste faire et de combien le vide l'a déjà fendu :
##     corps.jouer("frappe", 2.5)   lève l'épée, attend, et l'abat dans 2,5 s pile
##     corps.fendre(3)              les fissures et le contour du quatrième duel
##     corps.pointe()               où est la pointe de son épée : ses sorts en partent
##     corps.briser_l_armure()      sa mort : voir armure_brisee.gd
## Il regarde vers +Z et mesure « hauteur_m » ; on le grandit avec son échelle.
## Réglages : corps_sorcier.json. Gestes : outils/gestes_roi_dechu.gd.

const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const Bouffees := preload("res://scripts/boss_final/ossature/bouffees.gd")
const MATIERE := preload("res://scripts/boss_final/sorcier/corps_sorcier.gdshader")
const CONTOUR := preload("res://scripts/boss_final/sorcier/corps_contour.gdshader")
const VOLUTES := preload("res://scripts/boss_final/sorcier/volutes.gdshader")
const FILAMENTS := preload("res://scripts/boss_final/sorcier/filaments.gdshader")
const Emanation := preload("res://scripts/boss_final/sorcier/emanation.gd")
const ArmureBrisee := preload("res://scripts/boss_final/sorcier/armure_brisee.gd")
const LameNeuve := preload("res://scripts/boss_final/sorcier/lame_neuve.gd")
const AMBIANCE := "res://scripts/bdd/data/ambiance.json"
const JAMBES := ["hips", "upperleg.l", "lowerleg.l", "foot.l", "toes.l", "upperleg.r", "lowerleg.r", "foot.r", "toes.r"]
const FONDU := 0.18         # secondes entre deux gestes
const FONDU_ATTENTE := 0.7  # d'une attente à l'autre : il a tout son temps
const RETENUE := 0.04       # l'épée levée bouge à peine, le temps que le coup parte
const TROP_VITE := 40.0     # m/s : au-delà il n'a pas marché, il a changé de place
const ALLURE := 0.6         # m/s : à partir de là, il marche

## Vrai : aucune fissure, quel que soit le duel. À dire avant de le poser dans la scène.
var entier := false

var _fiche := fiche()
var _gestes: AnimationLibrary
var _arbre: AnimationTree
var _corps: Skeleton3D
var _cape: SpringBoneSimulator3D
var _repere: Node3D          # l'endroit d'où Godot calcule la cape, à la taille du corps
var _lampe: OmniLight3D
var _eclair: OmniLight3D
var _matieres: Array[ShaderMaterial] = []
var _contours := {}          # le contour de chaque morceau -> la part qu'il en garde
var _main := -1
var _bout: Transform3D       # du repos de la main à la pointe de l'épée

var _geste := "attente"
var _fait := 0.0             # secondes du geste déjà jouées
var _depuis := 0.0           # secondes depuis son début
var _coup_dans := 0.0        # secondes entre son début et le coup ; 0 : à son rythme
var _tenue := -1.0           # il s'arrête à cette part ; moins de 0 : jamais
var _variante := ""          # l'autre attente qu'il fait en ce moment, ou rien
var _variante_dans := 0.0    # secondes avant la prochaine, ou avant la fin de celle-ci
var _suite: AnimationNodeTransition
var _marche := 0.0           # 0 : immobile, 1 : il marche
var _avant: Vector3
var _fissures := 0.0
var _duel := 0.0             # entre deux duels, une valeur entre les deux
var _fente: Tween


## Les réglages, avec ceux de l'allure choisie. [param allure] : une autre que « allure ».
static func fiche(allure := "") -> Dictionary:
	var tout: Dictionary = ReglagesBossFinal.lire("corps_sorcier").duplicate(true)
	var choisie: Dictionary = tout["allures"][allure if allure != "" else tout["allure"]]
	for nom: String in choisie["matieres"]:
		(tout["matieres"].get_or_add(nom, {}) as Dictionary).merge(choisie["matieres"][nom], true)
	choisie.erase("matieres")
	tout.merge(choisie, true)
	return tout


func _ready() -> void:
	var modele: Node3D = (load(_fiche["modele"]) as PackedScene).instantiate()
	add_child(modele)
	_corps = modele.find_children("*", "Skeleton3D", true, false)[0]
	_gestes = load(_fiche["gestes_prets"])
	_habiller(modele)
	_montrer_le_duel(0.0)
	_assouplir_la_cape()
	_poser_les_yeux()
	_poser_le_vide()
	_animer(modele)
	_avant = global_position
	a_l_echelle(global_basis.y.length())
	_reposer_la_cape()
	_noter("allure « %s » : %d fumées, %d filaments ; attente « %s »" % [_fiche["allure"],
		int(_fiche.get("volutes", {}).get("nombre", 0)), int(_fiche.get("filaments", {}).get("nombre", 0)), _fiche["attentes"]["choix"]])


# --- Ce qu'on lui demande ---------------------------------------------------------

## Un geste de corps_sorcier.json. [param coup_dans] : secondes avant que le coup touche ;
## il garde l'arme levée jusque-là. 0 : à son rythme. Fini, il se remet en garde.
func jouer(geste: String, coup_dans := 0.0) -> void:
	_commencer(geste, coup_dans, float(_fiche["gestes"][geste].get("tenue", -1.0)))


## L'épée vers le ciel, sans bouger, jusqu'au prochain jouer().
func tenir_le_geste() -> void:
	jouer("incante")
	# L'éclair part de son épée levée vers le ciel.
	await get_tree().create_timer(_longueur("incante") * _tenue, false).timeout
	if _geste == "incante" and is_inside_tree():
		foudroyer()


## Un éclair, de la pointe de son épée jusqu'au ciel : violet et ramifié avec « beaux_sorts ».
func foudroyer() -> void:
	var ciel := pointe() + Vector3(randf_range(-3, 3), 25.0, randf_range(-3, 3))
	var beaux := EffetsSorts.beaux_sorts(self)
	if beaux != null:
		beaux.frapper(get_parent(), pointe(), ciel, "ennemi")
	else:
		EffetsSorts.eclair(get_parent(), pointe(), ciel)
	var lueur := create_tween()
	lueur.tween_property(_eclair, "light_energy", 6.0, 0.15)
	lueur.tween_property(_eclair, "light_energy", 0.0, 0.9)


## Les fissures de ce duel : [param duel] = le nombre d'éléments déjà posés.
func fendre(duel: int, duree := 0.0) -> void:
	if _fente != null:
		_fente.kill()
	if duree <= 0.0:
		_montrer_le_duel(duel)
		return
	_fente = create_tween()
	_fente.tween_method(_montrer_le_duel, _duel, float(duel), duree)


func fissures() -> float:
	return _fissures


## La pointe de son épée, dans le monde.
func pointe() -> Vector3:
	return _corps.global_transform * (_corps.get_bone_global_pose(_main) * _bout.origin)


## Il meurt : son armure, dans la pose qu'il a maintenant, prête à voler en morceaux.
func briser_l_armure() -> ArmureBrisee:
	var brisee := ArmureBrisee.new()
	_corps.add_child(brisee)
	brisee.preparer(_corps, _fiche, (_matieres as Array) + _contours.keys())
	return brisee


## Ce qui flotte autour de lui s'en va : la fumée, les éclats, les yeux, la lampe.
func s_eteindre() -> void:
	for nuee: CPUParticles3D in find_children("*", "CPUParticles3D", true, false):
		nuee.emitting = false
	for oeil: Sprite3D in find_children("*", "Sprite3D", true, false):
		oeil.visible = false
	_lampe.visible = false


## Le geste en cours, et la part déjà faite (tests, journaux).
func geste() -> String:
	return _geste


func avance() -> float:
	return _fait / _longueur(_geste)


# --- Les gestes -------------------------------------------------------------------

func _longueur(geste: String) -> float:
	return _gestes.get_animation(geste).length


func _commencer(geste: String, coup_dans: float, tenue: float) -> void:
	_geste = geste
	_fait = 0.0
	_depuis = 0.0
	_coup_dans = coup_dans
	_tenue = tenue
	_variante = ""
	_variante_dans = _prochaine_variante()
	_suite.xfade_time = FONDU
	_arbre["parameters/gestes/transition_request"] = _attente()["base"] if geste == "attente" else geste
	for i in _cape.setting_count:
		_cape.set_gravity(i, float(_fiche["cape"]["poids"]) * float(_fiche["gestes"][geste].get("cape", 1.0)))


# La famille d'attentes en service.
func _attente() -> Dictionary:
	return _fiche["attentes"][_fiche["attentes"]["choix"]]


func _prochaine_variante() -> float:
	var entre: Array = _attente()["toutes_les_s"]
	return randf_range(entre[0], entre[1])


# De temps en temps, debout et sans rien faire, il change d'attente, puis revient à la première.
# Pour le combat, c'est toujours « attente » : un geste demandé la coupe aussitôt.
func _varier_l_attente(delta: float) -> void:
	if _geste != "attente":
		return
	_variante_dans -= delta
	var choix: Array = _attente()["autres"]
	if _variante != "":
		if _variante_dans <= 0.0 or _marche > 0.0:
			_variante = ""
			_variante_dans = _prochaine_variante()
			_suite.xfade_time = FONDU_ATTENTE
			_arbre["parameters/gestes/transition_request"] = _attente()["base"]
			_noter("attente : revient à « %s »" % _attente()["base"])
	elif _variante_dans <= 0.0 and _marche <= 0.0 and not choix.is_empty():
		_variante = choix.pick_random()
		_variante_dans = _longueur(_variante) - FONDU_ATTENTE
		_suite.xfade_time = FONDU_ATTENTE
		_arbre["parameters/gestes/transition_request"] = _variante
		_noter("attente : « %s », pour %.1f s" % [_variante, _variante_dans])


# Une ligne au journal de partie, avec l'endroit où il est.
func _noter(quoi: String) -> void:
	var journal := get_node_or_null("/root/Debug")
	if journal != null and is_inside_tree():
		journal.noter("sorcier", "%s, en %s" % [quoi, journal.lieu(global_position)])


func _process(delta: float) -> void:
	_suivre_ses_pas(delta)
	_varier_l_attente(delta)
	var boucle: bool = _fiche["gestes"][_geste].get("boucle", false)
	var vitesse := _vitesse_du_geste() if not boucle else 1.0
	_arbre["parameters/tempo/scale"] = vitesse
	_depuis += delta
	_fait += delta * vitesse
	if not boucle and _tenue < 0.0 and _fait >= _longueur(_geste) - FONDU:
		_commencer("attente", 0.0, -1.0)


# À quelle vitesse jouer le geste maintenant.
func _vitesse_du_geste() -> float:
	var fiche: Dictionary = _fiche["gestes"][_geste]
	var long := _longueur(_geste)
	if _tenue >= 0.0 and _fait >= long * _tenue - 0.02:
		return 0.0
	var vitesse := float(fiche.get("vitesse", 1.0))
	if _coup_dans <= 0.0 or not fiche.has("impact") or _fait >= long * float(fiche["impact"]):
		return vitesse
	var au_coup := long * float(fiche["impact"])
	var leve := long * float(fiche["leve"])
	var reste := maxf(_coup_dans - _depuis, 0.001)
	if au_coup - _fait >= reste * vitesse:
		return (au_coup - _fait) / reste  # pressé : il accélère pour tomber juste
	if _fait < leve:
		return vitesse
	return RETENUE if _fait < (leve + au_coup) / 2.0 else 0.0  # un geste court n'atteint pas le coup trop tôt


# Il marche s'il avance, quel que soit son geste ; ses jambes suivent sa taille.
func _suivre_ses_pas(delta: float) -> void:
	var pas := (global_position - _avant) * Vector3(1, 0, 1)
	_avant = global_position
	if delta <= 0.0:
		return
	var vitesse := pas.length() / delta
	if vitesse > TROP_VITE:
		_reposer_la_cape()
		return
	var marche: bool = vitesse > ALLURE and not _fiche["gestes"][_geste].get("jambes", false)
	_marche = move_toward(_marche, 1.0 if marche else 0.0, delta * 5.0)
	var allure := vitesse / (float(_fiche["marche_m_s"]) * global_basis.y.length())
	if marche:
		allure = clampf(allure, 0.4, float(_fiche["pas_max"]))
		_arbre["parameters/allure/scale"] = allure
		_arbre["parameters/allure_jambes/scale"] = allure
	_arbre["parameters/buste/blend_amount"] = _marche if _geste == "attente" else 0.0
	_arbre["parameters/jambes/blend_amount"] = _marche


# gestes -> tempo -> buste (il marche sans rien faire d'autre) -> jambes (il marche).
func _animer(modele: Node3D) -> void:
	var lecteur := AnimationPlayer.new()
	modele.add_child(lecteur)
	lecteur.add_animation_library("", _gestes)
	var suite := AnimationNodeTransition.new()
	_suite = suite
	suite.xfade_time = FONDU
	suite.allow_transition_to_self = true
	var plan := AnimationNodeBlendTree.new()
	plan.add_node("gestes", suite)
	for nom: String in _gestes.get_animation_list():
		var clip := AnimationNodeAnimation.new()
		clip.animation = nom
		plan.add_node(nom, clip)
		if nom != "marche":
			suite.add_input(nom)
			plan.connect_node("gestes", suite.get_input_count() - 1, nom)
	plan.add_node("tempo", AnimationNodeTimeScale.new())
	plan.connect_node("tempo", 0, "gestes")
	plan.add_node("allure", AnimationNodeTimeScale.new())
	plan.connect_node("allure", 0, "marche")
	var clip_jambes := AnimationNodeAnimation.new()
	clip_jambes.animation = "marche"
	plan.add_node("marche_jambes", clip_jambes)
	plan.add_node("allure_jambes", AnimationNodeTimeScale.new())
	plan.connect_node("allure_jambes", 0, "marche_jambes")
	var buste := AnimationNodeBlend2.new()
	buste.sync = true
	plan.add_node("buste", buste)
	plan.connect_node("buste", 0, "tempo")
	plan.connect_node("buste", 1, "allure")
	var jambes := AnimationNodeBlend2.new()
	jambes.sync = true
	jambes.filter_enabled = true
	for os: String in JAMBES:
		jambes.set_filter_path(NodePath("%s:%s" % [modele.get_path_to(_corps), os]), true)
	plan.add_node("jambes", jambes)
	plan.connect_node("jambes", 0, "buste")
	plan.connect_node("jambes", 1, "allure_jambes")
	plan.connect_node("output", 0, "jambes")
	_arbre = AnimationTree.new()
	_arbre.tree_root = plan
	modele.add_child(_arbre)
	_arbre.anim_player = _arbre.get_path_to(lecteur)
	_arbre.active = true
	_commencer("attente", 0.0, -1.0)


# --- Son allure -------------------------------------------------------------------

func _habiller(modele: Node3D) -> void:
	var ciel: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AMBIANCE))["ciel"]
	var tour: Array = ciel["rotation_etoiles_deg"]
	var commun := {
		"bruit": load(_fiche["bruit"]),
		"etoiles": load(ciel["images"]["etoiles"]),
		"nebuleuse": load(ciel["images"]["nebuleuse"]),
		"vers_ciel": Basis.from_euler(Vector3(deg_to_rad(tour[0]), deg_to_rad(tour[1]), deg_to_rad(tour[2]))),
		"vif": Color(_fiche["vif"]),
		"autour": Color(_fiche["autour"]),
	}
	for nom: String in ["fuite", "fuite_large", "dedans", "reflet_froid", "reflet_teinte"]:
		commun[nom] = _fiche[nom]
	commun.merge(_fiche["commun"])
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		maille.extra_cull_margin = 2.0  # l'épée et la cape sortent de la boîte du repos
		var origine := maille.mesh.surface_get_material(0) as BaseMaterial3D
		if origine.resource_name == "lame" and _fiche.has("lame_neuve"):
			LameNeuve.forger(maille, _fiche["lame_neuve"])
		var matiere := ShaderMaterial.new()
		matiere.shader = MATIERE
		var propre: Dictionary = commun.merged(_fiche["matieres"].get(origine.resource_name, {}), true)
		var contour := float(propre.get("contour", 1.0)) * float(_fiche["contour_force"].max())
		propre.erase("contour")
		for nom: String in propre:
			matiere.set_shader_parameter(nom, Color(propre[nom]) if propre[nom] is String else propre[nom])
		matiere.set_shader_parameter("couleur", origine.albedo_texture)
		matiere.set_shader_parameter("facteur", origine.albedo_color)
		matiere.set_shader_parameter("orm", origine.roughness_texture)
		matiere.set_shader_parameter("relief", origine.normal_texture)
		if contour > 0.0:
			matiere.next_pass = _contour(contour, float(propre.get("bas", -1.0)))
		maille.set_surface_override_material(0, matiere)
		_matieres.append(matiere)
		if origine.resource_name == "lame":
			_mesurer_l_epee(maille)


func _contour(part: float, bas: float) -> ShaderMaterial:
	var contour := ShaderMaterial.new()
	contour.shader = CONTOUR
	contour.set_shader_parameter("vif", Color(_fiche["contour_teinte"]))
	contour.set_shader_parameter("d_un_cote", _fiche["contour_d_un_cote"])
	_contours[contour] = part
	contour.set_shader_parameter("bas", bas + 0.15 if bas > -0.5 else -1.0)
	return contour


# Au repos, l'épée pointe devant lui (+Z) : sa pointe est au bout de sa boîte.
func _mesurer_l_epee(lame: MeshInstance3D) -> void:
	var boite := lame.get_aabb()
	var bout := Vector3(boite.get_center().x, boite.get_center().y, boite.end.z)
	_main = _corps.find_bone("hand.r")
	_bout = Transform3D(Basis.IDENTITY, _corps.get_bone_global_rest(_main).affine_inverse() * bout)


func _montrer_le_duel(duel: float) -> void:
	_duel = duel
	_fissures = 0.0 if entier else _de_ce_duel("fissures")
	for matiere in _matieres:
		matiere.set_shader_parameter("fissures", _fissures)
		matiere.set_shader_parameter("reflet", _de_ce_duel("reflet"))
	for contour: ShaderMaterial in _contours:
		contour.set_shader_parameter("force", _de_ce_duel("contour_force") * _contours[contour])
		contour.set_shader_parameter("epaisseur", _de_ce_duel("contour_px"))


# Une liste de corps_sorcier.json, une valeur par duel.
func _de_ce_duel(liste: String) -> float:
	var valeurs: Array = _fiche[liste]
	var ici := clampf(_duel, 0.0, valeurs.size() - 1.0)
	return lerpf(valeurs[floori(ici)], valeurs[ceili(ici)], fposmod(ici, 1.0))


# Trois chaînes de quatre os pendent de ses épaules : Godot les fait flotter.
func _assouplir_la_cape() -> void:
	var fiche: Dictionary = _fiche["cape"]
	_repere = Node3D.new()
	_repere.top_level = true
	add_child(_repere)
	_cape = SpringBoneSimulator3D.new()
	_corps.add_child(_cape)
	_cape.setting_count = 3
	for i in 3:
		_cape.set_root_bone_name(i, "cape_%d_0" % i)
		_cape.set_end_bone_name(i, "cape_%d_3" % i)
		_cape.set_extend_end_bone(i, true)
		_cape.set_end_bone_direction(i, SkeletonModifier3D.BONE_DIRECTION_FROM_PARENT)
		_cape.set_end_bone_length(i, 0.3)
		_cape.set_stiffness(i, fiche["raideur"])
		_cape.set_drag(i, fiche["frein"])
		_cape.set_radius(i, 0.03)
		_cape.set_enable_all_child_collisions(i, true)
		_cape.set_center_from(i, SpringBoneSimulator3D.CENTER_FROM_NODE)
		_cape.set_center_node(i, _cape.get_path_to(_repere))
	for piece: Array in fiche["corps"]:
		var de := _corps.find_bone(piece[0])
		var ici := _corps.get_bone_global_rest(de)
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


func _poser_les_yeux() -> void:
	var tete := BoneAttachment3D.new()
	_corps.add_child(tete)
	tete.bone_name = "head"
	var repos := _corps.get_bone_global_rest(_corps.find_bone("head")).affine_inverse()
	var vif := Color(_fiche["vif"])
	for place: Array in _fiche["yeux"]:
		var oeil := Sprite3D.new()
		oeil.texture = _rond([Color.WHITE, Color(vif, 0.6), Color(vif, 0.12), Color(vif, 0.0)], [0.0, 0.16, 0.5, 1.0])
		oeil.pixel_size = float(_fiche["oeil_m"]) / oeil.texture.get_width()
		oeil.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		oeil.shaded = false
		oeil.position = repos * Vector3(place[0], place[1], place[2])
		tete.add_child(oeil)


# La lumière violette derrière lui, la fumée à ses pieds, les éclats qui s'en détachent.
func _poser_le_vide() -> void:
	_lampe = _lumiere(float(_fiche["lampe_force"]), Vector3(0.0, 0.55, -0.75))
	_eclair = _lumiere(0.0, Vector3(0.0, 2.6, 0.3))
	var noir := StandardMaterial3D.new()
	noir.albedo_texture = _rond([Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)], [0.0, 1.0])
	noir.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	noir.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	noir.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	noir.vertex_color_use_as_albedo = true
	var voile := QuadMesh.new()
	voile.size = Vector2.ONE * 0.68
	voile.material = noir
	var fumee := _nuee(int(_fiche["fumee"]), voile, Vector3(0.0, 0.12, -0.1), Vector3(0.52, 0.1, 0.4), Vector2(0.04, 0.14))
	fumee.color_ramp = _degrade([Color(0.014, 0.01, 0.03, 0.0), Color(0.02, 0.012, 0.04, 0.9), Color(0.04, 0.024, 0.08, 0.0)], [0.0, 0.25, 1.0])
	if int(_fiche["vapeur"]["nombre"]) > 0:
		_poser_la_vapeur(_fiche["vapeur"])
	# Le néant qui suinte de lui, à la place du contour : une fumée noire, puis des filaments.
	for genre: Array in [["volutes", VOLUTES, 0], ["filaments", FILAMENTS, Emanation.PLIS]]:
		if _fiche.has(genre[0]):
			var emanation := Emanation.new()
			emanation.name = genre[0].capitalize()
			add_child(emanation)
			emanation.preparer(_corps, _fiche[genre[0]], genre[1], genre[2], Color(_fiche["vif"]))
	var fer := StandardMaterial3D.new()
	fer.albedo_color = Color(0.03, 0.03, 0.045)
	fer.metallic = 0.6
	fer.roughness = 0.35
	fer.emission_enabled = true
	fer.emission = Color(_fiche["autour"]) * 0.35
	var eclat := PrismMesh.new()
	eclat.size = Vector3(0.044, 0.1, 0.016)
	eclat.left_to_right = 0.2
	eclat.material = fer
	var eclats := _nuee(int(_fiche["eclats"]), eclat, Vector3(0.0, 0.7, -0.24), Vector3(0.66, 0.7, 0.28), Vector2(0.06, 0.2))
	eclats.angle_max = 360.0
	eclats.scale_amount_min = 0.25
	eclats.scale_amount_max = 1.3
	eclats.scale_amount_curve = Curve.new()
	for point: Vector2 in [Vector2(0, 0), Vector2(0.2, 1), Vector2(1, 0)]:
		eclats.scale_amount_curve.add_point(point)


# Elle sort de ses épaules, de son dos et de ses bras, et monte.
func _poser_la_vapeur(r: Dictionary) -> void:
	var tailles: Array = r["tailles_m"]
	var vapeur := Bouffees.souffler(self, Bouffees.poudre(r["teintes"], r["opacite"], r["clarte"]),
		int(r["nombre"]), float(r["vie_s"]), Vector2(tailles[0], tailles[1]), true)
	vapeur.position = Vector3(0.0, 1.2, -0.08)
	vapeur.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	vapeur.emission_box_extents = Vector3(0.36, 0.42, 0.16)
	vapeur.direction = Vector3.UP
	vapeur.spread = 25.0
	vapeur.initial_velocity_min = float(r["monte"]) * 0.5
	vapeur.initial_velocity_max = float(r["monte"])
	vapeur.preprocess = vapeur.lifetime


func _nuee(combien: int, forme: Mesh, ou: Vector3, etendue: Vector3, vitesse: Vector2) -> CPUParticles3D:
	var nuee := CPUParticles3D.new()
	nuee.amount = combien
	nuee.mesh = forme
	nuee.lifetime = 3.0
	nuee.preprocess = 3.0
	nuee.local_coords = true
	nuee.gravity = Vector3.ZERO
	nuee.direction = Vector3(0.0, 1.0, 0.15)
	nuee.spread = 30.0
	nuee.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	nuee.emission_box_extents = etendue
	nuee.initial_velocity_min = vitesse.x
	nuee.initial_velocity_max = vitesse.y
	nuee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nuee.position = ou
	add_child(nuee)
	return nuee


func _lumiere(force: float, ou: Vector3) -> OmniLight3D:
	var lumiere := OmniLight3D.new()
	lumiere.light_color = Color(_fiche["vif"])
	lumiere.light_energy = force
	lumiere.omni_range = float(_fiche["lampe_m"])
	lumiere.light_specular = 0.2
	lumiere.position = ou
	add_child(lumiere)
	return lumiere


## Celui qui le grandit le dit ici : ni une lumière ni la souplesse de la cape ne suivent
## l'échelle de leur parent.
func a_l_echelle(echelle: float) -> void:
	_repere.scale = Vector3.ONE * echelle
	_lampe.omni_range = float(_fiche["lampe_m"]) * echelle
	_lampe.light_energy = float(_fiche["lampe_force"]) * echelle
	_eclair.omni_range = 7.0 * echelle


static func _degrade(couleurs: Array, places: Array) -> Gradient:
	var degrade := Gradient.new()
	degrade.offsets = PackedFloat32Array(places)
	degrade.colors = PackedColorArray(couleurs)
	return degrade


static func _rond(couleurs: Array, places: Array) -> GradientTexture2D:
	var rond := GradientTexture2D.new()
	rond.gradient = _degrade(couleurs, places)
	rond.fill = GradientTexture2D.FILL_RADIAL
	rond.fill_from = Vector2(0.5, 0.5)
	rond.fill_to = Vector2(1.0, 0.5)
	return rond
