extends Node3D
## =============================================================================
## monde_air.gd — Le ciel du Griffon, autour des trois îlots
## =============================================================================
## Rien que pour l'œil : aucune collision, aucune règle. Une mer de nuages percée par des
## sommets enneigés, des morceaux de roche qui flottent, la brume qui file. Lumière rasante.
## Les îlots eux-mêmes sont dans ilot.gd ; il prend ici leurs formes et leurs matières.
## Nombres : data/boss_final/monde_air.json.

const FORMES := preload("res://assets/boss_final/monde/ilots.glb")
const ROCHE := preload("res://scripts/boss_final/monde/roche.gdshader")
const MER := preload("res://scripts/boss_final/air/mer_de_nuages.gdshader")
const Bruit := preload("res://scripts/boss_final/monde/bruit_de_monde.gd")
const Brume := preload("res://scripts/boss_final/monde/brume.gd")
const Poussiere := preload("res://scripts/boss_final/monde/poussiere.gd")
const Voile := preload("res://scripts/boss_final/monde/voile.gd")
const Ciel := preload("res://scripts/boss_final/commun/ciel_de_plateforme.gd")
const Ambiance := preload("res://scripts/ambiance.gd")
const PAROI := preload("res://scripts/boss_final/monde/paroi.gdshader")
const STRATES := "res://assets/boss_final/monde/strates"
const FALAISE := "res://assets/boss_final/monde/falaise"
const GROUPE := "formes_du_monde_air"

## Ciel, brume et lumière d'ici, posés sur la caméra des héros.
var environnement: Environment

var _r: Dictionary = ReglagesBossFinal.lire("monde_air")
var _ciel: Ciel
var _soleil: DirectionalLight3D
var _rebond: DirectionalLight3D

static var _maillages := {}  # nom -> Mesh


## Une forme d'ilots.glb : « Roc », « Murs », « SommetA »…
static func forme(nom: String) -> Mesh:
	if _maillages.is_empty():
		var tout := FORMES.instantiate()
		for morceau: MeshInstance3D in tout.find_children("*", "MeshInstance3D", true, false):
			_maillages[String(morceau.name)] = morceau.mesh
		tout.free()
	return _maillages[nom]


## La matière d'un morceau, décrite dans « matieres ». [param teinte] la multiplie.
static func matiere(nom: String, teinte := Color.WHITE) -> ShaderMaterial:
	var r: Dictionary = ReglagesBossFinal.lire("monde_air")["matieres"][nom]
	var m := ShaderMaterial.new()
	m.shader = ROCHE
	m.set_shader_parameter("roche", load(FALAISE + ".webp"))
	m.set_shader_parameter("roche_relief", load(FALAISE + "_relief.webp"))
	m.set_shader_parameter("bruit", Bruit.creer())
	for cle: String in r:
		var valeur: Variant = r[cle]
		if valeur is String:
			valeur = load(valeur)
		elif valeur is Array:
			valeur = Vector3(valeur[0], valeur[1], valeur[2])
		if cle == "teinte":
			valeur *= Vector3(teinte.r, teinte.g, teinte.b)
		m.set_shader_parameter(cle, valeur)
	return m


## La roche relevée qui pend sous les îlots, avec ses propres images.
static func matiere_de_flanc(teinte := Color.WHITE) -> ShaderMaterial:
	var t: Array = ReglagesBossFinal.lire("monde_air")["flancs"]["teinte"]
	var m := ShaderMaterial.new()
	m.shader = PAROI
	m.set_shader_parameter("roche", load(STRATES + ".webp"))
	m.set_shader_parameter("roche_relief", load(STRATES + "_relief.webp"))
	m.set_shader_parameter("teinte", Vector3(t[0] * teinte.r, t[1] * teinte.g, t[2] * teinte.b))
	return m


## Pose une forme d'ilots.glb sur [param visuel], qui n'ombre que si « ombre » le veut.
static func habiller(visuel: MeshInstance3D, nom: String) -> void:
	visuel.mesh = forme(nom)
	visuel.set_meta("forme", nom)
	visuel.add_to_group(GROUPE)
	var ombre: Dictionary = ReglagesBossFinal.lire("monde_air")["ombre"]
	_ombrer(visuel, ombre["allegee" if ombre["legere"] else "entiere"])


static func _ombrer(visuel: MeshInstance3D, reglage: Dictionary) -> void:
	visuel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if visuel.get_meta("forme") in reglage["sans_ombre"] \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## L'ombre du soleil : allégée, ou comme avant. Change aussi pendant le combat, pour mesurer.
func regler_l_ombre(legere: bool) -> void:
	var reglage: Dictionary = _r["ombre"]["allegee" if legere else "entiere"]
	_soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if int(reglage["tranches"]) == 1 \
		else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_soleil.directional_shadow_max_distance = float(reglage["distance_m"])
	for visuel: MeshInstance3D in get_tree().get_nodes_in_group(GROUPE):
		_ombrer(visuel, reglage)


func _ready() -> void:
	name = "Monde"
	var r: Dictionary = _r["soleil"]
	var vers := Ambiance.direction(r["azimut_deg"], r["hauteur_deg"])
	_soleil = DirectionalLight3D.new()
	_soleil.light_color = Ambiance.couleur(r["couleur"])
	_soleil.light_energy = r["energie"]
	_soleil.light_specular = 0.2
	_soleil.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_soleil.shadow_enabled = true
	_soleil.visible = false
	regler_l_ombre(_r["ombre"]["legere"])
	add_child(_soleil)
	_soleil.basis = Basis.looking_at(-vers)
	# Le jour que la mer de nuages renvoie : sans lui, le dessous des îlots serait noir. Il vient
	# d'en bas : le sol, où se lisent les annonces, n'en reçoit rien.
	_rebond = DirectionalLight3D.new()
	_rebond.light_color = Ambiance.couleur(_r["rebond"]["couleur"])
	_rebond.light_energy = _r["rebond"]["energie"]
	_rebond.light_specular = 0.0
	_rebond.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_rebond.visible = false
	add_child(_rebond)
	_rebond.basis = Basis.looking_at(Vector3(vers.x * 0.6, 1.0, vers.z * 0.6).normalized(), Vector3.RIGHT)
	_ciel = Ciel.new()
	add_child(_ciel)
	_etendre_la_mer(Vector2(vers.x, vers.z).normalized())
	_dresser_les_sommets()
	add_child(Brume.voute(_r["voute"]))
	for n in _r["rideaux"].size():
		add_child(Brume.rideau(_r["rideaux"][n], n + 1))
	add_child(Poussiere.new(_r["givre"]))


## Le monde s'ouvre devant [param joueurs].
func arriver(joueurs: Array) -> void:
	get_node("/root/Debug").noter("decor", "monde de l'air : le décor s'ouvre, ombre %s" % ("allégée" if _r["ombre"]["legere"] else "entière"))
	var carte := get_world_3d().environment
	var e: Environment = carte.duplicate() if carte != null else Environment.new()
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Ambiance.couleur(_r["ambiante"]["couleur"])
	e.ambient_light_energy = _r["ambiante"]["energie"]
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_light_color = Ambiance.couleur(_r["brouillard"]["couleur"])
	e.fog_depth_begin = _r["brouillard"]["debut_m"]
	e.fog_depth_end = _r["brouillard"]["fin_m"]
	e.fog_density = _r["brouillard"]["opacite"]
	e.fog_sky_affect = 0.0
	environnement = e
	_ciel.poser(joueurs, e, _soleil, float(_r["vue_m"]))
	_soleil.visible = true
	_rebond.visible = true
	Voile.passer(self, _r["voile"])


func partir() -> void:
	if is_inside_tree():
		get_node("/root/Debug").noter("decor", "monde de l'air : le décor se referme")
		_ciel.rendre()
		_soleil.visible = false
		_rebond.visible = false
		Voile.passer(self, _r["voile"])


func _etendre_la_mer(vers_soleil: Vector2) -> void:
	var r: Dictionary = _r["mer"]
	var m := ShaderMaterial.new()
	m.shader = MER
	m.set_shader_parameter("bruit", Bruit.creer())
	m.set_shader_parameter("clair", Ambiance.couleur(r["clair"]))
	m.set_shader_parameter("sombre", Ambiance.couleur(r["sombre"]))
	m.set_shader_parameter("vers_soleil", vers_soleil)
	m.set_shader_parameter("epais_m", r["epais_m"])
	m.set_shader_parameter("taille_m", r["taille_m"])
	var nappe := PlaneMesh.new()
	nappe.size = Vector2.ONE * float(r["cote_m"])
	_poser(nappe, m, Transform3D(Basis.IDENTITY, Vector3.UP * float(r["hauteur_m"])))


func _dresser_les_sommets() -> void:
	var montagne := matiere("Sommet")
	for s: Array in _r["sommets"]:
		var ou := Ambiance.direction(s[0], 0.0) * float(s[1]) + Vector3.UP * float(s[2])
		_poser(forme("SommetB" if int(s[4]) == 1 else "SommetA"), montagne,
			Transform3D(Basis(Vector3.UP, float(s[0])).scaled(Vector3.ONE * float(s[3])), ou))
	var roche := matiere_de_flanc()
	for d: Array in _r["debris"]:
		var ou := Ambiance.direction(d[0], 0.0) * float(d[1]) + Vector3.UP * float(d[2])
		_poser(forme("Debris"), roche, Transform3D(Basis(Vector3.UP, float(d[0])).scaled(Vector3.ONE * float(d[3])), ou))


func _poser(maille: Mesh, m: Material, place: Transform3D) -> void:
	var visuel := MeshInstance3D.new()
	visuel.mesh = maille
	visuel.material_override = m
	visuel.transform = place
	visuel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visuel)
