extends CharacterBody3D
## =============================================================================
## loup.gd — Le loup qu'on a sauvé court à côté du héros et mord ce qu'il combat
## =============================================================================
## Il aide sans jouer à la place du joueur : il mord l'ennemi que le héros a choisi, dès
## qu'il est désigné, ou sinon celui qui menace le héros. Chaque morsure vaut une part de
## l'attaque automatique du héros (« part_de_l_attaque »), et il retient sa proie par moments.
## Il n'attaque ni boss ni gardien. Dès qu'une barre de boss s'affiche, en vol ou là où
## aucun chemin ne mène, il s'assied et attend.
##
## Il ne gêne personne : aucun calque de collision, donc ni le héros, ni les ennemis, ni
## la caméra ne butent sur lui, et sa place est sur le côté, hors de la vue.
##
## L'ennemi qu'il mord peut le toucher. Après « coups_avant_de_tomber » coups, il reste
## couché jusqu'à ce qu'on lui donne une potion de vie. Il n'en meurt pas ; mais quand le
## héros meurt, il est perdu avec le reste (joueur.gd, « compagnon »).
## Réglages : data/loup.json. Posé par loup_de_la_carte.gd.
##
## Avec le système « nourriture » : nourri d'une portion du sac (clic droit ou F), il
## retrouve sa vie et mord plus fort un temps. Sans être nourri, il est comme avant
## (« repas » de loup.json ; « morsure_affame » et « signe » y restent, éteints).

## Le héros veut le soigner (clic droit ou F).
signal appele
signal tombe
signal a_mordu(cible: Node3D, degats: int)
## Le héros veut le nourrir (clic droit ou F, une portion dans le sac).
signal nourriture_demandee

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const Calques := preload("res://scripts/calques.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const CHEMIN := "res://scripts/bdd/data/loup.json"
const FONDU_LENT := 0.6  # s
const GROUPE := "loup"
const BARRES_DE_BOSS := &"barres_boss"
const RECALCUL_S := 0.3
const GRAVITE := 18.0
const COINCE_S := 0.6
const COUP := "morsure du loup"  ## le nom de son coup : chiffres_degats.gd lui donne sa couleur
const SYSTEME_NOURRITURE := "nourriture"

enum Etat { BLESSE, SUIT, MORD, TOMBE, ATTEND }

static var _reglages := {}

var etat := Etat.BLESSE
var vie := 1.0               ## part, de 0 à 1
var cible: Node3D
## Secondes de morsure plus forte, depuis son dernier repas.
var nourri_s := 0.0
## Secondes avant qu'il ait faim.
var faim_dans_s := 0.0

var _navigation: Node
var _joueur: CharacterBody3D
var _combat: Node
var _modele: Node3D
var _lecteur: AnimationPlayer
var _invite: Label3D
var _signe_faim: Label3D
var _chemin := PackedVector3Array()
var _point := 0
var _but := Vector3.INF
var _recalcul := 0.0
var _coince := 0.0
var _perdu := 0.0            # secondes loin du héros, ou sans chemin vers lui
var _recharge := 0.0
var _retient_dans := 0.0
var _impact_dans := -1.0
var _approche := 0.0         # secondes à courir vers sa proie sans l'atteindre
var _tranquille := 0.0       # secondes sans recevoir de coup
var _cote := 1.0
var _sans_mordre := 0.0      # secondes avec une proie, sans la mordre : écrites au journal
var _pourquoi := ""          # ce qui l'empêche de mordre en ce moment
var _f_a_servi := false


static func reglages() -> Dictionary:
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _reglages


func _ready() -> void:
	name = "Loup"
	add_to_group(GROUPE)
	add_to_group(ToucheFouiller.GROUPE)
	collision_layer = 0
	collision_mask = Calques.DECOR
	var forme := CollisionShape3D.new()
	forme.shape = SphereShape3D.new()
	forme.shape.radius = 0.35
	forme.position.y = 0.36
	add_child(forme)
	_navigation = Navigation.pour(self)
	_joueur = get_tree().get_first_node_in_group("joueur")
	_combat = _joueur.get_node("CombatJoueur")
	_installer_le_modele()
	_poser_l_invite()
	if reglages().has("repas"):
		faim_dans_s = float(reglages()["repas"]["faim_apres_s"])
		if str(reglages()["repas"].get("signe", "")) != "":
			_poser_le_signe_de_faim()
	_changer(etat)


func debout() -> bool:
	return etat in [Etat.SUIT, Etat.MORD, Etat.ATTEND]


## Il se relève et suit le héros. [param part] : sa vie.
func relever(part := 1.0) -> void:
	vie = part
	_tranquille = 0.0
	_changer(Etat.SUIT)


## Couché là où il est : il faut une potion.
func coucher() -> void:
	vie = 0.0
	_lacher()
	_changer(Etat.TOMBE)


func _changer(nouvel_etat: Etat) -> void:
	etat = nouvel_etat
	velocity = Vector3.ZERO
	match etat:
		Etat.BLESSE, Etat.TOMBE:
			_jouer("couche")
			if reglages()["animations"].has("allonge"):  # il respire, une fois à terre
				_lecteur.queue(reglages()["animations"]["allonge"])
		Etat.ATTEND:
			_jouer("assis")
	_invite.text = ToucheFouiller.invite("nourrir le loup" if debout() else "soigner le loup avec une potion de vie")


# --- Son corps ----------------------------------------------------------------

func _installer_le_modele() -> void:
	_modele = (load(reglages()["modele"]) as PackedScene).instantiate()
	_modele.scale = Vector3.ONE * float(reglages()["taille"])
	_modele.rotation_degrees.y = reglages()["tourne_degres"]
	add_child(_modele)
	_lecteur = _modele.find_children("*", "AnimationPlayer", true, false)[0]
	_lecteur.playback_default_blend_time = 0.18
	for quoi: String in ["repos", "assis", "marche", "course", "allonge"]:
		if reglages()["animations"].has(quoi):
			_lecteur.get_animation(reglages()["animations"][quoi]).loop_mode = Animation.LOOP_LINEAR


func _jouer(quoi: String, vitesse := 1.0) -> void:
	var clip: String = reglages()["animations"][quoi]
	_lecteur.speed_scale = vitesse
	if _lecteur.current_animation != clip and _lecteur.assigned_animation != clip or quoi == "mord":
		# S'asseoir ou se coucher prend du temps, sinon il y passe d'un coup.
		_lecteur.play(clip, FONDU_LENT if quoi in ["assis", "couche"] else -1.0)


func _poser_l_invite() -> void:
	_invite = Label3D.new()
	_invite.position.y = 1.5
	_invite.pixel_size = 0.001
	_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_invite.no_depth_test = true
	_invite.fixed_size = true
	_invite.font_size = 32
	_invite.outline_size = 8
	_invite.visible = false
	add_child(_invite)
	var zone := Area3D.new()
	zone.name = "Clic"
	zone.collision_layer = Calques.CLIC_PNJ
	zone.collision_mask = 0
	zone.monitoring = false
	var forme := CollisionShape3D.new()
	forme.shape = SphereShape3D.new()
	forme.shape.radius = 0.8
	forme.position.y = 0.5
	zone.add_child(forme)
	add_child(zone)


# --- Chaque image -------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_invite.visible = a_portee()
	if _signe_faim != null:
		_signe_faim.visible = debout() and affame()
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITE * delta
	velocity.x = 0.0
	velocity.z = 0.0
	if debout():
		_vivre(delta)
	move_and_slide()


func _vivre(delta: float) -> void:
	_avoir_faim(delta)
	_recharge = maxf(_recharge - delta, 0.0)
	_retient_dans = maxf(_retient_dans - delta, 0.0)
	_recalcul -= delta
	_tranquille += delta
	if _tranquille > float(reglages()["vie"]["se_remet_apres_s"]):
		vie = minf(vie + float(reglages()["vie"]["se_remet_par_s"]) * delta, 1.0)
	if doit_attendre():
		_retenu(delta)
		if etat != Etat.ATTEND:
			_lacher()
			_changer(Etat.ATTEND)
		return
	if etat == Etat.ATTEND:
		_changer(Etat.SUIT)
	_choisir_sa_cible()
	if cible != null:
		_pourquoi = ""
		_mordre(delta)
		_dire_pourquoi(delta)
	else:
		_sans_mordre = 0.0
		_suivre(delta)


## Un boss se bat, ou le héros est en vol : ce n'est pas son combat.
func doit_attendre() -> bool:
	if not _combat.est_vivant() or _combat.plane() or _joueur.get_node("VolPlane").actif():
		return true
	return get_tree().get_nodes_in_group(BARRES_DE_BOSS).any(func(b: CanvasLayer) -> bool: return b.visible)


# --- Suivre -------------------------------------------------------------------

func _suivre(delta: float) -> void:
	var regle: Dictionary = reglages()["suit"]
	var loin := global_position.distance_to(_joueur.global_position)
	_perdu = _perdu + delta if loin > float(regle["rejoint_au_dela_m"]) or _coince > 1.5 else 0.0
	if _perdu > float(regle["rejoint_apres_s"]):
		_rejoindre()
		return
	var place := _sa_place()
	var reste := Vector2(place.x - global_position.x, place.z - global_position.z).length()
	# Arrivé, il ne repart que si le héros s'est vraiment éloigné.
	if etat == Etat.SUIT and _but == Vector3.INF and reste < float(regle["repart_m"]) and not _gene_la_vue():
		_jouer("repos" if loin < 12.0 else "assis")
		return
	if reste < 0.5:
		_but = Vector3.INF
		_jouer("repos")
		return
	# À côté du héros, il va à son allure : sans cela il ralentit et repart sans cesse.
	var allure := float(regle["course_m_s"])
	if loin <= float(regle["court_au_dela_m"]):
		var la_sienne := Vector2(_joueur.velocity.x, _joueur.velocity.z).length()
		allure = clampf(la_sienne * 1.05, float(regle["marche_m_s"]), allure)
	_aller(place, allure, delta)


# À côté du héros, un peu devant : jamais entre lui et la caméra.
func _sa_place() -> Vector3:
	var regle: Dictionary = reglages()["suit"]
	var devant: Vector3 = _joueur.devant()
	var droite := devant.cross(Vector3.UP).normalized()
	var ecart := (global_position - _joueur.global_position).dot(droite)
	if absf(ecart) > 1.0:
		_cote = signf(ecart)  # il reste du côté où il court déjà
	return _navigation.point_praticable(_joueur.global_position
		+ droite * _cote * float(regle["cote_m"]) + devant * float(regle["devant_m"]))


func _gene_la_vue() -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return false
	var tete := _joueur.global_position + Vector3.UP * 1.2
	var moi := global_position + Vector3.UP * 0.6
	return moi.distance_to(Geometry3D.get_closest_point_to_segment(moi, camera.global_position, tete)) \
		< float(reglages()["suit"]["loin_de_la_camera_m"]) and moi.distance_to(tete) > 1.0


# Trop loin, ou bloqué : il réapparaît derrière le héros, hors de sa vue.
func _rejoindre() -> void:
	_perdu = 0.0
	_coince = 0.0
	var derriere: Vector3 = _joueur.global_position - _joueur.devant() * 9.0
	var route: PackedVector3Array = _navigation.chemin(_joueur.global_position, _navigation.point_praticable(derriere))
	if route.is_empty() or absf(route[-1].y - _joueur.global_position.y) > 6.0:
		return  # le héros est là où il ne peut pas venir : une île, un toit
	global_position = route[-1] + Vector3.UP * 0.1
	reset_physics_interpolation()
	_but = Vector3.INF
	_chemin = PackedVector3Array()
	_noter("rejoint le héros")


func _aller(but: Vector3, allure: float, delta: float) -> void:
	if _recalcul <= 0.0 and (_but == Vector3.INF or _but.distance_to(but) > 0.8 or _point >= _chemin.size()):
		_recalcul = RECALCUL_S
		_but = but
		_chemin = _navigation.chemin(global_position, but)
		_point = 1
	while _point < _chemin.size() and Vector2(_chemin[_point].x - global_position.x,
			_chemin[_point].z - global_position.z).length() < 0.45:
		_point += 1
	var vers := (_chemin[_point] if _point < _chemin.size() else but) - global_position
	vers.y = 0.0
	if vers.length() < 0.05:
		return
	var sens := vers.normalized()
	velocity.x = sens.x * allure
	velocity.z = sens.z * allure
	_tourner(sens, delta)
	var fait := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	_coince = _coince + delta if fait < allure * 0.2 else 0.0
	# Les pattes suivent le sol : chaque clip a l'allure pour laquelle il est fait.
	var quoi := "course" if allure > float(reglages()["suit"]["marche_m_s"]) * 1.2 else "marche"
	_jouer(quoi, allure / float(reglages()["allure_des_clips_m_s"][quoi]))


func _tourner(sens: Vector3, delta: float) -> void:
	rotation.y = rotate_toward(rotation.y, atan2(sens.x, sens.z), delta * 9.0)


# --- Mordre -------------------------------------------------------------------

# Celui que le héros a choisi, dès qu'il l'est ; sinon celui qui le menace, le plus proche.
func _choisir_sa_cible() -> void:
	var voulue: Node3D = _joueur.get_node("Ciblage").cible_actuelle()
	if voulue != null and not _peut_mordre(voulue, true):
		voulue = null
	if voulue == null:
		voulue = _qui_menace()
	# Une proie disparue vaut « null » : c'est son état qui dit qu'il mordait encore.
	if voulue == cible and etat == (Etat.SUIT if voulue == null else Etat.MORD):
		return
	_lacher()
	cible = voulue
	if cible != null:
		_changer(Etat.MORD)
		cible.coup_donne.connect(_sur_coup_de_la_cible)
	else:
		_changer(Etat.SUIT)


# L'ennemi le plus proche du héros qui le poursuit ou le frappe, ou null. Celui qu'il mord
# déjà reste le sien tant qu'il menace. Le chemin, cher à calculer, n'est cherché que pour
# les trois plus proches.
func _qui_menace() -> Node3D:
	if is_instance_valid(cible) and _peut_mordre(cible):
		return cible
	var loin_max := float(reglages()["morsure"]["loin_du_heros_m"])
	var proches: Array = []
	for ennemi: Node3D in get_tree().get_nodes_in_group("ennemis"):
		if ennemi.get("etat") == null or ennemi.get("donnees") == null or not ennemi.has_signal("coup_donne") \
				or not ennemi.has_method("est_vivant") or not ennemi.est_vivant() \
				or not ennemi.etat in [ennemi.Etat.POURSUITE, ennemi.Etat.ATTAQUE, ennemi.Etat.TOUCHE]:
			continue
		var loin := ennemi.global_position.distance_to(_joueur.global_position)
		if loin < loin_max:
			proches.append([loin, ennemi])
	proches.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	for paire: Array in proches.slice(0, 3):
		if _peut_mordre(paire[1]):
			return paire[1]
	return null


## [param choisi] : le héros l'a désigné ; il n'a pas besoin de se battre déjà.
func _peut_mordre(ennemi: Node3D, choisi := false) -> bool:
	if not is_instance_valid(ennemi) or not ennemi.is_in_group("ennemis") or not ennemi.has_signal("coup_donne") \
			or not ennemi.est_vivant() or ennemi.is_in_group("boss") or ennemi.get("donnees") == null:
		return false
	if ennemi.donnees.get("famille", "") in ["gardien", "mannequin", "fantome"] or not ennemi.repoussable():
		return false
	return (choisi or ennemi.etat in [ennemi.Etat.POURSUITE, ennemi.Etat.ATTAQUE, ennemi.Etat.TOUCHE]) \
		and ennemi.global_position.distance_to(_joueur.global_position) < float(reglages()["morsure"]["loin_du_heros_m"]) \
		and (ennemi == cible or _navigation.mene_a(global_position, ennemi.global_position))


func _lacher() -> void:
	if is_instance_valid(cible) and cible.coup_donne.is_connected(_sur_coup_de_la_cible):
		cible.coup_donne.disconnect(_sur_coup_de_la_cible)
	cible = null
	_impact_dans = -1.0
	_approche = 0.0
	_but = Vector3.INF


func _mordre(delta: float) -> void:
	var regle: Dictionary = reglages()["morsure"]
	var vers := cible.global_position - global_position
	vers.y = 0.0
	var bord: float = cible.distance_bord(global_position)
	if _impact_dans >= 0.0:
		_impact_dans -= delta
		_tourner(vers.normalized(), delta)
		if _impact_dans < 0.0:
			# Un pas de côté pendant le geste ne fait pas rater (journal du test, 30/12 : morsures manquées à 1,9 et 2,2 m).
			if bord <= float(regle["portee_m"]) + 1.0:
				_planter_les_crocs()
			else:
				_noter("morsure manquée : %s s'est écarté à %.1f m" % [get_node("/root/Debug").id_de(cible), bord])
		return
	if bord > float(regle["portee_m"]):
		# Un mur à contourner, un détour sans fin : il repart d'à côté du héros.
		_approche += delta
		_pourquoi = "trop loin (%.1f m)" % bord
		if _approche > float(reglages()["suit"]["rejoint_apres_s"]):
			_approche = 0.0
			_noter("chemin bloqué vers %s : il revient au héros" % get_node("/root/Debug").id_de(cible))
			_rejoindre()
			return
		_aller(_son_flanc(), float(reglages()["suit"]["course_m_s"]), delta)
		return
	_approche = 0.0
	_tourner(vers.normalized(), delta)
	if _recharge > 0.0:
		if _lecteur.current_animation != reglages()["animations"]["mord"]:  # il finit son geste
			_jouer("repos")
		return
	_recharge = regle["recharge_s"]
	_impact_dans = regle["annonce_s"]
	# Les crocs se referment à l'impact : « crocs_a_s » est ce moment dans le clip.
	_jouer("mord", float(regle.get("crocs_a_s", _impact_dans)) / _impact_dans)


# Par le côté de l'ennemi, à l'opposé du héros : il ne se met pas entre les deux.
func _son_flanc() -> Vector3:
	var sens := (cible.global_position - _joueur.global_position).slide(Vector3.UP).normalized()
	var cote := sens.cross(Vector3.UP) * _cote
	return _navigation.point_praticable(cible.global_position + (cote + sens * 0.5).normalized() * 1.3)


## Une part de l'attaque automatique du héros : son niveau, son arme, ses potions, et
## l'attaque fixée par /degats, comme les sorts.
func degats_d_une_morsure() -> int:
	var heros := get_node("/root/Joueur")
	return maxi(roundi(heros.attaque_automatique() * float(reglages()["morsure"]["part_de_l_attaque"]) * facteur_morsure()), 1)


func _planter_les_crocs() -> void:
	var regle: Dictionary = reglages()["morsure"]
	var degats := degats_d_une_morsure()
	var mordu := cible
	var debug := get_node("/root/Debug")
	debug.annoncer_coup(COUP)
	var pris := Explosion.blesser(mordu, degats, false)
	get_node("/root/Sons").jouer("morsure_loup", global_position)
	_noter("morsure : %d sur %s (%d voulus, %.0f %% de l'attaque du héros, %d), à %.1f m du héros" % [
		pris, debug.id_de(mordu), degats, 100.0 * float(regle["part_de_l_attaque"]),
		get_node("/root/Joueur").attaque_automatique(), mordu.global_position.distance_to(_joueur.global_position)])
	a_mordu.emit(mordu, degats)
	if _retient_dans > 0.0 or not is_instance_valid(mordu) or not mordu.est_vivant():
		return
	var controles := Controles.de(mordu)
	if controles != null and controles.ralentir(regle["retient_part"], regle["retient_s"]):
		_retient_dans = regle["retient_recharge_s"]
		_noter("mord et retient %s" % get_node("/root/Debug").id_de(mordu))


# L'ennemi frappe : à sa portée et devant lui, le loup prend le coup aussi.
func _sur_coup_de_la_cible() -> void:
	var vers := global_position - cible.global_position
	vers.y = 0.0
	if vers.length() > float(reglages()["vie"]["portee_des_coups_m"]) \
			or vers.normalized().dot(cible.modele_racine.global_basis.z) < 0.2:
		return
	encaisser()


func encaisser() -> void:
	_tranquille = 0.0
	vie -= 1.0 / float(reglages()["vie"]["coups_avant_de_tomber"])
	if vie > 0.01:
		return
	coucher()
	_noter("tombé en %s" % global_position.snappedf(0.1))
	tombe.emit()


# --- Le soigner ---------------------------------------------------------------

func a_portee() -> bool:
	return (not debout() or veut_manger()) and _combat.est_vivant() \
		and _joueur.global_position.distance_to(global_position) <= float(reglages()["vie"]["soigne_m"])


## Pourquoi il ne répond pas au clic (refus.gd), "" s'il répond.
func raison_du_refus() -> String:
	if not debout() or veut_manger():
		return ""
	if nourri_s > 0.0:
		return "ton loup n'a plus faim"
	return "rien à donner à ton loup" if _nourriture_active() else "ton loup te suit déjà"


func clic_droit() -> bool:
	if debout():
		if not veut_manger():
			return false
		nourriture_demandee.emit()
		return true
	appele.emit()
	return true


func _shortcut_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("fouiller"):
		_f_a_servi = a_portee()
		# Un corps, une porte, un coffre passent avant le repas du loup, qui court toujours à côté.
		var butin := ToucheFouiller.butin_joueur(self)
		if _f_a_servi and debout() and (_autre_chose_a_portee()
				or butin != null and butin._corps_marques().any(butin.a_portee)):
			_f_a_servi = false
		if _f_a_servi:
			if debout():
				nourriture_demandee.emit()
			else:
				appele.emit()


# Autre chose que F ouvrirait en même temps (touche_fouiller.gd, GROUPE).
func _autre_chose_a_portee() -> bool:
	return get_tree().get_nodes_in_group(ToucheFouiller.GROUPE).any(func(n: Node) -> bool:
		return n != self and n.has_method("a_portee") and n.a_portee())


# --- Le nourrir ---------------------------------------------------------------

func _nourriture_active() -> bool:
	return Catalogue.systeme_actif(SYSTEME_NOURRITURE) and reglages().has("repas")


## Longtemps sans manger. Choix de l'utilisateur : sans effet (« morsure_affame » à 1).
func affame() -> bool:
	return _nourriture_active() and faim_dans_s <= 0.0


## Debout, pas nourri, une portion dans le sac : un clic ou F le nourrit.
func veut_manger() -> bool:
	return debout() and _nourriture_active() and nourri_s <= 0.0 and _a_de_quoi_le_nourrir()


func _a_de_quoi_le_nourrir() -> bool:
	var sac: Inventaire = get_node("/root/Joueur").inventaire
	return sac.cases().any(func(pile: Dictionary) -> bool:
		return Catalogue.obtenir_objet(str(pile.get("cle", ""))).get("type", "") == "nourriture")


## Par combien multiplier sa morsure : plus fort nourri, moins fort affamé.
func facteur_morsure() -> float:
	if not _nourriture_active():
		return 1.0
	if nourri_s > 0.0:
		return float(reglages()["repas"]["morsure_nourri"])
	return float(reglages()["repas"]["morsure_affame"]) if affame() else 1.0


## Une portion : sa vie revient au plein, il mord plus fort un temps.
func nourrir() -> void:
	var regle: Dictionary = reglages()["repas"]
	vie = 1.0
	nourri_s = float(regle["nourri_s"])
	faim_dans_s = float(regle["faim_apres_s"])
	_changer(etat)


func _avoir_faim(delta: float) -> void:
	if not _nourriture_active():
		return
	if nourri_s > 0.0:
		nourri_s = maxf(nourri_s - delta, 0.0)
		if nourri_s == 0.0:
			_noter("plus nourri : sa morsure redevient ordinaire")
	if faim_dans_s > 0.0:
		faim_dans_s = maxf(faim_dans_s - delta, 0.0)
		if faim_dans_s == 0.0:
			_noter("a faim depuis son dernier repas : morsure ×%.1f, en %s" % [facteur_morsure(),
				global_position.snappedf(0.1)])
			_changer(etat)


func _poser_le_signe_de_faim() -> void:
	var regle: Dictionary = reglages()["repas"]
	_signe_faim = Label3D.new()
	_signe_faim.name = "SigneFaim"
	_signe_faim.text = str(regle["signe"])
	_signe_faim.modulate = Color(str(regle["couleur_signe"]))
	_signe_faim.position.y = 1.2
	_signe_faim.pixel_size = 0.001
	_signe_faim.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_signe_faim.fixed_size = true
	_signe_faim.font_size = 26
	_signe_faim.outline_size = 6
	_signe_faim.visible = false
	add_child(_signe_faim)


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)


# Retenu (un boss se bat, le héros vole) alors que le héros a une cible : il le dit.
func _retenu(delta: float) -> void:
	if _joueur.get_node("Ciblage").cible_actuelle() == null:
		_sans_mordre = 0.0
		return
	_pourquoi = "retenu : un boss se bat" if _combat.est_vivant() and not _combat.plane() \
			and not _joueur.get_node("VolPlane").actif() else "retenu : le héros vole ou est mort"
	_dire_pourquoi(delta)


# Chaque seconde avec une proie et sans la mordre, la raison au journal.
func _dire_pourquoi(delta: float) -> void:
	if _pourquoi == "":
		_sans_mordre = 0.0
		return
	_sans_mordre += delta
	if _sans_mordre >= 1.0:
		_sans_mordre -= 1.0
		_noter("ne mord pas : %s" % _pourquoi)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("loup", message)
