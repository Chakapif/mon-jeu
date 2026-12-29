extends "res://scripts/pnj.gd"
## =============================================================================
## mercenaire.gd — Un du groupe : il tient sa place, se bat, soigne ou trace un sceau
## =============================================================================
## Créé par compagnie.gd avec sa ligne de data/mercenaires.json. Il va aux ennemis proches
## de sa place par la carte des chemins, et y revient. Sa vie est une CibleDeMission : un
## ennemi en route vers le coffre, attiré, la frappe comme il frapperait le coffre.
##
## Le sceau de la gardienne se trace là où l'ennemi est au début : elle met "delai_s" à le
## fermer, et un coup reçu avant le brise. À nous de la protéger.
##
## Ses coups n'attirent pas l'ennemi sur le héros (Mission.blesser).

signal tombe

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const CibleDeMission := preload("res://scripts/cible_de_mission.gd")
const Calques := preload("res://scripts/calques.gd")
const SceauDeRunes := preload("res://scripts/sceau_de_runes.gd")
const COURSE := "Running_A"
const MORT := "Death_A"
const GRAVITE := 18.0
const RECALCUL_CHEMIN := 0.4
const REGARDE_S := 0.3   # entre deux recherches d'une proie
const ARRIVE_M := 0.6
const FLECHE_M_S := 26.0
const VERSION_SIMPLE := 15.0  # m, de la caméra
const SANS_POILS := 25.0      # m : fourrure, barbe et mèches ne se voient plus, les cheveux peints suffisent

var fiche: Dictionary
var compagnie: Node3D
var cible: Node3D         # sa vie, que les ennemis frappent

var _proie: Node3D        # ennemi à frapper, ou camarade à soigner
var _recharge := 0.0
var _impact_dans := -1.0
var _sceau: Node3D        # celui qu'elle trace
var _regarde_dans := 0.0
var _chemin := PackedVector3Array()
var _point := 0
var _chemin_perime_dans := 0.0


func _lire_la_fiche() -> Dictionary:
	# Ses armes sont dans son modèle : rien à lui mettre en main.
	return Catalogue.completer_pnj({"id": "mercenaire", "nom": fiche["nom"], "attitude": "amical",
		"modele": fiche["modele"], "points_de_vie": 1,
		"animations": {"repos": fiche["repos"], "attaque": fiche["attaque"], "poursuite": COURSE, "mort": MORT}})


func _ready() -> void:
	super()
	add_to_group("mercenaires")  # une porte qu'ils gardent est défendue (ouvreur_de_murs.gd)
	# Personne ne bute sur lui : ni le héros, ni un ennemi en route, ni un camarade.
	collision_layer = 0
	collision_mask = Calques.OBSTACLES
	if modele_racine.get_child_count() > 0 and _reprendre_ses_animations(modele_racine.get_child(0)):
		bibliotheque_animations = "combat"
		_jouer(anim_repos)
	simplifier_au_loin(modele_racine)


## De loin, une maille « X » laisse la place à sa version simple « X_loin », si elle en a une.
static func simplifier_au_loin(modele: Node) -> void:
	for simple: MeshInstance3D in modele.find_children("*_loin", "MeshInstance3D", true, false):
		var pleine := simple.get_parent().get_node_or_null(simple.name.trim_suffix("_loin")) as MeshInstance3D
		if pleine != null:  # sa tête, à part, reste
			simple.visibility_range_begin = VERSION_SIMPLE
			pleine.visibility_range_end = VERSION_SIMPLE
	for poils: MeshInstance3D in modele.find_children("*_poils", "MeshInstance3D", true, false):
		poils.visibility_range_end = SANS_POILS


# Chaque modèle apporte ses gestes, réglés pour son corps et ses armes.
func _reprendre_ses_animations(modele: Node) -> bool:
	for autre: AnimationPlayer in modele.find_children("*", "AnimationPlayer", true, false):
		if not autre.has_animation(fiche["attaque"]):
			continue
		var siennes := AnimationLibrary.new()
		for nom: String in [anim_repos, COURSE, fiche["attaque"], MORT]:
			var geste := autre.get_animation(nom).duplicate() as Animation  # l'import ne met aucune boucle
			geste.loop_mode = Animation.LOOP_LINEAR if nom in [anim_repos, COURSE] else Animation.LOOP_NONE
			siennes.add_animation(nom, geste)
		lecteur.root_node = lecteur.get_path_to(autre.get_node(autre.root_node))
		lecteur.add_animation_library("combat", siennes)
		return true
	return false


## [param vague] : sa vie suit celle des ennemis.
func preparer(vague: int) -> void:
	var vie := roundi(float(fiche["vie"]) * (1.0 + float(compagnie.reglages["vie_par_vague"]) * (vague - 1)))
	if cible == null:
		cible = CibleDeMission.poser(self, fiche["nom"], vie, 0.5)
		cible.detruite.connect(func(_de: Node3D) -> void: mourir())
		cible.touchee.connect(func(_pv: int, _de: Node3D) -> void: perdre_le_sceau())
	else:
		cible.pv_max = vie
		cible.pv = vie


func est_vivant() -> bool:
	return cible != null and cible.est_debout()


func mourir() -> void:
	if cible.est_debout():
		cible.pv = 0
	perdre_le_sceau()
	velocity = Vector3.ZERO
	_jouer(MORT, true)
	tombe.emit()


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITE * delta
	else:
		velocity.y = 0.0
	velocity.x = 0.0
	velocity.z = 0.0
	if est_vivant():
		_vivre(delta)
	move_and_slide()


func _vivre(delta: float) -> void:
	_recharge = maxf(_recharge - delta, 0.0)
	_regarde_dans -= delta
	if _regarde_dans <= 0.0:
		_regarde_dans = REGARDE_S
		if _impact_dans < 0.0:
			_proie = _choisir()
		compagnie.attirer(self)
	if _impact_dans >= 0.0:
		var geste_a := float(fiche.get("geste_s", -1.0))
		if _impact_dans > geste_a and _impact_dans - delta <= geste_a:
			_jouer(anim_attaque, true)
		_impact_dans -= delta
		if _impact_dans < 0.0:
			_agir()
		return
	if not is_instance_valid(_proie):
		_aller(delta, compagnie.place_de(self), ARRIVE_M)
		return
	var vers := _proie.global_position - global_position
	vers.y = 0.0
	if vers.length() > float(fiche["portee_m"]) + float(_proie.get("rayon_corps") if _proie.get("rayon_corps") != null else 0.0):
		_aller(delta, _proie.global_position, 0.0)
		return
	_regarder(vers)
	if _recharge <= 0.0:
		_recharge = float(fiche["cadence_s"])
		_impact_dans = float(fiche["delai_s"])
		_jouer(anim_repos if fiche.has("geste_s") else anim_attaque, true)
		if fiche.has("sceau"):
			_sceau = SceauDeRunes.poser(compagnie, _proie.global_position, float(fiche["sceau"]["rayon_m"]), _impact_dans)
	elif not lecteur.is_playing():
		_jouer(anim_repos)


func _choisir() -> Node3D:
	if fiche.has("soin"):
		return compagnie.a_soigner(self)
	return compagnie.au_milieu_des_autres(self) if fiche.has("sceau") else compagnie.proie(self)


## Frappée ou tombée pendant qu'elle traçait. Elle recommence, mais pas tout de suite.
func perdre_le_sceau() -> void:
	if not is_instance_valid(_sceau):
		return
	_sceau.briser()
	_sceau = null
	_impact_dans = -1.0
	_recharge = float(fiche["sceau"]["brise_s"])
	if est_vivant():
		_jouer(anim_repos)


func _agir() -> void:
	if is_instance_valid(_sceau):
		_sceau.fermer(float(fiche["sceau"]["tient_s"]))
		compagnie.sceller(_sceau.global_position, fiche)
		_sceau = null
		return
	if not is_instance_valid(_proie):
		return
	if fiche.has("soin"):
		compagnie.soigner(_proie, float(fiche["soin"]), float(fiche["soin_heros"]))
		return
	if fiche.has("fleche"):
		_tirer(_proie)
		return
	compagnie.blesser(_proie, float(fiche["part_de_vie"]))
	if fiche.has("autour_m"):
		for autre: Node3D in compagnie.autour(_proie, float(fiche["autour_m"])):
			compagnie.blesser(autre, float(fiche["part_de_vie"]) / 2.0)


# La flèche ne se voit que voler : elle touche à l'arrivée si la proie est encore debout.
func _tirer(proie: Node3D) -> void:
	var fleche: Node3D = (load(fiche["fleche"]) as PackedScene).instantiate()
	get_parent().add_child(fleche)
	fleche.global_position = global_position + Vector3.UP * 1.2
	var but := proie.global_position + Vector3.UP
	fleche.look_at(but, Vector3.UP)
	fleche.rotate_object_local(Vector3.RIGHT, -PI / 2.0)
	var vol := fleche.create_tween()
	vol.tween_property(fleche, "global_position", but, fleche.global_position.distance_to(but) / FLECHE_M_S)
	vol.tween_callback(func() -> void:
		if is_instance_valid(proie):
			compagnie.blesser(proie, float(fiche["part_de_vie"]))
		fleche.queue_free())


func _aller(delta: float, but: Vector3, arret: float) -> void:
	var reste := but - global_position
	reste.y = 0.0
	if reste.length() <= arret:
		if lecteur.current_animation != "combat/" + anim_repos:
			_jouer(anim_repos)
		return
	_chemin_perime_dans -= delta
	if _chemin_perime_dans <= 0.0:
		_chemin_perime_dans = RECALCUL_CHEMIN
		_chemin = Navigation.pour(self).chemin(global_position, but)
		_point = mini(1, maxi(_chemin.size() - 1, 0))
	var vers := but
	while _point < _chemin.size():
		vers = _chemin[_point]
		if Vector2(vers.x - global_position.x, vers.z - global_position.z).length() > 0.5:
			break
		_point += 1
	var sens := vers - global_position
	sens.y = 0.0
	sens = sens.normalized()
	velocity.x = sens.x * float(compagnie.reglages["allure"])
	velocity.z = sens.z * float(compagnie.reglages["allure"])
	_regarder(sens)
	if lecteur.current_animation != "combat/" + COURSE:
		_jouer(COURSE)


func _regarder(vers: Vector3) -> void:
	if vers.length() > 0.05:
		modele_racine.global_rotation.y = lerp_angle(modele_racine.global_rotation.y, atan2(vers.x, vers.z), 0.25)
