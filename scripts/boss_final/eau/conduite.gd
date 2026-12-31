extends Node3D
## =============================================================================
## conduite.gd — Un joueur conduit dans les courants, « comme une voiture »
## =============================================================================
## Un nœud par joueur. prendre() lui retire player.gd, rendre() le lui rend tel
## qu'avant (caméra comprise). Entre les deux, appeler avancer() à chaque image
## physique.
##
## Dans un courant : il porte tout seul, à « vitesse_courant ». Gauche et droite
## écartent le cap de celui du courant ; sans touche, le cap y revient et le
## joueur se recentre. Sorti du courant, l'élan s'use et on nage lentement.
## Monter et descendre décalent d'un courant à celui du dessus ou du dessous.
## Dash : coup d'accélérateur, ou écart brusque si on tourne en même temps.
## Reculer freine : on résiste au courant, sans en sortir (« frein_part »).
## Chaque mouvement voulu qu'un corps, un bord ou la boule empêche est dit au journal
## (signal a_noter), une fois au début, une fois à la fin, avec sa durée.
## Avec « sort_en_tournant », tourner dans un courant ne coupe pas un sort. À la nage,
## bouger le coupe, comme à pied. Avec « sort_suspendu_par_un_geste », le bouclier et le
## dash le mettent en pause, sans le couper.
##
## La caméra suit comme à pied (camera_rig.gd) : elle revient derrière le cap du
## héros. Avec le clic droit, la souris dirige.

## Le joueur vient de passer le bord de la boule, porté par un courant dévié.
signal ejecte
signal courant_pris(branche: int)
## Une ligne pour le journal : un mouvement empêché, et par quoi ; un frein.
signal a_noter(texte: String)

const Etourdissement := preload("res://scripts/etourdissement.gd")
const BULLE_DU_HEROS := preload("res://scripts/boss_final/eau/bulle_du_heros.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const BULLE_FILANTE := preload("res://scripts/boss_final/eau/bulle_filante.gdshader")
const FILET_D_EAU := preload("res://scripts/boss_final/eau/filet_d_eau.gdshader")
const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")
const CLIP := "vol/Jump_Idle"

var joueur: CharacterBody3D
var reseau: Node3D
var reglages: Dictionary
## La branche qui porte le joueur, -1 s'il nage.
var branche := -1
## Mètres parcourus dans cette branche.
var distance := 0.0
var elan := Vector3.ZERO
## Faux : les courants ne portent plus personne (tout est arrêté).
var courants_en_marche := true
## Faux : on peut nager hors de la boule sans être retenu (chute).
var retenu := true
## Ce qui le tire, en mètres par seconde (repère du monde) : la gueule du Kraken.
var aspiration := Vector3.ZERO
## La même force, de 0 à 1 : ce qu'on en voit (héros penché, filets d'eau, recul).
var tire := 0.0

var _avant := {}
var _cap_courant := 0.0
var _dash := 0.0
var _choc := 0.0             # secondes pendant lesquelles il est ralenti
var _choc_allure := 1.0
var _recul := 0.0
var _volant := 0.0
var _bulle: MeshInstance3D
var _bulles_filantes: CPUParticles3D
var _filets: CPUParticles3D
var _horloge := 0.0
var _empeche := {}           # ce qui l'empêche -> [début, dernière fois] (secondes)
var _freine := false
const EMPECHE_M_S := 3.0     # perdre moins que ça ne compte pas
const FIN_EMPECHE_S := 0.3


func prendre(corps: CharacterBody3D, courants: Node3D, valeurs: Dictionary) -> void:
	joueur = corps
	reseau = courants
	reglages = valeurs
	var combat := joueur.get_node("CombatJoueur")
	combat.interrompre()
	if joueur.get_node("VolPlane").actif():
		joueur.get_node("VolPlane").arreter()
	var rig := joueur.get_node("CameraPivot")
	_avant = {
		"physique": joueur.is_physics_processing(), "pivot": rig.vitesse_pivot_clavier,
		"retour": rig.vitesse_retour, "douceur": rig.douceur_retour,
		"champ": _camera().fov, "haut": _bras().get_parent().position.y,
	}
	joueur.set_physics_process(false)
	rig.vitesse_pivot_clavier = 0.0  # A et D : c'est ici qu'ils tournent
	rig.vitesse_retour = float(reglages["camera_retour"])
	rig.douceur_retour = float(reglages["camera_douceur"])
	combat.capacite_lancee.connect(_sur_capacite)
	elan = Vector3.ZERO
	branche = -1
	_creer_bulle()


func rendre() -> void:
	if _avant.is_empty():
		return
	if is_instance_valid(joueur) and joueur.is_inside_tree():
		var combat := joueur.get_node("CombatJoueur")
		combat.capacite_lancee.disconnect(_sur_capacite)
		combat.interrompre()
		dire_porte(false)
		var rig := joueur.get_node("CameraPivot")
		rig.vitesse_pivot_clavier = _avant["pivot"]
		rig.vitesse_retour = _avant["retour"]
		rig.douceur_retour = _avant["douceur"]
		_camera().fov = _avant["champ"]
		_bras().get_parent().position.y = _avant["haut"]
		_bras().spring_length -= _recul
		rig.recul_ajoute -= _recul
		joueur.set_physics_process(_avant["physique"])
		joueur.get_node("Knight").rotation.x = 0.0
		joueur.get_node("Knight").rotation.z = 0.0
		joueur.reprendre_animation()
	_recul = 0.0
	_avant = {}
	if _bulle != null:
		_bulle.queue_free()
		_bulle = null
		_bulles_filantes.queue_free()
		_filets.queue_free()


## Pose le joueur dans une branche, déjà lancé.
func placer(dans: int, a: float) -> void:
	var t: Vector3 = reseau.tangente(dans, a)
	joueur.global_position = reseau.to_global(reseau.point(dans, a))
	joueur.cap = atan2(t.x, t.z)
	_cap_courant = joueur.cap
	branche = dans
	distance = a
	elan = t * float(reglages["vitesse_courant"])
	_dash = 0.0
	_choc = 0.0
	aspiration = Vector3.ZERO
	joueur.velocity = elan
	joueur.get_node("Knight").rotation.y = joueur.cap
	joueur.get_node("CameraPivot").rotation.y = joueur.cap + PI
	joueur.reset_physics_interpolation()
	suivre_le_joueur()
	_bulle.reset_physics_interpolation()


## Vrai pendant le coup d'accélérateur : on passe à travers ce qui est rouge.
func fonce() -> bool:
	return _dash > 0.0


## Il s'est cogné : réduit à cette [param part] de son allure pendant [param duree] s.
func cogner(part: float, duree: float) -> void:
	_choc = duree
	_choc_allure = part
	_dash = 0.0
	elan *= part


## 1 : à l'allure du courant ou plus vite ; 0 : à l'arrêt.
func part_d_allure() -> float:
	return clampf(elan.length() / float(reglages["vitesse_courant"]), 0.0, 1.0)


func direction() -> Vector3:
	return elan.normalized() if elan.length_squared() > 1.0 else joueur.devant()


## Pour combat_joueur.gd : dans un courant, ce ne sont pas ses jambes qui le déplacent.
func dire_porte(oui: bool) -> void:
	var combat := joueur.get_node("CombatJoueur")
	combat.porte = oui
	combat.allonge = float(reglages.get("allonge_m", 0.0)) if oui else 0.0
	combat.incante_en_tournant = oui and reglages.get("sort_en_tournant", false)
	combat.reprend_son_sort = oui and reglages.get("sort_suspendu_par_un_geste", false)


## Le sens du coup donné à un oursin : du côté où l'on tourne, même si l'on vient
## juste de commencer à tourner.
func coup() -> Vector3:
	if _volant == 0.0 or branche < 0:
		return direction()
	return Vector3.BACK.rotated(Vector3.UP, _cap_courant + _volant * deg_to_rad(float(reglages["ecart_max_deg"])))


func montrer_bulle(oui: bool) -> void:
	_bulle.visible = oui
	_bulles_filantes.emitting = oui
	_filets.emitting = oui and tire > 0.0


func _sur_capacite(capacite: Dictionary) -> void:
	if not capacite.get("effet", "") in CombatsDynamiques.ESQUIVES:
		return
	_dash = float(reglages["dash_s"])
	var voulu := _lire_volant()
	if voulu != 0.0 and branche >= 0:  # un écart : on se jette sur le côté
		joueur.cap = _cap_courant + voulu * deg_to_rad(float(reglages["ecart_max_deg"]))
		elan = joueur.devant() * maxf(elan.length(), float(reglages["vitesse_courant"]))


# +1 : à gauche. Q, E, A et D tournent tous.
func _lire_volant() -> float:
	if Etourdissement.est_etourdi(joueur):
		return 0.0
	return clampf(Input.get_axis("pas_droite", "pas_gauche")
		+ Input.get_axis("pivoter_droite", "pivoter_gauche"), -1.0, 1.0)


func avancer(delta: float) -> void:
	# Le dash de combat_joueur.gd s'écoule comme à pied, mais ne déplace rien.
	joueur.get_node("CombatJoueur").vitesse_imposee(delta)
	_dash = maxf(_dash - delta, 0.0)
	_choc = maxf(_choc - delta, 0.0)
	_horloge += delta
	_volant = _lire_volant()
	var vertical := 0.0 if Etourdissement.est_etourdi(joueur) \
		else Input.get_axis("descendre", "sauter")
	var ici: Vector3 = reseau.to_local(joueur.global_position)
	var prise := {}
	if courants_en_marche:
		prise = reseau.plus_proche(ici, direction(), branche, _volant == 0.0 and vertical == 0.0 and not fonce())
	if prise.is_empty():
		branche = -1
		_nager(delta, vertical)
	else:
		_se_laisser_porter(delta, vertical, ici, prise)
	dire_porte(branche >= 0)
	if retenu:
		_rester_dans_la_boule(ici, delta)
	joueur.velocity = elan
	joueur.move_and_slide()
	_noter_les_heurts()
	joueur.en_deplacement = elan.length() > 1.0
	_poser_le_heros(delta)
	suivre_le_joueur()


func _se_laisser_porter(delta: float, vertical: float, ici: Vector3, prise: Dictionary) -> void:
	var t: Vector3 = prise["tangente"]
	var cap_du_courant := atan2(t.x, t.z)
	var nouvelle: int = prise["branche"]
	if nouvelle == branche or (branche >= 0 and nouvelle in reseau.suivantes(branche)):
		# La route tourne : le héros, son élan et la vue tournent avec elle.
		var virage := angle_difference(_cap_courant, cap_du_courant)
		joueur.cap += virage
		joueur.get_node("Knight").rotation.y += virage
		joueur.get_node("CameraPivot").rotation.y += virage
		elan = elan.rotated(Vector3.UP, virage)
	_cap_courant = cap_du_courant
	distance = prise["distance"]
	if nouvelle != branche:
		branche = nouvelle
		courant_pris.emit(branche)
	reseau.occuper(branche)

	# L'écart entre le cap du héros et celui du courant.
	var ecart := angle_difference(cap_du_courant, joueur.cap)
	var limite := deg_to_rad(float(reglages["ecart_max_deg"]))
	if absf(ecart) > limite:  # entré à contre-courant : l'eau le retourne
		ecart = move_toward(ecart, signf(ecart) * limite,
			deg_to_rad(float(reglages["retournement_deg_s"])) * delta)
	elif _volant != 0.0:
		ecart = clampf(ecart + _volant * deg_to_rad(float(reglages["virage_deg_s"])) * delta,
			-limite, limite)
	elif not joueur.get_node("CameraPivot").clic_droit:
		ecart = move_toward(ecart, 0.0, deg_to_rad(float(reglages["redressement_deg_s"])) * delta)
	joueur.cap = cap_du_courant + ecart

	var allure: float = float(reglages["vitesse_courant"]) * reseau.facteur(branche)
	var freine := not fonce() and not Etourdissement.est_etourdi(joueur) \
		and Input.get_axis("reculer", "avancer") < -0.5
	if freine != _freine:
		_freine = freine
		a_noter.emit("freine dans le courant %d, à %.1f m/s" % [branche, elan.length()] if freine
			else "ne freine plus, courant %d" % branche)
	if fonce():
		allure *= float(reglages["dash_facteur"])
	elif _choc > 0.0:
		allure *= _choc_allure
	if freine:
		allure *= float(reglages.get("frein_part", 1.0))
	var voulu := t.rotated(Vector3.UP, ecart) * allure
	# Recentrage doux, sauf dans le sens où l'on est en train de sortir.
	var vers: Vector3 = prise["point"] - ici
	vers -= t * vers.dot(t)
	var rappel := vers * float(reglages["recentrage"])
	if _volant != 0.0 or absf(ecart) > 0.2:
		rappel.x = 0.0
		rappel.z = 0.0
	if vertical != 0.0:
		rappel.y = vertical * float(reglages["vitesse_verticale"])
	voulu += rappel + aspiration
	# Juste avant un carrefour, le bord du courant retient : tourner un peu tôt
	# choisit la branche, au lieu de faire sortir.
	if vers.length() > float(reglages["bord_carrefour_m"]) \
			and reseau.longueur(branche) - distance < float(reglages["carrefour_m"]):
		var dehors := -vers.normalized()
		if _volant != 0.0 or vertical != 0.0:
			_empeche_par("le bord du courant, avant le carrefour", maxf(voulu.dot(dehors), 0.0), elan.length())
		voulu -= dehors * maxf(voulu.dot(dehors), 0.0)
		elan -= dehors * maxf(elan.dot(dehors), 0.0)
	elan = elan.move_toward(voulu, float(reglages["acceleration"]) * delta)


func _nager(delta: float, vertical: float) -> void:
	var virage := _volant * deg_to_rad(float(reglages["virage_nage_deg_s"])) * delta
	joueur.cap += virage
	elan = elan.rotated(Vector3.UP, virage)
	var rig := joueur.get_node("CameraPivot")
	var avance := Input.get_axis("reculer", "avancer")
	if rig.clic_gauche and rig.clic_droit:
		avance = 1.0
	if Etourdissement.est_etourdi(joueur):
		avance = 0.0
	var allure := float(reglages["vitesse_nage"])
	var voulu: Vector3 = joueur.devant() * avance * allure + Vector3.UP * vertical * allure
	if rig.clic_droit:  # on va là où l'on regarde
		voulu.y += sin(rig.get_node("PitchPivot").rotation.x + deg_to_rad(20.0)) * avance * allure
	if fonce():
		elan = joueur.devant() * float(reglages["vitesse_dash_nage"]) + Vector3.UP * voulu.y + aspiration
		return
	voulu += aspiration
	# L'élan pris dans le courant s'use : on a le temps d'atteindre le suivant.
	elan = elan.move_toward(voulu, float(reglages["freinage"]) * delta)


# Seul un courant dévié fait sortir de la boule.
func _rester_dans_la_boule(ici: Vector3, delta: float) -> void:
	var loin := ici.length()
	if branche >= 0 and reseau.branches[branche].est_deviee:
		if loin > reseau.rayon_boule:
			ejecte.emit()
		return
	var bord: float = reseau.rayon_boule - 2.0
	if loin > bord:
		var dehors := ici / loin
		_empeche_par("le bord de la boule", maxf(elan.dot(dehors), 0.0), elan.length())
		elan -= dehors * maxf(elan.dot(dehors), 0.0)
		elan -= dehors * minf((loin - bord) / delta, 10.0)


# Ce qu'il voulait faire, ce qu'il a fait : un corps touché qui lui prend de l'allure
# l'empêche. Puis ce qui ne l'empêche plus depuis un moment.
func _noter_les_heurts() -> void:
	var perdu := (elan - joueur.get_real_velocity()).length()
	for i in joueur.get_slide_collision_count():
		var objet: Object = joueur.get_slide_collision(i).get_collider()
		var nom := str(objet)
		if objet is Node:
			var donnees = objet.get("donnees")
			nom = str(donnees.get("nom", objet.name)) if donnees is Dictionary else str(objet.name)
		_empeche_par(nom, perdu, joueur.get_real_velocity().length())
	for par: String in _empeche.keys():
		if _horloge - float(_empeche[par][1]) > FIN_EMPECHE_S:
			a_noter.emit("plus empêché par %s, après %.1f s" % [par, float(_empeche[par][1]) - float(_empeche[par][0])])
			_empeche.erase(par)


func _empeche_par(par: String, perdu: float, reste: float) -> void:
	if perdu < EMPECHE_M_S:
		return
	if _empeche.has(par):
		_empeche[par][1] = _horloge
		return
	_empeche[par] = [_horloge, _horloge]
	a_noter.emit("mouvement empêché par %s : %.1f m/s perdus, reste %.1f m/s, courant %d, à %s" % [
		par, perdu, reste, branche, reseau.to_local(joueur.global_position).snappedf(0.1)])


## Ce qui l'empêche d'avancer en ce moment (pour les tests).
func empeche() -> Array:
	return _empeche.keys()


func _poser_le_heros(delta: float) -> void:
	var heros: Node3D = joueur.get_node("Knight")
	var poids := clampf(10.0 * delta, 0.0, 1.0)
	if not joueur.get_node("CombatJoueur").vise_un_ennemi():
		heros.rotation.y = lerp_angle(heros.rotation.y, joueur.cap, poids)
	heros.rotation.x = lerpf(heros.rotation.x,
		deg_to_rad(float(reglages["inclinaison_deg"])) * clampf(elan.length() / 20.0, 0.2, 1.0), poids)
	# Tiré, il penche du côté de ce qui le tire.
	var gauche: Vector3 = Vector3.UP.cross(joueur.devant())
	var penche := tire * signf(aspiration.dot(gauche)) * float(reglages.get("penche_deg", 0.0))
	heros.rotation.z = lerpf(heros.rotation.z,
		-deg_to_rad(_volant * float(reglages["roulis_deg"]) + penche), poids)
	var lecteur: AnimationPlayer = joueur.get_node("AnimationPlayer")
	if lecteur.has_animation(CLIP) and (not lecteur.is_playing()
			or lecteur.current_animation.begins_with("kaykit/")):
		lecteur.play(CLIP, 0.15)


# La vue s'élargit et recule avec la vitesse. Courants arrêtés, elle recule tout à
# fait et passe au-dessus du héros : sa bulle ne cache pas l'adversaire.
func _process(delta: float) -> void:
	if _avant.is_empty() or not is_instance_valid(joueur):
		return
	var part := clampf(elan.length() / float(reglages["vitesse_courant"]), 0.0,
		float(reglages["dash_facteur"]))
	var camera := _camera()
	camera.fov = lerpf(camera.fov, float(_avant["champ"]) + part * float(reglages["champ_en_plus_deg"]),
		clampf(4.0 * delta, 0.0, 1.0))
	var pivot: Node3D = _bras().get_parent()
	pivot.position.y = lerpf(pivot.position.y, float(_avant["haut"]) + float(reglages["camera_haut_m"]),
		clampf(4.0 * delta, 0.0, 1.0))
	var recul := move_toward(_recul, float(reglages["recul_camera_m"])
		* (minf(part, 1.0) if courants_en_marche else 1.0)
		+ tire * float(reglages.get("recul_aspire_m", 0.0)), 6.0 * delta)
	_bras().spring_length = maxf(_bras().spring_length + recul - _recul, 2.0)
	joueur.get_node("CameraPivot").recul_ajoute += recul - _recul  # la molette ne compte pas ce recul
	_recul = recul


## À appeler aussi quand on déplace le joueur sans avancer().
func suivre_le_joueur() -> void:
	_bulle.global_position = joueur.global_position + Vector3.UP * 0.9
	_bulles_filantes.global_position = joueur.global_position + direction() * 14.0
	# Les filets partent de l'amont, passent autour de lui et filent vers la gueule.
	_filets.emitting = tire > 0.05 and _bulle.visible
	if aspiration.length_squared() > 0.01:
		var vers := aspiration.normalized()
		_filets.global_position = joueur.global_position - vers * 6.0
		_filets.direction = vers
		_filets.initial_velocity_min = 18.0 + 22.0 * tire
		_filets.initial_velocity_max = 26.0 + 30.0 * tire


func _camera() -> Camera3D:
	return joueur.get_node("CameraPivot/PitchPivot/SpringArm3D/Camera3D")


func _bras() -> SpringArm3D:
	return joueur.get_node("CameraPivot/PitchPivot/SpringArm3D")


func _creer_bulle() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = float(reglages["rayon_bulle_m"])
	sphere.height = sphere.radius * 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	var matiere := ShaderMaterial.new()
	matiere.shader = BULLE_DU_HEROS
	matiere.set_shader_parameter("bruit", BRUIT)
	sphere.material = matiere
	_bulle = MeshInstance3D.new()
	_bulle.mesh = sphere
	_bulle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bulle)
	# Immobiles dans l'eau : c'est nous qui passons, d'où l'impression de vitesse.
	var goutte := QuadMesh.new()
	goutte.size = Vector2.ONE * 0.2
	var air := ShaderMaterial.new()
	air.shader = BULLE_FILANTE
	goutte.material = air
	_bulles_filantes = CPUParticles3D.new()
	_bulles_filantes.mesh = goutte
	_bulles_filantes.amount = 60
	_bulles_filantes.lifetime = 1.4
	_bulles_filantes.local_coords = false
	_bulles_filantes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_bulles_filantes.emission_box_extents = Vector3(10.0, 6.0, 10.0)
	_bulles_filantes.gravity = Vector3(0.0, 0.8, 0.0)
	_bulles_filantes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bulles_filantes)
	# L'eau aspirée : de longs traits clairs, tous dans le même sens.
	var filet := CylinderMesh.new()
	filet.top_radius = 0.03
	filet.bottom_radius = 0.1
	filet.height = 3.2
	filet.radial_segments = 8
	filet.rings = 0
	filet.cap_top = false
	filet.cap_bottom = false
	var trainee := ShaderMaterial.new()
	trainee.shader = FILET_D_EAU
	filet.material = trainee
	_filets = CPUParticles3D.new()
	_filets.mesh = filet
	_filets.amount = 70
	_filets.lifetime = 0.8
	_filets.local_coords = false
	_filets.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_filets.emission_box_extents = Vector3(9.0, 6.0, 9.0)
	_filets.spread = 4.0
	_filets.gravity = Vector3.ZERO
	_filets.particle_flag_align_y = true
	_filets.emitting = false
	_filets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_filets)
