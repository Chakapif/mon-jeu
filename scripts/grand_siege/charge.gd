extends Node3D
## =============================================================================
## charge.gd — L'aube : les cavaliers passent la crête et brisent l'armée
## =============================================================================
## Un cor, au loin ; la pluie s'arrête ; un cavalier seul à contre-jour, puis toute la ligne. Ils dévalent la
## pente taillée dans les falaises devant le premier mur (outils/grand_siege/relief.py), sautent le
## ressaut et prennent l'armée de flanc. Ceux du milieu entrent par la brèche et balaient la cour
## basse, qu'elle a envahie. La caméra reste au joueur.
##
## Combien ils sont, quand ils viennent et s'ils finissent la bataille : « charge » dans nuit.json. Ils
## viennent toujours, à chaque aube (choix de jeu du 30/12 : plus de feux d'alarme au siège). L'armée
## tient ses rangs jusqu'au choc ; puis elle tombe là où passent les chevaux, et la débandade gagne de
## proche en proche, en rond autour du choc (« fuite_m_s »), jusqu'au fond de la gorge.
##
## Ni squelette ni corps physique : les gestes sont dans une image (outils/grand_siege/cavalier.py),
## les chemins sont calculés une fois, et toute la troupe coûte deux dessins.

const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const Mission := preload("res://scripts/mission.gd")
const CAVALIER := preload("res://scripts/grand_siege/cavalier.gdshader")
const BANNIERE := preload("res://scripts/grand_siege/banniere.gdshader")
const PIECES := "res://assets/grand_siege/cavaliers/"
const GESTES := "res://assets/mondes/grand_siege/cavaliers.json"
const PAR_RANG := 17
const ENTRE_RANGS := 4.2      # m
const TAILLE := 1.2           # de grands chevaux de guerre
const MAIN := Vector3(-0.28, 1.80, 0.06)  # celle qui tient la lance, dans le modèle (cavalier.py)
const BANNIERE_M := Vector2(3.4, 1.15)   # longue, haute : elle se lit de la cour, à contre-jour
const DERRIERE := 15.0        # m : d'où ils montent, cachés par la crête
const SAUT := 7.0             # m, du bord du ressaut à là où ils retombent
const FONDU_S := 0.25         # d'un geste à l'autre
const OR := Color(1.9, 1.35, 0.80)     # la poussière, prise dans le soleil
const PAR_LA_BRECHE := 0.2   # le milieu de la ligne : de part et d'autre de 0,5
const TOUCHE_M := 2.4         # un ennemi plus près d'un cheval est renversé
const A_TERRE_S := 6.0        # le chef, quand la charge ne finit pas la bataille
## Le déroulé, en secondes depuis le début de la scène.
const TARIR := 3.0
const COR := 0.3              # d'abord le cor : c'est lui qui fait lever la tête
const LUEUR := 1.5            # le soleil perce derrière la crête
const SEUL := 2.5
const CABRE := 7.5
const LIGNE := 9.5            # la crête se remplit, de gauche à droite
const DEPART := 14.0          # moins de quinze secondes, du cor au galop
const LE_LONG := 28.0         # m : le premier longe la crête, de profil devant le soleil
const JOUR_AVANT := 0.45      # la part du jour levée quand ils touchent l'armée

## La charge vient d'atteindre l'armée.
signal choc

var nuit: Node3D
var commencee := false
var a_choque := false
var _envahie := false         # c'est écrit au journal

var _regles: Dictionary
var _venue: Dictionary        # « complete » dans nuit.json
var _temps := 0.0
var _gestes: Dictionary
var _matieres: Array[ShaderMaterial] = []
var _tas: Array[MultiMesh] = []
var _nombre := 0
var _pres := 0
var _chemins: Array[PackedVector3Array] = []
var _haltes := PackedFloat32Array()   # m depuis le départ, là où il s'arrête sur la crête
var _places := PackedFloat32Array()   # de 0 à 1, de gauche à droite sur la crête
var _ou := PackedFloat32Array()       # m parcourus
var _vitesses := PackedFloat32Array()
var _phases := PackedFloat32Array()
var _retards := PackedFloat32Array()
var _quoi := PackedInt32Array()       # 0 attente, 1 galop, 2 cabré
var _images := PackedInt32Array()     # la dernière image montrée
var _depuis := PackedInt32Array()     # celle d'où il vient, pendant un fondu
var _fondus := PackedFloat32Array()
var _lances := PackedFloat32Array()
var _nuages: Array[CPUParticles3D] = []
var _banniere: MeshInstance3D         # celle du premier, à sa lance
var _pas_du_sol := 0.0
var _choc_m := -1000.0
var _fuite_m := 0.0           # m : jusqu'où la débandade est allée, autour du choc
var _fuite_dite := 0          # combien de ses étapes sont au journal


func _ready() -> void:
	name = "Charge"
	_regles = nuit.reglages["charge"]
	_venue = _regles["complete"].duplicate()
	_nombre = int(_venue["cavaliers"])
	nuit.noter("à l'aube, la grande charge viendra : %d cavaliers, %.0f s avant le jour" % [_nombre, float(_venue["avant_l_aube_s"])])
	visible = false
	if _nombre > 0:
		_preparer()


## Vrai si elle doit venir : l'aube attend alors le choc pour gagner la nuit.
func attendue() -> bool:
	return _nombre > 0


func finit_la_bataille() -> bool:
	return bool(_venue.get("finit", false))


## La part du jour déjà levée derrière la crête.
func jour() -> float:
	return JOUR_AVANT * smoothstep(LUEUR, DEPART + 5.0, _temps) if commencee else 0.0


# --- Préparer --------------------------------------------------------------------------

func _preparer() -> void:
	_gestes = JSON.parse_string(FileAccess.get_file_as_string(GESTES))
	_pres = mini(_nombre, int(_regles["de_pres"]))
	for version: Array in [["pres", _pres], ["loin", _nombre - _pres]]:
		if version[1] > 0:
			_tas.append(_troupe(version[0], version[1]))
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 23
	for tableau in [_haltes, _places, _ou, _vitesses, _phases, _retards, _fondus, _lances]:
		tableau.resize(_nombre)
	for tableau in [_quoi, _images, _depuis]:
		tableau.resize(_nombre)
	for i in _nombre:
		_chemins.append(_chemin(i, hasard))
		# Les premiers rangs s'arrêtent plus bas que la crête : de la cour, on les voit tous.
		_haltes[i] = (LE_LONG if i == 0 else DERRIERE) + rangs_derriere(i) * ENTRE_RANGS * 2.0
		_phases[i] = hasard.randf()
		_retards[i] = hasard.randf()
		_fondus[i] = 1.0
		_lances[i] = 1.0
	_coudre_la_banniere()
	for k in 7:
		var nuage := Poussiere.preparer(Vector3(3.2, 0.3, 3.2), 24, 3.4, Vector3.ZERO, 2.4, OR)
		nuage.one_shot = false
		nuage.explosiveness = 0.0
		add_child(nuage)
		_nuages.append(nuage)
	var p: Dictionary = _regles["pente"]
	nuit.armee.charger(Vector2(p["pied"][0], p["pied"][1]), -Vector2(p["sens"][0], p["sens"][1]), float(_regles["vitesse_m_s"]))


# La bannière du premier cavalier : une longue flamme fendue, unie. Tenue par sa hampe, elle part derrière lui.
func _coudre_la_banniere() -> void:
	var etoffe := PlaneMesh.new()
	etoffe.orientation = PlaneMesh.FACE_X
	etoffe.size = BANNIERE_M
	etoffe.subdivide_width = 18
	etoffe.subdivide_depth = 3
	_banniere = MeshInstance3D.new()
	_banniere.name = "Banniere"
	_banniere.mesh = etoffe
	var m := ShaderMaterial.new()
	m.shader = BANNIERE
	_banniere.material_override = m
	_banniere.extra_cull_margin = 2.0
	_banniere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_banniere)


# Au bout de sa lance, qui se couche quand il charge (cavalier.gdshader).
func _porter_la_banniere(place: Transform3D, lance: float, vitesse: float) -> void:
	var angle := lance * 1.32 - 0.05
	var bout := MAIN + Vector3(0.0, sin(angle), cos(angle)) * 2.25
	_banniere.global_transform = Transform3D(place.basis.orthonormalized(), place * (bout + Vector3(0.0, 0.0, -BANNIERE_M.x * 0.5 / TAILLE)))
	var m: ShaderMaterial = _banniere.material_override
	m.set_shader_parameter("horloge", _temps)
	m.set_shader_parameter("vent", clampf(0.45 + vitesse / float(_regles["vitesse_m_s"]), 0.0, 1.0))


## Où est le premier cavalier, celui qui paraît seul.
func premier() -> Vector3:
	return _point(_chemins[0], _ou[0]) if not _chemins.is_empty() else Vector3.ZERO


func rangs_derriere(i: int) -> int:
	return (_nombre - 1) / PAR_RANG - i / PAR_RANG


func _matiere(version: String) -> ShaderMaterial:
	var fiche: Dictionary = _gestes[version]
	var image := Monde.image(nuit.MONDE, "cavaliers_%s.exr" % version)
	image.convert(Image.FORMAT_RGBAH)
	var m := ShaderMaterial.new()
	m.shader = CAVALIER
	m.set_shader_parameter("gestes", ImageTexture.create_from_image(image))
	m.set_shader_parameter("lignes", int(fiche["lignes"]))
	var main := int(fiche["points"])
	m.set_shader_parameter("la_main", Vector2i(main % int(_gestes["large"]), main / int(_gestes["large"])))
	return m


func _troupe(version: String, nombre: int) -> MultiMesh:
	var modele: Node = (load(PIECES + version + ".glb") as PackedScene).instantiate()
	var maille: Mesh = (modele.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	modele.free()
	var tas := MultiMesh.new()
	tas.transform_format = MultiMesh.TRANSFORM_3D
	tas.use_colors = true  # sans elle, le rendu compatible lit n'importe quoi à sa place
	tas.use_custom_data = true
	tas.mesh = maille
	tas.instance_count = nombre
	for i in nombre:
		tas.set_instance_color(i, Color.WHITE)
	tas.custom_aabb = AABB(Vector3(-60, -12, -125), Vector3(200, 70, 190))
	var vue := MultiMeshInstance3D.new()
	vue.multimesh = tas
	vue.material_override = _matiere(version)
	vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_matieres.append(vue.material_override)
	add_child(vue)
	return tas


## De derrière la crête à sa place, un point par mètre. Le premier rang va le plus loin.
func _chemin(i: int, hasard: RandomNumberGenerator) -> PackedVector3Array:
	var p: Dictionary = _regles["pente"]
	var pied := Vector2(p["pied"][0], p["pied"][1])
	var sens := Vector2(p["sens"][0], p["sens"][1])
	var travers := Vector2(-sens.y, sens.x)
	var rang := i / PAR_RANG
	# Le premier est au milieu, les autres de part et d'autre.
	var file := i % PAR_RANG
	var place := 0.5 + (ceilf(file / 2.0) * (1.0 if file % 2 == 0 else -1.0) + (0.25 if rang % 2 == 1 else 0.0)) / PAR_RANG
	var s := lerpf(p["large"][0], p["large"][1], place) + hasard.randf_range(-0.4, 0.4)
	# La pente s'ouvre vers le haut : la ligne s'y étale, puis se resserre en descendant.
	var s_haut := lerpf(p["large_en_haut"][0], p["large_en_haut"][1], place) + hasard.randf_range(-0.6, 0.6)
	_places[i] = clampf(place, 0.0, 1.0)
	var points := PackedVector3Array()
	var haut := float(p["longue_m"]) + 0.5 + rang * ENTRE_RANGS + hasard.randf_range(0.0, 1.2)
	var t := haut + DERRIERE
	if i == 0:
		t = float(p["longue_m"])
		for k in int(LE_LONG):
			points.append(_au_sol(pied + sens * (t + 0.6) + travers * (s_haut - LE_LONG + k), t))
	while t > 0.0:
		points.append(_au_sol(pied + sens * t + travers * lerpf(s, s_haut, smoothstep(0.0, float(p["longue_m"]), t)), t))
		t -= 1.0
	var bas := pied + travers * s
	var part := float(rang) / maxi((_nombre - 1) / PAR_RANG, 1)  # 0 : le premier rang
	var debut := points.size()
	for ici: Vector2 in _en_bas(bas, -sens, place, part, hasard):
		points.append(_au_sol(ici, -bas.distance_to(ici)))
	# Un cheval ne suit pas chaque bosse : la chaussée et les gravats se prennent d'un bond.
	var bruts := points.duplicate()
	for k in range(debut + int(SAUT), points.size() - 1):
		var somme := 0.0
		for j in range(-3, 4):
			var ici := clampi(k + j, 1, bruts.size() - 2)
			somme += maxf(bruts[ici].y, maxf(bruts[ici - 1].y, bruts[ici + 1].y))
		points[k].y = somme / 7.0
	return points


# Le pied de la pente passé, un point par mètre. Le milieu de la ligne file droit sur la brèche et
# s'ouvre dans la cour ; les autres balaient la vallée, à l'ouest ou vers la grande porte.
func _en_bas(bas: Vector2, vers: Vector2, place: float, part: float, hasard: RandomNumberGenerator) -> PackedVector2Array:
	var trajet := Curve2D.new()
	trajet.bake_interval = 1.0
	var a_cote := (place - 0.5) / PAR_LA_BRECHE  # -1 à 1 pour ceux du milieu
	if absf(a_cote) <= 1.0:
		var x: float = nuit.forteresse.get_node(NodePath(nuit.reglages["suite"]["mine"]["pan"])).position.x + a_cote * 3.2
		var fin := Vector2(x + a_cote * 13.0 + hasard.randf_range(-2.0, 2.0), lerpf(38.0, 14.0, part) - absf(a_cote) * 7.0)
		trajet.add_point(bas, Vector2.ZERO, vers * 24.0)
		trajet.add_point(Vector2(x, -6.0), Vector2(6.0, -10.0), Vector2(0, 3))
		trajet.add_point(Vector2(x, 4.0), Vector2(0, -3), Vector2(0, 8))
		trajet.add_point(fin, (Vector2(x, 14.0) - fin) * 0.4)
	else:
		var fin := Vector2(lerpf(-40.0, -14.0, part), lerpf(-58.0, -22.0, clampf(place / 0.3, 0.0, 1.0)))
		if a_cote > 0.0:
			fin = Vector2(lerpf(-2.0, 20.0, part), lerpf(-24.0, -15.0, clampf((place - 0.7) / 0.3, 0.0, 1.0)))
		fin += Vector2(hasard.randf_range(-3.0, 3.0), hasard.randf_range(-0.8, 0.8))
		trajet.add_point(bas, Vector2.ZERO, vers * bas.distance_to(fin) * 0.45)
		trajet.add_point(fin)
	return trajet.get_baked_points()


func _au_sol(ici: Vector2, t: float) -> Vector3:
	var y: float = (nuit.hauteur(ici.x, ici.y) * 2.0 + nuit.hauteur(ici.x + 0.8, ici.y) + nuit.hauteur(ici.x - 0.8, ici.y)) / 4.0
	if t < 1.5 and t > 1.5 - SAUT:  # le ressaut, d'un bond
		var p: Dictionary = _regles["pente"]
		y = maxf(y, float(p["bas_m"]) + float(p["ressaut_m"]) * (1.0 - pow((1.5 - t) / SAUT, 2.0)))
	return Vector3(ici.x, y, ici.y)


## De quoi dessiner une fois tout ce qu'elle montrera, avant l'assaut : sinon l'image s'arrêterait au
## plus beau moment (nuit.gd, _prechauffer).
func temoins() -> Array[Node3D]:
	var tout: Array[Node3D] = []
	for i in _tas.size():
		var un := MultiMesh.new()
		un.transform_format = MultiMesh.TRANSFORM_3D
		un.use_colors = true
		un.use_custom_data = true
		un.mesh = _tas[i].mesh
		un.instance_count = 1
		un.set_instance_color(0, Color.WHITE)
		un.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * 0.05), Vector3.ZERO))
		var vue := MultiMeshInstance3D.new()
		vue.multimesh = un
		vue.material_override = _matieres[i]
		tout.append(vue)
	return tout


# --- Se dérouler -----------------------------------------------------------------------

## À chaque pas de la nuit, du repli à la fin de l'aube.
func pas(delta: float) -> void:
	if not attendue():
		return
	var reste: float = nuit.suite.aube_s() - nuit.heure
	var lui: CharacterBody3D = nuit.heros()
	if not commencee and reste <= float(_venue["avant_l_aube_s"]) + float(_regles["cour_envahie_avant_s"]) and nuit.armee.front > 0.0 and nuit.suite.mur_tombe:
		nuit.armee.avancer(-float(_regles["cour_envahie_m"]), float(_regles["envahir_en_s"]))
		if not _envahie:
			_envahie = true
			nuit.noter("l'armée entre dans la cour basse")
	if lui != null and nuit.armee.front < 6.0:
		nuit.armee.s_ouvrir(lui.global_position, 10.0 if lui.global_position.y < 5.0 else 0.0)
	if not commencee and reste <= float(_venue["avant_l_aube_s"]):
		commencer()
	if commencee:
		_derouler(delta)


func commencer() -> void:
	commencee = true
	visible = true
	nuit.noter("la pluie s'arrête ; %d cavaliers derrière la crête" % _nombre)


func _derouler(delta: float) -> void:
	var avant := _temps
	_temps += delta
	if nuit.ciel != null:
		if _temps < TARIR + 0.5:
			nuit.ciel.tarir(clampf(_temps / TARIR, 0.0, 1.0))
		nuit.ciel.percer(smoothstep(LUEUR, LIGNE, _temps))
		nuit.ciel.aube(jour())
		nuit.armee.eclairer(jour())
	if avant < COR and _temps >= COR:
		nuit.noter("un cor, loin, sur la crête")
		nuit.son("cor_de_la_charge")
	if avant < SEUL and _temps >= SEUL:
		nuit.noter("un cavalier seul paraît sur la crête")
	if avant < CABRE and _temps >= CABRE:
		nuit.noter("un cavalier seul se cabre sur la crête")
		_se_retourner()
	if avant < LIGNE and _temps >= LIGNE:
		nuit.noter("toute la ligne se dresse sur la crête")
	if avant < DEPART and _temps >= DEPART:
		nuit.noter("la charge descend")
		nuit.son("cri_de_la_charge")
		nuit.son("galop")
	_mener(delta)
	_renverser(delta)


# Les morts aussi lèvent la tête : deux secondes sans un coup.
func _se_retourner() -> void:
	for ennemi: CharacterBody3D in nuit.vivants():
		if ennemi.is_physics_processing():
			ennemi.set_physics_process(false)
			ennemi._jouer(ennemi.anim_repos)
			var vers := _chemins[0][int(LE_LONG)] - ennemi.global_position
			create_tween().tween_property(ennemi, "rotation:y", ennemi.rotation.y + angle_difference(ennemi.rotation.y, atan2(vers.x, vers.z)), 0.6)
			get_tree().create_timer(2.2, false, true).timeout.connect(func() -> void:
				if is_instance_valid(ennemi) and ennemi.est_vivant():
					ennemi.set_physics_process(true))


func _mener(delta: float) -> void:
	var pleine := float(_regles["vitesse_m_s"])
	var au_galop := false
	for i in _nombre:
		var rang := i / PAR_RANG
		var chemin := _chemins[i]
		var long := chemin.size() - 1.0
		var monte := _temps >= (SEUL if i == 0 else LIGNE + _places[i] * 1.7 + rang * 0.35 + _retards[i] * 0.3)
		# En coin : le milieu part d'abord, les bords suivent.
		var part := _temps >= DEPART + absf(_places[i] - 0.5) * 2.4 + rang * 0.35 + _retards[i] * 0.35
		var halte := LE_LONG if i == 0 and _temps < LIGNE else _haltes[i]  # le premier attend seul, tout en haut
		var but := long if part else (halte if monte else 0.0)
		# Il freine pour s'arrêter juste là.
		var voulue := minf(pleine if part else 6.5, sqrt(2.0 * 7.0 * maxf(but - _ou[i], 0.0)))
		_vitesses[i] = move_toward(_vitesses[i], voulue, (9.0 if part else 14.0) * delta) if voulue > _vitesses[i] else voulue
		_ou[i] = minf(_ou[i] + _vitesses[i] * delta, but)
		au_galop = au_galop or part and _vitesses[i] > 6.0
		var leve := 1.0 if not part or _ou[i] > long - 6.0 else 0.0
		_lances[i] = move_toward(_lances[i], leve, delta * 1.3)
		_poser(i, delta, chemin)
	for m in _matieres:
		m.set_shader_parameter("horloge", _temps)
		m.set_shader_parameter("vent", clampf(_vitesses[0] / pleine, 0.0, 1.0))
	for k in _nuages.size():
		var guide := mini(k * 5, _nombre - 1)
		_nuages[k].emitting = au_galop and _vitesses[guide] > 5.0
		_nuages[k].global_position = _point(_chemins[guide], _ou[guide] - 3.0) + Vector3(0, 0.3, 0)
	if au_galop:
		_pas_du_sol -= delta
		if _pas_du_sol <= 0.0:
			_pas_du_sol = 0.3
			nuit.trembler()


func _point(chemin: PackedVector3Array, m: float) -> Vector3:
	m = clampf(m, 0.0, chemin.size() - 1.001)
	return chemin[int(m)].lerp(chemin[int(m) + 1], m - int(m))


func _poser(i: int, delta: float, chemin: PackedVector3Array) -> void:
	var ici := _point(chemin, _ou[i])
	var devant := _point(chemin, _ou[i] + 1.3) - _point(chemin, _ou[i] - 1.3)
	if devant.length() < 0.1:
		devant = chemin[-1] - chemin[-3]
	devant.y *= 0.85
	var base := Basis.looking_at(-devant.normalized())  # le modèle regarde vers +z
	# Quel geste, et où il en est.
	var quoi := 1 if _vitesses[i] > 0.8 else (2 if i == 0 and _temps > CABRE and _temps < CABRE + 2.9 else 0)
	var fiche: Dictionary = _gestes["gestes"][["attente", "galop", "cabre"][quoi]]
	if quoi != _quoi[i]:
		_quoi[i] = quoi
		_depuis[i] = _images[i]
		_fondus[i] = 0.0
		if quoi == 2:
			_phases[i] = 0.0
	_phases[i] += delta / float(fiche["duree_s"]) * (clampf(_vitesses[i] / 13.0, 0.5, 1.15) if quoi == 1 else 1.0)
	var combien := int(fiche["images"])
	var image := fposmod(_phases[i], 1.0) * combien if quoi != 2 else minf(_phases[i], 0.98) * combien
	var a := int(fiche["debut"]) + int(image) % combien
	var b := int(fiche["debut"]) + (int(image) + 1) % combien if quoi != 2 else mini(a + 1, int(fiche["debut"]) + combien - 1)
	var m := image - int(image)
	_images[i] = a
	if _fondus[i] < 1.0:
		_fondus[i] = minf(_fondus[i] + delta / FONDU_S, 1.0)
		b = a
		a = _depuis[i]
		m = _fondus[i]
	var tas := _tas[0] if i < _pres else _tas[1]
	var rang := i if i < _pres else i - _pres
	tas.set_instance_transform(rang, Transform3D(base.scaled(Vector3.ONE * TAILLE), ici))
	tas.set_instance_custom_data(rang, Color(a, b, m, _lances[i]))
	if i == 0:
		_porter_la_banniere(Transform3D(base.scaled(Vector3.ONE * TAILLE), ici), _lances[0], _vitesses[0])


# Ce qu'ils touchent : la foule dessinée d'un seul front, les ennemis debout un par un.
func _renverser(delta: float) -> void:
	var p: Dictionary = _regles["pente"]
	var pied := Vector2(p["pied"][0], p["pied"][1])
	var sens := -Vector2(p["sens"][0], p["sens"][1])
	var tete := _point(_chemins[0], _ou[0])
	var avance := (Vector2(tete.x, tete.z) - pied).dot(sens)
	if not a_choque and avance > -1.0:
		a_choque = true
		_choc_m = avance
		nuit.noter("la charge brise l'armée au pied du mur : le choc en (%.0f, %.0f), l'armée tenait ses rangs jusque-là" % [tete.x, tete.z])
		nuit.son("choc_de_la_charge", tete)
		choc.emit()
	if not a_choque:
		return
	# Au-delà de la tête, l'onde continue : tout finit par tomber, même là où aucun cheval ne va.
	_choc_m += float(_regles["vitesse_m_s"]) * delta
	_fuite_m += float(_regles["fuite_m_s"]) * delta
	nuit.armee.renverser(_choc_m, _fuite_m)
	_dire_la_fuite()
	for ennemi: CharacterBody3D in nuit.vivants().duplicate():
		var touche := false
		for i in _nombre:
			if _vitesses[i] > 4.0 and _point(_chemins[i], _ou[i]).distance_to(ennemi.global_position) < TOUCHE_M:
				_bousculer(ennemi)
				touche = true
				break
		if not touche and (ennemi != nuit.suite.seigneur or finit_la_bataille()) and Vector2(ennemi.global_position.x, ennemi.global_position.z).distance_to(pied) < _fuite_m:
			Mission.blesser(ennemi, 100000000, "cavaliers", "la débandade")


## Vrai quand la débandade a gagné toute l'armée, jusqu'au fond de la gorge.
func fuite_finie() -> bool:
	return a_choque and _fuite_m >= float(_regles["fuite_jusqu_a_m"])


# Chaque étape de la débandade a sa ligne : jusqu'où, et pourquoi.
func _dire_la_fuite() -> void:
	var etapes: Array = _regles["fuite_dite_m"]
	while _fuite_dite < etapes.size() and _fuite_m >= float(etapes[_fuite_dite]):
		var m := float(etapes[_fuite_dite])
		_fuite_dite += 1
		nuit.noter("la débandade gagne %.0f m autour du choc : ceux-là n'ont pas vu les chevaux, ils voient tomber leurs voisins et fuient" % m)
	if _fuite_dite == etapes.size() and fuite_finie():
		_fuite_dite += 1
		nuit.noter("toute l'armée est brisée, jusqu'au fond de la gorge (%.0f m)" % _fuite_m)


func _bousculer(ennemi: CharacterBody3D) -> void:
	if ennemi != nuit.suite.seigneur or finit_la_bataille():
		Mission.blesser(ennemi, 100000000, "cavaliers", "la charge")
		return
	if ennemi.has_meta("bouscule"):
		return
	ennemi.set_meta("bouscule", true)
	nuit.noter("le seigneur des morts est renversé par la charge")
	ennemi.inebranlable = false
	ennemi.etourdir(A_TERRE_S)
	get_tree().create_timer(A_TERRE_S, false, true).timeout.connect(func() -> void:
		if is_instance_valid(ennemi):
			ennemi.inebranlable = true)
