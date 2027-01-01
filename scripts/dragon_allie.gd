extends Node3D
## =============================================================================
## dragon_allie.gd — Le dragon né de l'œuf : il suit le héros, puis le porte
## =============================================================================
## Petit, il volette à côté du héros. Grand, il reste en l'air tout près ; un clic droit
## et le héros monte dessus (F aussi). En selle :
##   les touches de course dirigent, Espace monte, X descend, Maj accélère ;
##   n'importe quelle touche de sort : c'est LUI qui attaque, d'un souffle de feu ;
##   descendre jusqu'au sol, ou F : on met pied à terre.
##
## Il ne raccourcit rien : pas de vol vers les îles que la foudre ferme encore, et il se
## pose dès qu'un boss entre en combat, sans repartir avant la fin.
##
## Le vol passe par vol_plane.gd (« monture ») : ce qui sait déjà attendre la fin d'un
## vol (sauvegarde, dégâts de chute, caméra, construction) marche sans rien ajouter.
## Réglages : data/oeuf_dragon.json. Créé par oeuf_de_la_carte.gd.

signal monte
signal descendu(pourquoi: String)
signal souffle(touches: int)

const CHEMIN := "res://scripts/bdd/data/oeuf_dragon.json"
const RegleDegats := preload("res://scripts/regle_degats.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Calques := preload("res://scripts/calques.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const BoutonSpecial := preload("res://scripts/bouton_special.gd")
const Refus := preload("res://scripts/refus.gd")
const SIMULATION := "res://assets/kaykit/character-animations/gltf/Rig_Medium/Rig_Medium_Simulation.glb"
const ASSIS := "Sit_Chair_Idle"
const BARRES_DE_BOSS := &"barres_boss"
const Effets := preload("res://scripts/effets_danger.gd")
const EFFETS := "res://scripts/effets_dragons/effets_dragons.gd"  # le nouveau souffle des dragons
const POSE_APRES_S := 1.5         # le héros ne bouge plus depuis ce temps : le dragon se pose
const HAUT_POUR_PARTIR := 3.0     # m : il décolle avec le héros

static var _reglages := {}

## De 0 (il sort de l'œuf) à 1 (on peut le monter).
var croissance := 0.0:
	set(valeur):
		croissance = clampf(valeur, 0.0, 1.0)
		if is_node_ready():
			_mettre_a_la_taille()
var en_selle := false

var _joueur: CharacterBody3D
var _vol: Node3D
var _penche := Node3D.new()
var _modele: Node3D
var _lecteur: AnimationPlayer
var _squelette: Skeleton3D
var _invite: Label3D
var _zone: Area3D
var _corps_en_vol: CollisionShape3D
var _vitesse := Vector3.ZERO
var _cap := 0.0
var _recharge := 0.0
var _coups: Array[float] = []     # secondes avant chaque morsure du feu
var _vise := Vector3.ZERO
var _recul_mis := 0.0
var _depuis := 0.0
var _force_a_descendre := ""
var _f_a_servi := false
var _refus_dit := -100.0
var _immobile := 0.0
var _pose_en := Vector3.INF       # là où il se tient au sol


static func reglages() -> Dictionary:
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _reglages


func _ready() -> void:
	name = "DragonAllie"
	add_to_group("dragon_allie")
	add_to_group(ToucheFouiller.GROUPE)
	_joueur = get_tree().get_first_node_in_group("joueur")
	_vol = _joueur.get_node("VolPlane")
	add_child(_penche)
	_modele = (load(reglages()["modele"]["scene"]) as PackedScene).instantiate()
	_modele.rotation_degrees.y = reglages()["modele"]["tourne_degres"]
	_penche.add_child(_modele)
	_lecteur = _modele.find_children("*", "AnimationPlayer", true, false)[0]
	_squelette = _modele.find_children("*", "Skeleton3D", true, false)[0]
	for geste: Array in reglages()["modele"]["gestes"].values():
		_lecteur.get_animation(geste[0]).loop_mode = Animation.LOOP_LINEAR
	_faire("vol")
	_poser_l_invite()
	_mettre_a_la_taille()
	global_position = _sa_place()


## Mètres d'une aile à l'autre.
func envergure() -> float:
	var regle: Dictionary = reglages()["grandit"]
	return lerpf(regle["envergure_petit_m"], regle["envergure_grand_m"], croissance)


func est_grand() -> bool:
	return croissance >= 1.0


func _echelle() -> float:
	return envergure() / float(reglages()["modele"]["envergure_m"])


# Un geste de « gestes » : [clip, vitesse].
func _faire(geste: String) -> void:
	var gestes: Dictionary = reglages()["modele"]["gestes"]
	var voulu: Array = gestes.get(geste, gestes["vol"])
	if _lecteur.assigned_animation == voulu[0]:
		return
	# « vol » et « souffle » ont la même durée : les ailes continuent là où elles en étaient.
	var suite := _lecteur.current_animation_position if geste != "repos" and _lecteur.is_playing() \
		and gestes.has("souffle") and _lecteur.assigned_animation in [gestes["vol"][0], gestes["souffle"][0]] else 0.0
	_lecteur.play(voulu[0], 0.4, voulu[1])
	_lecteur.seek(suite)


func _mettre_a_la_taille() -> void:
	_modele.scale = Vector3.ONE * _echelle()
	_modele.position.y = -float(reglages()["modele"]["centre_m"]) * _echelle()
	_invite.position.y = envergure() * 0.16 + 0.6
	(_zone.get_child(0) as CollisionShape3D).shape.radius = envergure() * 0.2 + 0.3


func _poser_l_invite() -> void:
	_invite = Label3D.new()
	_invite.text = ToucheFouiller.invite("monter sur ton dragon")
	_invite.pixel_size = 0.001
	_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_invite.no_depth_test = true
	_invite.fixed_size = true
	_invite.font_size = 32
	_invite.outline_size = 8
	_invite.visible = false
	add_child(_invite)
	_zone = Area3D.new()
	_zone.name = "Clic"
	_zone.collision_layer = Calques.CLIC_PNJ
	_zone.collision_mask = 0
	_zone.monitoring = false
	var forme := CollisionShape3D.new()
	forme.shape = SphereShape3D.new()
	_zone.add_child(forme)
	add_child(_zone)


# --- À côté du héros ----------------------------------------------------------

func _process(delta: float) -> void:
	_recharge = maxf(_recharge - delta, 0.0)
	_faire_mordre_le_feu(delta)
	_invite.visible = a_portee()
	# Pendant le combat final il ne porte personne : un clic sur lui va au boss qu'il cache.
	_zone.collision_layer = 0 if _combat_final() else Calques.CLIC_PNJ
	if en_selle:
		_faire("vol" if _coups.is_empty() else "souffle")  # gueule ouverte le temps du feu
		_montrer_la_recharge()


# En selle, il bouge avec le héros, dans conduire().
func _physics_process(delta: float) -> void:
	if not en_selle:
		_suivre(delta)


# Petit, contre son épaule ; grand, un peu plus loin, pour ne pas boucher la vue.
func _sa_place() -> Vector3:
	var regle: Dictionary = reglages()["suit"]
	var devant: Vector3 = _joueur.devant()
	var droite := devant.cross(Vector3.UP)
	var loin := lerpf(regle["cote_m"], regle["loin_grand_m"] * 0.6, croissance)
	var place := _joueur.global_position + droite * loin + devant * loin * 0.5
	return Vector3(place.x, maxf(_joueur.global_position.y, _sol_sous(place)) + _garde(), place.z)


# Le ventre et les ailes au-dessus du sol.
func _garde() -> float:
	return maxf(reglages()["suit"]["hauteur_m"], envergure() * 0.17 + 0.5)


func _sol_sous(point: Vector3) -> float:
	var touche := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 12.0, point + Vector3.DOWN * 30.0, Calques.DECOR, [_joueur.get_rid()]))
	return touche["position"].y if not touche.is_empty() else -INF


# Le héros s'arrête : il se pose à côté, s'il a un geste pour se tenir au sol.
func _choisir_de_se_poser(delta: float) -> void:
	var arrete: bool = _joueur.is_on_floor() and _joueur.velocity.slide(Vector3.UP).length() < 0.4
	_immobile = _immobile + delta if arrete else 0.0
	if _immobile < POSE_APRES_S or not reglages()["modele"]["gestes"].has("repos"):
		_pose_en = Vector3.INF
	elif _pose_en == Vector3.INF:
		var place := _sa_place()
		var sol := _sol_sous(place)
		if absf(sol - _joueur.global_position.y) < 3.0:  # ni dans un ravin, ni sur un toit
			_pose_en = Vector3(place.x, sol + float(reglages()["modele"]["centre_m"]) * _echelle(), place.z)


func _suivre(delta: float) -> void:
	_choisir_de_se_poser(delta)
	var but := _pose_en if _pose_en != Vector3.INF else _sa_place()
	_faire("repos" if _pose_en != Vector3.INF and global_position.distance_to(but) < 0.6 else "vol")
	var vers := but - global_position
	if vers.length() > float(reglages()["suit"]["rejoint_au_dela_m"]):
		global_position = but
		reset_physics_interpolation()
		_vitesse = Vector3.ZERO
		return
	var voulue := vers.limit_length(1.0) * minf(vers.length() * 2.2, reglages()["suit"]["vitesse_m_s"])
	_vitesse = _vitesse.lerp(voulue, clampf(4.0 * delta, 0.0, 1.0))
	global_position += _vitesse * delta
	var regard := Vector3(_vitesse.x, 0.0, _vitesse.z)
	if regard.length() < 1.5:
		regard = _joueur.devant()  # arrêté, il regarde où regarde le héros
	_orienter(atan2(regard.x, regard.z), 0.0, delta)


func _orienter(cap: float, tangage: float, delta: float) -> void:
	var poids := clampf(5.0 * delta, 0.0, 1.0)
	var virage := angle_difference(_cap, cap)
	_cap = lerp_angle(_cap, cap, poids)
	rotation.y = _cap
	var roulis := clampf(-virage, -1.0, 1.0) * deg_to_rad(reglages()["monte"]["roulis_degres"])
	_penche.rotation.x = lerp_angle(_penche.rotation.x, tangage, poids)
	_penche.rotation.z = lerp_angle(_penche.rotation.z, roulis, poids)


# --- Monter, descendre --------------------------------------------------------

func a_portee() -> bool:
	return est_grand() and not en_selle and not _vol.actif() and not _combat_final() and get_node("/root/Joueur").personnage.est_vivant() \
		and _joueur.global_position.distance_to(global_position) <= float(reglages()["monte"]["portee_m"])


func clic_droit() -> bool:
	return a_portee() and monter()


## Pourquoi il ne se laisse pas monter maintenant (refus.gd), "" s'il se laisse monter.
func raison_du_refus() -> String:
	if en_selle:
		return ""
	if not est_grand():
		return "ton dragon est encore trop petit pour te porter"
	if un_boss_se_bat():
		return "ton dragon refuse : un boss se bat"
	return "pose-toi d'abord au sol" if not _joueur.is_on_floor() else ""


## Faux, avec la raison à l'écran, quand il refuse.
func monter() -> bool:
	if not est_grand() or en_selle:
		return false
	if un_boss_se_bat():
		Refus.dire(self, "le dragon", "ton dragon refuse : un boss se bat")
		_noter("refus : un boss se bat")
		return false
	if not _joueur.is_on_floor() or not _vol.enfourcher(self):
		return false
	en_selle = true
	_pose_en = Vector3.INF
	_faire("vol")
	_depuis = 0.0
	_force_a_descendre = ""
	_vitesse = Vector3.UP * float(reglages()["monte"]["montee_m_s"])
	_cap = _joueur.cap
	_grossir_le_corps(true)
	_asseoir(true)
	_recul_mis = float(reglages()["monte"]["recul_camera"])
	_joueur.camera_rig.recul_ajoute += _recul_mis
	_joueur.camera_rig.spring_arm.spring_length += _recul_mis
	_montrer_la_recharge()
	_noter("monté en %s" % _joueur.global_position.snappedf(0.1))
	monte.emit()
	return true


## Appelé par vol_plane.gd quand le vol finit, quelle qu'en soit la cause.
func quitter_la_selle(pourquoi: String) -> void:
	if not en_selle:
		return
	en_selle = false
	_coups.clear()
	_recharge = 0.0
	_montrer_la_recharge()
	_grossir_le_corps(false)
	_asseoir(false)
	_joueur.camera_rig.recul_ajoute -= _recul_mis
	_joueur.camera_rig.spring_arm.spring_length -= _recul_mis
	_noter("descendu en %s : %s" % [_joueur.global_position.snappedf(0.1), pourquoi])
	descendu.emit(pourquoi)


func _asseoir(oui: bool) -> void:
	var lecteur := _joueur.get_node("AnimationPlayer") as AnimationPlayer
	if oui:
		if not lecteur.has_animation("selle/" + ASSIS):
			AnimationsKayKit.charger(lecteur, _joueur.knight, "selle", [ASSIS], [ASSIS], [SIMULATION])
		lecteur.play("selle/" + ASSIS, 0.15)


# Un corps plus large que le héros : les ailes ne traversent pas les murs de trop.
func _grossir_le_corps(oui: bool) -> void:
	if not oui:
		if is_instance_valid(_corps_en_vol):
			_corps_en_vol.queue_free()
		return
	_corps_en_vol = CollisionShape3D.new()
	_corps_en_vol.shape = SphereShape3D.new()
	_corps_en_vol.shape.radius = reglages()["monte"]["garde_m"]
	_corps_en_vol.position.y = 0.2
	_joueur.add_child(_corps_en_vol)


# Toutes les cases lancent le même souffle : elles attendent ensemble. Au sol, chaque sort
# du héros réaffiche sa propre attente (combat_joueur.gd).
func _montrer_la_recharge() -> void:
	var hud := _joueur.get_parent().get_node_or_null("Hud")
	if hud == null:
		return
	hud.bloquer_sorts(false)
	for i in hud.emplacements_sorts.size():
		hud.definir_recharge(i, _recharge)


## La barre d'un boss est à l'écran, ou c'est le combat final : ses duels n'en ont pas en haut.
func un_boss_se_bat() -> bool:
	return _combat_final() or get_tree().get_nodes_in_group(BARRES_DE_BOSS).any(func(b: CanvasLayer) -> bool: return b.visible)


func _combat_final() -> bool:
	return get_tree().get_nodes_in_group(&"boss_final").any(func(combat: Node) -> bool: return combat.en_cours())


# --- En vol -------------------------------------------------------------------

## Une image de vol : vol_plane.gd l'appelle à la place des pas du héros.
func conduire(delta: float) -> void:
	_depuis += delta
	if not _joueur.get_node("CombatJoueur").est_vivant():
		_vol.arreter("le héros est mort")
		return
	var regle: Dictionary = reglages()["monte"]
	if _force_a_descendre == "" and un_boss_se_bat():
		_force_a_descendre = "un boss se bat"
		_dire("Ton dragon se pose : un boss se bat.")
	var allure := float(regle["vitesse_rapide_m_s"] if Input.is_action_pressed("marcher") else regle["vitesse_m_s"])
	var voulue: Vector3 = _joueur.direction_demandee() * allure
	voulue.y = Input.get_axis("descendre", "sauter") * float(regle["montee_m_s"])
	if _depuis < HAUT_POUR_PARTIR / float(regle["montee_m_s"]):
		voulue.y = regle["montee_m_s"]
	elif _force_a_descendre != "":
		voulue = Vector3(voulue.x * 0.5, -float(regle["montee_m_s"]), voulue.z * 0.5)
	if _joueur.global_position.y > float(regle["plafond_m"]):
		voulue.y = minf(voulue.y, 0.0)
	_vitesse = _vitesse.move_toward(voulue, float(regle["acceleration"]) * delta)
	_vitesse = _loin_des_iles_fermees(_vitesse)
	_joueur.velocity = _vitesse
	_joueur.move_and_slide()
	# Jamais plus vite que demandé : au départ, le sol repousse d'un coup le corps élargi (_grossir_le_corps),
	# et cet élan l'emportait à plus de cent mètres.
	_vitesse = _joueur.get_real_velocity().limit_length(_vitesse.length())
	var a_plat := Vector3(_vitesse.x, 0.0, _vitesse.z)
	var cap: float = atan2(a_plat.x, a_plat.z) if a_plat.length() > 2.0 else _joueur.cap
	_orienter(cap, clampf(-_vitesse.y * 0.03, -0.45, 0.45), delta)
	_porter_le_heros()
	if _joueur.is_on_floor() and _depuis > 0.6:
		_vol.point_de_depart = _joueur.global_position
		if voulue.y < 0.0:
			_vol.arreter("posé" if _force_a_descendre == "" else _force_a_descendre)
	elif _vol._dans_l_eau():
		_joueur.global_position.y += 0.05
		_vitesse.y = 4.0  # il rase l'eau, sans y entrer


# Le héros est sur son dos, et penche avec lui. « selle_m » : du dos du dragon aux pieds du héros, debout.
func _porter_le_heros() -> void:
	var selle: Array = reglages()["monte"]["selle_m"]
	var chevalier: Node3D = _joueur.knight
	chevalier.rotation = Vector3(_penche.rotation.x, _cap, _penche.rotation.z)
	var base := Basis(Vector3.UP, _cap) * _penche.basis
	global_position = _joueur.global_position - base * (_dos() + Vector3(selle[0], selle[1], selle[2]))


# L'os du dos, dans le repère du corps : il monte et descend à chaque battement, la selle avec lui.
func _dos() -> Vector3:
	var os := _squelette.find_bone(reglages()["modele"]["dos"])
	return _penche.global_transform.affine_inverse() * (_squelette.global_transform * _squelette.get_bone_global_pose(os).origin)


# Le plus court chemin hors de portée d'une île fermée ; la voie reste libre ailleurs.
func _loin_des_iles_fermees(vitesse: Vector3) -> Vector3:
	if not _vol._iles_fermees():
		return vitesse
	var marge := float(reglages()["monte"]["marge_des_iles_m"])
	var bientot := _joueur.global_position + vitesse * 0.35
	for iles: Node3D in get_tree().get_nodes_in_group("iles_volantes"):
		if not iles.pose_dessus(bientot, marge, 40.0):
			continue
		if Time.get_ticks_msec() / 1000.0 - _refus_dit > 6.0:
			_refus_dit = Time.get_ticks_msec() / 1000.0
			_dire("La foudre ferme encore ces îles : il n'approche pas.")
			_noter("écarté des îles fermées en %s" % _joueur.global_position.snappedf(0.1))
		var pire := INF
		var centre := iles.global_position
		for i in iles.positions.size():
			var ici: Vector3 = iles.to_global(iles.centre(i))
			if ici.distance_to(bientot) < pire:
				pire = ici.distance_to(bientot)
				centre = ici
		var dehors := (_joueur.global_position - centre).slide(Vector3.UP).normalized()
		var rentre := vitesse.dot(-dehors)
		return vitesse + dehors * (maxf(rentre, 0.0) + 6.0)
	return vitesse


# --- Son souffle --------------------------------------------------------------

## Une touche de sort, en selle : le dragon crache là où regarde le joueur.
func attaquer() -> bool:
	if not en_selle or _recharge > 0.0:
		return false
	var regle: Dictionary = reglages()["souffle"]
	_recharge = float(regle["recharge_s"])
	_vise = _direction_visee()
	for i in int(regle["coups"]):
		_coups.append(float(regle["annonce_s"]) + float(regle["dure_s"]) * i / float(regle["coups"]))
	_montrer_le_souffle()
	_noter("souffle")
	get_tree().call_group(&"retour_sur", &"sur_une_attaque", "souffle de sa monture")  # sa protection de retour tombe
	return true


## Secondes avant le prochain souffle.
func recharge() -> float:
	return _recharge


# La cible choisie, sinon le milieu de l'écran.
func _direction_visee() -> Vector3:
	var cible: Node3D = _joueur.get_node("Ciblage").cible_actuelle()
	if cible != null and cible.global_position.distance_to(gueule()) < float(reglages()["souffle"]["portee_m"]) * 1.3:
		return (cible.global_position + Vector3.UP - gueule()).normalized()
	return -get_viewport().get_camera_3d().global_basis.z


func gueule() -> Vector3:
	var os := _squelette.find_bone(reglages()["modele"]["gueule"])
	return (_squelette.global_transform * _squelette.get_bone_global_pose(os)).origin if os >= 0 else global_position


func _faire_mordre_le_feu(delta: float) -> void:
	if _coups.is_empty():
		return
	for i in _coups.size():
		_coups[i] -= delta
	if _coups[0] <= 0.0:
		_coups.pop_front()
		_vise = _direction_visee()
		souffle.emit(_bruler())


func _bruler() -> int:
	var regle: Dictionary = reglages()["souffle"]
	var base := RegleDegats.reglage("budget_par_seconde") * float(regle["recharge_s"]) * float(regle["part_du_heros"]) / float(regle["coups"])
	var degats: int = maxi(roundi(get_node("/root/Joueur").personnage.degats_portes(roundi(base * 100.0), 0) / 100.0), 1)
	var bouche := gueule()
	var touches := 0
	for ennemi: Node3D in get_tree().get_nodes_in_group("ennemis"):
		if not ennemi.has_method("est_vivant") or not ennemi.est_vivant() or ennemi.is_in_group("boss"):
			continue
		var vers := ennemi.global_position + Vector3.UP - bouche
		if vers.length() > float(regle["portee_m"]) or vers.angle_to(_vise) > deg_to_rad(regle["angle_degres"]) / 2.0 \
				or not Explosion.obstacle(get_parent(), bouche, ennemi.global_position + Vector3.UP).is_empty():
			continue
		get_node("/root/Debug").annoncer_coup("souffle du dragon")
		Explosion.blesser(ennemi, degats, false)
		touches += 1
	return touches


# Le souffle des autres dragons : le jet part de la gueule, le sol brûle devant lui.
func _montrer_le_souffle() -> void:
	var regle: Dictionary = reglages()["souffle"]
	var attente: float = regle["annonce_s"]
	var demi: float = float(regle["angle_degres"]) / 2.0
	var au_sol := gueule() + _vise * float(regle["portee_m"]) * 0.5
	au_sol.y = maxf(_sol_sous(au_sol), au_sol.y - 6.0)
	if ResourceLoader.exists(EFFETS) and Catalogue.systeme_actif("effets_dragons"):
		var effets := load(EFFETS) as GDScript
		var zone: Node3D = effets.annoncer(self, "souffle", "vorndrak", effets.tour_du_souffle(self, avant(),
			regle["portee_m"], demi), Vector3(global_position.x, au_sol.y, global_position.z), attente,
			{"gueule": gueule, "souffle_s": regle["dure_s"]})
		get_tree().create_timer(attente, false).timeout.connect(func() -> void:
			if is_instance_valid(zone):
				zone.frapper())
		return
	get_tree().create_timer(attente, false).timeout.connect(func() -> void:
		if is_inside_tree() and en_selle:
			Effets.flammes(self, gueule(), _vise, regle["portee_m"], demi, regle["dure_s"], float(regle["portee_m"]) - 0.5))


## Vers où il souffle, à plat.
func avant() -> Vector3:
	return _vise.slide(Vector3.UP).normalized() if _vise != Vector3.ZERO else global_basis.z


# --- F, comme le clic droit ---------------------------------------------------

func _shortcut_input(evenement: InputEvent) -> void:
	if not evenement.is_action_pressed("fouiller"):
		return
	# Le bouton montré (parler à quelqu'un) passe d'abord : le même F ne fait pas aussi monter.
	_f_a_servi = a_portee() and not BoutonSpecial.prend_f(_joueur) or en_selle
	if en_selle:
		if _depuis > 0.6:
			_force_a_descendre = "le héros descend"
	elif _f_a_servi:
		monter()


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)


func _dire(texte: String) -> void:
	var butin: Node = ToucheFouiller.butin_joueur(self)
	if butin != null:
		butin.message(texte, Color(0.86, 0.74, 0.58))


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("dragon allié", message)
