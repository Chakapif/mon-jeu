extends "res://scripts/pnj.gd"
## =============================================================================
## mercenaire.gd — Un du groupe : il tient sa place, se bat ou soigne
## =============================================================================
## Repris de #877. Créé par compagnie.gd avec sa ligne de « mercenaires » dans
## data/siege_deux_temps.json. Il va aux ennemis proches de sa place par la carte des chemins,
## et y revient. Sa vie est une CibleDeMission : un ennemi de la vague attiré par lui la frappe
## (mission.gd). Ses coups n'attirent pas l'ennemi sur le héros (Mission.blesser).
## Corps réalistes déjà dans le jeu : le garde du grand siège, avec ses propres gestes, chacun
## dans sa tenue (« teinte »), et une habitante, avec les gestes réalistes (gestes_realistes.gd).
## Chaque ligne dit son modèle et ses gestes : « repos », « attaque », « course », « mort ».

signal tombe

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const CibleDeMission := preload("res://scripts/cible_de_mission.gd")
const Calques := preload("res://scripts/calques.gd")
const TAILLE_M := 1.8
const GRAVITE := 18.0
const RECALCUL_CHEMIN := 0.4
const REGARDE_S := 0.3   # entre deux recherches d'une proie
const ARRIVE_M := 0.6
const FLECHE_M_S := 26.0

var fiche: Dictionary
var compagnie: Node3D
var cible: Node3D         # sa vie, que les ennemis frappent

var _proie: Node3D        # ennemi à frapper, ou camarade à soigner
var _recharge := 0.0
var _impact_dans := -1.0
var _regarde_dans := 0.0
var _chemin := PackedVector3Array()
var _point := 0
var _chemin_perime_dans := 0.0


func _lire_la_fiche() -> Dictionary:
	return Catalogue.completer_pnj({"id": "mercenaire", "nom": fiche["nom"], "attitude": "amical",
		"modele": fiche["modele"], "points_de_vie": 1,
		"animations": {"repos": fiche["repos"], "attaque": fiche["attaque"], "poursuite": fiche["course"], "mort": fiche["mort"]}})


func _clips_en_plus() -> Array:
	return [fiche["course"], fiche["attaque"], fiche["mort"]]


func _boucles_en_plus() -> Array:
	return [fiche["course"]]


func _ready() -> void:
	super()
	_mettre_a_la_taille(float(fiche.get("taille_m", TAILLE_M)))
	compagnie.teindre(modele_racine, fiche.get("teinte", ""))
	add_to_group("mercenaires")  # une porte qu'ils gardent est défendue (ouvreur_de_murs.gd)
	# Personne ne bute sur lui : ni le héros, ni un ennemi en route, ni un camarade.
	collision_layer = 0
	collision_mask = Calques.OBSTACLES


## [param vague] : sa vie suit celle des ennemis. [param part] : celle qui lui reste.
func preparer(vague: int, part := 1.0) -> void:
	var vie := roundi(float(fiche["vie"]) * (1.0 + float(compagnie.reglages["vie_par_vague"]) * (maxi(vague, 1) - 1)))
	if cible == null:
		cible = CibleDeMission.poser(self, fiche["nom"], vie, 0.5)
		cible.detruite.connect(func(_de: Node3D) -> void: mourir())
	cible.pv_max = vie
	cible.pv = clampi(roundi(vie * part), 1, vie)


func est_vivant() -> bool:
	return cible != null and cible.est_debout()


## La part de vie qui lui reste : 0 s'il est tombé.
func part_de_vie() -> float:
	return float(cible.pv) / cible.pv_max if est_vivant() else 0.0


func mourir() -> void:
	if cible.est_debout():
		cible.pv = 0
	velocity = Vector3.ZERO
	_jouer(anim_mort, true)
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
			_proie = compagnie.a_soigner(self) if fiche.has("soin") else compagnie.proie(self)
		compagnie.attirer(self)
	if _impact_dans >= 0.0:
		_impact_dans -= delta
		if _impact_dans < 0.0:
			_agir()
		return
	if not is_instance_valid(_proie):
		_aller(delta, compagnie.place_de(self), ARRIVE_M)
		return
	var vers := _proie.global_position - global_position
	vers.y = 0.0
	var rayon: Variant = _proie.get("rayon_corps")
	if vers.length() > float(fiche["portee_m"]) + (float(rayon) if rayon != null else 0.0):
		_aller(delta, _proie.global_position, 0.0)
		return
	_regarder(vers)
	if _recharge <= 0.0:
		_recharge = float(fiche["cadence_s"])
		_impact_dans = float(fiche["delai_s"])
		_jouer(anim_attaque, true)
	elif not lecteur.is_playing():
		_jouer(anim_repos)


func _agir() -> void:
	if not is_instance_valid(_proie):
		return
	if fiche.has("soin"):
		compagnie.soigner(_proie, float(fiche["soin"]), float(fiche["soin_heros"]))
		return
	if fiche.get("fleche", false):
		_tirer(_proie)
		return
	compagnie.blesser(_proie, float(fiche["part_de_vie"]), fiche["nom"])
	if fiche.has("autour_m"):
		for autre: Node3D in compagnie.autour(_proie, float(fiche["autour_m"])):
			compagnie.blesser(autre, float(fiche["part_de_vie"]) / 2.0, fiche["nom"])


# La flèche ne se voit que voler : elle touche à l'arrivée si la proie est encore debout.
func _tirer(proie: Node3D) -> void:
	var fleche := MeshInstance3D.new()
	var tige := CylinderMesh.new()
	tige.top_radius = 0.02
	tige.bottom_radius = 0.02
	tige.height = 0.8
	fleche.mesh = tige
	get_parent().add_child(fleche)
	fleche.global_position = global_position + Vector3.UP * 1.2
	var but := proie.global_position + Vector3.UP
	if fleche.global_position.distance_to(but) > 0.1:
		fleche.look_at(but, Vector3.UP)
		fleche.rotate_object_local(Vector3.RIGHT, -PI / 2.0)
	var vol := fleche.create_tween()
	vol.tween_property(fleche, "global_position", but, fleche.global_position.distance_to(but) / FLECHE_M_S)
	vol.tween_callback(func() -> void:
		if is_instance_valid(proie):
			compagnie.blesser(proie, float(fiche["part_de_vie"]), fiche["nom"])
		fleche.queue_free())


func _aller(delta: float, but: Vector3, arret: float) -> void:
	var reste := but - global_position
	reste.y = 0.0
	if reste.length() <= arret:
		if lecteur.current_animation != bibliotheque_animations + "/" + anim_repos:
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
	if lecteur.current_animation != bibliotheque_animations + "/" + anim_poursuite:
		_jouer(anim_poursuite)


func _regarder(vers: Vector3) -> void:
	if vers.length() > 0.05:
		modele_racine.global_rotation.y = lerp_angle(modele_racine.global_rotation.y, atan2(vers.x, vers.z), 0.25)
