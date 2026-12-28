extends Node3D
## =============================================================================
## lave.gd — Geste à essayer : fabriquer son chemin sur la lave
## =============================================================================
## Un lac de lave dans le ciel et quelques dalles. Chaque pas durcit la lave
## pour 2,5 s ; fermer une boucle avec ses pas fait une île. Trois fois, il faut
## enfermer ainsi une lueur qui se déplace lentement sous la lave.
##
## C'est l'essai du geste du Phénix. Les pierres, la boucle et les îles sont dans
## boss_final/feu/lac_de_lave.gd, que le combat reprend. Tous les nombres :
## data/gestes/lave.json. Le joueur garde ses commandes de marche habituelles.
##
## On ne perd rien : pendant l'essai le joueur est invincible et la sauvegarde
## automatique est arrêtée ; arreter() lui rend tout ce qu'il avait.

signal fini(reussi: bool)
## La phrase du départ ; la commande /geste l'affiche.
signal message(texte: String)
## Une ligne pour le journal de partie, à chaque réussite ou erreur. À la fin,
## bilan() résume l'essai : de quoi juger si le geste est trop dur.
signal note(texte: String)

const Lac := preload("res://scripts/boss_final/feu/lac_de_lave.gd")
const CHEMIN_REGLAGES := "res://scripts/bdd/data/gestes/lave.json"
const TOUR_TENTE_DEG := 200.0  # au-delà, on compte que le joueur voulait une boucle

var reglages: Dictionary
var lac: Node3D
## Nombre de fois où la lueur a été enfermée.
var captures := 0
var chutes := 0
## La lueur, dans le repère du lac (x, z).
var lueur := Vector2.ZERO
var lueur_visible := true

var _joueur: CharacterBody3D
var _avant := {}
var _dormeurs := {}         # dragons mis au repos : nœud -> [mode, visible]
var _but := Vector2.ZERO
var _retour := 0.0
var _chute := -1.0
var _fin := -1.0
var _boucles := 0
var _ratees := 0            # tours bien entamés, jamais refermés
var _marge := INF           # la plus courte des boucles fermées
var _tour_vu := 0.0         # le tour en cours, en degrés
var _ecart_vu := INF        # et le plus près qu'il soit repassé de sa trace
var _disque: MeshInstance3D
var _lampes: Array[StandardMaterial3D] = []
var _hasard := RandomNumberGenerator.new()


func _init() -> void:
	reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))


func _ready() -> void:
	set_physics_process(false)


func _exit_tree() -> void:
	arreter()


func demarrer(joueur: Node3D) -> void:
	if _joueur != null:
		return
	_joueur = joueur
	var lieu: Array = reglages["lieu"]
	global_position = Vector3(lieu[0], lieu[1], lieu[2])
	_retenir()
	lac = Lac.new()
	add_child(lac)
	lac.preparer(reglages["lac"])
	lac.boucle_fermee.connect(_sur_boucle)
	lac.tombe.connect(func(_qui: Node3D) -> void:
		chutes += 1
		note.emit("la pierre a fondu sous lui (%d fois)" % chutes)
		_chute = float(reglages["chute_s"]))
	_creer_lueur()
	_creer_lampes()
	_au_depart()
	message.emit(reglages["phrase"])
	set_physics_process(true)


## Rend au joueur sa place, sa vitesse, sa caméra, sa vie et sa mana. Peut être
## appelée plusieurs fois.
func arreter() -> void:
	if _joueur == null:
		return
	set_physics_process(false)
	lac.oublier(_joueur)
	_rendre()
	_joueur = null
	visible = false


## Après une chute ou une mort, si la commande /geste le demande.
func revenir(_qui: Node3D) -> void:
	_au_depart()


func _physics_process(delta: float) -> void:
	lac.avancer(delta)
	_guetter_les_boucles()
	_promener_la_lueur(delta)
	if _chute >= 0.0:
		_chute -= delta
		if _chute < 0.0:
			_au_depart()
	if _fin >= 0.0:
		_fin -= delta
		if _fin < 0.0:
			arreter()
			fini.emit(true)


# --- Les règles de l'essai ----------------------------------------------------

func _au_depart() -> void:
	_chute = -1.0
	var depart: Array = reglages["depart"]
	_joueur.global_position = lac.to_global(Vector3(depart[0], 0.05, depart[1]))
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = PI  # face au lac
	_joueur.get_node("Knight").rotation.y = PI
	_joueur.get_node("CameraPivot").rotation.y = 0.0
	_joueur.reset_physics_interpolation()
	lac.remettre(_joueur)


func _sur_boucle(_qui: Node3D, polygone: PackedVector2Array) -> void:
	_boucles += 1
	_marge = minf(_marge, lac.marge_s)
	_tour_vu = 0.0
	_ecart_vu = INF
	var dedans := lueur_visible and Geometry2D.is_point_in_polygon(lueur, polygone)
	note.emit("boucle fermée, %.1f s de marge, île de %d m², %s" % [lac.marge_s, Lac.aire(polygone),
		"lueur enfermée (%d)" % (captures + 1) if dedans else "sans la lueur"])
	if not dedans:
		return
	captures += 1
	lueur_visible = false
	_retour = float(reglages["lueur"]["retour_s"])
	if captures <= _lampes.size():
		_lampes[captures - 1].emission_energy_multiplier = 3.0
	if captures >= int(reglages["captures"]):
		_fin = float(reglages["fin_s"])


# Un tour bien entamé puis abandonné : sans cela, le journal ne dirait que les
# boucles réussies.
func _guetter_les_boucles() -> void:
	var points: PackedVector2Array = lac.trace(_joueur)
	var tour := 0.0
	var chemin := 0.0
	var ecart := INF
	for i in range(points.size() - 2, -1, -1):
		var pas := points[i + 1] - points[i]
		chemin += pas.length()
		if chemin >= float(lac.reglages["tour_min_m"]):
			ecart = minf(ecart, points[i].distance_to(points[-1]))
		if i > 0:
			tour += (points[i] - points[i - 1]).angle_to(pas)
	tour = absf(rad_to_deg(tour))
	if tour >= TOUR_TENTE_DEG:
		_tour_vu = maxf(_tour_vu, tour)
		_ecart_vu = minf(_ecart_vu, ecart)
	elif _tour_vu > 0.0 and tour < TOUR_TENTE_DEG / 2.0:
		_ratees += 1
		note.emit("boucle pas refermée : %d° de tour, repassé à %.1f m de sa trace (il faut %.1f)"
			% [_tour_vu, _ecart_vu, lac.reglages["tolerance_m"]])
		_tour_vu = 0.0
		_ecart_vu = INF


func bilan() -> String:
	return "lueur enfermée %d fois sur %d ; boucles : %d fermées, %d pas refermées%s ; %d chutes" % [
		captures, reglages["captures"], _boucles, _ratees,
		"" if _boucles == 0 else ", marge la plus courte %.1f s" % _marge, chutes]


func _promener_la_lueur(delta: float) -> void:
	_disque.visible = lueur_visible
	if not lueur_visible:
		_retour -= delta
		if _retour > 0.0 or _fin >= 0.0:
			return
		lueur_visible = true
		var ici: Vector2 = lac.a_plat(_joueur)
		for essai in 30:
			lueur = _place_au_hasard()
			if lueur.distance_to(ici) >= float(reglages["lueur"]["loin_du_joueur_m"]):
				break
		_but = _place_au_hasard()
	if lueur.distance_to(_but) < 0.5:
		_but = _place_au_hasard()
	lueur = lueur.move_toward(_but, float(reglages["lueur"]["vitesse"]) * delta)
	_disque.position = Vector3(lueur.x, -0.05, lueur.y)


# Loin du bord et des dalles : il faut pouvoir tourner autour.
func _place_au_hasard() -> Vector2:
	var rayon: float = lac.reglages["rayon_m"] - reglages["lueur"]["loin_du_bord_m"]
	for essai in 30:
		var place := Vector2.from_angle(_hasard.randf() * TAU) * rayon * sqrt(_hasard.randf())
		if lac.dalles.all(func(d: Array) -> bool: return place.distance_to(d[0]) > d[1] + 2.0):
			return place
	return Vector2.ZERO


# --- Ce qu'on prend au joueur, et ce qu'on lui rend ---------------------------

func _retenir() -> void:
	var stats := _joueur.get_node("StatsVitales")
	var rig := _joueur.get_node("CameraPivot")
	var bras: SpringArm3D = rig.get_node("PitchPivot/SpringArm3D")
	var sauvegarde := get_node("/root/Sauvegarde")
	_joueur.get_node("CombatJoueur").interrompre()
	if _joueur.get_node("VolPlane").actif():
		_joueur.get_node("VolPlane").arreter()
	_avant = {
		"position": _joueur.global_position, "vitesse": _joueur.velocity, "cap": _joueur.cap,
		"heros": _joueur.get_node("Knight").rotation,
		"vue": rig.rotation, "bascule": rig.get_node("PitchPivot").rotation,
		"bras": bras.spring_length, "zoom_max": rig.zoom_max,
		"invincible": stats.invincible, "pv": stats.pv_courants, "mana": stats.mana_courante,
		"sauvegarde": sauvegarde.actif,
	}
	# De plus haut et de plus loin : on voit la boucle se dessiner.
	rig.zoom_max += float(reglages["recul_camera_m"])
	bras.spring_length += float(reglages["recul_camera_m"])
	rig.get_node("PitchPivot").rotation.x = deg_to_rad(float(reglages["vue_plongeante_deg"]))
	# Écrite au sol, avant de partir ; plus rien ensuite jusqu'au retour.
	if sauvegarde.actif:
		sauvegarde._sauvegarder_partie()
		sauvegarde.actif = false
	stats.invincible = true
	for dragon in get_tree().get_nodes_in_group("dragon_combat"):
		var corps: Node3D = dragon.get_parent()  # il tournerait autour du joueur
		_dormeurs[corps] = [corps.process_mode, corps.visible]
		corps.process_mode = Node.PROCESS_MODE_DISABLED
		corps.visible = false


func _rendre() -> void:
	get_node("/root/Sauvegarde").actif = _avant["sauvegarde"]
	for corps in _dormeurs:
		if is_instance_valid(corps):
			corps.process_mode = _dormeurs[corps][0]
			corps.visible = _dormeurs[corps][1]
	_dormeurs = {}
	if not is_instance_valid(_joueur) or not _joueur.is_inside_tree():
		return
	_joueur.get_node("CombatJoueur").interrompre()
	var stats := _joueur.get_node("StatsVitales")
	stats.invincible = _avant["invincible"]
	stats.soigner(_avant["pv"] - stats.pv_courants)
	stats.restaurer_mana(_avant["mana"] - stats.mana_courante)
	var rig := _joueur.get_node("CameraPivot")
	rig.zoom_max = _avant["zoom_max"]
	rig.rotation = _avant["vue"]
	rig.get_node("PitchPivot").rotation = _avant["bascule"]
	rig.get_node("PitchPivot/SpringArm3D").spring_length = _avant["bras"]
	_joueur.global_position = _avant["position"]
	_joueur.velocity = _avant["vitesse"]
	_joueur.cap = _avant["cap"]
	_joueur.get_node("Knight").rotation = _avant["heros"]
	_joueur.reset_physics_interpolation()


# --- Le décor -----------------------------------------------------------------

# Une clarté pâle qui bat, posée juste au-dessus de la lave.
func _creer_lueur() -> void:
	var valeurs: Dictionary = reglages["lueur"]
	lueur = Vector2(valeurs["depart"][0], valeurs["depart"][1])
	_but = lueur
	var plan := PlaneMesh.new()
	plan.size = Vector2.ONE * float(valeurs["rayon_m"]) * 2.0
	var matiere := ShaderMaterial.new()
	matiere.shader = Shader.new()
	matiere.shader.code = "shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never;
uniform vec4 couleur : source_color;
void fragment() {
	float r = distance(UV, vec2(0.5)) * 2.0;
	float bat = 0.85 + 0.15 * sin(TIME * 4.0);
	ALBEDO = mix(vec3(1.0), couleur.rgb, smoothstep(0.0, 0.5, r));
	ALPHA = (1.0 - smoothstep(0.35, 1.0, r / bat)) * 0.95;
}"
	matiere.set_shader_parameter("couleur", Color(valeurs["couleur"]))
	plan.material = matiere
	_disque = MeshInstance3D.new()
	_disque.mesh = plan
	_disque.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lac.add_child(_disque)


# Sur la rive d'en face, une borne s'allume à chaque réussite.
func _creer_lampes() -> void:
	var total := int(reglages["captures"])
	for n in total:
		var borne := CylinderMesh.new()
		borne.top_radius = 0.6
		borne.bottom_radius = 1.0
		borne.height = 5.0
		borne.radial_segments = 8
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.35, 0.4, 0.42)
		m.emission_enabled = true
		m.emission = Color(reglages["lueur"]["couleur"])
		m.emission_energy_multiplier = 0.0
		borne.material = m
		var visuel := MeshInstance3D.new()
		visuel.mesh = borne
		visuel.position = Vector3((n - (total - 1) / 2.0) * 4.0, 2.5, -32.0)
		lac.add_child(visuel)
		_lampes.append(m)
