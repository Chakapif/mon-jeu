extends "res://scripts/ennemi.gd"
## =============================================================================
## dragonnet.gd — Un petit de Cethiel, avec un rôle à lui
## =============================================================================
## Deux seulement, solides, le temps d'un moment du combat (duel_dragons/couvee.gd) :
##   GARDIEN  il se tient entre Cethiel et le héros. Tant qu'il vit, la roche de sa mère ne
##            s'ouvre pas. Qui s'approche : il monte, plie les ailes, et fond sur un rond de braise.
##   VOLEUR   il lui prend ses runes une à une, tourne autour du héros avec, et les lui jette
##            quand il en a assez. Abattu près d'elle, elles éclatent sur elle.
## Ils volent au ras du sol : ils ne suivent ni chemin ni mur. Rien ne les ébranle. Ni butin
## ni niveau. Réglages : « dragonnets » de duel_dragons.json.

enum Role { GARDIEN, VOLEUR }

const SCENE := "res://scenes/ennemi.tscn"
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const Effets := preload("res://scripts/effets_danger.gd")
const BORD := preload("res://scripts/duel_dragons/bord_de_lumiere.gdshader")
const PLIE_S := 0.55   # avant de fondre : il plie les ailes et pique du nez
const EffetsDragons := preload("res://scripts/effets_dragons/effets_dragons.gd")

var duel: Node         # duel_dragons.gd
var role := Role.GARDIEN
var reglage: Dictionary
var portees := 0       ## runes volées, encore sur lui
var _runes: Array[Node3D] = []
var _temps := 0.0      # dans le pas en cours
var _attente := 2.0    # avant le prochain vol, ou la prochaine morsure
var _cap := 0.0        # du voleur, autour du héros
var _tour := 0.0       # des runes, autour de lui
var _fond := false     # le gardien plonge
var _but := Vector3.ZERO
var _ciel := Vector3.ZERO  # d'où il fond
var _plie := false
var _anneau: Node3D


static func faire_surgir(le_duel: Node, le_role: Role, ou: Vector3) -> Node3D:
	var petit: Node3D = (load(SCENE) as PackedScene).instantiate()
	petit.set_script(load("res://scripts/dragonnet.gd"))
	petit.id_pnj = "dragonnet"
	petit.duel = le_duel
	petit.role = le_role
	petit.reglage = le_duel.reglages["dragonnets"]
	var parent: Node3D = le_duel.cethiel.get_parent()
	petit.position = parent.global_transform.affine_inverse() * ou
	parent.add_child(petit, true)
	return petit


func _ready() -> void:
	super()
	add_to_group("dragonnets")
	encaisse_debout = true
	_joueur = duel.joueur
	modele_racine.scale = Vector3.ONE * 0.05
	create_tween().tween_property(modele_racine, "scale", Vector3.ONE * float(reglage["echelle"]), 0.5) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_prendre_ses_couleurs()
	# Il vole : on passe dessous. Sinon, il retiendrait le joueur dans une zone de feu.
	add_collision_exception_with(_joueur)
	(_joueur as PhysicsBody3D).add_collision_exception_with(self)
	pv_max = VieSelonNiveau.vie_pour(_joueur, float(reglage["vie_s"][_nom_du_role()]), rarete_de_reference())
	personnage.definir_pv_max(pv_max)
	personnage.definir_pv(pv_max)
	_changer_etat(Etat.POURSUITE)
	_jouer(anim_poursuite)


func _nom_du_role() -> String:
	return "gardien" if role == Role.GARDIEN else "voleur"


# Le corps de Vorndrak, aux couleurs de leur mère, et un bord de lumière pour s'en détacher.
func _prendre_ses_couleurs() -> void:
	var bord := ShaderMaterial.new()
	bord.shader = BORD
	bord.set_shader_parameter("force", float(reglage["bord"]))
	var teinte: Array = reglage["teinte"]
	for maille: MeshInstance3D in modele_racine.find_children("*", "MeshInstance3D", true, false):
		maille.material_overlay = bord
		for i in maille.mesh.get_surface_count():
			var matiere := maille.get_active_material(i) as BaseMaterial3D
			if matiere != null:
				var copie: BaseMaterial3D = matiere.duplicate()
				copie.albedo_color = Color(teinte[0], teinte[1], teinte[2])
				maille.set_surface_override_material(i, copie)


func _physics_process(delta: float) -> void:
	for geste in gestes:
		if geste.tenir(delta):
			return  # étourdi, projeté : comme tout ennemi
	_temps += delta
	_attente -= delta
	if role == Role.GARDIEN:
		_garder(delta)
	else:
		_voler(delta)


func _sol(point: Vector3) -> Vector3:
	return duel.attaques._sol(point + Vector3.UP * 4.0)


# Vers [param but], sans jamais traverser le sol.
func _filer(but: Vector3, allure: float, delta: float, regard: Vector3) -> void:
	velocity = (but - global_position).limit_length(1.0) * allure
	global_position = global_position.move_toward(but, allure * delta)
	global_position.y = maxf(global_position.y, _sol(global_position).y + 0.2)
	_regarder((regard - global_position) * Vector3(1, 0, 1))


# --- Le gardien -----------------------------------------------------------------------

func _garder(delta: float) -> void:
	var mere: Node3D = duel.cethiel
	var ici := _joueur.global_position
	if _fond:
		_filer(_but, float(reglage["fond_m_s"]), delta, _but)
		if global_position.distance_to(_but) < 0.3:
			_mordre()
		return
	if is_instance_valid(_anneau):
		# En l'air, à côté de sa mère et non devant elle : on voit qui attaque, et où il tombe.
		_filer(_ciel, float(reglage["monte_m_s"]), delta, _but)
		var reste := dans_combien() - global_position.distance_to(_but) / float(reglage["fond_m_s"])
		_piquer_du_nez(1.0 - reste / PLIE_S)
		if reste <= PLIE_S and not _plie:
			_plie = true
			_jouer(anim_attaque, true)
		if reste <= 0.0:
			_fond = true
		return
	_piquer_du_nez(0.0)
	var vers := (ici - mere.global_position) * Vector3(1, 0, 1)
	vers = vers.normalized() if vers.length() > 0.5 else mere.avant()
	# Son corps est long : devant sa gueule comme sur ses flancs, il reste dehors.
	var place := mere.global_position
	while mere.distance_bord(place) < float(reglage["devant_m"]):
		place += vers * 0.5
	_filer(_sol(place) + Vector3.UP * float(reglage["hauteur_m"]), float(reglage["vitesse_m_s"]), delta, ici)
	if _attente <= 0.0 and Vector2(ici.x - global_position.x, ici.z - global_position.z).length() <= float(reglage["fond_a_m"]):
		_annoncer()


func _annoncer() -> void:
	_temps = 0.0
	_but = _sol(_joueur.global_position)
	var d_ici := (global_position - _but) * Vector3(1, 0, 1)
	d_ici = d_ici.rotated(Vector3.UP, deg_to_rad(float(reglage["de_cote_deg"])))
	_ciel = _but + d_ici.normalized() * float(reglage["recule_m"]) + Vector3.UP * float(reglage["monte_m"])
	_plie = false
	_anneau = duel.annoncer("plongeon", EffetsDragons.tour_rond(_but, float(reglage["rayon_m"])), float(reglage["annonce_s"]), {}, _but)
	duel.attaques._jouer_son("dragon_feu", global_position)


# [param part] : 0, à plat ; 1, le nez vers le rond.
func _piquer_du_nez(part: float) -> void:
	var vers := _but - global_position
	var pente := atan2(-vers.y, Vector2(vers.x, vers.z).length())
	modele_racine.rotation.x = pente * clampf(part, 0.0, 1.0) * signf(cos(decalage_orientation))


## Le rond où le gardien va tomber, ou rien. Le pilote et le juge s'en servent.
func dans_la_zone(point: Vector3) -> bool:
	return is_instance_valid(_anneau) and Vector2(point.x - _but.x, point.z - _but.z).length() <= float(reglage["rayon_m"])


func dans_combien() -> float:
	return maxf(float(reglage["annonce_s"]) - _temps, 0.0)


func _mordre() -> void:
	if dans_la_zone(_joueur.global_position) and _joueur.global_position.y - _but.y < 2.5:
		get_node("/root/Debug").annoncer_attaque(self, "morsure")
		_joueur.get_node("CombatJoueur").recevoir_part_de_vie(float(reglage["morsure_part"]), "morsure du gardien")
	if _anneau.has_method("frapper"):
		_anneau.frapper()  # le sol éclate, puis la zone s'efface toute seule
		_anneau = null
	else:
		Effets.poussiere_ronde(self, 0.4, float(reglage["rayon_m"]), 1.5)
		_effacer_l_anneau()
	_fond = false
	_attente = float(reglage["repos_s"])
	_jouer(anim_poursuite)


func _effacer_l_anneau() -> void:
	if is_instance_valid(_anneau):
		if _anneau.has_method("lacher"):
			_anneau.lacher()
		else:
			_anneau.queue_free()
	_anneau = null


# --- Le voleur ------------------------------------------------------------------------

func _voler(delta: float) -> void:
	var mere: Node3D = duel.cethiel
	var ici := _joueur.global_position
	if _attente > 0.0:
		# Il tourne autour du héros, à portée d'épée.
		_cap += delta * float(reglage["tourne"])
		var rond := Vector3.FORWARD.rotated(Vector3.UP, _cap) * float(reglage["tourne_m"])
		_filer(_sol(ici + rond) + Vector3.UP * float(reglage["hauteur_m"]), float(reglage["vitesse_m_s"]), delta, ici)
		_temps = 0.0
	else:
		var flanc: Vector3 = mere.global_position + (ici - mere.global_position).normalized().cross(Vector3.UP) * (float(mere.rayon_corps) + 1.0)
		_filer(_sol(flanc) + Vector3.UP * float(reglage["hauteur_m"]), float(reglage["vitesse_m_s"]), delta, mere.global_position)
		if Vector2(global_position.x - flanc.x, global_position.z - flanc.z).length() > 1.0:
			_temps = 0.0
		elif _temps >= float(reglage["prend_s"]):
			_prendre()
	_tour += delta * 3.0
	for i in _runes.size():
		_runes[i].position = Vector3.UP * float(reglage["runes_haut_m"]) + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / _runes.size() + _tour) * float(reglage["runes_loin_m"])


func _prendre() -> void:
	_attente = float(reglage["vole_tous_les_s"])
	var siennes: Node = duel.cethiel.get_node_or_null("Runes")
	if siennes == null:
		return
	portees += 1
	var rune: Node3D = siennes._runes[(portees - 1) % siennes._runes.size()].duplicate()
	add_child(rune)
	rune.scale = Vector3.ONE * float(reglage["runes_taille"])
	_faire_luire(rune)
	_runes.append(rune)
	duel.attaques._jouer_son("rune_allumee", global_position)
	duel.noter("le voleur prend une rune : %d" % portees)
	if portees >= int(reglage["runes_max"]):
		siennes.allumees = siennes._runes.size()  # il les rend toutes, d'un coup : la salve dorée part
		duel.noter("le voleur jette ses runes")
		_vider()


# Volée, elle rougeoie et traîne des braises derrière elle : on voit qu'elle est à lui, plus à sa mère.
func _faire_luire(rune: Node3D) -> void:
	var corps: MeshInstance3D = rune.get_child(0)
	corps.material_override = corps.material_override.duplicate()
	corps.material_override.set_shader_parameter("chaud", 2.4)
	var halo: MeshInstance3D = rune.get_child(1)
	halo.visible = true
	halo.scale = Vector3.ONE * 0.7
	var braises: CPUParticles3D = rune.get_child(2)
	braises.local_coords = false
	braises.amount = 24
	braises.lifetime = 0.6
	braises.gravity = Vector3.ZERO
	braises.initial_velocity_min = 0.0
	braises.initial_velocity_max = 0.15
	braises.emitting = true


func _vider() -> void:
	portees = 0
	for rune in _runes:
		rune.queue_free()
	_runes.clear()


# --- La fin ------------------------------------------------------------------------------

## La charge de leur mère les fauche : une grosse part de leur vie, une fois par charge.
func fauche() -> void:
	subir_degats(maxi(roundi(pv_max * float(reglage["fauche_part"])), 1))


## Le moment est passé : il s'en va, sans rien donner.
func partir() -> void:
	_vider()
	if est_vivant():
		_mourir()


func _mourir() -> void:
	_effacer_l_anneau()
	super()
	duel.couvee.tombe(self)
	_vider()


# Les clips des squelettes n'ont aucun sens sur lui.
func _variete() -> Dictionary:
	return {}


func _laisser_butin() -> void:
	get_tree().create_timer(duree_cadavre, false).timeout.connect(queue_free)
