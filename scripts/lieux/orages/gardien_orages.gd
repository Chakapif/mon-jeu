extends "res://scripts/ennemi.gd"
## =============================================================================
## gardien_orages.gd — Le gardien de pierre du cercle : seule la foudre le fend
## =============================================================================
## Nos coups ricochent sur sa roche. La foudre le fend, et il reste ouvert un moment : là,
## tout passe. C'est le lieu (cercle_des_orages.gd) qui tient l'orage et les lances ; il
## l'appelle avec foudroyer(). Ses nombres : data/lieux_vivants/orages.json, « gardien ».
##
## Fendu, il porte le signe commun « frappe maintenant » (signe_vulnerable.gd) : ses éclairs
## s'éteignent d'un coup, la pierre se ternit, ses fentes battent en blanc. Quand sa roche se
## referme, la foudre le reprend un instant (« rallume_s »). Son corps le dit aussi (« a_genou ») :
## il chancelle, tombe sur un genou, tête basse, bras lourds, et respire ; il se relève d'un coup
## une seconde avant la fin, pour prévenir. Gestes du modèle : « Touche », puis « Surgit » à rebours.
##
## Un seul de ses coups se pare, le revers (lumière d'or) : il en perd l'équilibre. Il ne le
## donne pas à qui porte une lance : cette main-là n'a plus de bouclier.
##
##   ETEINT -> EVEIL -> MARCHE -> LEVE (l'annonce) -> le coup -> SOUFFLE -> MARCHE
##                      foudroyé -> FENDU -> MARCHE
##                      à la moitié : MARCHE -> LANCE (il jette une lance arrachée)

## « evite », « touche », « pare », « ricoche », « fendu », « lance » : pour le journal et les tests.
signal fait(quoi: String, coup: String)
signal vaincu
## Il veut une lance du sol : le lieu lui en donne une, ou null.
signal frappe_le_sol(ou: Vector3)

enum Gardien { ETEINT, EVEIL, MARCHE, LEVE, SOUFFLE, FENDU, LANCE, TOMBE }

const ROCHE := preload("res://scripts/lieux/orages/roche_mouillee.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const Signes := preload("res://scripts/lieux/signes_duel.gd")
const Bousculade := preload("res://scripts/bousculade.gd")
const FoudreDuCiel := preload("res://scripts/lieux/foudre_du_ciel.gd")
const SigneVulnerable := preload("res://scripts/signe_vulnerable.gd")
const FENTES := preload("res://assets/creatures/infernal_lave/feu_orange.jpg")
const BLEU := Color(0.62, 0.74, 1.0)
const COUP_MAX := 0.5         # part de la vie du héros, même sans armure
const HAUTEUR_TOUCHEE := 3.0

var regles: Dictionary = LieuVivant.lire("orages")["gardien"]
var fait_quoi := Gardien.ETEINT
var coup := {}
var nom_du_coup := ""
## () -> Node3D : la lance qu'il peut arracher maintenant, ou null. Posé par le lieu.
var chercher_une_lance := Callable()
## La lance fichée dans sa fente, ou null : le lieu la suit.
var centre := Vector3.ZERO

var _reste := 0.0
var _depuis := 0.0
var _annonce := 0.0
var _signe: Node3D
var _pied: Vector3
var _sens := Vector3.BACK
var _dernier := ""
var _lance: Node3D
var _prochaine_lance := 0.0
var _os: Skeleton3D
var _fumee: CPUParticles3D
var _lueur: OmniLight3D
var _arc_dans := 0.0
var _ouvert_s := 0.0     # combien de temps il reste fendu, en tout
## Le signe « frappe maintenant », allumé tant qu'il est fendu, et jamais en dehors.
var signe_vulnerable: Node3D
var _rallume := 0.0      # la foudre le reprend : encore tant de secondes
var _fenetre := {}       # la fenêtre ouverte : depuis combien de temps, les coups et les dégâts reçus
enum Genou { CHANCELLE, DESCEND, A_GENOU, RELEVE }
## Où en est son corps, fendu.
var genou := Genou.CHANCELLE
var _fendu_depuis := 0.0
var _pose_a_genou := {}  # os -> sa rotation, à genou, avant le souffle


func _ready() -> void:
	super()
	ecart_heros = 0.0
	rayon_corps = float(regles["corps_m"])
	centre = global_position
	_os = modele_racine.find_children("*", "Skeleton3D", true, false).pop_front()
	signe_vulnerable = SigneVulnerable.new()
	add_child(signe_vulnerable)
	_eteindre_la_roche()
	_preparer_la_fumee()
	_poser_eteint()


func _clips_en_plus() -> Array:
	return ["Surgit"]


# Le corps est celui de l'infernal de lave : ici, le feu est mort et la pierre a pris la pluie.
func _eteindre_la_roche() -> void:
	for maille: MeshInstance3D in modele_racine.find_children("*", "MeshInstance3D", true, false):
		for i in maille.mesh.get_surface_count():
			var lave := maille.get_active_material(i) as BaseMaterial3D
			var roche := ShaderMaterial.new()
			roche.shader = ROCHE
			roche.set_shader_parameter("couleur", lave.albedo_texture)
			roche.set_shader_parameter("relief", lave.normal_texture)
			roche.set_shader_parameter("relief_force", lave.normal_scale)
			roche.set_shader_parameter("bruit", BRUIT)
			roche.set_shader_parameter("fentes", lave.emission_texture if lave.emission_texture != null else FENTES)
			maille.set_surface_override_material(i, roche)
			signe_vulnerable.brancher(roche)


# Fendu, il fume. Sa roche refermée, la foudre court sur lui un instant (_crepiter).
func _preparer_la_fumee() -> void:
	_lueur = OmniLight3D.new()
	_lueur.light_color = BLEU.lerp(Color.WHITE, 0.3)
	_lueur.omni_range = 9.0
	_lueur.light_energy = 0.0
	_lueur.position = Vector3.UP * 2.6
	add_child(_lueur)
	_fumee = CPUParticles3D.new()
	var bouffee := QuadMesh.new()
	bouffee.size = Vector2.ONE * 1.5
	var douce := ShaderMaterial.new()
	douce.shader = FoudreDuCiel.DOUCE
	douce.set_shader_parameter("image", FoudreDuCiel.FUMEE)
	bouffee.material = douce
	_fumee.mesh = bouffee
	_fumee.emitting = false
	_fumee.local_coords = false
	_fumee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fumee.amount = 26
	_fumee.lifetime = 2.2
	_fumee.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_fumee.emission_sphere_radius = 1.0
	_fumee.position = Vector3.UP * 2.4
	_fumee.direction = Vector3.UP
	_fumee.spread = 25.0
	_fumee.gravity = Vector3(0.2, 0.5, 0.1)
	_fumee.initial_velocity_min = 0.5
	_fumee.initial_velocity_max = 1.6
	_fumee.angle_max = 360.0
	_fumee.scale_amount_min = 0.6
	_fumee.scale_amount_max = 1.5
	var teintes := Gradient.new()
	teintes.offsets = PackedFloat32Array([0.0, 0.15, 0.6, 1.0])
	teintes.colors = PackedColorArray([Color(0.55, 0.58, 0.65, 0.0), Color(0.42, 0.43, 0.47, 0.5), Color(0.3, 0.3, 0.33, 0.22), Color(0.25, 0.25, 0.26, 0.0)])
	_fumee.color_ramp = teintes
	add_child(_fumee)


# Sa roche se referme : la foudre court sur lui un instant, puis s'éteint.
func _crepiter(delta: float) -> void:
	_rallume -= delta
	var part := clampf(_rallume / maxf(float(regles["rallume_s"]), 0.01), 0.0, 1.0)
	_lueur.light_energy = part * randf_range(0.4, 1.6)
	_arc_dans -= delta
	if part <= 0.0 or _arc_dans > 0.0 or _os == null:
		return
	_arc_dans = 0.06
	var de := _un_point_de_lui()
	FoudreDuCiel.arc(get_parent(), de, _un_point_de_lui(de), BLEU, randf_range(0.1, 0.2))


func _eteindre_la_foudre() -> void:
	_rallume = 0.0
	_lueur.light_energy = 0.0


# Sur l'un de ses os, à la surface de la pierre ; loin de [param de], pour que l'arc se voie.
func _un_point_de_lui(de := Vector3.INF) -> Vector3:
	var point := Vector3.ZERO
	for essai in 4:
		var place := _os.global_transform * _os.get_bone_global_pose(randi() % _os.get_bone_count()).origin
		point = place + Vector3(randf_range(-1, 1), randf_range(-0.3, 1), randf_range(-1, 1)).normalized() * 0.55
		if de == Vector3.INF or point.distance_to(de) > 0.9:
			break
	return point


# --- Ce que le lieu lui demande -------------------------------------------------------

func _poser_eteint() -> void:
	fait_quoi = Gardien.ETEINT
	epargner("pierre éteinte, l'orage n'est pas levé")  # ennemi.gd : ni ciblé, ni blessé, sans barre
	_jouer("Surgit", true)
	lecteur.seek(0.35 * lecteur.current_animation_length, true)
	lecteur.pause()


func commencer(contre: Node3D) -> void:
	_joueur = contre
	_soigner()
	_changer_etat(Etat.ATTAQUE)
	epargner("")
	_changer(Gardien.EVEIL, float(regles["eveil_s"]))
	lecteur.play()
	_prochaine_lance = 0.0


## Le combat s'arrête : il regagne le milieu et redevient pierre.
func cesser() -> void:
	_lacher_le_signe(false)
	_fermer_la_fenetre("le combat s'arrête")
	_eteindre_la_foudre()
	_lance = null
	_changer_etat(Etat.REPOS)
	_soigner()
	global_position = centre
	velocity = Vector3.ZERO
	_poser_eteint()


func en_combat() -> bool:
	return not fait_quoi in [Gardien.ETEINT, Gardien.TOMBE]


func part_de_vie() -> float:
	return float(personnage.obtenir_pv()) / maxi(pv_max, 1)


## La foudre l'a touché : sa roche s'ouvre pour [param secondes].
func foudroyer(secondes: float) -> void:
	if not en_combat():
		return
	_lacher_le_signe(false)
	lecteur.speed_scale = 1.0
	_lacher_la_lance()
	var deja := fait_quoi == Gardien.FENDU
	if not deja:
		_jouer("Touche", true)
	_ouvert_s = maxf(secondes, _reste if deja else 0.0)
	_changer(Gardien.FENDU, _ouvert_s)
	_ouvrir_la_fenetre(deja)
	fait.emit("fendu", "")


# Ses éclairs s'éteignent d'un coup, et le signe s'allume. Refendu, la fenêtre dure plus.
func _ouvrir_la_fenetre(deja: bool) -> void:
	_eteindre_la_foudre()
	_fumee.emitting = true
	var debug := get_node("/root/Debug")
	if deja and signe_vulnerable.allume:
		debug.noter("gardien", "vulnérable encore %.1f s : refendu" % _ouvert_s)
		if genou == Genou.RELEVE:  # il se relevait : il retombe sur son genou
			genou = Genou.DESCEND
			_fendu_depuis = float(regles["a_genou"]["chancelle_s"])
			lecteur.speed_scale = 1.0
			lecteur.pause()
		return
	_fenetre = {"duree_s": 0.0, "coups": 0, "degats": 0}
	genou = Genou.CHANCELLE
	_fendu_depuis = 0.0
	debug.noter("gardien", "vulnérable : début, %.1f s" % _ouvert_s)
	signe_vulnerable.ouvrir()


# Le signe s'éteint au moment exact où sa roche se referme ; la foudre le reprend un instant.
func _fermer_la_fenetre(pourquoi: String) -> void:
	_fumee.emitting = false
	if not signe_vulnerable.allume:
		return
	signe_vulnerable.fermer()
	lecteur.speed_scale = 1.0
	_pose_a_genou.clear()
	_rallume = float(regles["rallume_s"])
	_arc_dans = 0.0
	get_node("/root/Debug").noter("gardien", "vulnérable : fin (%s) après %.1f s, %d coup(s), %d dégâts reçus pendant" % [
		pourquoi, float(_fenetre["duree_s"]), int(_fenetre["coups"]), int(_fenetre["degats"])])
	_fenetre = {}


# --- À chaque image -------------------------------------------------------------------

func _changer(nouveau: Gardien, secondes := 0.0) -> void:
	fait_quoi = nouveau
	_reste = secondes
	_depuis = 0.0


func _physics_process(delta: float) -> void:
	_reste -= delta
	_depuis += delta
	_prochaine_lance -= delta
	velocity = Vector3(0.0, 0.0 if is_on_floor() else velocity.y - gravite * delta, 0.0)
	match fait_quoi:
		Gardien.EVEIL:
			if _reste <= 0.0:
				_marcher_encore(0.4)
		Gardien.MARCHE:
			_marcher(delta)
		Gardien.LEVE:
			_lever()
		Gardien.LANCE:
			_viser_avec_la_lance(delta)
		Gardien.SOUFFLE:
			if _reste <= 0.0:
				_marcher_encore(float(regles["entre_deux_s"]))
		Gardien.FENDU:
			_plier_le_genou(delta)
			if _reste <= 0.0:
				_fermer_la_fenetre("sa roche se referme")
				_marcher_encore(0.3)
			else:
				_fenetre["duree_s"] += delta
				signe_vulnerable.suivre(_reste, delta)
	if _rallume > 0.0:
		_crepiter(delta)
	vitesse_voulue = velocity
	if fait_quoi != Gardien.ETEINT:
		move_and_slide()
		_rester_dans_le_cercle()


# Foudroyé : il chancelle (« Touche »), descend sur un genou (« Surgit » à rebours, jusqu'à
# « genou_part »), y respire tête basse, et se relève d'un coup « releve_avant_s » avant la fin.
func _plier_le_genou(delta: float) -> void:
	var r: Dictionary = regles["a_genou"]
	_fendu_depuis += delta
	var long := lecteur.get_animation(bibliotheque_animations + "/Surgit").length if lecteur.has_animation(bibliotheque_animations + "/Surgit") else 0.0
	var bas := float(r["genou_part"]) * long
	if genou != Genou.RELEVE and _reste <= float(r["releve_avant_s"]) and long > 0.0:
		genou = Genou.RELEVE
		_pose_a_genou.clear()
		_jouer("Surgit", true)
		lecteur.seek(bas, true)
		lecteur.speed_scale = (long - bas) / maxf(float(r["releve_s"]), 0.05)
		return
	match genou:
		Genou.CHANCELLE:
			if _fendu_depuis >= float(r["chancelle_s"]) and long > 0.0:
				genou = Genou.DESCEND
				_jouer("Surgit", true)
				lecteur.pause()
		Genou.DESCEND:
			var part := clampf((_fendu_depuis - float(r["chancelle_s"])) / maxf(float(r["descend_s"]), 0.05), 0.0, 1.0)
			lecteur.seek(lerpf(long, bas, ease(part, 0.5)), true)  # lourd : vite d'abord, puis il se pose
			if part >= 1.0:
				genou = Genou.A_GENOU
				_retenir_la_pose()
		Genou.A_GENOU:
			_respirer(r)
		Genou.RELEVE:
			if not lecteur.is_playing():
				lecteur.speed_scale = 1.0
				_jouer(anim_repos)


# La pose à genou, os par os, pour que le souffle parte toujours d'elle.
func _retenir_la_pose() -> void:
	_pose_a_genou.clear()
	if _os == null:
		return
	for groupe: Array in regles["a_genou"]["os"].values():
		for nom: String in groupe:
			var i := _os.find_bone(nom)
			if i >= 0:
				_pose_a_genou[i] = _os.get_bone_pose_rotation(i)


# Le dos se soulève et retombe ; la tête reste basse, les bras pendent.
func _respirer(r: Dictionary) -> void:
	if _os == null or _pose_a_genou.is_empty():
		return
	var souffle := sin(TAU * _fendu_depuis / float(r["souffle_s"]))
	var plis := {"dos": deg_to_rad(float(r["souffle_deg"])) * souffle, "tete": deg_to_rad(float(r["tete_deg"])),
		"bras": deg_to_rad(float(r["bras_deg"])) * (1.0 + 0.3 * souffle)}
	for groupe: String in regles["a_genou"]["os"]:
		for nom: String in regles["a_genou"]["os"][groupe]:
			var i := _os.find_bone(nom)
			if _pose_a_genou.has(i):
				_os.set_bone_pose_rotation(i, _pose_a_genou[i] * Quaternion(Vector3.RIGHT, plis[groupe]))


# On ne l'attire pas dehors : ses lances et la foudre sont ici.
func _rester_dans_le_cercle() -> void:
	var ecart := (global_position - centre) * Vector3(1, 0, 1)
	var trop := ecart.length() - float(regles["garde_m"])
	if trop > 0.0:
		global_position -= ecart.normalized() * trop


func _marcher_encore(secondes: float) -> void:
	_changer(Gardien.MARCHE, secondes)


func _marcher(delta: float) -> void:
	if _joueur == null:
		return
	var vers := _vers_le_heros()
	_tourner_vers(vers, delta)
	var loin := vers.length()
	if loin > float(regles["approche_m"]):
		_jouer(anim_poursuite)
		var allure := vers.normalized() * float(regles["marche_m_s"])
		velocity.x = allure.x
		velocity.z = allure.z
	else:
		_jouer(anim_repos)
	if _reste > 0.0:
		return
	if part_de_vie() <= float(regles["jette_sous"]) and _prochaine_lance <= 0.0:
		var lance: Node3D = chercher_une_lance.call() if chercher_une_lance.is_valid() else null
		if lance != null:
			_arracher(lance)
			return
	_choisir(loin)


func _choisir(loin: float) -> void:
	if absf(_ecart_d_angle()) >= deg_to_rad(35.0):
		return
	var possibles: Array = regles["coups"].keys().filter(func(nom: String) -> bool:
		var fiche: Dictionary = regles["coups"][nom]
		return loin >= float(fiche["de_m"]) and loin <= float(fiche["a_m"]) \
			and (fiche.get("geste_du_heros", "") != "parer" or _peut_parer(float(fiche["annonce_s"]))))
	if possibles.size() > 1:
		possibles.erase(_dernier)
	if not possibles.is_empty():
		_dernier = possibles[tirage.randi() % possibles.size()]
		_annoncer(_dernier)


# Le bouclier du héros se recharge, ou sa main est prise : il ne demande pas l'impossible.
func _peut_parer(dans_s: float) -> bool:
	var porteur := _joueur.get_node_or_null("Porteur")
	if porteur != null and porteur.porte() != null:
		return false
	var combat := _joueur.get_node("CombatJoueur")
	return combat.bouclier_leve() or combat.recharge_restante("blocage") <= dans_s - float(regles["reaction_s"])


func se_pare() -> bool:
	return coup.get("geste_du_heros", "") == "parer"


# Annoncé, le coup ne bouge plus : ce qui est dessiné est ce qui touche.
func _annoncer(nom: String) -> void:
	nom_du_coup = nom
	coup = regles["coups"][nom]
	_sens = _vers_le_heros().normalized()
	_pied = global_position + _sens * float(coup.get("devant_m", 0.0))
	_annonce = float(coup["annonce_s"])
	_signe = Signes.parer(get_parent(), _joueur, global_position) if se_pare() \
		else Signes.esquiver(get_parent(), coup, _pied, _sens)
	get_node("/root/Debug").noter_attaque(self, nom, _annonce + 0.3)
	_jouer(anim_attaque, true)
	lecteur.speed_scale = float(regles["impact_du_geste_s"]) / _annonce
	_changer(Gardien.LEVE, _annonce)


func _lever() -> void:
	var part := clampf(_depuis / _annonce, 0.0, 1.0)
	if se_pare():
		_signe.accompagner(_joueur, part)
	else:
		_signe.suivre(part)
	if _reste > 0.0:
		return
	lecteur.speed_scale = 1.0
	_lacher_le_signe(true)
	get_node("/root/Sons").jouer("rocher_casse", _pied)
	frappe_le_sol.emit(_pied)
	var apres := float(coup["apres_s"])
	if _joueur == null or not est_dans_la_zone(_joueur.global_position):
		fait.emit("evite", nom_du_coup)
	elif se_pare() and _joueur.get_node("CombatJoueur").bloque_le_coup():
		if _joueur.get_node("CombatJoueur").bouclier_leve():
			fait.emit("pare", nom_du_coup)
			_jouer("Touche", true)
			apres = float(coup["pare_s"])
		else:
			fait.emit("evite", nom_du_coup)
	else:
		_blesser(coup, nom_du_coup)
	_changer(Gardien.SOUFFLE, apres)


func est_dans_la_zone(point: Vector3) -> bool:
	if coup.is_empty() or absf(point.y - global_position.y) > HAUTEUR_TOUCHEE:
		return false
	var vers := (point - _pied) * Vector3(1, 0, 1)
	if coup["forme"] == "rond":
		return vers.length() <= float(coup["portee_m"])
	var long := vers.dot(_sens)
	return long >= 0.0 and long <= float(coup["portee_m"]) \
		and absf(vers.dot(_sens.cross(Vector3.UP))) <= float(coup["largeur_m"]) / 2.0


# --- La lance qu'il jette -------------------------------------------------------------

func _arracher(lance: Node3D) -> void:
	_lance = lance
	lance.prenable = false
	coup = regles["lance"]
	nom_du_coup = "lance"
	_annonce = float(coup["annonce_s"])
	_sens = _vers_le_heros().normalized()
	_pied = global_position
	_signe = Signes.esquiver(get_parent(), coup, _pied, _sens)
	get_node("/root/Debug").noter_attaque(self, "lance", _annonce + 0.3)
	_jouer(anim_attaque, true)
	lecteur.speed_scale = float(regles["impact_du_geste_s"]) / _annonce
	_changer(Gardien.LANCE, _annonce)


# Foudroyé ou tombé avant de l'avoir jetée : elle retombe à ses pieds, on peut la reprendre.
func _lacher_la_lance() -> void:
	if is_instance_valid(_lance):
		_lance.se_poser(_pied + _sens * (rayon_corps + 1.0), atan2(_sens.x, _sens.z))
		_lance.prenable = true
	_lance = null


func _viser_avec_la_lance(delta: float) -> void:
	_tourner_vers(_sens, delta)
	_signe.suivre(clampf(_depuis / _annonce, 0.0, 1.0))
	if is_instance_valid(_lance):
		# Elle vient à sa main, au-dessus de lui, pointée vers où elle va partir.
		var main_ := global_position + Vector3.UP * 4.2
		_lance.global_position = _lance.global_position.lerp(main_, minf(delta * 7.0, 1.0))
		_lance.global_basis = Basis.looking_at(_sens, Vector3.UP) * Basis(Vector3.RIGHT, -PI / 2.0)
	if _reste > 0.0:
		return
	lecteur.speed_scale = 1.0
	_lacher_le_signe(true)
	_prochaine_lance = float(regles["lance"]["toutes_les_s"])
	fait.emit("lance", "")
	if _joueur != null and est_dans_la_zone(_joueur.global_position):
		_blesser(coup, "lance")
	else:
		fait.emit("evite", "lance")
	if is_instance_valid(_lance):
		var lance := _lance
		# Elle ne se perd jamais hors du cercle : il faudrait quitter le combat pour la reprendre.
		var de := (_pied - centre) * Vector3(1, 0, 1)
		var vers := de.dot(_sens)
		var place := -vers + sqrt(maxf(vers * vers - de.length_squared() + pow(float(regles["lances_dans_m"]), 2.0), 0.0))
		var but := _pied + _sens * minf(float(coup["portee_m"]), place)
		var vol := lance.create_tween()
		vol.tween_property(lance, "global_position", but + Vector3.UP * 0.4, 0.18)
		vol.tween_callback(func() -> void:
			lance.se_poser(but, atan2(_sens.x, _sens.z))
			lance.prenable = true)
	_lance = null
	_changer(Gardien.SOUFFLE, float(coup["apres_s"]))


# --- Les coups reçus et donnés --------------------------------------------------------

func subir_degats(montant: int) -> void:
	if etat == Etat.MORT or montant <= 0 or not en_combat():
		return
	if fait_quoi != Gardien.FENDU:
		_ricocher()
		return
	personnage.modifier_pv(-montant)
	if not _fenetre.is_empty():
		_fenetre["coups"] += 1
		_fenetre["degats"] += montant
	get_tree().call_group_flags(SceneTree.GROUP_CALL_DEFERRED, "impact", "sur_coup", self)
	if not personnage.est_vivant():
		_mourir()


func _ricocher() -> void:
	var sort: String = get_node("/root/Debug").coup_en_cours()
	if not sort.begins_with("auto_attaque"):
		fait.emit("ricoche", sort)
	var vers := _vers_le_heros().normalized() if _joueur != null else Vector3.FORWARD
	# Le fer sur la roche : deux éclats de feu très brefs, là où le coup a porté.
	var ici := global_position + Vector3.UP * 1.5 + vers * rayon_corps
	for i in 2:
		FoudreDuCiel.arc(get_parent(), ici, ici + (vers + Vector3(randf_range(-1, 1), randf_range(-0.6, 1), randf_range(-1, 1))).normalized() * 0.5,
			Color(1.0, 0.72, 0.4), 0.04)
	get_node("/root/Sons").jouer("blocage", global_position)


func _blesser(fiche: Dictionary, nom: String) -> void:
	fait.emit("touche", nom)
	get_node("/root/Debug").annoncer_attaque(self, nom)
	var faute := float(regles["fautes"][fiche["faute"]]) * force
	var maximum: int = get_node("/root/Joueur").personnage.pv_max_sans_equipement()
	Bousculade.bousculer(_joueur, _sens, float(fiche.get("recul_m", 0.0)))
	_joueur.get_node("CombatJoueur").recevoir_degats(
		roundi(maximum * minf(RegleDegats.avant_armure(faute, rarete_de_reference()), COUP_MAX)), true, nom)


func repoussable() -> bool:
	return false


func oublier_joueur() -> void:
	pass


func rejoindre(_duree: float) -> bool:
	return false


func perdre_de_vue(_secondes: float) -> void:
	pass


func _mourir() -> void:
	_lacher_le_signe(false)
	_fermer_la_fenetre("il tombe")
	_eteindre_la_foudre()
	lecteur.speed_scale = 1.0
	_changer(Gardien.TOMBE)
	_changer_etat(Etat.MORT)
	_jouer(anim_mort, true)
	mort.emit()
	vaincu.emit()


# --- Outils ---------------------------------------------------------------------------

func _lacher_le_signe(il_frappe: bool) -> void:
	lecteur.speed_scale = 1.0
	if is_instance_valid(_signe):
		_signe.lacher(get_parent(), il_frappe)
	_signe = null


func _vers_le_heros() -> Vector3:
	return Vector3.ZERO if _joueur == null else (_joueur.global_position - global_position) * Vector3(1, 0, 1)


func _ecart_d_angle() -> float:
	var vers := _vers_le_heros()
	return angle_difference(modele_racine.global_rotation.y - decalage_orientation, atan2(vers.x, vers.z))


func _tourner_vers(vers: Vector3, delta: float) -> void:
	if vers.length() > 0.1:
		modele_racine.global_rotation.y = rotate_toward(modele_racine.global_rotation.y,
			atan2(vers.x, vers.z) + decalage_orientation, deg_to_rad(float(regles["tourne_deg_s"])) * delta)
