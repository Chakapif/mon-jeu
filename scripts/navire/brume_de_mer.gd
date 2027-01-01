extends Node3D
## =============================================================================
## brume_de_mer.gd — La brume qui monte de la mer, et la nuit qu'elle apporte
## =============================================================================
## Locale : épaisse sur la grève, elle s'efface vers les terres. Le mode d'affichage du jeu
## n'a pas de brume en volume ; c'est donc le brouillard de la carte, dosé d'après la place
## de la caméra, et quelques nappes posées sur la mer, qui se voient de loin. Le dôme brille
## au travers de tout : là où elle est épaisse, elle le voile aussi, puis lui rend sa lumière.
##
## La nuit est à part (nuit(), avec ciel_sombre.gd) : le jour où la carte aura un vrai cycle
## du jour et de la nuit, c'est la seule fonction à changer.

const CielSombre := preload("res://scripts/ciel_sombre.gd")
const BANC := preload("res://scripts/navire/banc_de_brume.gdshader")
const DOME := &"dome_magique"
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")

## De 0, rien, à 1, au plus épais.
var epaisseur := 0.0

var _fiche: Dictionary
var _cote_x: float
var _y_eau: float
var _serre := 1.0        # la part de la vue qui reste
var _ciel: CielSombre
var _monde: WorldEnvironment
var _avant := {}         # le brouillard de la carte
var _nappes: Array[MeshInstance3D] = []
var _dome := {}          # matière du dôme -> sa force
var _montee: Tween
var _resserre: Tween


func _init(fiche: Dictionary, couloir: Dictionary) -> void:
	name = "BrumeDeMer"
	_fiche = fiche
	_cote_x = couloir["cote_x"]
	_y_eau = couloir["y_eau"]


func _ready() -> void:
	set_process(false)
	var carte := get_tree().current_scene
	if carte == null:
		carte = get_parent().get_parent()  # une carte posée à la main (des tests) n'est pas encore la scène courante
	_monde = _premier(carte, "WorldEnvironment")
	var soleil := _premier(carte, "DirectionalLight3D")
	if _monde == null or soleil == null:
		return
	_ciel = CielSombre.new()
	_ciel.entre_eclairs = 0.0
	_ciel.intensite_ciel = _fiche["nuit"]["ciel"]
	_ciel.intensite_soleil = _fiche["nuit"]["soleil"]
	_ciel.teinte = _couleur(_fiche["nuit"]["teinte"])
	add_child(_ciel)
	_ciel.environnement = _ciel.get_path_to(_monde)
	_ciel.soleil = _ciel.get_path_to(soleil)
	_ciel.eclaircir(0.0)  # il retient le ciel clair avant que les dragons l'assombrissent


func _premier(carte: Node, sorte: String) -> Node:
	var trouves := carte.find_children("*", sorte, true, false)
	return trouves[0] if not trouves.is_empty() else null


# --- Ce que demande le navire -------------------------------------------------------

func monter(duree: float) -> void:
	if _monde == null:
		return
	if _nappes.is_empty():
		_poser_les_nappes()
	_serre = 1.0
	_vers(1.0, duree)
	nuit(true, duree)


func retomber() -> void:
	if _monde == null or epaisseur <= 0.0:
		return
	_vers(0.0, _fiche["retombe_s"])
	nuit(false, _fiche["retombe_s"])


## Sans attendre qu'elle retombe : le héros est mort, et l'écran est noir (relever_sur_place.gd).
func lever() -> void:
	if _monde == null or _montee == null:  # elle n'est jamais montée
		return
	_vers(0.0, 0.0)
	nuit(false, 0.0)


## Après [param coups] de cloche, on voit moins loin.
func serrer(coups: int) -> void:
	if _resserre != null:
		_resserre.kill()
	_resserre = create_tween()
	_resserre.tween_property(self, "_serre", pow(float(_fiche["serre"]), coups), 4.0)


func nuit(tombe: bool, duree: float) -> void:
	if tombe:
		_ciel.assombrir(duree)
	else:
		_ciel.eclaircir(duree)


# --- Le brouillard ------------------------------------------------------------------

func _vers(cible: float, duree: float) -> void:
	if _montee != null:
		_montee.kill()
	set_process(true)
	if duree <= 0.0:
		epaisseur = cible
		return
	_montee = create_tween()
	_montee.tween_property(self, "epaisseur", cible, duree)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var e := _monde.environment
	if _avant.is_empty():
		_avant = {"allume": e.fog_enabled, "couleur": e.fog_light_color, "debut": e.fog_depth_begin,
			"fin": e.fog_depth_end, "opacite": e.fog_density, "ciel": e.fog_sky_affect, "mode": e.fog_mode}
		_retenir_le_dome()
	for nappe in _nappes:
		(nappe.material_override as ShaderMaterial).set_shader_parameter("epaisseur", epaisseur)
	if epaisseur <= 0.0:
		_rendre()
		return
	var dans_les_terres := camera.global_position.x - _cote_x
	var part := epaisseur * (1.0 - smoothstep(float(_fiche["pres_m"]), float(_fiche["loin_m"]), dans_les_terres))
	for matiere: ShaderMaterial in _dome:
		matiere.set_shader_parameter("force", _dome[matiere] * (1.0 - float(_fiche["sur_le_dome"]) * part))
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_light_color = (_avant["couleur"] as Color).lerp(_couleur(_fiche["couleur"]), part)
	e.fog_depth_begin = lerpf(_avant["debut"], float(_fiche["debut_m"]) * _serre, part)
	e.fog_depth_end = lerpf(_avant["fin"], float(_fiche["fin_m"]) * _serre, part)
	e.fog_density = lerpf(_avant["opacite"] if _avant["allume"] else 0.0, _fiche["opacite"], part)
	e.fog_sky_affect = lerpf(_avant["ciel"], _fiche["sur_le_ciel"], part)


func _rendre() -> void:
	var e := _monde.environment
	e.fog_enabled = _avant["allume"]
	e.fog_mode = _avant["mode"]
	e.fog_light_color = _avant["couleur"]
	e.fog_depth_begin = _avant["debut"]
	e.fog_depth_end = _avant["fin"]
	e.fog_density = _avant["opacite"]
	e.fog_sky_affect = _avant["ciel"]
	for matiere: ShaderMaterial in _dome:
		matiere.set_shader_parameter("force", _dome[matiere])
	_dome.clear()
	_avant = {}
	for nappe in _nappes:
		nappe.queue_free()
	_nappes.clear()
	set_process(false)


func _retenir_le_dome() -> void:
	for dome in get_tree().get_nodes_in_group(DOME):
		for maille: MeshInstance3D in dome.find_children("*", "MeshInstance3D", true, false):
			var matiere := maille.material_override as ShaderMaterial
			if matiere != null and matiere.get_shader_parameter("allume") != null:
				var force: Variant = matiere.get_shader_parameter("force")
				_dome[matiere] = float(force) if force != null else 1.0


# Un rideau par nappe, parallèle à la côte : un dessin chacun, sans ombre.
func _poser_les_nappes() -> void:
	for banc: Dictionary in _fiche["bancs"]:
		var rideau := QuadMesh.new()
		rideau.size = Vector2(_fiche["longueur_m"], banc["haut_m"])
		var matiere := ShaderMaterial.new()
		matiere.shader = BANC
		matiere.set_shader_parameter("bruit", BRUIT)
		matiere.set_shader_parameter("couleur", _couleur(_fiche["couleur"]))
		matiere.set_shader_parameter("force", banc["force"])
		matiere.set_shader_parameter("taille", rideau.size)
		matiere.set_shader_parameter("epaisseur", 0.0)
		var nappe := MeshInstance3D.new()
		nappe.name = "Nappe"
		nappe.mesh = rideau
		nappe.material_override = matiere
		nappe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(nappe, true)
		nappe.global_position = Vector3(banc["x"], _y_eau + float(banc["haut_m"]) / 2.0 - 0.3, _fiche["milieu_z"])
		nappe.rotation.y = PI / 2.0
		_nappes.append(nappe)


static func _couleur(valeurs: Array) -> Color:
	return Color(valeurs[0], valeurs[1], valeurs[2])
