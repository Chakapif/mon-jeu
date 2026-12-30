extends "res://scripts/portail_foudre.gd"
## =============================================================================
## portail_crocs.gd — Un portail entre des crocs de pierre
## =============================================================================
##   var porte := PortailCrocs.nouveau("vide")     # ou "braise" ; ailleurs : l'ovale de foudre
##   porte.largeur = 5.0 ; porte.hauteur = 7.0     # le passage ; les crocs dépassent autour
##   add_child(porte)
##   porte.ouvrir()     # les crocs jaillissent l'un après l'autre, puis le passage s'ouvre
##   porte.fermer()     # le passage se ferme, puis les crocs rentrent
## Mêmes appels, mêmes sons et même durée d'ouverture que portail_foudre.gd. On passe au
## travers des pierres. Réglages : portails_crocs.json.

const CHEMIN := "res://scripts/bdd/data/portails_crocs.json"
const SYSTEME := "portails_de_pierre"
const IMAGES := "res://assets/boss_final/neant/"
const LARGEUR_REFERENCE := 5.0   # les mètres des réglages valent pour un passage de cette largeur
const LONG := 12.0               # la longueur du croc taillé, pour un rayon de 1
const ANNEAUX := 22
const COTES := 10
const Roche := preload("res://scripts/effets_zone/roche.gd")
const Relief := preload("res://scripts/effets_zone/terrain.gd")

static var _fiche := {}
static var _taille: ArrayMesh    # un seul croc taillé : chaque portail le plie à sa façon

var genre := "vide"

var _pierres: Array[ShaderMaterial] = []
var _mottes: Array[CPUParticles3D] = []
var _gravats: Array[MultiMeshInstance3D] = []  # la terre soulevée au pied de chaque croc
var _sols: Array[float] = []                   # la hauteur du sol à ce pied
var _bouche: ShaderMaterial
## 1 : il brille ; vers 0, il s'éteint. Ses fentes, son passage et sa lumière baissent ensemble.
var vigueur := 1.0:
	set(valeur):
		valeur = clampf(valeur, 0.0, 1.0)
		if absf(valeur - vigueur) < 0.01 and valeur != 1.0:
			return
		if is_inside_tree() and (valeur < 1.0) != (vigueur < 1.0):
			noter("sa lueur baisse" if valeur < 1.0 else "sa lueur revient")
		vigueur = valeur
		if _bouche != null:
			_eclairer()
var _souffle: Array[CPUParticles3D] = []
var _animation: Tween
var _avance := 0.0
var _ouvert_depuis := 0.0


## [param quoi] : la matière, dans portails_crocs.json. Sans le système, l'ovale d'avant.
static func nouveau(quoi: String) -> Node3D:
	if not Catalogue.systeme_actif(SYSTEME):
		return load("res://scripts/portail_foudre.gd").new()
	var portail := new()
	portail.genre = quoi
	return portail


static func reglages() -> Dictionary:
	if _fiche.is_empty():
		_fiche = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _fiche


func _ready() -> void:
	_arcs = ImmediateMesh.new()  # portail_foudre.gd s'en sert ; ici, pas d'arcs
	_corps = Node3D.new()
	add_child(_corps)
	var matiere: Dictionary = reglages()["matieres"][genre]
	couleur = Color(str(matiere["fente"]))
	for croc: Dictionary in reglages()["crocs"]:
		for cote: float in [-1.0, 1.0]:
			_dresser(croc, cote, matiere)
	_tendre_la_bouche(matiere)
	_semer(matiere)
	_lumiere = OmniLight3D.new()
	_lumiere.light_color = couleur
	_lumiere.omni_range = hauteur * 2.4
	_lumiere.position = Vector3(0.0, hauteur * 0.4, largeur * 0.3)
	_lumiere.visible = not endormi
	add_child(_lumiere)
	_montrer(0.0)
	visible = false
	set_process(false)


func ouvrir() -> void:
	visible = true
	_ouvert_depuis = 0.0
	_mesurer_le_sol()
	set_process(true)
	_jouer(sons_ouverture)
	_animer(1.0, duree_ouverture)
	_animation.tween_callback(ouvert.emit)
	get_node("/root/Debug").noter("portail", "crocs de pierre (%s), %.1f m de large : il s'ouvre" % [genre, largeur])


## Ouvert d'un coup, sans un son : pour tout dessiner une fois à l'avance (prechauffage_evenement.gd).
func poser() -> void:
	visible = true
	_montrer(1.0)


func fermer() -> void:
	noter("se ferme")
	_jouer(sons_fermeture)
	_animer(0.0, float(reglages()["fermeture_s"]))
	_animation.tween_callback(_eteindre)


func _eteindre() -> void:
	visible = false
	set_process(false)
	ferme.emit()


func _animer(vers: float, duree: float) -> void:
	if _animation != null:
		_animation.kill()
	_animation = create_tween()
	_animation.tween_method(_montrer, _avance, vers, duree)


# De 0 à 1 : les crocs sortent l'un après l'autre, puis le passage s'ouvre par le milieu.
func _montrer(avance: float) -> void:
	var part_crocs: float = reglages()["part_crocs"]
	var elan: float = reglages()["part_d_un_croc"]
	for i in _pierres.size():
		var depart := (part_crocs - elan) * i / maxf(_pierres.size() - 1, 1)
		var part := clampf((avance - depart) / elan, 0.0, 1.0)
		if avance > _avance and part > 0.0 and _sortie(i) == 0.0:
			_mottes[i].restart()
			_mottes[i].emitting = true
		var sortie := 1.0 - pow(1.0 - part, 3.0)
		_pierres[i].set_shader_parameter("sortie", sortie)
		_gravats[i].visible = sortie > 0.0
		_gravats[i].position.y = _sols[i] - (1.0 - sortie) * _gravats[i].get_meta("haut")
	var ouverture := smoothstep(part_crocs, 1.0, avance)
	_bouche.set_shader_parameter("ouverture", ouverture)
	for grains in _souffle:
		grains.emitting = ouverture > 0.5
	_avance = avance
	_lumiere.light_energy = float(reglages()["matieres"][genre]["lumiere"]) * avance * vigueur


func _eclairer() -> void:
	var matiere: Dictionary = reglages()["matieres"][genre]
	for nom: String in ["fente", "coeur", "autour"]:
		var teinte := Color(str(matiere[nom])) * vigueur
		_bouche.set_shader_parameter(nom, teinte)
		if nom != "autour":
			for pierre in _pierres:
				pierre.set_shader_parameter(nom, teinte)
	_lumiere.light_energy = float(matiere["lumiere"]) * _avance * vigueur


## De 0, sous terre, à 1 : où en est ce croc.
func _sortie(rang: int) -> float:
	return _pierres[rang].get_shader_parameter("sortie") if _avance > 0.0 else 0.0


# Il ne crépite qu'en s'ouvrant : un portail reste ouvert des minutes, et le même son de sort,
# sans fin, passait pour une attaque.
func _process(delta: float) -> void:
	_ouvert_depuis += delta
	if _ouvert_depuis > float(reglages()["crepite_s"]):
		return
	_crepitement -= delta
	if _crepitement <= 0.0 and not endormi:
		_crepitement = 0.9
		_jouer(sons_crepitement)


# --- Les crocs ----------------------------------------------------------------

func _dresser(croc: Dictionary, cote: float, matiere: Dictionary) -> void:
	var unite := Vector2(largeur, hauteur) / 2.0
	var echelle := largeur / LARGEUR_REFERENCE
	var haut := 1.0 if cote > 0.0 else 0.93  # les deux côtés ne sont pas pareils
	var points: Array[Vector2] = []
	for nom: String in ["pied", "coude", "pointe"]:
		points.append(Vector2(float(croc[nom][0]) * cote, float(croc[nom][1]) * haut) * unite)
	var pierre := ShaderMaterial.new()
	pierre.shader = preload("res://scripts/portail_crocs/croc.gdshader")
	var valeurs := {"pied": points[0], "coude": points[1], "pointe": points[2], "avance_m": float(croc["avance_m"]) * echelle,
		"rayon": float(croc["rayon_m"]) * echelle, "hasard": _pierres.size() * 1.7, "passage": unite,
		"longueur": points[0].distance_to(points[1]) + points[1].distance_to(points[2]),
		"roche": load(IMAGES + "roche.webp"), "relief": load(IMAGES + "roche_relief.webp"), "bruit": load(IMAGES + "bruit.png")}
	for nom: String in ["sombre", "claire", "bout", "fente", "coeur"]:
		valeurs[nom] = Color(str(matiere[nom]))
	for nom: String in valeurs:
		pierre.set_shader_parameter(nom, valeurs[nom])
	_pierres.append(pierre)
	var piece := MeshInstance3D.new()
	piece.mesh = _tailler()
	piece.material_override = pierre
	# Plié par la carte graphique : sa vraie place n'est pas celle du modèle.
	piece.custom_aabb = AABB(Vector3(-largeur * 1.3, -hauteur * 0.7, -largeur * 0.3), Vector3(largeur * 2.6, hauteur * 2.0, largeur * 0.9))
	_corps.add_child(piece)
	var ici := Vector3(points[0].x, 0.0, float(croc["avance_m"]) * echelle)
	var terre := _matiere_de_la_terre(matiere)
	_mottes.append(_creer_les_mottes(ici + Vector3.UP * 0.1, echelle, terre))
	_gravats.append(_creer_les_gravats(ici, float(croc["rayon_m"]) * echelle, terre))
	_sols.append(0.0)


# Des blocs arrachés au sol, en couronne autour du croc : ils se soulèvent avec lui et cachent
# l'endroit où il perce. Pas de collision, comme le reste.
func _creer_les_gravats(lieu: Vector3, rayon: float, terre: Material) -> MultiMeshInstance3D:
	var fiche: Dictionary = reglages()["gravats"]
	var hasard := RandomNumberGenerator.new()
	hasard.seed = _pierres.size() * 31 + 5
	var tas := MultiMesh.new()
	tas.transform_format = MultiMesh.TRANSFORM_3D
	tas.mesh = Roche.bloc(_pierres.size() % Roche.FORMES)
	tas.instance_count = int(fiche["nombre"])
	for i in tas.instance_count:
		var sens := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + hasard.randf_range(-0.3, 0.3)) / tas.instance_count)
		var taille := rayon * hasard.randf_range(float(fiche["taille"][0]), float(fiche["taille"][1]))
		# Penchés vers dehors, comme repoussés par la pierre qui monte.
		var pose := Basis(Vector3.UP.cross(sens), hasard.randf_range(0.2, 0.8)) * Basis(Vector3.UP, hasard.randf() * TAU)
		tas.set_instance_transform(i, Transform3D(pose.scaled(Vector3.ONE * taille),
			sens * rayon * hasard.randf_range(float(fiche["ecart"][0]), float(fiche["ecart"][1])) + Vector3.UP * taille * 0.12))
	var gravats := MultiMeshInstance3D.new()
	gravats.name = "Gravats%d" % _gravats.size()
	gravats.multimesh = tas
	gravats.material_override = terre
	gravats.position = lieu
	gravats.set_meta("haut", rayon * float(fiche["taille"][1]) * 1.2)
	_corps.add_child(gravats)
	return gravats


# Sur une pente, chaque tas se pose à la hauteur du sol sous lui.
func _mesurer_le_sol() -> void:
	var hauteur_du_sol := Relief.du_monde(self, 1, hauteur * 0.5)
	for i in _gravats.size():
		var lieu := Vector3(_gravats[i].position.x, 0.0, _gravats[i].position.z)
		_sols[i] = to_local(Vector3(0.0, hauteur_du_sol.call(to_global(lieu)), 0.0) + to_global(lieu) * Vector3(1, 0, 1)).y


func _matiere_de_la_terre(matiere: Dictionary) -> StandardMaterial3D:
	var terre := StandardMaterial3D.new()
	terre.albedo_color = Color(str(matiere["claire"]))
	terre.albedo_texture = load(IMAGES + "roche.webp")
	terre.normal_enabled = true
	terre.normal_texture = load(IMAGES + "roche_relief.webp")
	terre.uv1_triplanar = true
	terre.uv1_scale = Vector3.ONE * 0.9
	terre.roughness = 1.0
	return terre


# Un cône cabossé, debout, de rayon 1 au pied, qui finit en pointe.
static func _tailler() -> ArrayMesh:
	if _taille != null:
		return _taille
	var bosses := FastNoiseLite.new()
	bosses.seed = 5
	bosses.frequency = 0.42
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for anneau in ANNEAUX + 1:
		var part := float(anneau) / ANNEAUX
		for cote in COTES + 1:
			var angle := TAU * (cote % COTES) / COTES
			var point := Vector3(cos(angle), part * LONG, sin(angle))
			var rayon := pow(1.0 - part, 0.75) * (1.0 + 0.55 * bosses.get_noise_3dv(point * Vector3(2.2, 1.0, 2.2)))
			surface.set_uv(Vector2(float(cote) / COTES, part))
			surface.add_vertex(Vector3(point.x * rayon, point.y, point.z * rayon))
	for anneau in ANNEAUX:
		for cote in COTES:
			var ici := anneau * (COTES + 1) + cote
			for coin: int in [0, 1, COTES + 1, 1, COTES + 2, COTES + 1]:
				surface.add_index(ici + coin)
	surface.generate_normals()
	surface.generate_tangents()
	_taille = surface.commit()
	return _taille


# --- Le passage ---------------------------------------------------------------

func _tendre_la_bouche(matiere: Dictionary) -> void:
	_bouche = ShaderMaterial.new()
	_bouche.shader = preload("res://scripts/portail_crocs/bouche.gdshader")
	_bouche.set_shader_parameter("passage", Vector2(largeur, hauteur) / 2.0)
	_bouche.set_shader_parameter("fumee", preload("res://assets/portail_crocs/fumee.png"))
	_bouche.set_shader_parameter("feu", float(matiere["feu"]))
	for nom: String in ["fente", "coeur", "autour", "fond"]:
		_bouche.set_shader_parameter(nom, Color(str(matiere[nom])))
	var plan := QuadMesh.new()
	plan.size = Vector2(largeur * 1.5, hauteur * 1.15)
	var nappe := MeshInstance3D.new()
	nappe.name = "Bouche"
	nappe.mesh = plan
	nappe.material_override = _bouche
	nappe.position.y = plan.size.y / 2.0
	nappe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_corps.add_child(nappe)


# --- Ce qui vole --------------------------------------------------------------

func _semer(matiere: Dictionary) -> void:
	for fiche: Dictionary in matiere["souffle"]:
		var grains := _creer_des_grains(fiche, _matiere_des_grains(fiche))
		grains.position = Vector3(0.0, hauteur * float(fiche["hauteur"]), 0.1)
		grains.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		grains.emission_box_extents = Vector3(largeur * 0.5, hauteur * float(fiche["etale"]), 0.3)
		_corps.add_child(grains)
		_souffle.append(grains)


# La terre qui saute quand un croc perce.
func _creer_les_mottes(lieu: Vector3, echelle: float, terre: Material) -> CPUParticles3D:
	var grains := CPUParticles3D.new()
	grains.mesh = Roche.bloc(_mottes.size() % Roche.FORMES)
	grains.material_override = terre
	grains.amount = 9
	grains.lifetime = 0.9
	grains.one_shot = true
	grains.explosiveness = 0.95
	grains.emitting = false
	grains.direction = Vector3.UP
	grains.spread = 38.0
	grains.initial_velocity_min = 3.0 * echelle
	grains.initial_velocity_max = 6.5 * echelle
	grains.angular_velocity_min = -360.0
	grains.angular_velocity_max = 360.0
	grains.scale_amount_min = 0.09 * echelle
	grains.scale_amount_max = 0.30 * echelle
	grains.position = lieu
	_corps.add_child(grains)
	return grains


func _creer_des_grains(fiche: Dictionary, matiere: Material) -> CPUParticles3D:
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * float(fiche["taille_m"]) * largeur / LARGEUR_REFERENCE
	carre.material = matiere
	var grains := CPUParticles3D.new()
	grains.mesh = carre
	grains.amount = int(fiche["nombre"])
	grains.lifetime = fiche["vie_s"]
	grains.randomness = 0.4
	grains.emitting = false
	grains.gravity = Vector3.ZERO
	grains.direction = Vector3.UP
	grains.spread = 24.0
	grains.initial_velocity_min = float(fiche["monte_m_s"]) * 0.6
	grains.initial_velocity_max = float(fiche["monte_m_s"]) * 1.4
	grains.angle_max = 360.0
	grains.scale_amount_min = 0.5
	grains.scale_amount_max = 1.4
	var fondu := Gradient.new()
	var teinte := Color(str(fiche["couleur"]))
	fondu.set_color(0, Color(teinte, 0.0))
	fondu.set_color(1, Color(teinte, 0.0))
	fondu.add_point(0.2, teinte)
	fondu.add_point(0.6, teinte)
	grains.color_ramp = fondu
	grains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return grains


func _matiere_des_grains(fiche: Dictionary) -> StandardMaterial3D:
	var rond := GradientTexture2D.new()
	rond.fill = GradientTexture2D.FILL_RADIAL
	rond.fill_from = Vector2(0.5, 0.5)
	rond.fill_to = Vector2(0.5, 0.0)
	rond.width = 64
	rond.height = 64
	rond.gradient = Gradient.new()
	rond.gradient.set_color(0, Color.WHITE)
	rond.gradient.set_color(1, Color(1, 1, 1, 0))
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.billboard_keep_scale = true  # sinon un grain pas encore parti est un disque noir
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = rond
	if fiche["brille"]:
		matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return matiere
