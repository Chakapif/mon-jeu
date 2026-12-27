extends Node3D
## =========================================================================
## vol_plane.gd — Saut du tremplin puis vol plané
## =========================================================================
## Nœud "VolPlane" du joueur. tremplin.gd appelle decoller() ; tant que
## actif() est vrai, player.gd lui laisse tout le déplacement (avancer()).
##
## Vol de combat (tremplin « vol_de_combat ») : après la montée, pendant
## « duree_combat » secondes, on vole librement (les touches de course ; sans
## touche, on reste sur place ; « sauter » monte, « descendre » descend) et
## toutes les attaques marchent sauf le dash. Puis le vol plané prend la suite.
##
## Point de chute (definir_point_de_chute, par exemple le boss) : le vol de
## combat fini, le joueur est ramené à « distance_chute_boss » mètres de ce
## point, sur un sol dégagé, avec une descente en courbe sur les dernières
## secondes. Les touches de course décalent un peu l'arrivée. Sans point de
## chute, ou sans sol sûr autour, le vol plané ordinaire prend la suite.
##
## Montée droite vers le haut, puis vol plané : vitesse constante, perte
## d'altitude régulière. La direction suit les touches de course, ou le cap du
## héros si aucune n'est tenue : on dirige avec le clic droit ou A/D, et le clic
## gauche regarde autour sans dévier, comme à pied. Le vol finit en touchant le sol, un toit, l'eau ou un
## obstacle de face, avec la touche de saut, à la mort, ou si le joueur est
## déplacé (partie chargée, retour au départ). Ensuite la chute est normale.
##
## Toutes les valeurs sont dans bdd/data/vol.json ; un tremplin peut en changer.

## Vrai au décollage, faux à la fin du vol.
signal vol_change(en_vol: bool)
## Le vol de combat commence, pour [param duree] secondes.
signal vol_combat_commence(duree: float)
## Fin du vol de combat : temps écoulé, ou vol interrompu.
signal vol_combat_termine
## Après un vol de combat : le joueur touche le sol à [param position]. Pas émis
## s'il meurt en route.
signal atterrissage(position: Vector3)

enum Etat { SOL, MONTEE, COMBAT, PLANE, RETOUR }

const CHEMIN_REGLAGES := "res://scripts/bdd/data/vol.json"
const CLIP := "Jump_Idle"
## Au-delà, en une image, le joueur a été déplacé par autre chose que le vol.
const SAUT_DE_POSITION := 3.0
## Après le vol de combat, la touche de saut (qui montait) ne lâche pas tout de suite.
const DELAI_AVANT_LACHER := 0.5
## Moins que DEPLACEMENT_MINIMAL pendant DUREE_BLOCAGE : le joueur est coincé.
const DUREE_BLOCAGE := 0.6
const DEPLACEMENT_MINIMAL := 0.5
## Retour vers le point de chute : au-delà de ce retard, le joueur retombe.
const RETARD_MAXIMAL := 3.0

var reglages: Dictionary   # ceux du vol en cours
var etat := Etat.SOL
## Où le vol a commencé : c'est ce point que la sauvegarde garde en vol.
var point_de_depart: Vector3

var _communs: Dictionary   # vol.json
var _combat_prevu := false
var _atterrissage_attendu := false
var _chute_pres_de = null  # Node3D ou Vector3 : voir definir_point_de_chute()
var _depart_retour: Vector3
var _arrivee: Vector3
var _decalage := Vector3.ZERO  # ce que le joueur déplace l'arrivée
var _duree_retour := 0.0
var _temps_retour := 0.0
var _surplus := 0.0      # altitude prise pour passer un obstacle
var _restant := 0.0       # secondes de vol de combat
var _delai_lacher := 0.0
var _pitch_max := 0.0
var _compte: Label
var _cap := 0.0        # direction du vol (rotation.y du chevalier)
var _vitesse := 0.0    # vitesse horizontale en vol plané
var _derniere_position: Vector3
var _repere: Vector3
var _temps_repere := 0.0
var _chute_surveillee := false
var _recul := 0.0
var _voile: MeshInstance3D
var _vent: CPUParticles3D

@onready var _joueur: CharacterBody3D = get_parent()


func _ready() -> void:
	add_to_group("vol_plane")
	_communs = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
	reglages = _communs.duplicate()
	_creer_compte()
	_joueur.get_node("StatsVitales").pv_change.connect(func(pv: int, _maximum: int) -> void:
		if pv <= 0:
			arreter()
			_chute_surveillee = false
			_atterrissage_attendu = false)
	_creer_voile()
	_creer_vent()
	_charger_clip.call_deferred()


func actif() -> bool:
	return etat != Etat.SOL


## Vrai pendant les secondes où l'on vole librement et où l'on peut attaquer.
func en_vol_de_combat() -> bool:
	return etat == Etat.COMBAT


## Secondes de vol de combat restantes (0 hors de ce vol).
func temps_restant() -> float:
	return _restant


## Après les vols de combat suivants, ramener le joueur près de [param cible]
## (un nœud, suivi s'il bouge, ou une position). null : plus de point de chute.
func definir_point_de_chute(cible) -> void:
	_chute_pres_de = cible


## Le sol où le joueur sera posé à la fin d'un vol de combat, ou null.
func point_de_chute():
	if _chute_pres_de == null or (_chute_pres_de is Object and not is_instance_valid(_chute_pres_de)):
		return null
	var centre: Vector3 = _chute_pres_de.global_position if _chute_pres_de is Node3D else _chute_pres_de
	var vers := _joueur.global_position - centre
	var face := atan2(vers.x, vers.z)
	# Du côté du joueur d'abord, puis de part et d'autre.
	for distance in [1.0, 0.85, 1.2]:
		for pas in 12:
			var angle := face + deg_to_rad(30.0 * ceili(pas / 2.0) * (1 if pas % 2 == 1 else -1))
			var sol = _sol_sur(centre + Vector3(sin(angle), 0.0, cos(angle))
				* float(reglages["distance_chute_boss"]) * distance, centre.y)
			if sol != null:
				return sol
	return null


## Projette le joueur en l'air. [param propres] remplace des valeurs de vol.json
## pour ce vol ; [param combat] : vol de combat avant le vol plané.
func decoller(propres := {}, combat := false) -> void:
	if actif() or not _joueur.get_node("CombatJoueur").est_vivant():
		return
	_joueur.get_node("CombatJoueur").interrompre()
	reglages = _communs.merged(propres, true)
	_combat_prevu = combat
	_atterrissage_attendu = combat
	_delai_lacher = 0.0
	etat = Etat.MONTEE
	_chute_surveillee = false
	_joueur.velocity = Vector3(0.0,
		sqrt(2.0 * _joueur.gravite * reglages["hauteur_saut"]), 0.0)
	_cap = _joueur.cap
	_derniere_position = _joueur.global_position
	point_de_depart = _joueur.global_position
	_jouer_clip()
	vol_change.emit(true)


## Finit le vol ; le joueur retombe ou reprend pied.
func arreter() -> void:
	if not actif():
		return
	if etat == Etat.COMBAT:
		_finir_combat()
	etat = Etat.SOL
	_chute_surveillee = true
	_repere = _joueur.global_position
	_temps_repere = 0.0
	_voile.visible = false
	_vent.emitting = false
	var chevalier: Node3D = _joueur.get_node("Knight")
	chevalier.rotation.x = 0.0
	chevalier.rotation.z = 0.0
	_joueur.reprendre_animation()
	vol_change.emit(false)


## Une image de vol. Appelée par player.gd tant que actif() est vrai.
func avancer(delta: float) -> void:
	if _joueur.global_position.distance_to(_derniere_position) > SAUT_DE_POSITION:
		_joueur.velocity = Vector3.ZERO
		arreter()
		return
	_delai_lacher = maxf(_delai_lacher - delta, 0.0)
	if etat == Etat.RETOUR:
		_revenir(delta)
		return
	var voulue := _direction_voulue()
	if etat == Etat.COMBAT:
		var devant_camera := -_camera().global_basis.z
		voulue = Vector3(devant_camera.x, 0.0, devant_camera.z).normalized()
	var ancien_cap := _cap
	_cap = rotate_toward(_cap, atan2(voulue.x, voulue.z),
		deg_to_rad(reglages["virage_degres_par_seconde"]) * delta)
	var devant := Vector3(sin(_cap), 0.0, cos(_cap))

	if etat == Etat.MONTEE:
		var touches: Vector3 = _joueur.direction_demandee() * float(reglages["vitesse_montee"])
		_joueur.velocity = Vector3(touches.x,
			_joueur.velocity.y - _joueur.gravite * delta, touches.z)
		if _joueur.velocity.y <= 0.0:
			if _combat_prevu:
				_commencer_combat()
			else:
				_planer()
	elif etat == Etat.COMBAT:
		var vitesses := _direction_des_touches() * float(reglages["vitesse_combat"])
		_joueur.velocity = Vector3(vitesses.x,
			Input.get_axis("descendre", "sauter") * float(reglages["vitesse_verticale_combat"]),
			vitesses.z)
		_restant = maxf(_restant - delta, 0.0)
	else:
		if Input.is_action_just_pressed("sauter") and _delai_lacher == 0.0:
			arreter()
			return
		_vitesse = move_toward(_vitesse, reglages["vitesse_plane"],
			reglages["acceleration_plane"] * delta)
		_joueur.velocity = Vector3(devant.x * _vitesse,
			move_toward(_joueur.velocity.y, -float(reglages["chute_par_seconde"]),
				_joueur.gravite * delta),
			devant.z * _vitesse)

	_joueur.move_and_slide()
	_derniere_position = _joueur.global_position
	_pencher(ancien_cap, delta)
	if etat == Etat.PLANE and (_joueur.is_on_floor() or _dans_l_eau()
			or _heurte_de_face(devant) or _coince(delta)):
		arreter()
	elif etat == Etat.COMBAT:
		_tenir_la_pose()
		# Toucher l'eau ne met pas fin au vol s'il y a où ramener le joueur.
		var mouille := _dans_l_eau()
		if _joueur.is_on_floor() or (mouille and point_de_chute() == null):
			arreter()
		elif _restant < delta * 0.5 or mouille:
			_finir_combat()
			var sol = point_de_chute()
			if sol != null:
				_commencer_retour(sol)
			else:
				_delai_lacher = DELAI_AVANT_LACHER
				_planer()


func _commencer_retour(sol: Vector3) -> void:
	etat = Etat.RETOUR
	_depart_retour = _joueur.global_position
	_arrivee = sol
	_decalage = Vector3.ZERO
	_temps_retour = 0.0
	_surplus = 0.0
	var ecart := Vector2(sol.x - _depart_retour.x, sol.z - _depart_retour.z).length()
	# 1,5 : au plus fort de la courbe, on va à « vitesse_retour ».
	# De très haut ou de très loin, on met plus longtemps : jamais de plongeon.
	_duree_retour = maxf(maxf(ecart * 1.5 / float(reglages["vitesse_retour"]),
		float(reglages["duree_descente"])), (_depart_retour.y - sol.y) / 8.0)
	_voile.visible = true
	_vent.emitting = true


# Une image du retour : à plat en courbe douce, puis la descente à la fin.
func _revenir(delta: float) -> void:
	_temps_retour += delta
	# Le joueur garde un peu la main sur l'endroit où il se pose.
	var voulu := (_decalage + _direction_des_touches() * float(reglages["vitesse_controle_retour"])
		* delta).limit_length(reglages["marge_controle_retour"])
	if voulu != _decalage and _sol_sur(_arrivee + voulu, _arrivee.y) != null:
		_decalage = voulu
	var but := _arrivee + _decalage
	var sol = _sol_sur(but, _arrivee.y)
	if sol != null:
		but.y = sol.y
	var part := smoothstep(0.0, 1.0, _temps_retour / _duree_retour)
	var descente := float(reglages["duree_descente"])
	var chute := smoothstep(0.0, 1.0, (_temps_retour - _duree_retour + descente) / descente)
	var voulue := _depart_retour.lerp(but, part)
	# D'abord on perd de la hauteur jusqu'à « hauteur_approche », puis la courbe.
	var haut := maxf(_depart_retour.y, but.y + 2.0)
	if _duree_retour > descente:
		haut = lerpf(haut, minf(haut, but.y + float(reglages["hauteur_approche"])),
			smoothstep(0.0, 1.0, _temps_retour / (_duree_retour - descente)))
	voulue.y = lerpf(haut + _surplus, but.y, chute)
	var avant := _joueur.global_position
	_joueur.velocity = (voulue - avant) / delta
	var ancien_cap := _cap
	var plat := Vector3(but.x - avant.x, 0.0, but.z - avant.z)
	if plat.length() > 1.0:
		_cap = rotate_toward(_cap, atan2(plat.x, plat.z),
			deg_to_rad(reglages["virage_degres_par_seconde"]) * 2.0 * delta)
	_joueur.move_and_slide()
	_derniere_position = _joueur.global_position
	# Un obstacle en route : on passe par-dessus.
	if _joueur.is_on_wall() and chute < 0.5:
		_surplus += 10.0 * delta
	_pencher(ancien_cap, delta)
	var reste := Vector2(but.x - _joueur.global_position.x, but.z - _joueur.global_position.z).length()
	if (_joueur.is_on_floor() and reste < 2.0) or _temps_retour > _duree_retour + RETARD_MAXIMAL:
		_joueur.velocity = Vector3.ZERO
		arreter()
	elif _temps_retour >= _duree_retour:
		_joueur.velocity.y = minf(_joueur.velocity.y, -2.0)


# Le sol sous [param point], près de la hauteur [param niveau], s'il est sûr pour
# se poser : assez plat, hors de l'eau, sans mur ni falaise autour. Sinon null.
func _sol_sur(point: Vector3, niveau: float):
	var espace := get_world_3d().direct_space_state
	var trouve := _rayon_vers_le_bas(espace, Vector3(point.x, niveau + 6.0, point.z))
	if trouve.is_empty() or trouve.normal.y < 0.85 or trouve.collider is CharacterBody3D:
		return null
	var sol: Vector3 = trouve.position
	if sol.y <= _niveau_de_l_eau() + 0.2:
		return null
	for cote in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var voisin := _rayon_vers_le_bas(espace, sol + cote * 2.0 + Vector3.UP * 3.0)
		if voisin.is_empty() or absf(voisin.position.y - sol.y) > 1.2 \
				or voisin.position.y <= _niveau_de_l_eau():
			return null
		var mur := PhysicsRayQueryParameters3D.create(sol + Vector3.UP * 1.4,
			sol + Vector3.UP * 1.4 + cote * 2.0, 1, [_joueur.get_rid()])
		if not espace.intersect_ray(mur).is_empty():
			return null
	return sol


func _rayon_vers_le_bas(espace: PhysicsDirectSpaceState3D, depuis: Vector3) -> Dictionary:
	return espace.intersect_ray(PhysicsRayQueryParameters3D.create(depuis,
		depuis + Vector3.DOWN * 20.0, 1, [_joueur.get_rid()]))


func _planer() -> void:
	etat = Etat.PLANE
	_vitesse = Vector2(_joueur.velocity.x, _joueur.velocity.z).length()
	_repere = _joueur.global_position
	_temps_repere = 0.0
	_voile.visible = true
	_vent.emitting = true


func _commencer_combat() -> void:
	etat = Etat.COMBAT
	_restant = reglages["duree_combat"]
	_voile.visible = true
	# On doit pouvoir lever les yeux vers ce qui vole plus haut.
	var rig := _joueur.get_node("CameraPivot")
	_pitch_max = rig.pitch_max_deg
	rig.pitch_max_deg = reglages["regard_haut_degres"]
	_compte.visible = true
	_compte.text = "Vol de combat : %d s" % ceili(_restant)
	vol_combat_commence.emit(_restant)


func _finir_combat() -> void:
	etat = Etat.PLANE
	_restant = 0.0
	_compte.visible = false
	var rig := _joueur.get_node("CameraPivot")
	rig.pitch_max_deg = _pitch_max
	var bascule: Node3D = rig.get_node("PitchPivot")
	bascule.rotation.x = minf(bascule.rotation.x, deg_to_rad(_pitch_max))
	vol_combat_termine.emit()


# Après un geste d'attaque, la pose de vol reprend.
func _tenir_la_pose() -> void:
	var lecteur: AnimationPlayer = _joueur.get_node("AnimationPlayer")
	if not lecteur.is_playing():
		_jouer_clip()


func _creer_compte() -> void:
	var calque := CanvasLayer.new()
	_compte = Label.new()
	_compte.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_compte.offset_top = 130.0
	_compte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compte.add_theme_font_size_override("font_size", 34)
	_compte.add_theme_constant_override("outline_size", 8)
	_compte.add_theme_color_override("font_outline_color", Color.BLACK)
	_compte.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	_compte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compte.visible = false
	calque.add_child(_compte)
	add_child(calque)


# Après le vol : un joueur resté en l'air sans bouger est décroché.
func _physics_process(delta: float) -> void:
	if not _chute_surveillee:
		return
	if _joueur.is_on_floor():
		_chute_surveillee = false
		if _atterrissage_attendu:
			_atterrissage_attendu = false
			atterrissage.emit(_joueur.global_position)
	elif _coince(delta):
		var ecart := Vector3.UP
		if _joueur.get_slide_collision_count() > 0:
			ecart += _joueur.get_slide_collision(0).get_normal()
		_joueur.global_position += ecart * 0.5
		_joueur.velocity = Vector3.ZERO


# La caméra recule en vol, sans toucher au zoom choisi à la molette.
func _process(delta: float) -> void:
	if etat == Etat.COMBAT:
		_compte.text = "Vol de combat : %d s" % ceili(_restant - 0.001)
	var voulu: float = reglages["recul_camera"] if actif() else 0.0
	if _recul == voulu:
		return
	var recul := move_toward(_recul, voulu, reglages["vitesse_recul_camera"] * delta)
	var bras: SpringArm3D = _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D")
	bras.spring_length = maxf(bras.spring_length + recul - _recul, 2.0)
	_recul = recul


func _camera() -> Camera3D:
	return get_viewport().get_camera_3d()


# Les touches de course, rapportées au cap du héros ; nulle si aucune n'est tenue.
func _direction_des_touches() -> Vector3:
	return _joueur.direction_demandee()


func _direction_voulue() -> Vector3:
	var touches: Vector3 = _joueur.direction_demandee()
	return touches if touches != Vector3.ZERO else _joueur.devant()


func _dans_l_eau() -> bool:
	return _joueur.global_position.y <= _niveau_de_l_eau()


func _niveau_de_l_eau() -> float:
	var eau := _joueur.get_node_or_null("../Terrain/Eau") as MeshInstance3D
	return -INF if eau == null else eau.global_position.y + eau.mesh.get_aabb().position.y


# Un obstacle pris de face arrête le vol ; effleuré, on glisse le long.
func _heurte_de_face(devant: Vector3) -> bool:
	for i in _joueur.get_slide_collision_count():
		var normale := _joueur.get_slide_collision(i).get_normal()
		var plate := Vector3(normale.x, 0.0, normale.z)
		if absf(normale.y) < 0.7 and devant.dot(-plate.normalized()) > 0.6:
			return true
	return false


func _coince(delta: float) -> bool:
	_temps_repere += delta
	if _temps_repere < DUREE_BLOCAGE:
		return false
	var bloque := _joueur.global_position.distance_to(_repere) < DEPLACEMENT_MINIMAL
	_repere = _joueur.global_position
	_temps_repere = 0.0
	return bloque


func _pencher(ancien_cap: float, delta: float) -> void:
	var virage := angle_difference(ancien_cap, _cap) / delta \
		/ deg_to_rad(reglages["virage_degres_par_seconde"])
	var poids := clampf(8.0 * delta, 0.0, 1.0)
	var chevalier: Node3D = _joueur.get_node("Knight")
	# Pendant une attaque, le chevalier reste tourné vers ce qu'il vise.
	if not _joueur.get_node("CombatJoueur").en_action():
		chevalier.rotation.y = lerp_angle(chevalier.rotation.y, _cap, poids)
	var inclinaison := 0.0
	var roulis := 0.0
	if etat == Etat.COMBAT:
		inclinaison = deg_to_rad(reglages["inclinaison_combat_degres"])
	elif etat == Etat.PLANE or etat == Etat.RETOUR:
		inclinaison = deg_to_rad(reglages["inclinaison_degres"])
		roulis = -virage * deg_to_rad(reglages["roulis_degres"])
	chevalier.rotation.x = lerpf(chevalier.rotation.x, inclinaison, poids)
	chevalier.rotation.z = lerpf(chevalier.rotation.z, roulis, poids)
	rotation = Vector3(0.0, chevalier.rotation.y, chevalier.rotation.z)


func _charger_clip() -> void:
	AnimationsKayKit.charger(_joueur.get_node("AnimationPlayer"),
		_joueur.get_node("Knight"), "vol", [CLIP], [CLIP])


func _jouer_clip() -> void:
	var lecteur: AnimationPlayer = _joueur.get_node("AnimationPlayer")
	if lecteur.has_animation("vol/" + CLIP):
		lecteur.play("vol/" + CLIP, 0.15)


# Une aile en toile au-dessus du dos, pointe en avant.
func _creer_voile() -> void:
	var toile := PrismMesh.new()
	toile.size = Vector3(3.0, 1.5, 0.05)
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.75, 0.15, 0.12)
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	toile.material = matiere
	_voile = MeshInstance3D.new()
	_voile.mesh = toile
	_voile.position = Vector3(0.0, 2.2, 0.3)
	_voile.rotation.x = deg_to_rad(90.0)
	_voile.visible = false
	add_child(_voile)


# Quelques traits d'air qui filent vers l'arrière.
func _creer_vent() -> void:
	var trait_air := BoxMesh.new()
	trait_air.size = Vector3(0.02, 0.02, 0.9)
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = Color(1.0, 1.0, 1.0, 0.45)
	trait_air.material = matiere
	_vent = CPUParticles3D.new()
	_vent.mesh = trait_air
	_vent.amount = 24
	_vent.lifetime = 0.4
	_vent.local_coords = true
	_vent.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_vent.emission_box_extents = Vector3(3.0, 1.5, 1.0)
	_vent.direction = Vector3(0.0, 0.0, -1.0)
	_vent.spread = 0.0
	_vent.gravity = Vector3.ZERO
	_vent.initial_velocity_min = 14.0
	_vent.initial_velocity_max = 18.0
	_vent.position = Vector3(0.0, 1.0, 3.0)
	_vent.emitting = false
	add_child(_vent)
