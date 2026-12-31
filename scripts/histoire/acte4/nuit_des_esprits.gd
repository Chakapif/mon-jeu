extends Node
## =============================================================================
## nuit_des_esprits.gd — Un esprit meurt : un morceau de la nuit d'il y a cent ans
## =============================================================================
## Histoire, quête 16 (« Les cinq prisonniers »), une étape « script » par esprit.
## Dans la fiche : « esprit » (air, eau, feu, terre, foudre) et « reglages »
## {« duree_s », « fondu_s »}. Le combat n'est pas touché : on attend sa ligne
## « [boss final] voix prévue : <esprit>/vaincu », ou, s'il s'est tu (une autre voix parlait, l'autel
## touché avant sa phrase), son élément posé (« étape A_TERRE, posés : … »). On montre alors, sans un mot, une
## scène courte, à part, dans son propre monde (SubViewport) :
##   air     les cris sur le mur
##   eau     la fièvre
##   feu     le bûcher qu'un père n'allume pas
##   terre   la tombe vide
##   foudre  l'instant où quelque chose répond
## L'étape finit quand la scène est vue (finir_etape). Relancé à l'ouverture d'une carte
## (règle des scripts d'étape) : l'esprit déjà vaincu (« fait:esprit_<esprit>_vaincu »),
## l'étape finit tout de suite, la scène est perdue avec la carte.
## Pendant la scène, le jeu est en pause : le chrono du combat ne perd rien.

const Outils := preload("res://scripts/histoire/acte4/outils_acte4.gd")
const Deroulement := preload("res://scripts/histoire/deroulement.gd")
const TITRES := {"air": "les cris sur le mur", "eau": "la fièvre", "feu": "le bûcher qu'un père n'allume pas",
	"terre": "la tombe vide", "foudre": "l'instant où quelque chose répond"}
const NUIT := Color(0.03, 0.03, 0.05)
const OMBRE := Color(0.04, 0.04, 0.05)
const LINGE := Color(0.55, 0.53, 0.5)
const FLAMME := Color(1.0, 0.55, 0.2)
const VIOLET := Color(0.55, 0.2, 1.0)
const GRAIN := """
shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float g = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	c.rgb = mix(vec3(g), c.rgb, 0.5);
	c.rgb *= smoothstep(0.8, 0.2, distance(UV, vec2(0.5)));
	float n = fract(sin(dot(UV * (1.0 + fract(TIME)), vec2(12.9898, 78.233))) * 43758.5453);
	c.rgb += (n - 0.5) * 0.05;
	COLOR = vec4(c.rgb, 1.0);
}
"""

var esprit := ""
var _deroulement
var _etape: Dictionary
var _vue: SubViewport
var _image: TextureRect
var _noir: ColorRect
var _monde: Node3D
var _camera: Camera3D
var _temps := 0.0
var _duree := 6.0
var _animer := Callable()  # ce qui bouge dans la scène, appelé avec l'avance (0 à 1)


func commencer(deroulement, etape: Dictionary) -> void:
	_deroulement = deroulement
	_etape = etape
	esprit = str(etape.get("esprit", ""))
	_duree = float(Outils.reglage(etape, "duree_s", 6.0))
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	if deroulement != null and deroulement.memoire().sait(_vaincu()):
		Outils.noter(self, "nuit : %s, esprit déjà vaincu, la scène est perdue avec la carte" % esprit)
		_finir.call_deferred()
		return
	if is_inside_tree():
		get_node("/root/Debug").ligne_notee.connect(_sur_ligne)
	Outils.noter(self, "nuit : %s attend la mort de son esprit" % esprit)


func _vaincu() -> String:
	return "fait:esprit_%s_vaincu" % esprit


func _finir() -> void:
	if _deroulement != null:
		_deroulement.finir_etape(str(_etape.get("id", "")))


func _sur_ligne(texte: String) -> void:
	if Deroulement.d_un_essai(texte) or _combat_d_essai():
		return
	if _deroulement != null:
		retenir(_deroulement.memoire(), texte)
	if texte.begins_with("[boss final] voix prévue : %s/vaincu" % esprit) or _pose(texte, esprit):
		get_node("/root/Debug").ligne_notee.disconnect(_sur_ligne)
		if _deroulement != null:
			_deroulement.memoire().noter(_vaincu())
		montrer.call_deferred()


## Tout élément posé est un esprit vaincu, retenu avec la partie : une étape en retard sur le combat le
## rattrape, même le combat fini. Sert aussi à l'étape d'avant (acte3/oeuf_et_dragon.gd).
static func retenir(memoire, texte: String) -> void:
	if Deroulement.d_un_essai(texte):
		return
	for element: String in TITRES:
		if _pose(texte, element):
			memoire.noter("fait:esprit_%s_vaincu" % element)


# Sa voix ne dit pas, elle, que le combat est un essai.
func _combat_d_essai() -> bool:
	return is_inside_tree() and get_tree().get_nodes_in_group("boss_final").any(func(combat: Node) -> bool:
		return combat.get("essai") != null and combat.essai.en_essai)


# « [boss final] étape A_TERRE, posés : air, eau (essai) » : [param element] y est.
static func _pose(texte: String, element: String) -> bool:
	if not texte.begins_with("[boss final] étape "):
		return false
	var poses := texte.get_slice("posés : ", 1).get_slice(" (", 0) if texte.contains("posés : ") else ""
	return element != "" and element in Array(poses.split(", ", false)).map(func(mot: String) -> String: return mot.strip_edges())


## La scène, du noir au noir. Aussi appelée par les tests.
func montrer() -> void:
	_noir = Outils.calque_noir(self, 40)
	var fondu := float(Outils.reglage(_etape, "fondu_s", 0.7))
	Outils.noter(self, "nuit : %s, %s, %.1f s, sans un mot, jeu en pause" % [esprit, TITRES.get(esprit, "?"), _duree])
	var pausait := get_tree().paused
	get_tree().paused = true
	var tween := create_tween()
	tween.tween_property(_noir, "color:a", 1.0, fondu)
	await tween.finished
	_dresser()
	_temps = 0.0
	set_process(true)
	tween = create_tween()
	tween.tween_property(_noir, "color:a", 0.0, fondu)
	tween.tween_interval(maxf(_duree - 2.0 * fondu, 0.5))
	tween.tween_property(_noir, "color:a", 1.0, fondu)
	await tween.finished
	set_process(false)
	if is_instance_valid(_image):
		_image.get_parent().queue_free()
	if is_instance_valid(_vue):
		_vue.queue_free()
	get_tree().paused = pausait
	tween = create_tween()
	tween.tween_property(_noir, "color:a", 0.0, fondu)
	await tween.finished
	Outils.noter(self, "nuit : %s vue" % esprit)
	_finir()
	queue_free()


func _process(delta: float) -> void:
	_temps += delta
	if _animer.is_valid():
		_animer.call(clampf(_temps / _duree, 0.0, 1.0))


# --- Les scènes ------------------------------------------------------------------

func _dresser() -> void:
	var taille := Vector2i(get_viewport().get_visible_rect().size) if is_inside_tree() else Vector2i(960, 540)
	_vue = SubViewport.new()
	_vue.own_world_3d = true
	_vue.size = taille
	_vue.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vue)
	_monde = Node3D.new()
	_vue.add_child(_monde)
	var environnement := Environment.new()
	environnement.background_mode = Environment.BG_COLOR
	environnement.background_color = NUIT
	environnement.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environnement.ambient_light_color = Color(0.12, 0.12, 0.16)
	environnement.ambient_light_energy = 0.4
	environnement.fog_enabled = true
	environnement.fog_light_color = NUIT
	environnement.fog_density = 0.04
	var monde_env := WorldEnvironment.new()
	monde_env.environment = environnement
	_monde.add_child(monde_env)
	_camera = Camera3D.new()
	_camera.fov = 50.0
	_monde.add_child(_camera)
	match esprit:
		"air": _le_mur(environnement)
		"eau": _la_fievre()
		"feu": _le_bucher()
		"terre": _la_tombe()
		_: _la_reponse(environnement)
	var calque := CanvasLayer.new()
	calque.layer = 39
	add_child(calque)
	_image = TextureRect.new()
	_image.texture = _vue.get_texture()
	_image.set_anchors_preset(Control.PRESET_FULL_RECT)
	_image.stretch_mode = TextureRect.STRETCH_SCALE
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grain := Shader.new()
	grain.code = GRAIN
	var matiere := ShaderMaterial.new()
	matiere.shader = grain
	_image.material = matiere
	calque.add_child(_image)


func _lampe(ou: Vector3, couleur: Color, force: float, portee: float) -> OmniLight3D:
	var lampe := OmniLight3D.new()
	lampe.position = ou
	lampe.light_color = couleur
	lampe.light_energy = force
	lampe.omni_range = portee
	_monde.add_child(lampe)
	return lampe


func _viser(depuis: Vector3, vers: Vector3) -> void:
	_camera.position = depuis
	_camera.look_at(vers)


# Le mur, la nuit du premier siège : des torches, et ceux qui crient dessus.
func _le_mur(environnement: Environment) -> void:
	environnement.background_color = Color(0.12, 0.03, 0.02)
	environnement.fog_light_color = Color(0.2, 0.05, 0.02)
	environnement.fog_density = 0.025
	Outils.bloc(_monde, Vector3(60, 0.2, 30), Vector3(0, -0.1, 0), OMBRE)
	Outils.bloc(_monde, Vector3(40, 7, 2.5), Vector3(0, 3.5, -6), Color(0.09, 0.08, 0.08))
	for i in 20:
		Outils.bloc(_monde, Vector3(1.0, 1.0, 2.5), Vector3(-19.0 + i * 2.0, 7.5, -6), Color(0.09, 0.08, 0.08))
	var torches: Array[OmniLight3D] = []
	for x in [-10.0, -3.0, 4.0, 11.0]:
		Outils.tige(_monde, 0.05, 0.8, Vector3(x, 7.8, -4.9), OMBRE)
		torches.append(_lampe(Vector3(x, 8.4, -4.6), FLAMME, 3.0, 9.0))
		Outils.boule(_monde, 0.12, Vector3(x, 8.3, -4.9), FLAMME, 4.0)
	var crieurs: Array[Node3D] = []
	for x in [-8.0, -6.5, -1.5, 0.5, 2.0, 6.5, 9.0]:
		crieurs.append(Outils.silhouette(_monde, Vector3(x, 7.0, -6.2), "bras_leves" if int(x) % 2 == 0 else "debout"))
	_viser(Vector3(-6, 1.6, 8), Vector3(0, 7, -6))
	_animer = func(avance: float) -> void:
		_camera.position.x = lerpf(-6.0, 4.0, avance)
		_camera.look_at(Vector3(0, 7, -6))
		for i in torches.size():
			torches[i].light_energy = 2.5 + 1.2 * sin(_temps * 13.0 + i * 2.1) * sin(_temps * 7.0 + i)
		for i in crieurs.size():
			crieurs[i].rotation.z = 0.12 * sin(_temps * (5.0 + i) + i)
		if avance > 0.55 and crieurs.size() > 3:  # un des leurs tombe du mur
			crieurs[3].position.y = maxf(7.0 - (avance - 0.55) * 30.0, 0.0)
			crieurs[3].position.z = -6.2 + (avance - 0.55) * 6.0


# La fièvre : un lit, une bougie, un père à genoux.
func _la_fievre() -> void:
	Outils.bloc(_monde, Vector3(8, 0.2, 8), Vector3(0, -0.1, 0), Color(0.08, 0.06, 0.05))
	Outils.bloc(_monde, Vector3(8, 4, 0.2), Vector3(0, 2, -2.5), Color(0.07, 0.06, 0.05))
	Outils.bloc(_monde, Vector3(2.1, 0.45, 1.0), Vector3(0, 0.22, -1.5), Color(0.12, 0.08, 0.05))
	Outils.silhouette(_monde, Vector3(0.15, 0.45, -1.5), "couchee", LINGE, 1.6)
	Outils.bloc(_monde, Vector3(1.5, 0.08, 1.02), Vector3(-0.15, 0.62, -1.5), Color(0.4, 0.38, 0.35))
	var pere := Outils.silhouette(_monde, Vector3(0.0, 0.0, -0.6), "a_genoux", OMBRE)
	pere.rotation_degrees.y = 90.0
	Outils.tige(_monde, 0.035, 0.2, Vector3(1.4, 0.55, -1.9), LINGE)
	Outils.bloc(_monde, Vector3(0.4, 0.45, 0.4), Vector3(1.4, 0.22, -1.9), Color(0.1, 0.07, 0.05))
	var bougie := _lampe(Vector3(1.4, 0.8, -1.8), FLAMME, 1.6, 5.0)
	Outils.boule(_monde, 0.025, Vector3(1.4, 0.68, -1.9), FLAMME, 6.0)
	var lune := DirectionalLight3D.new()
	lune.light_color = Color(0.35, 0.45, 0.7)
	lune.light_energy = 0.25
	lune.rotation_degrees = Vector3(-35, 30, 0)
	_monde.add_child(lune)
	_viser(Vector3(2.6, 1.5, 1.8), Vector3(0, 0.6, -1.4))
	_animer = func(avance: float) -> void:
		_camera.position = Vector3(2.6, 1.5, 1.8).lerp(Vector3(1.4, 1.1, 0.5), avance)
		_camera.look_at(Vector3(0, 0.6, -1.4))
		bougie.light_energy = 1.4 + 0.4 * sin(_temps * 11.0) * sin(_temps * 3.7)


# Le bûcher : le corps dessus, un père qui tient la torche et ne l'approche pas.
func _le_bucher() -> void:
	Outils.bloc(_monde, Vector3(40, 0.2, 40), Vector3(0, -0.1, 0), OMBRE)
	for etage in 4:
		for i in 5:
			var x := -1.0 + i * 0.5
			if etage % 2 == 0:
				Outils.tige(_monde, 0.12, 2.6, Vector3(x, 0.15 + etage * 0.24, 0), Color(0.13, 0.09, 0.06), Vector3(90, 0, 0))
			else:
				Outils.tige(_monde, 0.12, 2.6, Vector3(0, 0.15 + etage * 0.24, x), Color(0.13, 0.09, 0.06), Vector3(0, 0, 90))
	Outils.silhouette(_monde, Vector3(0.8, 1.05, 0), "couchee", LINGE, 1.6)
	var pere := Outils.silhouette(_monde, Vector3(0.0, 0.0, 2.6), "debout", OMBRE)
	var bras := Node3D.new()
	bras.position = Vector3(0.25, 1.35, 2.6)
	_monde.add_child(bras)
	Outils.tige(bras, 0.04, 0.8, Vector3(0, 0, -0.35), Color(0.15, 0.1, 0.06), Vector3(80, 0, 0))
	var torche := _lampe(Vector3(0.25, 1.4, 1.85), FLAMME, 3.5, 8.0)
	var flamme := Outils.boule(_monde, 0.1, Vector3(0.25, 1.4, 1.85), FLAMME, 5.0)
	var lune := DirectionalLight3D.new()
	lune.light_color = Color(0.3, 0.35, 0.55)
	lune.light_energy = 0.15
	lune.rotation_degrees = Vector3(-30, -140, 0)
	_monde.add_child(lune)
	_viser(Vector3(-3.5, 1.4, 5.5), Vector3(0.3, 1.0, 0.8))
	_animer = func(avance: float) -> void:
		# Il l'approche, puis la baisse. Elle s'éteint par terre.
		var baisse := smoothstep(0.35, 0.8, avance)
		bras.rotation_degrees.x = lerpf(0.0, -55.0, baisse)
		var bout := bras.position + Vector3(0, 0, -0.75).rotated(Vector3.RIGHT, bras.rotation.x)
		torche.position = bout
		flamme.position = bout
		var vie := 1.0 - smoothstep(0.7, 0.95, avance)
		torche.light_energy = (3.0 + 0.8 * sin(_temps * 12.0)) * vie
		flamme.scale = Vector3.ONE * maxf(vie, 0.01)
		pere.rotation_degrees.z = lerpf(0.0, -6.0, baisse)


# La tombe vide : la terre retournée, la pelle, la pluie.
func _la_tombe() -> void:
	Outils.bloc(_monde, Vector3(30, 0.2, 30), Vector3(0, -0.1, 0), Color(0.07, 0.07, 0.06))
	Outils.bloc(_monde, Vector3(1.0, 0.05, 2.1), Vector3(0, 0.005, 0), Color(0.0, 0.0, 0.0))
	Outils.bloc(_monde, Vector3(1.2, 0.5, 2.2), Vector3(1.4, 0.2, 0), Color(0.12, 0.1, 0.08), Vector3(0, 0, 12))
	Outils.tige(_monde, 0.025, 1.3, Vector3(1.5, 0.8, 0.5), Color(0.2, 0.15, 0.1), Vector3(15, 0, -10))
	Outils.bloc(_monde, Vector3(0.25, 0.3, 0.05), Vector3(1.62, 1.35, 0.62), Color(0.25, 0.25, 0.25), Vector3(15, 0, -10))
	var croix := Node3D.new()
	croix.position = Vector3(-0.2, 0.06, -1.5)
	croix.rotation_degrees = Vector3(-88, 20, 0)
	_monde.add_child(croix)
	Outils.bloc(croix, Vector3(0.08, 1.2, 0.08), Vector3(0, 0.6, 0), Color(0.15, 0.12, 0.09))
	Outils.bloc(croix, Vector3(0.6, 0.08, 0.08), Vector3(0, 0.85, 0), Color(0.15, 0.12, 0.09))
	var lune := DirectionalLight3D.new()
	lune.light_color = Color(0.4, 0.45, 0.6)
	lune.light_energy = 0.35
	lune.rotation_degrees = Vector3(-60, 20, 0)
	_monde.add_child(lune)
	var pluie := CPUParticles3D.new()
	pluie.amount = 600
	pluie.lifetime = 1.0
	pluie.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	pluie.emission_box_extents = Vector3(6, 0.1, 6)
	pluie.position = Vector3(0, 6, 0)
	pluie.direction = Vector3.DOWN
	pluie.spread = 2.0
	pluie.initial_velocity_min = 9.0
	pluie.initial_velocity_max = 11.0
	pluie.gravity = Vector3.ZERO
	var goutte := BoxMesh.new()
	goutte.size = Vector3(0.01, 0.25, 0.01)
	goutte.material = Outils.matiere(Color(0.5, 0.55, 0.65), 0.3)
	pluie.mesh = goutte
	_monde.add_child(pluie)
	_viser(Vector3(0.0, 3.2, 2.6), Vector3(0, 0, -0.2))
	_animer = func(avance: float) -> void:
		_camera.position = Vector3(0.0, 3.2, 2.6).lerp(Vector3(0.0, 2.2, 1.2), avance)
		_camera.look_at(Vector3(0, 0, -0.2))


# Le noir. Un père qui tient sa fille. Puis, devant eux, quelque chose s'ouvre.
func _la_reponse(environnement: Environment) -> void:
	environnement.background_color = Color(0, 0, 0)
	environnement.ambient_light_energy = 0.05
	environnement.fog_density = 0.0
	var pere := Outils.silhouette(_monde, Vector3(0, 0, 0), "a_genoux", OMBRE)
	pere.rotation_degrees.y = -90.0
	var fille := Outils.silhouette(_monde, Vector3(0.45, 0.35, 0.05), "couchee", LINGE, 1.6)
	fille.rotation_degrees.y = 90.0
	var lueur := _lampe(Vector3(0, 1.5, -3.0), VIOLET, 0.0, 9.0)
	var fente := Outils.boule(_monde, 1.0, Vector3(0, 1.6, -4.0), Color(0.02, 0.0, 0.04), 0.0)
	fente.scale = Vector3(0.01, 0.01, 0.01)
	var bord := Outils.boule(_monde, 1.0, Vector3(0, 1.6, -4.05), VIOLET, 3.0)
	bord.scale = Vector3(0.01, 0.01, 0.01)
	_viser(Vector3(1.8, 1.0, 2.6), Vector3(0, 1.0, -2.0))
	_animer = func(avance: float) -> void:
		var ouvre := smoothstep(0.45, 0.9, avance)
		lueur.light_energy = 4.0 * ouvre
		fente.scale = Vector3(1.0, 1.7, 0.05) * maxf(ouvre, 0.01)
		bord.scale = Vector3(1.12, 1.85, 0.05) * maxf(ouvre, 0.01)
		_camera.position = Vector3(1.8, 1.0, 2.6).lerp(Vector3(1.2, 0.9, 1.8), avance)
		_camera.look_at(Vector3(0, 1.0, -2.0))
