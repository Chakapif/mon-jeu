extends "res://scripts/ennemi.gd"
## =============================================================================
## gardien.gd — Le monstre qui garde une île volante
## =============================================================================
## Un ennemi de la table (pnjs.json) qui ne quitte pas son île et ne tombe jamais.
## Pour s'approcher, il a la conduite de tous les ennemis (ennemi.gd), sur la carte des
## chemins des îles (chemins_des_iles.gd) ; sans elle, il va tout droit. Toutes ses
## attaques préviennent, exactement sur ce qui touche, et aucune ne pousse le joueur :
## par le sol qui travaille (effets_zone/choc.gd) avec le système « zones_en_relief »,
## sinon par une zone rouge. Réglages : data/gardiens_iles.json.

const Effets := preload("res://scripts/effets_danger.gd")
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const CHOC := preload("res://scenes/effets_zone/choc.tscn")
const CorpsBoss := preload("res://scripts/corps_boss.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const BOULE := "res://scenes/effets/feu.tscn"
const ROUGE := Color(1.0, 0.04, 0.02, 0.5)
const HAUTEUR_TOUCHEE := 3.0
const BOND := 0.4  # secondes de saut, à la fin de l'annonce
const SANS_ROUTE_S := 1.5  # aucune route ne l'approche plus : tout droit pendant ce temps
## Ce que chaque attaque fait au sol, chez choc.gd. Le monstre, lui, donne sa « matiere ».
const FORMES := {"devant": "cratere", "saut": "onde", "pluie": "gerbe", "cone": "sillons"}

var centre_ile: Vector3
var rayon_ile := 8.0
var marge_bord := 1.2
var sol_ile := Color("57534c")  ## la couleur du sol qu'il casse
var reglage: Dictionary
var gains: Dictionary   ## son butin (data/gardiens_iles.json)
var duree_corps := 0.0  ## 0 : jusqu'à la fouille
var chemins: Node      ## la carte des chemins des îles ; null : il va tout droit
var actif := false     ## faux pendant son arrivée : il n'attaque ni n'encaisse
var zones: Array = []  ## l'attaque annoncée : {centre, rayon, devant, demi_angle, noeud}
var annonce := 0.0     ## temps restant avant l'impact

var _attente := 0.5  # la première attaque vient vite : le combat est court
var _depart_du_bond := Vector3.ZERO
var _frappe := false  # le geste de l'attaque annoncée est parti
var _flammes: Array[Node3D] = []
var _tout_droit := 0.0  # secondes


func _ready() -> void:
	super()
	var taille := float(reglage["taille"])
	_prendre_du_volume(taille)
	if reglage.has("teinte"):
		_enflammer(Color(str(reglage["teinte"])), taille)


func _physics_process(delta: float) -> void:
	vitesse_voulue = Vector3.ZERO
	if etat == Etat.MORT or not actif:
		return
	_trouver_le_joueur()
	# Joueur mort ou parti de l'île : il l'attend, avec la vie qui lui reste.
	if _joueur == null or not _joueur_vivant() or not sur_l_ile(_joueur.global_position):
		_annuler()
		if not lecteur.is_playing():
			_jouer(anim_repos)
		return
	var vers := _joueur.global_position - global_position
	vers.y = 0.0
	if not zones.is_empty():
		_preparer_l_impact(delta)
		return
	_attente -= delta
	_regarder(vers)
	var distance := vers.length()
	var voulue := float(reglage.get("distance_m", 0.0))
	var allure := 0.0
	if distance < voulue - 1.0:
		allure = -vitesse
	elif distance > maxf(voulue, float(reglage["portee_m"]) * 0.7):
		allure = vitesse
	_tout_droit = maxf(_tout_droit - delta, 0.0)
	var contourne := chemins != null and allure > 0.0 and _tout_droit <= 0.0
	velocity = Vector3.ZERO
	if contourne:
		_navigation = _carte_des_chemins()
		_avancer(delta, _joueur.global_position)
		if velocity == Vector3.ZERO:
			_tout_droit = SANS_ROUTE_S
	if velocity == Vector3.ZERO:
		velocity = vers.normalized() * allure
	vitesse_voulue = velocity
	if allure != 0.0:
		move_and_slide()
		if contourne:
			_contourner(delta, _joueur.global_position)
		_jouer(anim_poursuite)
	elif not lecteur.is_playing() or lecteur.current_animation.ends_with(anim_poursuite):
		_jouer(anim_repos)
	global_position = _ramener(global_position)
	if _attente <= 0.0 and distance <= float(reglage["portee_m"]):
		attaquer()


# La carte du sol (ennemi.gd) ne monte pas jusqu'aux îles, et celle des îles n'en descend
# pas. « en_bas » : il a sauté de la sienne après le joueur (gardien_realiste.gd).
func _carte_des_chemins() -> Node:
	return Navigation.pour(self) if has_method("en_bas") and call("en_bas") else chemins


## Annonce l'attaque. Faux : elle ne laisserait aucun abri, il patiente.
func attaquer() -> bool:
	var ici := _ramener(_joueur.global_position)
	var devant := _joueur.global_position - global_position
	devant.y = 0.0
	devant = devant.normalized() if devant.length() > 0.1 else Vector3.BACK
	var rayon := float(reglage["rayon_m"])
	var nouvelles: Array = []
	match str(reglage["attaque"]):
		"devant":
			nouvelles.append(_zone(global_position + devant * float(reglage["devant_m"]), rayon))
		"saut":
			nouvelles.append(_zone(ici, rayon))
		"cone":
			nouvelles.append(_zone(global_position, rayon, devant, float(reglage["demi_angle"])))
		"pluie":
			nouvelles.append(_zone(ici, rayon))
			for i in int(reglage["nombre"]) - 1:
				var ecart := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) \
						* randf_range(rayon, float(reglage["dispersion_m"]))
				nouvelles.append(_zone(_ramener(ici + ecart), rayon))
	if not reste_un_abri(nouvelles):
		_attente = 0.5
		return false
	zones = nouvelles
	for zone: Dictionary in zones:
		_dessiner(zone)
	annonce = float(reglage["annonce_s"])
	_depart_du_bond = global_position
	_regarder(devant)
	_frappe = false
	_jouer(anim_repos)
	return true


## Vrai si "point" est touché par la zone : la même forme que le dessin.
func touche(zone: Dictionary, point: Vector3) -> bool:
	var ecart: Vector3 = point - zone["centre"]
	var a_plat := Vector2(ecart.x, ecart.z)
	if a_plat.length() > zone["rayon"] or absf(ecart.y) > HAUTEUR_TOUCHEE:
		return false
	var devant: Vector3 = zone["devant"]
	return zone["demi_angle"] >= 180.0 or a_plat.length() < 0.01 \
			or absf(Vector2(devant.x, devant.z).angle_to(a_plat)) <= deg_to_rad(zone["demi_angle"])


## Un point de l'île hors des zones données, du feu et du piqué du dragon.
func reste_un_abri(menaces: Array) -> bool:
	var dragon := get_tree().get_first_node_in_group("dragon_attaques")
	for part: float in [0.0, 0.35, 0.65, 0.9]:
		for i in 12:
			var point := centre_ile + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 12.0) * rayon_ile * part
			if not _dans_une_zone(menaces, point) and not _dragon_menace(dragon, point):
				return true
	return false


func sur_l_ile(point: Vector3) -> bool:
	return Bulle.distance_a_plat(point, centre_ile) <= rayon_ile + 0.5 and absf(point.y - centre_ile.y) < 4.0


func _dans_une_zone(menaces: Array, point: Vector3) -> bool:
	for zone: Dictionary in menaces:
		if touche(zone, point):
			return true
	return false


# Ramené à l'intérieur du bord, au niveau du sol de l'île.
func _ramener(point: Vector3) -> Vector3:
	var ecart := point - centre_ile
	ecart.y = 0.0
	return centre_ile + ecart.limit_length(rayon_ile - marge_bord)


func _dragon_menace(dragon: Node, point: Vector3) -> bool:
	if dragon == null:
		return false
	for arc in dragon.arcs:
		if arc.menace(point, dragon._horloge, 0.6):
			return true
	return dragon.genre == "pique" \
			and Bulle.distance_a_plat(point, dragon.zone_centre) <= float(dragon.reglages["pique"]["rayon_m"]) + 0.5


func _zone(centre: Vector3, rayon: float, devant := Vector3.BACK, demi_angle := 180.0) -> Dictionary:
	return {"centre": Vector3(centre.x, centre_ile.y, centre.z), "rayon": rayon,
		"devant": devant, "demi_angle": demi_angle, "noeud": null}


func _dessiner(zone: Dictionary) -> void:
	if not Catalogue.systeme_actif("zones_en_relief"):
		_dessiner_en_rouge(zone)
		return
	var effet := CHOC.instantiate()
	effet.name = "ZoneGardien"
	effet.boss = str(reglage.get("matiere", "pierre"))
	effet.forme = FORMES[reglage["attaque"]]
	effet.geste = "esquiver"
	effet.teinte_du_sol = sol_ile
	effet.limite = Vector4(centre_ile.x, centre_ile.y, centre_ile.z, rayon_ile)
	add_child(effet, true)
	var sol := EffetZone.rond(zone["rayon"]) if zone["demi_angle"] >= 180.0 \
			else EffetZone.cone(Vector3.ZERO, zone["devant"], 2.0 * zone["demi_angle"], zone["rayon"])
	effet.annoncer(Transform3D(Basis.IDENTITY, zone["centre"]), sol[0], sol[1], global_position)
	zone["noeud"] = effet


func _dessiner_en_rouge(zone: Dictionary) -> void:
	var ancre := Node3D.new()
	ancre.name = "ZoneGardien"
	ancre.top_level = true
	add_child(ancre, true)
	ancre.global_position = zone["centre"]
	if zone["demi_angle"] >= 180.0:
		Effets.disque(ancre, zone["rayon"], ROUGE)
	else:
		var points := PackedVector3Array([Vector3.ZERO])
		var devant: Vector3 = zone["devant"]
		for i in 13:
			var angle := deg_to_rad(lerpf(-zone["demi_angle"], zone["demi_angle"], i / 12.0))
			points.append(devant.rotated(Vector3.UP, angle) * float(zone["rayon"]))
		Effets.contour(ancre, points, ROUGE)
	zone["noeud"] = ancre


func _preparer_l_impact(delta: float) -> void:
	annonce -= delta
	for zone: Dictionary in zones:
		if zone["noeud"] is EffetZone:
			zone["noeud"].suivre(clampf(1.0 - annonce / float(reglage["annonce_s"]), 0.0, 1.0))
	# Le geste finit avec l'annonce : le coup se voit quand il touche.
	if not _frappe and annonce <= _duree_du_geste(anim_attaque):
		_frappe = true
		_jouer(anim_attaque, true)
	if reglage["attaque"] == "saut" and annonce < BOND:
		var centre: Vector3 = zones[0]["centre"]
		var arrivee := _ramener(centre + (_depart_du_bond - centre).limit_length(1.2))
		var part := clampf(1.0 - annonce / BOND, 0.0, 1.0)
		global_position = _depart_du_bond.lerp(arrivee, part) + Vector3.UP * sin(part * PI) * 4.0
	if annonce > 0.0:
		return
	var atteints := Cibles.touchables(self).filter(func(qui: Node3D) -> bool: return _dans_une_zone(zones, qui.global_position))
	CoupEvite.juger(get_tree(), func(point: Vector3) -> bool: return _dans_une_zone(zones, point),
		self, reglage["attaque"])
	for zone: Dictionary in zones:
		var noeud: Node3D = zone["noeud"]
		if noeud is EffetZone:
			noeud.frapper()  # il s'efface tout seul
			continue
		for enfant in noeud.get_children():
			enfant.queue_free()
		Effets.poussiere_ronde(noeud, 0.5, zone["rayon"], 1.5)
		get_tree().create_timer(1.5, false, true).timeout.connect(noeud.queue_free)
	zones.clear()
	global_position = _ramener(global_position)
	_attente = float(reglage["repos_s"])
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer("boule_de_feu_impact" if reglage["attaque"] == "pluie" else "impact", _joueur.global_position)
	coup_donne.emit()
	for atteint: Node3D in atteints:
		var combat := atteint.get_node("CombatJoueur")
		var maximum: int = get_node("/root/Joueur").personnage.pv_max_sans_equipement()
		get_node("/root/Debug").annoncer_attaque(self, reglage["attaque"])
		var part := RegleDegats.avant_armure(float(reglage["degats_part"]) * force, rarete_de_reference())
		# Le plafond vaut une fois l'armure portée comptée.
		part = minf(part, float(reglage.get("coup_max_part", INF)) / (1.0 - combat.reduction_armure()))
		combat.recevoir_degats(roundi(maximum * part), false, personnage.obtenir_nom())


func _annuler() -> void:
	if zones.is_empty():
		return
	for zone: Dictionary in zones:
		if is_instance_valid(zone["noeud"]):
			zone["noeud"].queue_free()
	zones.clear()
	global_position = _ramener(global_position)
	_attente = 1.0


func refus_d_etre_attire() -> String:
	return epargne if actif else "il entre en scène"  # il ne guette ni ne rentre : rien d'autre ne le retient


func coup_en_cours() -> bool:
	return not zones.is_empty()


func tient_sa_cible() -> bool:
	return etat != Etat.MORT and is_instance_valid(_joueur) and sur_l_ile(_joueur.global_position)


# Il n'a ni repos ni retour : il suit sa cible dès qu'elle est sur son île.
func _se_lancer() -> void:
	pass


func _laisser_le_coup() -> void:
	_annuler()


func repoussable() -> bool:
	return false


## Pour /kill : ce qui le protège en ce moment, "" si rien.
func pourquoi_intouchable() -> String:
	return "" if actif else "il entre en scène, à refaire dans 2 s"


## Rien ne l'interrompt.
func subir_degats(montant: int) -> void:
	if etat == Etat.MORT or not actif or montant <= 0:
		return
	personnage.modifier_pv(-montant)
	if not personnage.est_vivant():
		_mourir()


func oublier_joueur() -> void:
	_annuler()


func _duree_du_geste(nom: String) -> float:
	var clip := bibliotheque_animations + "/" + nom
	return lecteur.get_animation(clip).length if lecteur.has_animation(clip) else 0.0


func _mourir() -> void:
	_annuler()
	super()
	if reglage.has("mort_s"):
		lecteur.speed_scale = _duree_du_geste(anim_mort) / float(reglage["mort_s"])
	for flamme in _flammes:
		(flamme.get_node("Particules") as CPUParticles3D).emitting = false
		var fin := flamme.create_tween()
		fin.tween_property(flamme, "scale", Vector3.ONE * 0.01, 0.4)
		fin.tween_callback(flamme.queue_free)


# Toujours un équipement, comme les autres boss, en plus modeste. Avec les styles :
# ce que laisse un ennemi ordinaire, tenue comprise.
func _laisser_butin() -> void:
	if Styles.actif():
		super()
		return
	CorpsBoss.recompenser.call_deferred(self, personnage.obtenir_nom(), gains["argent"], tirage)
	if _laisser_butin_fixe(CorpsBoss.duree(duree_corps), 0.9):
		return
	butin = Butin.tirer(gains["objets"], tirage, gains["raretes"].duplicate())
	if butin.is_empty():
		return
	duree_cadavre = CorpsBoss.duree(duree_corps)
	_marquer_butin(0.9)


func prendre_butin() -> void:
	super()
	get_tree().create_timer(duree_cadavre, false).timeout.connect(queue_free)


# L'élémentaire : la forme du démon, couleur de braise, entouré de flammes.
func _enflammer(teinte: Color, taille: float) -> void:
	var braise := StandardMaterial3D.new()
	braise.albedo_color = teinte
	braise.emission_enabled = true
	braise.emission = teinte
	braise.emission_energy_multiplier = 0.6
	for maille: MeshInstance3D in modele_racine.find_children("*", "MeshInstance3D", true, false):
		maille.material_override = braise
	for i in 3:
		var flamme := (load(BOULE) as PackedScene).instantiate() as Node3D
		add_child(flamme)
		flamme.position = Vector3(0.7, taille * (0.35 + 0.25 * i), 0.0).rotated(Vector3.UP, i * TAU / 3.0)
		flamme.scale = Vector3.ONE * 1.5
		_flammes.append(flamme)
