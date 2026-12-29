extends Node3D
## =============================================================================
## signe_etourdi.gd — Un corps étourdi, sans étoiles : héros, ennemi ou boss
## =============================================================================
## Il titube, sa tête tombe et se secoue, de la matière en retombe, son souffle se voit, et
## une jauge claire se vide sous sa barre de vie : c'est le moment de frapper, et on voit
## jusqu'à quand. Il se redresse peu à peu. Purement visuel.
##
##     const SigneEtourdi := preload("res://scripts/signe_etourdi.gd")
##     if SigneEtourdi.actif():                     # la carte d'essai seulement
##         SigneEtourdi.montrer(self, 3.0)          # rappelé, il prolonge
##         SigneEtourdi.finir(self)                 # plus tôt que prévu ; sinon, inutile
##
## Sa matière vient de sa famille (bdd/data/etourdi.json). Pour un corps à part :
##     SigneEtourdi.montrer(self, 3.0, {"matiere": "sable", "ampleur": 3.0})
## Options :
##   matiere   une ligne de « matieres »
##   ampleur   1 : un homme ; 3 : trois fois plus gros, pour tout ce qui tombe
##   modele    le Node3D qui balance ; null : le corps entier ne balance pas
##   squelette le Skeleton3D dont la tête tombe ; null : aucun
##   tete, torse  les noms de ses os, s'ils ne sont pas dans « os »
##   bouche    Callable -> Vector3, dans le monde : d'où tout tombe, sans os de tête
##   avant     Callable -> Vector3 : où il regarde
##   jauge     faux : pas de jauge

const CorpsSonne := preload("res://scripts/corps_sonne.gd")
const BARRE := preload("res://scripts/barre_vie_ennemi.gdshader")
const FUMEE := preload("res://assets/effets/particules/smoke_05.png")  # sur fond noir :
const DOUCE := preload("res://scripts/particule_douce.gdshader")       # d'où ce shader
const CHEMIN := "res://scripts/bdd/data/etourdi.json"
const NOM := "SigneEtourdi"
const RETOMBE_S := 1.6       # le temps que les derniers morceaux touchent le sol
const HAUTEUR_TETE := 1.6    # sans os de tête, et sans « bouche »
const DE_L_OS_A_LA_BOUCHE := 0.16  # l'os de la tête est à la base du cou

static var _reglages := {}

var total := 0.0
var reste := 0.0
var matiere := ""

var _corps: Node3D
var _modele: Node3D
var _options := {}
var _sonne: CorpsSonne       # ce qui penche les os
var _tombe: Array[CPUParticles3D] = []
var _souffle: CPUParticles3D
var _jauge: Sprite3D
var _ecoule := 0.0


static func actif() -> bool:
	return Catalogue.systeme_actif("etourdi_sans_etoiles")


static func reglages() -> Dictionary:
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _reglages


static func montrer(corps: Node3D, duree: float, options := {}) -> Node3D:
	var signe: Node3D = corps.get_node_or_null(NOM)
	if signe != null and options.get("matiere", signe.matiere) != signe.matiere:
		duree = maxf(duree, signe.reste)  # une autre matière : un autre signe
		corps.remove_child(signe)
		signe.queue_free()
		signe = null
	if signe == null:
		signe = (load("res://scripts/signe_etourdi.gd") as GDScript).new()
		signe.name = NOM
		signe._corps = corps
		signe._options = options
		corps.add_child(signe)
	signe._options = options  # « bouche » et « avant » sont relus à chaque image
	signe._durer(duree)
	return signe


## Celui de ce corps, tant qu'il est étourdi ; sinon null.
static func de(corps: Node3D) -> Node3D:
	var signe: Node3D = corps.get_node_or_null(NOM)
	return signe if signe != null and signe.reste > 0.0 else null


static func finir(corps: Node3D) -> void:
	var signe: Node3D = de(corps)
	if signe != null:
		signe._finir()


## De 1, au début, à 0, quand il se reprend.
func part() -> float:
	return reste / total if total > 0.0 else 0.0


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # placé à chaque image
	_modele = _options.get("modele", _corps.get("modele_racine") if _corps.get("modele_racine") != null
		else _corps.get_node_or_null("Knight"))
	matiere = _options.get("matiere", reglages()["familles"].get(_famille(), "terre"))
	_trouver_les_os()
	var fiche: Dictionary = reglages()["matieres"][matiere]
	var ampleur: float = _options.get("ampleur", 1.0)
	_tombe = [_eclats(fiche["eclats"], ampleur), _fumee(fiche["poussiere"], ampleur, 1.1)]
	_souffle = _fumee(fiche["souffle"], ampleur, reglages()["souffle_toutes_s"])
	_souffle.amount = 5
	_souffle.explosiveness = 0.75  # par bouffées, au rythme d'une respiration
	_souffle.spread = 9.0
	_souffle.gravity = Vector3.UP * 0.25
	_souffle.emission_sphere_radius = 0.03 * ampleur
	_souffle.initial_velocity_min = 0.7 * ampleur
	_souffle.initial_velocity_max = 1.1 * ampleur
	if _options.get("jauge", true):
		_poser_la_jauge()


func _famille() -> String:
	if _corps.is_in_group("joueur"):
		return "heros"
	var fiche: Variant = _corps.get("donnees")
	return str(fiche.get("famille", "")) if fiche is Dictionary else ""


func _durer(duree: float) -> void:
	if duree <= 0.0:
		return
	if reste <= 0.0:
		_ecoule = 0.0
	reste = maxf(reste, duree)
	total = reste
	visible = true
	for effet: CPUParticles3D in _tombe + [_souffle]:
		effet.emitting = true
	set_process(true)
	_suivre()


# Ce qui est déjà en l'air retombe ; un nouveau coup peut le reprendre en attendant.
func _finir() -> void:
	reste = 0.0
	_ecoule = 0.0
	if _sonne != null:
		_sonne.active = false
	if _modele != null:
		_modele.rotation.z = 0.0
	if _jauge != null:
		_jauge.visible = false
	for effet: CPUParticles3D in _tombe + [_souffle]:
		effet.emitting = false


func _exit_tree() -> void:
	if is_instance_valid(_sonne):
		_sonne.queue_free()


# L'étourdissement est compté en temps de jeu, comme chez celui qui le subit.
func _physics_process(delta: float) -> void:
	if reste > 0.0:
		reste = maxf(reste - delta, 0.0)
		if reste <= 0.0:
			_finir()


func _process(delta: float) -> void:
	_ecoule += delta
	if reste <= 0.0:
		if _ecoule > RETOMBE_S:
			visible = false
			set_process(false)
		return
	_suivre()


func _suivre() -> void:
	var prend: float = reglages()["corps"]["prend_s"]
	var force := smoothstep(0.0, prend, _ecoule) * smoothstep(0.0, prend, reste)
	if _modele != null and not _corps.is_in_group("joueur"):
		var tour: float = TAU * _ecoule / float(reglages()["corps"]["tour_s"])
		_modele.rotation.z = deg_to_rad(reglages()["corps"]["balance_degres"]) * sin(tour) * force
	if _sonne != null:
		_sonne.active = true
		_sonne.force = force
		_sonne.part = part()
		_sonne.temps = _ecoule
		_sonne.avant = _avant()
	global_position = _bouche()
	_souffle.direction = _avant()
	if _jauge != null:
		_jauge.visible = true
		_jauge.material_override.set_shader_parameter("ratio", part())
		_jauge.global_position = _corps.get_global_transform_interpolated().origin + Vector3.UP * _hauteur_de_la_jauge()


# --- Son corps ------------------------------------------------------------------------

func _trouver_les_os() -> void:
	var squelette: Skeleton3D = _options.get("squelette")
	if squelette == null and not _options.has("squelette") and _modele != null:
		var trouves := _modele.find_children("*", "Skeleton3D", true, false)
		squelette = trouves[0] if not trouves.is_empty() else null
	if squelette == null:
		return
	var tete := _os(squelette, "tete")
	if tete < 0:
		return
	_sonne = CorpsSonne.new()
	_sonne.name = "Sonne"
	_sonne.tete = tete
	_sonne.torse = _os(squelette, "torse")
	_sonne.reglages = reglages()["corps"]
	_sonne.active = false
	squelette.add_child(_sonne)


func _os(squelette: Skeleton3D, lequel: String) -> int:
	if _options.has(lequel):
		return squelette.find_bone(_options[lequel])
	for nom: String in reglages()["os"][lequel]:
		for i in squelette.get_bone_count():
			if squelette.get_bone_name(i).to_lower() == nom:
				return i
	return -1


func _bouche() -> Vector3:
	if _options.has("bouche"):
		return _options["bouche"].call()
	if _sonne != null:
		return _sonne.ou_est_la_tete() + (Vector3.UP + _avant()) * DE_L_OS_A_LA_BOUCHE * float(_options.get("ampleur", 1.0))
	return _corps.get_global_transform_interpolated().origin + Vector3.UP * HAUTEUR_TETE


func _avant() -> Vector3:
	if _options.has("avant"):
		return _options["avant"].call()
	return (_modele if _modele != null else _corps).global_basis.z.normalized()


# --- Ce qui tombe ---------------------------------------------------------------------

func _particules(fiche: Dictionary, vie: float) -> CPUParticles3D:
	var effet := CPUParticles3D.new()
	effet.amount = maxi(int(fiche.get("nombre", 5)), 1)
	effet.lifetime = vie
	effet.randomness = 0.5
	effet.emitting = false
	effet.local_coords = false
	effet.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	effet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(effet)
	return effet


# Des morceaux de sa matière, qui tombent tout autour de sa tête et de ses épaules : partis du
# milieu, le corps les cacherait.
func _eclats(fiche: Dictionary, ampleur: float) -> CPUParticles3D:
	var effet := _particules(fiche, 0.8)
	var morceau := PrismMesh.new()
	morceau.size = Vector3(1.0, 1.3, 0.5) * float(fiche["taille_m"]) * ampleur
	var peau := StandardMaterial3D.new()
	peau.albedo_color = Color(str(fiche["couleur"]))
	peau.roughness = 1.0
	morceau.material = peau
	effet.mesh = morceau
	effet.position = Vector3.DOWN * 0.1 * ampleur
	effet.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	effet.emission_ring_axis = Vector3.UP
	effet.emission_ring_height = 0.3 * ampleur
	effet.emission_ring_radius = 0.42 * ampleur
	effet.emission_ring_inner_radius = 0.26 * ampleur
	effet.radial_accel_min = 1.5 * ampleur
	effet.radial_accel_max = 4.0 * ampleur
	effet.direction = Vector3.UP
	effet.spread = 60.0
	effet.initial_velocity_min = 0.3 * ampleur
	effet.initial_velocity_max = 1.0 * ampleur
	effet.gravity = Vector3.DOWN * 7.0
	effet.scale_amount_min = 0.5
	effet.scale_amount_max = 1.4
	effet.particle_flag_rotate_y = true
	effet.angle_min = -180.0
	effet.angle_max = 180.0
	effet.angular_velocity_min = -260.0
	effet.angular_velocity_max = 260.0
	return effet


func _fumee(fiche: Dictionary, ampleur: float, vie: float) -> CPUParticles3D:
	var effet := _particules(fiche, vie)
	var bouffee := QuadMesh.new()
	bouffee.size = Vector2.ONE * float(fiche["taille_m"]) * ampleur
	var peau := ShaderMaterial.new()
	peau.shader = DOUCE
	peau.set_shader_parameter("image", FUMEE)
	bouffee.material = peau
	effet.mesh = bouffee
	effet.emission_sphere_radius = 0.34 * ampleur
	effet.direction = Vector3.DOWN
	effet.spread = 40.0
	effet.initial_velocity_min = 0.1 * ampleur
	effet.initial_velocity_max = 0.4 * ampleur
	effet.gravity = Vector3.DOWN * 0.7
	effet.angle_max = 360.0
	var grossit := Curve.new()
	grossit.add_point(Vector2(0.0, 0.35))
	grossit.add_point(Vector2(1.0, 1.0))
	effet.scale_amount_curve = grossit
	var couleur := Color(str(fiche["couleur"]))
	var fondu := Gradient.new()
	fondu.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	fondu.colors = PackedColorArray([Color(couleur, 0.0), Color(couleur, fiche["opacite"]), Color(couleur, 0.0)])
	effet.color_ramp = fondu
	return effet


# --- La jauge -------------------------------------------------------------------------

# La même forme que sa barre de vie, juste dessous, et plus mince. Sans barre de vie au-dessus
# de lui, il n'y en a pas.
func _poser_la_jauge() -> void:
	var barre := _corps.get_node_or_null("BarreVie") as BarreVieEnnemi
	if barre == null:
		return
	var fiche: Dictionary = reglages()["jauge"]
	var taille := Vector2(barre.largeur, float(fiche["epaisseur_m"]) * barre.epaisseur / 0.12)
	var forme := PlaceholderTexture2D.new()
	forme.size = taille * 100.0
	_jauge = Sprite3D.new()
	_jauge.name = "Jauge"
	_jauge.texture = forme
	_jauge.pixel_size = 0.01
	_jauge.custom_aabb = AABB(Vector3.ONE * -taille.length() / 2.0, Vector3.ONE * taille.length())
	_jauge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var peau := ShaderMaterial.new()
	peau.shader = BARRE
	peau.set_shader_parameter("couleur_vie", Color(str(fiche["couleur"])))
	peau.set_shader_parameter("couleur_fond", Color(str(fiche["fond"])))
	_jauge.material_override = peau
	_jauge.top_level = true
	add_child(_jauge)


func _hauteur_de_la_jauge() -> float:
	var barre := _corps.get_node("BarreVie") as BarreVieEnnemi
	return barre.position.y - float(reglages()["jauge"]["ecart_m"]) * barre.epaisseur / 0.12
