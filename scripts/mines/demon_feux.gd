extends Node3D
## =============================================================================
## demon_feux.gd — Ce qu'on voit des attaques du démon
## =============================================================================
## Enfant de demon_corps.gd, qui décide de tout : ici, rien ne touche au jeu. Les zones
## rouges au sol viennent d'effets_danger.gd. Les flammes sont celles de la créature de feu
## (infernal_flammes.gd), plantées au sol au lieu de l'être sur son corps.

const Effets := preload("res://scripts/effets_danger.gd")
const Flammes := preload("res://scripts/infernal_flammes.gd")
const ROUGE := Color(1.0, 0.04, 0.02, 0.25)
const ROUGE_PLEIN := 0.62     # le rouge se renforce jusqu'au coup
const LUEUR := Color(1.0, 0.42, 0.12)
const FRONT := 55.0           # m/s : le feu court le long de la coulée
const DUREE := 1.0            # s que vit une flamme au sol
const FLAMMES_DE_L_ONDE := 84
const HAUT_DE_CHUTE := 18.0
const FLAMMES_D_UNE_BRAISE := 9  # une boule de feu et sa traîne

var lampe: OmniLight3D        ## il est la seule lumière de la salle

var _annonces: Array[Node3D] = []
var _flambees: Array[Dictionary] = []  # {noeud, points: [{ou, retard, taille}], age}
var _tombent: Array[Dictionary] = []   # {ancre, nappe, ou, reste, duree}
var _onde: MultiMeshInstance3D
var _onde_centre := Vector3.ZERO
var _onde_haut := 1.0
var _force := 5.0


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY  # tout ce qu'il pose est en mètres du monde
	lampe = OmniLight3D.new()
	lampe.light_color = LUEUR
	lampe.light_energy = 0.0
	lampe.omni_range = 34.0
	lampe.omni_attenuation = 0.8
	lampe.position.y = 5.0
	get_parent().add_child.call_deferred(lampe)


## Il sort de terre : la salle s'éclaire de lui.
func allumer(duree: float) -> void:
	create_tween().tween_property(lampe, "light_energy", _force, duree)


func s_embraser() -> void:
	_force = 8.0
	lampe.light_color = Color(1.0, 0.24, 0.05)
	create_tween().tween_property(lampe, "light_energy", _force, 0.4)
	var points := []
	for i in 40:
		points.append(get_parent().global_position + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(0.5, 4.0))
	_flamber(points, get_parent().global_position, 3.4)


func s_eteindre() -> void:
	effacer_les_annonces()
	finir_l_onde()
	for chute in _tombent:
		chute["ancre"].queue_free()
		chute["nappe"].queue_free()
	_tombent.clear()
	create_tween().tween_property(lampe, "light_energy", 0.0, 2.5)


# --- Les annonces au sol -------------------------------------------------------------------

func annoncer_un_rond(centre: Vector3, rayon: float, duree: float) -> Node3D:
	var ancre := _ancre(centre)
	_rougir(Effets.disque(ancre, rayon, ROUGE), duree)
	return ancre


func annoncer_les_bandes(bandes: Array, duree: float) -> void:
	for bande: Dictionary in bandes:
		_rougir(Effets.couloir(_ancre(bande["de"]), bande["vers"], bande["long"], bande["demi"], ROUGE), duree)


func effacer_les_annonces() -> void:
	for ancre in _annonces:
		if is_instance_valid(ancre):
			ancre.queue_free()
	_annonces.clear()


func _ancre(ou: Vector3) -> Node3D:
	var ancre := Node3D.new()
	add_child(ancre)
	ancre.global_position = ou
	_annonces.append(ancre)
	return ancre


# De plus en plus rouge jusqu'au coup : on lit le temps qu'il reste.
func _rougir(zone: Node3D, duree: float) -> void:
	var matiere: StandardMaterial3D = (zone as MeshInstance3D).material_override
	zone.create_tween().tween_property(matiere, "albedo_color:a", ROUGE_PLEIN, duree).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


# --- La coulée -------------------------------------------------------------------------------

func flamber_les_bandes(bandes: Array) -> void:
	effacer_les_annonces()
	var points := []
	for bande: Dictionary in bandes:
		var cote: Vector3 = bande["vers"].cross(Vector3.UP)
		for i in ceili(bande["long"] * 0.75):
			points.append(bande["de"] + bande["vers"] * randf_range(0.8, bande["long"]) + cote * randf_range(-1.0, 1.0) * bande["demi"])
	if not points.is_empty():
		_flamber(points, bandes[0]["de"], 2.6)


# Des flammes au sol, d'autant plus tard qu'elles sont loin de [param depuis].
func _flamber(points: Array, depuis: Vector3, haut: float) -> void:
	var nappe := _nappe(points.size())
	var flammes := []
	for ou: Vector3 in points:
		flammes.append({"ou": ou, "retard": ou.distance_to(depuis) / FRONT, "taille": haut * randf_range(0.6, 1.15)})
	_flambees.append({"noeud": nappe, "points": flammes, "age": 0.0})


func _nappe(combien: int) -> MultiMeshInstance3D:
	var couleurs: Array = get_parent().donnees["feu"]["couleurs"]["orange"]["flamme"]
	var nappe := MultiMeshInstance3D.new()
	nappe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nappe.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	nappe.multimesh = MultiMesh.new()
	nappe.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	nappe.multimesh.use_custom_data = true
	nappe.multimesh.mesh = QuadMesh.new()
	nappe.multimesh.instance_count = combien
	nappe.material_override = Flammes._matiere(Flammes.FLAMME, {"images": Flammes.IMAGES, "bord": Flammes._teinte(couleurs[0]),
		"milieu": Flammes._teinte(couleurs[1]), "coeur": Flammes._teinte(couleurs[2])})
	nappe.custom_aabb = AABB(Vector3(-250.0, -2.0, -250.0), Vector3(500.0, 12.0, 500.0))
	add_child(nappe)
	return nappe


func _poser(nappe: MultiMeshInstance3D, i: int, ou: Vector3, haut: float, vigueur: float) -> void:
	nappe.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(haut * 0.7, haut, haut * 0.7) * maxf(vigueur, 0.01)), ou))
	nappe.multimesh.set_instance_custom_data(i, Color(fposmod(i * 0.618, 1.0), vigueur, 0.0, 0.0))


# --- Le cercle de feu --------------------------------------------------------------------------

func lancer_l_onde(centre: Vector3, haut: float) -> void:
	effacer_les_annonces()
	finir_l_onde()
	_onde = _nappe(FLAMMES_DE_L_ONDE)
	_onde_centre = centre
	_onde_haut = haut * 1.35  # le haut d'une flamme se voit à peine : il ne compte pas
	suivre_l_onde(1.0)


func suivre_l_onde(rayon: float) -> void:
	if _onde == null:
		return
	for i in FLAMMES_DE_L_ONDE:
		var vers := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / FLAMMES_DE_L_ONDE)
		_poser(_onde, i, _onde_centre + vers * (rayon + 0.3 * (i % 3 - 1)), _onde_haut, 1.0)


func finir_l_onde() -> void:
	if _onde != null:
		_onde.queue_free()
		_onde = null


# --- Les braises ---------------------------------------------------------------------------------

func faire_tomber(ou: Vector3, rayon: float, duree: float) -> Node3D:
	var ancre := annoncer_un_rond(ou, rayon, duree)
	_annonces.erase(ancre)  # elle vit sa vie, même s'il change d'attaque
	_tombent.append({"ancre": ancre, "nappe": _nappe(FLAMMES_D_UNE_BRAISE), "ou": ou, "reste": duree, "duree": duree})
	return ancre


func eclater(ancre: Node3D, ou: Vector3, rayon: float) -> void:
	for chute in _tombent.filter(func(c: Dictionary) -> bool: return c["ancre"] == ancre):
		chute["nappe"].queue_free()
		_tombent.erase(chute)
	ancre.queue_free()
	var points := []
	for i in 14:
		points.append(ou + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * rayon * sqrt(randf()))
	_flamber(points, ou, 2.0)


func _process(delta: float) -> void:
	for chute in _tombent:
		chute["reste"] = maxf(chute["reste"] - delta, 0.0)
		var bas: Vector3 = chute["ou"] + Vector3.UP * HAUT_DE_CHUTE * chute["reste"] / chute["duree"]
		for i in FLAMMES_D_UNE_BRAISE:
			var loin := i / float(FLAMMES_D_UNE_BRAISE)
			var autour := Vector3.FORWARD.rotated(Vector3.UP, i * 2.4) * 0.35 * (1.0 - loin)
			_poser(chute["nappe"], i, bas + autour + Vector3.UP * loin * 3.0, 2.2 * (1.0 - loin * 0.6), 1.0)
	for flambee in _flambees.duplicate():
		flambee["age"] += delta
		var vit := false
		for i in flambee["points"].size():
			var flamme: Dictionary = flambee["points"][i]
			var age: float = flambee["age"] - flamme["retard"]
			vit = vit or age < DUREE
			_poser(flambee["noeud"], i, flamme["ou"], flamme["taille"], smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(DUREE * 0.35, DUREE, age)))
		if not vit:
			_flambees.erase(flambee)
			flambee["noeud"].queue_free()
