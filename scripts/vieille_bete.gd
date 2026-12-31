extends Node3D
## =============================================================================
## vieille_bete.gd — Un éléphant de guerre géant, échappé, trois lances dans le dos
## =============================================================================
## Elle ne veut de mal à personne : elle fait le tour de la carte et contourne les ennemis.
## Mais ce qui se trouve sous un pied quand il se pose est écrasé, ennemi ou héros, et les
## arbres tombent sur son passage.
##
## Une corde pend à son flanc : clic droit, et le héros grimpe sur son dos. La bête n'aime
## pas ça. Elle s'arrête, frémit, puis se secoue : qui ne tient pas une lance est jeté en
## l'air. On tient une lance d'un clic droit (vieille_bete_lance.gd), et là on choisit :
##  - l'enfoncer, à coups d'arme : à chaque lance au fond, elle s'enfuit droit devant et
##    ouvre dans la forêt une allée qui ne se referme pas ; à la troisième, elle meurt ;
##  - l'arracher, en tirant : à la troisième, elle est apaisée. Elle ne se secoue plus,
##    n'écrase plus le héros, et va où il regarde quand il se tient sur sa nuque.
## Elle garde ses lances comme on les a laissées jusqu'à la fin de la partie.
##
## Système « vieille_bete » (data/systemes.json), réglages dans data/vieille_bete.json.
##   /bete : te dépose près d'une lance ; /bete amie : apaisée, toi sur sa nuque ;
##   /bete devant : devant elle, à terre ; /bete neuve : ses trois lances de nouveau plantées.
## Ce script décide ; vieille_bete_vue.gd montre.

## Un pied vient de se poser. [param touches] : ceux qu'il a écrasés.
signal pas(point: Vector3, touches: Array)
signal monte(heros: Node3D)
signal humeur_change(humeur: int)
signal lance_changee(lance: Node3D)

const Bousculade := preload("res://scripts/bousculade.gd")
const Calques := preload("res://scripts/calques.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Arbres := preload("res://scripts/arbres.gd")
const Corde := preload("res://scripts/vieille_bete_corde.gd")
const Lance := preload("res://scripts/vieille_bete_lance.gd")
const Vue := preload("res://scripts/vieille_bete_vue.gd")

## RAIDIE : elle s'arrête et frémit, c'est l'annonce. SECOUE : qui ne tient rien est jeté.
enum Humeur { CALME, RAIDIE, SECOUE, FUIT, AMIE, MORTE }

## Les quatre jambes : l'os du pied, l'os du genou (L : sa gauche).
const JAMBES := {"pes_R": "tibia_R", "pes_L": "tibia_L", "manus_R": "forearm_R", "manus_L": "forearm_L"}
const TRONC := "spine_02"
## Le dos, à l'échelle 1 : le long du corps, hauteur de la crête et demi-largeur, puis ce
## qu'on perd en s'éloignant d'elle vers le flanc. Mesuré sur le modèle, au repos.
const CRETE := [[-2.2, 3.45, 0.5], [-2.0, 3.73, 0.7], [-1.6, 4.15, 0.85], [-1.2, 4.43, 0.95], [-0.6, 4.6, 1.0],
	[0.0, 4.5, 1.0], [0.6, 4.62, 0.9], [1.2, 4.75, 0.8], [1.8, 4.8, 0.8], [2.4, 4.86, 0.7], [3.0, 4.87, 0.5]]
const FLANC := [[0.0, 0.0], [0.4, 0.24], [0.8, 0.6], [1.0, 0.91]]
const VENTRE := 2.0
const NUQUE := Vector3(0.0, 5.07, 2.4)
## Sans geste de mort, elle tombe sur le flanc gauche : l'axe court au sol, à cette distance de son milieu.
const FLANC_DE_CHUTE := 0.9
const COUCHEE_DEG := 84.0

## L'état des lances, gardé quand la carte se recharge (mort du héros, nouvelle manche).
static var _souvenir: Array = []

var reglages: Dictionary
var echelle := 4.0
var cap := 0.0
var humeur := Humeur.CALME
var lances: Array[Node3D] = []
var mailles: Array[MeshInstance3D] = []
## Qui la dirige, ou null.
var pilote: Node3D
var corde: Node3D

var _modele: Node3D
var _chute: Node3D  # tourne autour de son flanc quand elle meurt
var _tombe: Tween
var ombre: MeshInstance3D  # l'ombre simple, sur le même squelette
var _lecteur: AnimationPlayer
var _taille := 1.0  # l'échelle 1 de la bête, en mètres du modèle
## Héros à plus de « loin_m » : ses gestes et ses choix ralentissent.
var loin := false
var _images_loin := 0
var _retard := 0.0  # le temps de geste pas encore joué, de loin
var _squelette: Skeleton3D
var _pieds := {}      # os -> {corps, leve, repos}
var dos: AnimatableBody3D  # null tant que ses chemins ne sont pas comptés
var _repos_du_tronc: Transform3D
var _cap_voulu := 0.0
var _allure := 0.0
var _etape := 0
var _reflexion := 0.0
var _hauteur := 0.0
var _tangage := 0.0
var _roulis := 0.0
var _temps := 0.0            # dans l'humeur du moment
var _avant_secousse := 0.0   # ce qu'elle supporte encore
var _issues: Dictionary = {}  # pendant une secousse : ce qui est déjà écrit au journal, par héros (jeté, protégé)


func _ready() -> void:
	set_physics_process(false)
	if not Catalogue.systeme_actif("vieille_bete"):
		return
	reglages = Catalogue.reglages_vieille_bete()
	echelle = float(reglages["echelle"])
	add_to_group("vieille_bete")
	Commandes.ajouter("bete", "te dépose sur le dos de la vieille bête (amie, devant, neuve)", commande)
	_creer_le_modele()
	await get_tree().physics_frame  # le sol doit exister
	await get_tree().physics_frame
	var depart: Array = reglages["parcours"][0]
	placer(Vector3(depart[0], 0.0, depart[1]))
	# Après la carte des chemins : les ennemis ne doivent pas la contourner pour toujours.
	get_tree().create_timer(float(reglages["attente_s"]), false, true).timeout.connect(_creer_le_corps)
	_avant_secousse = float(reglages["premiere_secousse_s"])
	set_physics_process(true)


## La pose là, tournée vers la suite de son parcours.
func placer(ou: Vector3) -> void:
	var suite: Array = reglages["parcours"][(_etape + 1) % reglages["parcours"].size()]
	cap = atan2(suite[0] - ou.x, suite[1] - ou.z)
	_cap_voulu = cap
	_hauteur = sol(ou)
	global_transform = Transform3D(Basis(Vector3.UP, cap), Vector3(ou.x, _hauteur, ou.z))
	reset_physics_interpolation()


func avant() -> Vector3:
	return Vector3(sin(cap), 0.0, cos(cap))


## Un point du corps, donné à l'échelle 1 (x : sa gauche, y : le haut, z : devant).
func point_du_corps(local: Vector3) -> Vector3:
	return global_transform * (local * echelle)


## Vrai si ce héros est debout sur son dos.
func porte(heros: Node3D) -> bool:
	var ici := to_local(heros.global_position) / echelle
	return absf(ici.x) < 1.6 and ici.z > -2.6 and ici.z < 3.4 and ici.y > 3.3 and ici.y < 6.5


## Le sol sous ce point, l'eau et les arbres non compris.
func sol(point: Vector3) -> float:
	var requete := PhysicsRayQueryParameters3D.create(Vector3(point.x, 70.0, point.z), Vector3(point.x, -30.0, point.z), Calques.DECOR)
	requete.exclude = _heros()
	return get_world_3d().direct_space_state.intersect_ray(requete).get("position", Vector3.ZERO).y


# Les héros sont sur le calque du décor : ni sol, ni obstacle pour elle.
func _heros() -> Array[RID]:
	var rids: Array[RID] = []
	for heros: CollisionObject3D in get_tree().get_nodes_in_group("joueur"):
		rids.append(heros.get_rid())
	return rids


# --- Sa marche ----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_temps += delta
	if humeur == Humeur.MORTE:
		_suivre_les_os()
		return
	_suivre_l_humeur(delta)
	_reflexion -= delta
	if _reflexion <= 0.0:
		_economiser()
		_reflexion = 1.0 if loin else 0.25  # 3,6 m par seconde : ses arbres et sa route se voient encore
		_choisir_ou_aller()
		_coucher_les_arbres()
	_avancer(delta)
	_suivre_les_os()


# De loin, ses gestes et ses os ne se calculent qu'une image sur quatre ; ses pieds
# écrasent toujours (une foulée dure plus d'une seconde).
func _economiser() -> void:
	var proche := INF
	for heros: Node3D in get_tree().get_nodes_in_group("joueur"):
		proche = minf(proche, heros.global_position.distance_to(global_position))
	var voulu := proche > float(reglages["loin_m"])
	if voulu == loin:
		return
	loin = voulu
	_lecteur.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if loin \
			else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	_retard = 0.0
	_noter("%s, héros à %.0f m" % ["de loin, gestes une image sur quatre" if loin else "de près, gestes entiers", proche])


func _avancer(delta: float) -> void:
	var fuit := humeur == Humeur.FUIT
	var voulue := 0.0
	if humeur != Humeur.RAIDIE and humeur != Humeur.SECOUE:
		voulue = float(reglages["vitesse_fuite" if fuit else "vitesse"])
	_allure = move_toward(_allure, voulue, float(reglages["elan_m_s2"]) * delta)
	# Les pieds ne glissent pas : la foulée suit sa vitesse et sa taille. Arrêtée, elle se tient au repos.
	var geste: String = reglages["gestes"]["fuite" if fuit else "marche"] if voulue > 0.0 or _allure > 0.3 else reglages["gestes"]["repos"]
	if _lecteur.current_animation != geste:
		_lecteur.play(geste, 0.8)
	_lecteur.speed_scale = 1.0 if geste == reglages["gestes"]["repos"] \
			else _allure / (float(reglages["foulee_fuite_m_s" if fuit else "foulee_m_s"]) * echelle)
	_jouer(delta)
	var virage := float(reglages["virage_fuite_deg_s" if fuit else "virage_deg_s"]) * _allure / maxf(voulue, 0.1)
	cap = rotate_toward(cap, _cap_voulu, deg_to_rad(minf(virage, 60.0)) * delta if voulue > 0.0 else 0.0)
	var ici := global_position + avant() * _allure * delta
	# Portée par ses quatre pieds : la hauteur et la pente du sol, en douceur.
	var devant := sol(ici + avant() * 0.9 * echelle)
	var derriere := sol(ici - avant() * 2.1 * echelle)
	_hauteur = lerpf(_hauteur, (devant + derriere) * 0.5, minf(delta * 1.5, 1.0))
	_tangage = lerpf(_tangage, clampf(atan2(devant - derriere, 3.0 * echelle), -0.2, 0.2), minf(delta * 1.5, 1.0))
	global_transform = Transform3D(Basis(Vector3.UP, cap) * Basis(Vector3.RIGHT, -_tangage) * Basis(Vector3.BACK, _roulis),
			Vector3(ici.x, _hauteur, ici.z))


# --- Son humeur ---------------------------------------------------------------------

func _suivre_l_humeur(delta: float) -> void:
	_roulis = 0.0
	match humeur:
		Humeur.CALME:
			if not get_tree().get_nodes_in_group("joueur").any(porte):
				_avant_secousse = maxf(_avant_secousse, float(reglages["premiere_secousse_s"]))
				return
			_avant_secousse -= delta
			if _avant_secousse <= 0.0:
				_changer(Humeur.RAIDIE)
		Humeur.RAIDIE:
			# Elle frémit de plus en plus fort : c'est le moment de s'accrocher.
			var part := _temps / float(reglages["annonce_s"])
			_roulis = 0.012 * part * sin(_temps * 38.0)
			if part >= 1.0:
				_changer(Humeur.SECOUE)
		Humeur.SECOUE:
			var reste := 1.0 - _temps / float(reglages["secousse_s"])
			_roulis = 0.09 * sin(_temps * 9.0) * minf(1.0, reste * 2.0)
			if _temps > 0.12 and reste > 0.25:
				_jeter_qui_ne_tient_pas()
			if reste <= 0.0:
				_noter_qui_a_tenu()
				_avant_secousse = float(reglages["entre_secousses_s"]) * (1.0 + 0.5 * _nombre(Lance.Etat.SORTIE))
				_changer(Humeur.CALME)
		Humeur.FUIT:
			if _temps > float(reglages["fuite_s"]):
				_avant_secousse = float(reglages["premiere_secousse_s"])
				_changer(Humeur.CALME)


# De loin, le geste avance par quatre images d'un coup.
func _jouer(delta: float) -> void:
	if not loin:
		return
	_retard += delta
	_images_loin += 1
	if _images_loin % 4 == 0:
		_lecteur.advance(_retard)
		_retard = 0.0


func _changer(nouvelle: Humeur) -> void:
	humeur = nouvelle
	_temps = 0.0
	if humeur == Humeur.SECOUE:
		_issues = {}
	if humeur == Humeur.RAIDIE:
		_noter("elle frémit : secousse dans %.1f s" % float(reglages["annonce_s"]))
	humeur_change.emit(humeur)


func _jeter_qui_ne_tient_pas() -> void:
	for heros: CharacterBody3D in get_tree().get_nodes_in_group("joueur"):
		if porte(heros) and heros.is_physics_processing() and heros.get_node("CombatJoueur").est_vivant() \
				and not heros.get_node("VolPlane").actif():
			jeter(heros)


## Elle l'envoie en l'air ; sa voile s'ouvre, il peut se reposer sur elle. Sous la bulle ou en
## esquive, il reste : rien ne le blesse ni ne le déplace.
func jeter(heros: CharacterBody3D) -> void:
	if heros.get_node("CombatJoueur").protege():
		if not _issues.has("%d protégé" % heros.get_instance_id()):
			_issues["%d protégé" % heros.get_instance_id()] = true
			_noter("secousse parée : le héros est protégé (bulle ou esquive), il reste, en %s" % _debug().lieu(heros.global_position))
		return
	_issues[heros.get_instance_id()] = true
	_debug().annoncer_attaque("vieille bête", "secousse")
	heros.get_node("CombatJoueur").recevoir_degats(roundi(get_node("/root/Joueur").personnage.obtenir_pv_max()
			* float(reglages["part_secousse"])), true, "vieille bête")
	_noter("secousse : le héros est jeté en l'air, en %s" % _debug().lieu(heros.global_position))
	if heros.get_node("CombatJoueur").est_vivant():
		heros.get_node("VolPlane").decoller({"hauteur_saut": reglages["jete_m"]}, false, "vieille bête")


# Fin de la secousse : qui tenait une lance a tenu bon.
func _noter_qui_a_tenu() -> void:
	for lance: Node3D in lances:
		if lance.tenue_par != null and not _issues.has(lance.tenue_par.get_instance_id()):
			_issues[lance.tenue_par.get_instance_id()] = true
			_noter("secousse parée : le héros a tenu bon à une lance, en %s" % _debug().lieu(lance.tenue_par.global_position))


func _nombre(etat_voulu: int) -> int:
	return lances.filter(func(l: Node3D) -> bool: return l.etat == etat_voulu).size()


## Une lance vient de s'enfoncer d'un cran : la douleur la fait se secouer tout de suite.
func sentir_le_coup() -> void:
	if humeur == Humeur.CALME:
		_avant_secousse = minf(_avant_secousse, float(reglages["reaction_s"]))


## Une lance est au fond, ou arrachée.
func changer_de_lance(lance: Node3D) -> void:
	_souvenir = lances.map(func(l: Node3D) -> int: return l.etat)
	var enfoncees := _nombre(Lance.Etat.ENFONCEE)
	var sorties := _nombre(Lance.Etat.SORTIE)
	_noter("lance %s : %d enfoncée(s), %d arrachée(s)" % ["enfoncée" if lance.etat == Lance.Etat.ENFONCEE else "arrachée", enfoncees, sorties])
	lance_changee.emit(lance)
	if sorties == lances.size():
		_noter("elle est apaisée")
		_changer(Humeur.AMIE)
	elif enfoncees == lances.size():
		_mourir()
	elif lance.etat == Lance.Etat.ENFONCEE:
		_noter("elle s'enfuit")
		_changer(Humeur.FUIT)


func _mourir() -> void:
	_noter("elle est morte, en %s" % _debug().lieu(global_position))
	_changer(Humeur.MORTE)
	pilote = null
	# Pas de geste de mort : elle se fige, puis bascule sur le flanc, de plus en plus vite.
	_lecteur.speed_scale = 0.0
	_lecteur.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	loin = false
	_tombe = create_tween()
	_tombe.tween_property(_chute, "rotation:z", -deg_to_rad(COUCHEE_DEG), 1.6 / float(reglages["chute_allure"])) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	for os: String in _pieds:
		_pieds[os]["corps"].process_mode = Node.PROCESS_MODE_DISABLED
	get_node("/root/Joueur").personnage.ajouter_experience(int(reglages["experience"]))


func _montrer(oui: bool) -> void:
	visible = oui
	for corps: Node in _pieds.values().map(func(pied: Dictionary) -> Node: return pied["corps"]) + [dos]:
		corps.process_mode = Node.PROCESS_MODE_INHERIT if oui else Node.PROCESS_MODE_DISABLED


## Ses trois lances de nouveau dans cet état, sur pied et calme (ou apaisée).
func remettre(etat_des_lances: int) -> void:
	_montrer(true)
	for lance in lances:
		lance.mettre(etat_des_lances)
	_souvenir = lances.map(func(l: Node3D) -> int: return l.etat)
	if _tombe != null:
		_tombe.kill()
	_chute.rotation = Vector3.ZERO
	_lecteur.play(reglages["gestes"]["marche"])
	_avant_secousse = float(reglages["premiere_secousse_s"])
	_changer(Humeur.AMIE if etat_des_lances == Lance.Etat.SORTIE else Humeur.CALME)


# --- Sa route -----------------------------------------------------------------------

# Vers l'étape suivante, ou là où regarde celui qui se tient sur sa nuque ; en évitant
# toujours l'eau, les bâtiments et les lieux interdits.
func _choisir_ou_aller() -> void:
	pilote = _qui_dirige()
	var voulu: float
	if pilote != null:
		voulu = pilote.cap
	else:
		var but: Array = reglages["parcours"][_etape]
		var ecart := Vector2(but[0] - global_position.x, but[1] - global_position.z)
		if ecart.length() < float(reglages["etape_atteinte_m"]):
			_etape = (_etape + 1) % reglages["parcours"].size()
		voulu = atan2(ecart.x, ecart.y)
	for pas_angle in 13:
		var angle := voulu + deg_to_rad(15.0 * ceili(pas_angle / 2.0) * (1 if pas_angle % 2 == 1 else -1))
		if _libre(angle):
			_cap_voulu = angle
			return
	_cap_voulu = cap + PI * 0.5  # cernée : elle tourne jusqu'à trouver


func _qui_dirige() -> Node3D:
	if humeur != Humeur.AMIE:
		return null
	for heros: Node3D in get_tree().get_nodes_in_group("joueur"):
		if porte(heros) and to_local(heros.global_position).z > float(reglages["nuque_z"]) * echelle \
				and heros.get_node("CombatJoueur").est_vivant():
			return heros
	return null


# Rien ne l'arrête dans cette direction ?
func _libre(angle: float) -> bool:
	var sens := Vector3(sin(angle), 0.0, cos(angle))
	for loin: float in reglages["regarde_m"]:
		var la := global_position + sens * loin
		if absf(la.x) > float(reglages["bord_m"]) or absf(la.z) > float(reglages["bord_m"]):
			return false
		for lieu: Dictionary in reglages["interdits"]:
			if Vector2(la.x - lieu["x"], la.z - lieu["z"]).length() < float(lieu["rayon"]):
				return false
		var niveau := sol(la)
		if niveau < float(reglages["niveau_eau"]) or absf(niveau - global_position.y) > loin * 0.5:
			return false
		var boule := SphereShape3D.new()
		boule.radius = 1.4 * echelle
		var requete := PhysicsShapeQueryParameters3D.new()
		requete.shape = boule
		requete.transform.origin = Vector3(la.x, maxf(niveau, global_position.y) + boule.radius + 2.0, la.z)
		requete.collision_mask = Calques.DECOR
		requete.exclude = _heros()
		if not get_world_3d().direct_space_state.intersect_shape(requete, 1).is_empty():
			return false
		# Seule, elle contourne les vivants. Dirigée ou affolée, elle passe au travers.
		if pilote == null and humeur != Humeur.FUIT and _quelqu_un(la):
			return false
	return true


func _quelqu_un(la: Vector3) -> bool:
	for ennemi: Node3D in get_tree().get_nodes_in_group("ennemis"):
		var ecart := ennemi.global_position - la
		if Vector2(ecart.x, ecart.z).length() < float(reglages["evite_m"]) and absf(ecart.y) < 6.0 \
				and ennemi.get("personnage") != null and ennemi.est_vivant() and not Coulisses.y_est(ennemi):
			return true
	return false


# --- Ses pieds ----------------------------------------------------------------------

func _suivre_les_os() -> void:
	for os: String in _pieds:
		var pied: Dictionary = _pieds[os]
		var bas := _os(os).origin
		var genou := _os(JAMBES[os]).origin
		if pied["corps"] != null:
			var axe := (genou - bas).normalized()
			var cote := axe.cross(avant()).normalized()
			pied["corps"].global_transform = Transform3D(Basis(cote, axe, cote.cross(axe)), (genou + bas) * 0.5)
		# Levé, puis reposé : c'est un pas. Compté dans son corps, quelle que soit la pente.
		var haut := _modele.to_local(bas).y - float(pied["repos"])
		if haut > float(reglages["pied_leve"]):
			pied["leve"] = true
		elif pied["leve"] and haut < float(reglages["pied_pose"]):
			pied["leve"] = false
			if humeur != Humeur.MORTE:
				_poser_le_pied(bas)
	if dos == null:
		return
	var avant_lui := dos.global_transform
	dos.global_transform = (_os(TRONC) * _repos_du_tronc.affine_inverse()).orthonormalized()
	# Au sol, Godot porte le héros. En plein saut, player.gd oublie la vitesse du dos : sans
	# ceci, chaque saut le laisserait trois mètres en arrière.
	for heros: CharacterBody3D in get_tree().get_nodes_in_group("joueur"):
		if not heros.is_on_floor() and porte(heros):
			heros.global_position = dos.global_transform * (avant_lui.affine_inverse() * heros.global_position)


# Le repère d'un os, dans le monde.
func _os(nom: String) -> Transform3D:
	return _squelette.global_transform * _squelette.get_bone_global_pose(_squelette.find_bone(nom))


func _poser_le_pied(sous: Vector3) -> void:
	var centre := Vector3(sous.x, sol(sous), sous.z)
	var rayon := float(reglages["pied_m"]) * echelle
	var touches: Array = []
	for groupe in ["joueur", "ennemis"]:
		for cible: Node3D in get_tree().get_nodes_in_group(groupe):
			var ecart := cible.global_position - centre
			var loin := Vector2(ecart.x, ecart.z).length()
			if absf(ecart.y) > 2.5 or loin > rayon * float(reglages["souffle"]):
				continue
			if groupe == "joueur":
				if humeur == Humeur.AMIE or not cible.get_node("CombatJoueur").est_vivant() or cible.get_node("CombatJoueur").protege():
					continue
			elif cible.get("personnage") == null or not cible.est_vivant() or Coulisses.y_est(cible):
				continue
			Bousculade.bousculer(cible, ecart, float(reglages["recul_m"]))
			if loin <= rayon:
				touches.append(cible)
				_ecraser(cible, groupe == "joueur")
	if not touches.is_empty():
		_noter("pied posé en %s : %s écrasé(s)" % [_debug().lieu(centre), ", ".join(touches.map(_debug().id_de))])
	pas.emit(centre, touches)


# Aucun bouclier n'arrête un pied pareil ; une esquive et la bulle, si (_poser_le_pied).
func _ecraser(cible: Node3D, heros: bool) -> void:
	if heros:
		var combat := cible.get_node("CombatJoueur")
		_debug().annoncer_attaque("vieille bête", "pied")
		combat.recevoir_degats(roundi(get_node("/root/Joueur").personnage.obtenir_pv_max() * float(reglages["part_du_heros"])), true, "vieille bête")
		return
	var gros: bool = cible.has_method("repoussable") and not cible.repoussable()
	_debug().annoncer_coup("vieille bête")
	Explosion.blesser(cible, roundi(cible.personnage.obtenir_pv_max() * float(reglages["part_du_gros" if gros else "part_de_l_ennemi"])), false)


func _coucher_les_arbres() -> void:
	var boule := SphereShape3D.new()
	boule.radius = 1.3 * echelle
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = boule
	requete.collision_mask = Calques.ARBRES
	requete.transform.origin = point_du_corps(Vector3(0.0, 0.9, 2.2))
	for touche in get_world_3d().direct_space_state.intersect_shape(requete, 12):
		if not Arbres.est_un_arbre(touche["collider"]):
			continue
		for metier in get_tree().get_nodes_in_group("metiers"):
			if metier.systeme == "bois" and metier.renverser(touche["collider"], avant(), humeur != Humeur.FUIT):
				break


# --- Son corps ----------------------------------------------------------------------

func _creer_le_modele() -> void:
	_taille = float(reglages["taille_du_modele"])
	_chute = Node3D.new()
	_chute.name = "Chute"
	_chute.position = Vector3(FLANC_DE_CHUTE, 0.0, 0.0) * echelle
	add_child(_chute)
	_modele = (load(reglages["modele"]) as PackedScene).instantiate()
	_modele.name = "Modele"
	_modele.scale = Vector3.ONE * echelle * _taille
	_modele.position = -_chute.position
	_chute.add_child(_modele)
	for nom: String in reglages["mailles"]:
		mailles.append(_modele.find_child(nom, true, false) as MeshInstance3D)
	for petite: MeshInstance3D in mailles.slice(1):
		petite.visibility_range_end = float(reglages["loin_m"])  # ses yeux : au-delà, quelques points de l'écran
	ombre = _modele.find_child(reglages["ombre_simple"], true, false) as MeshInstance3D
	_squelette = _modele.find_children("*", "Skeleton3D", true, false)[0]
	_lecteur = _modele.find_children("*", "AnimationPlayer", true, false)[0]
	_lecteur.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	for geste: String in reglages["gestes"].values():
		_lecteur.get_animation(geste).loop_mode = Animation.LOOP_LINEAR
	_lecteur.play(reglages["gestes"]["marche"])
	_repos_du_tronc = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * echelle * _taille), Vector3.ZERO) \
			* _squelette.get_bone_global_rest(_squelette.find_bone(TRONC))
	for os: String in JAMBES:
		_pieds[os] = {"corps": null, "leve": false, "repos": _squelette.get_bone_global_rest(_squelette.find_bone(os)).origin.y}
	add_child(Vue.new())


func _creer_le_corps() -> void:
	for os: String in _pieds:
		var jambe := CapsuleShape3D.new()
		jambe.radius = 0.36 * echelle
		jambe.height = 2.0 * echelle
		_pieds[os]["corps"] = _solide("Jambe" + os, jambe)
	var points := PackedVector3Array()
	for cran: Array in CRETE:
		for ecart: Array in FLANC:
			if ecart[0] > cran[2]:
				break
			for cote in [-1.0, 1.0]:
				points.append(Vector3(ecart[0] * cote, cran[1] - ecart[1], cran[0]) * echelle)
		points.append(Vector3(0.9, VENTRE, clampf(cran[0], -1.6, 1.6)) * echelle)
		points.append(Vector3(-0.9, VENTRE, clampf(cran[0], -1.6, 1.6)) * echelle)
	var enveloppe := ConvexPolygonShape3D.new()
	enveloppe.points = points
	dos = _solide("Dos", enveloppe)
	corde = Corde.new()
	corde.bete = self
	add_child(corde)
	_suivre_les_os()
	for i in reglages["lances"].size():
		var place: Array = reglages["lances"][i]
		var lance: Node3D = Lance.new()
		lance.bete = self
		lance.position = Vector3(place[0], place[1], place[2]) * echelle
		lance.rotation_degrees = Vector3(place[3], 0.0, place[4])
		dos.add_child(lance)
		lances.append(lance)
	if _souvenir.size() == lances.size():
		for i in lances.size():
			lances[i].mettre(_souvenir[i])
		if _nombre(Lance.Etat.SORTIE) == lances.size():
			_changer(Humeur.AMIE)
		elif _nombre(Lance.Etat.ENFONCEE) == lances.size():
			_changer(Humeur.MORTE)  # morte plus tôt dans la partie : elle n'est plus là
			_montrer(false)


# Sur le calque des arbres : il porte et arrête les corps, mais la caméra passe.
func _solide(nom: String, forme: Shape3D) -> AnimatableBody3D:
	var corps := AnimatableBody3D.new()
	corps.name = nom
	corps.top_level = true
	corps.sync_to_physics = false  # sa place est écrite à chaque image de physique
	corps.collision_layer = Calques.ARBRES
	corps.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = forme
	corps.add_child(collision)
	add_child(corps)
	return corps


# --- Monter -------------------------------------------------------------------------

## Pose un héros sur son dos, à cet endroit (échelle 1) : la nuque par défaut.
func deposer(heros: CharacterBody3D, local := NUQUE) -> void:
	var vol := heros.get_node_or_null("VolPlane")
	if vol != null:
		vol.arreter("sur la vieille bête")
	# Une poussée en cours (un pied qui vient de l'écraser) le ferait glisser jusqu'au bord.
	var pousse := heros.get_node_or_null(Bousculade.NOM)
	if pousse != null:
		pousse.set_physics_process(false)
	heros.global_position = point_du_corps(local)
	heros.velocity = Vector3.ZERO
	heros.cap = cap
	_camera_derriere(heros)
	heros.reset_physics_interpolation()
	_noter("le héros est sur son dos, en %s" % _debug().lieu(heros.global_position))
	monte.emit(heros)


func commande(arguments: PackedStringArray) -> String:
	var heros := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if heros == null or not heros.get_node("CombatJoueur").est_vivant():
		return "Pas maintenant."
	if dos == null:
		return "Elle arrive : redemande dans quelques secondes."
	for lance in lances:
		lance.lacher()
	var mot := "" if arguments.is_empty() else arguments[0].to_lower()
	if humeur == Humeur.MORTE or mot == "neuve":
		remettre(Lance.Etat.PLANTEE)
	match mot:
		"neuve":
			return "Ses trois lances sont de nouveau plantées."
		"amie":
			remettre(Lance.Etat.SORTIE)
			deposer(heros)
			return "Apaisée. Tu es sur sa nuque : elle va où tu regardes."
		"devant":
			_poser_devant(heros)
			return "Elle vient vers toi. La corde pend à son flanc gauche."
	if humeur != Humeur.AMIE:
		_changer(Humeur.CALME)  # sinon la secousse en cours le jette aussitôt
	_avant_secousse = float(reglages["premiere_secousse_s"])
	var prete := lances.filter(func(l: Node3D) -> bool: return l.etat == Lance.Etat.PLANTEE)
	deposer(heros, NUQUE if prete.is_empty() else prete[0].position / echelle + Vector3(-prete[0].position.x / echelle * 0.5, 0.3, -0.3))
	return "Elle va se secouer : clic droit sur une lance pour tenir."


func _poser_devant(heros: CharacterBody3D) -> void:
	var la := global_position + avant() * 9.0 * echelle
	heros.global_position = Vector3(la.x, sol(la) + 0.2, la.z)
	heros.velocity = Vector3.ZERO
	heros.cap = cap + PI
	_camera_derriere(heros)
	heros.reset_physics_interpolation()


func _camera_derriere(heros: CharacterBody3D) -> void:
	heros.camera_rig.tourner(angle_difference(heros.camera_rig.rotation.y, heros.cap + PI), 0.0, false)


func _noter(message: String) -> void:
	_debug().noter("bete", message)


func _debug() -> Node:
	return get_node("/root/Debug")
