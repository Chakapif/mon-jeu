extends Node3D
## =============================================================================
## incantation_regard.gd — L'œil et le gong : se retourner au bon moment
## =============================================================================
## Pendant « ouverture_s », un œil s'ouvre ici et un son monte ; puis un gong résonne
## « resonance_s ». « Regarder » veut dire une seule chose : le corps est à l'écran.
##   trop_tot      se retourner avant le gong ;
##   trop_tard     le voir encore après le gong ;
##   coup_d_oeil   s'être retourné, puis le revoir avant la fin du gong ;
##   reussi        ne plus le voir jusqu'à la fin du gong.
## Pendant toute l'incantation, le sol n'existe que là où le joueur regarde.
##
## Ce script juge seulement : ce qui arrive ensuite est à qui écoute « issue ».
## « tolerance_gong_s » : le délai permis après le gong. Avant lui, c'est le même, sauf si
## « tolerance_avant_gong_s » en donne un autre.
## « un_seul_instant » : rien d'autre ne compte que ce qu'on voit à la fin de ce délai ; c'est
## alors « reussi » ou « trop_tard », et l'incantation est finie.
## Réglages lus : ouverture_s, resonance_s, tolerance_gong_s, tolerance_fin_s,
## etouffement_db, etouffement_hz, vibration_m, vibration_s, son_montee, son_gong.

signal issue(nom: String)

const OEIL := preload("res://scripts/gestes/oeil_du_vide.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const TOILE_M := Vector2(9.0, 6.0)  # l'œil ouvert fait 7 m sur 3,6 ; autour, ses lambeaux
const OEIL_FERME := 0.03
const BUS_ETOUFFES := ["Musique", "Bruitages", "Ambiance"]

enum Phase { REPOS, OUVERTURE, RESONANCE }

var reglages: Dictionary
var phase := Phase.REPOS
## Les dalles qui n'existent que là où l'on regarde.
var sols: Array = []

var _joueur: CharacterBody3D
var _points: Callable      # les points du corps à ne plus voir, dans le monde
var _temps := 0.0          # depuis le début de la phase
var _detourne := false     # il s'est retourné depuis le gong
var _demi_tour := 0.0      # secondes entre le gong et ce demi-tour (négatif : avant)
## Pour le journal : de combien la dernière incantation a été réussie ou ratée.
var marge := ""
var _montee: Node          # le lecteur du son qui monte
var _flux_montee: AudioStream
var _effets := []          # [nom du bus, effet] posés pendant le gong
var _vibration: Tween


func _init(les_reglages: Dictionary) -> void:
	reglages = les_reglages
	process_physics_priority = 10  # après le joueur et sa caméra
	_creer_l_oeil()
	visible = false


func _exit_tree() -> void:
	annuler()


func en_cours() -> bool:
	return phase != Phase.REPOS


## [param points] renvoie les points du corps à regarder, puis à ne plus voir.
func commencer(joueur: CharacterBody3D, points: Callable) -> void:
	annuler()
	_joueur = joueur
	_points = points
	phase = Phase.OUVERTURE
	_temps = 0.0
	visible = true
	scale.y = OEIL_FERME
	_montee = get_node("/root/Sons").jouer(reglages["son_montee"])
	_flux_montee = _montee.stream if _montee != null else null


## Coupe tout et rend le sol, les sons et la caméra. Sans effet hors incantation.
func annuler() -> void:
	phase = Phase.REPOS
	visible = false
	_taire_la_montee()
	_rendre_les_sons()
	for sol in sols:
		if is_instance_valid(sol):
			sol.tout_montrer()
	if _vibration != null:
		_vibration.kill()
		_vibration = null
		if is_instance_valid(_joueur):
			camera_de(_joueur).h_offset = 0.0


## Vrai si le corps est à l'écran.
func vu() -> bool:
	var camera := camera_de(_joueur)
	return _points.call().any(func(point: Vector3) -> bool: return camera.is_position_in_frustum(point))


static func camera_de(joueur: Node3D) -> Camera3D:
	return joueur.camera_rig.get_node("PitchPivot/SpringArm3D/Camera3D")


func _physics_process(delta: float) -> void:
	if not en_cours():
		return
	_temps += delta
	if phase == Phase.OUVERTURE:
		_ouvrir()
	else:
		_resonner()
	if en_cours():
		var ecran := camera_de(_joueur).get_frustum()
		for sol in sols:
			sol.ne_montrer_que(ecran, [_joueur.global_position])


func _ouvrir() -> void:
	var duree: float = reglages["ouverture_s"]
	scale.y = lerpf(OEIL_FERME, scale.x, clampf(_temps / duree, 0.0, 1.0))
	if not reglages.get("un_seul_instant", false) and not vu() \
			and _temps < duree - float(reglages.get("tolerance_avant_gong_s", reglages["tolerance_gong_s"])):
		marge = "%.2f s avant le gong" % (duree - _temps)
		_finir("trop_tot")
		return
	if vu():
		_demi_tour = 0.0
	elif _demi_tour == 0.0:
		_demi_tour = _temps - duree
	if _temps >= duree:
		phase = Phase.RESONANCE
		_temps = 0.0
		_detourne = not vu()
		_sonner_le_gong()


func _resonner() -> void:
	var encore := vu()
	if not encore and not _detourne:
		_demi_tour = _temps
	_detourne = _detourne or not encore
	if reglages.get("un_seul_instant", false):
		if _temps >= float(reglages["tolerance_gong_s"]):
			marge = "encore vu à %+.2f s du gong" % _temps if encore else "demi-tour à %+.2f s du gong" % _demi_tour
			_finir("trop_tard" if encore else "reussi")
		return
	if encore and _temps > float(reglages["tolerance_gong_s"]) \
			and _temps < float(reglages["resonance_s"]) - float(reglages["tolerance_fin_s"]):
		marge = "demi-tour à %+.2f s du gong, puis revu à %+.2f s" % [_demi_tour, _temps] if _detourne \
			else "encore vu à %+.2f s du gong" % _temps
		_finir("coup_d_oeil" if _detourne else "trop_tard")
	elif _temps >= float(reglages["resonance_s"]):
		marge = "demi-tour à %+.2f s du gong, %.2f s permises" % [_demi_tour, reglages["tolerance_gong_s"]]
		_finir("reussi")


# Raté au milieu du gong : il continue de résonner, sinon la coupure s'entendrait.
func _finir(nom: String) -> void:
	phase = Phase.REPOS
	visible = false
	_taire_la_montee()
	for sol in sols:
		sol.tout_montrer()
	issue.emit(nom)


# --- Les sons -----------------------------------------------------------------

func _sonner_le_gong() -> void:
	_taire_la_montee()
	get_node("/root/Sons").jouer(reglages["son_gong"])
	_etouffer_le_reste()
	var camera := camera_de(_joueur)
	var force: float = reglages["vibration_m"]
	var pas := 0.04
	_vibration = create_tween()
	for i in maxi(int(float(reglages["vibration_s"]) / pas), 1):
		force *= -0.85
		_vibration.tween_property(camera, "h_offset", force, pas)
	_vibration.tween_property(camera, "h_offset", 0.0, pas)


func _taire_la_montee() -> void:
	# Les lecteurs resservent : celui-ci joue peut-être déjà autre chose.
	if is_instance_valid(_montee) and _montee.playing and _montee.stream == _flux_montee:
		_montee.stop()
	_montee = null


# Des effets posés sur les bus : les volumes choisis par le joueur ne bougent pas.
# Le gong joue sur le bus général, il n'est donc pas touché.
func _etouffer_le_reste() -> void:
	_rendre_les_sons()
	for nom in BUS_ETOUFFES:
		var bus := AudioServer.get_bus_index(nom)
		if bus < 0:
			continue
		var filtre := AudioEffectLowPassFilter.new()
		filtre.cutoff_hz = reglages["etouffement_hz"]
		var volume := AudioEffectAmplify.new()
		volume.volume_db = reglages["etouffement_db"]
		for effet: AudioEffect in [filtre, volume]:
			AudioServer.add_bus_effect(bus, effet)
			_effets.append([nom, effet])
	get_tree().create_timer(float(reglages["resonance_s"]), false).timeout.connect(_rendre_les_sons)


func _rendre_les_sons() -> void:
	for pose in _effets:
		var bus := AudioServer.get_bus_index(pose[0])
		for i in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
			if AudioServer.get_bus_effect(bus, i) == pose[1]:
				AudioServer.remove_bus_effect(bus, i)
	_effets.clear()


# Un carré debout, face au joueur ; tout le reste est dans son shader. Il s'ouvre en hauteur.
func _creer_l_oeil() -> void:
	var toile := QuadMesh.new()
	toile.size = TOILE_M
	var matiere := ShaderMaterial.new()
	matiere.shader = OEIL
	matiere.set_shader_parameter("bruit", BRUIT)
	toile.material = matiere
	var image := MeshInstance3D.new()
	image.mesh = toile
	image.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Fermé, le nœud est presque plat, mais le shader dessine à la vraie hauteur.
	image.custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).grow(TOILE_M.x / OEIL_FERME)
	add_child(image)
	var lampe := OmniLight3D.new()
	lampe.light_color = Color("8a4dff")
	lampe.light_energy = 2.5
	lampe.omni_range = 16.0
	lampe.position.z = 1.5  # vers le joueur
	add_child(lampe)
