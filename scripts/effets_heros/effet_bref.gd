extends Node3D
## =============================================================================
## effet_bref.gd — Un effet d'un instant : lueur, étincelles, débris, poussière
## =============================================================================
## Assemblé par effets_heros.gd. Chaque morceau est un seul dessin ; son mouvement se
## calcule sur la carte graphique, d'après l'âge donné ici. Le nœud se retire seul.

const GERBE := preload("res://scripts/effets_heros/gerbe.gdshader")
const DEBRIS := preload("res://scripts/effets_heros/debris.gdshader")
const SOUFFLE := preload("res://scripts/effets_heros/souffle.gdshader")
const ECLAT := preload("res://scripts/effets_heros/eclat.gdshader")
const PORTEE_M := 12.0         # rien ne va plus loin que cela de son point de départ

var age := 0.0
var duree_s := 0.0

var _matieres: Array[ShaderMaterial] = []

static var _plan: QuadMesh
static var _morceau: PrismMesh


func _process(delta: float) -> void:
	age += delta
	if age >= duree_s:
		queue_free()
		return
	for m in _matieres:
		m.set_shader_parameter("age", age)


## [param sens] : le sens du coup ; [param sol] : la hauteur du sol, dans le monde.
func eclat(fiche: Dictionary, sens: Vector3, bruit: Texture2D) -> void:
	var m := _matiere(ECLAT, fiche, ["duree_s", "allonge", "force"])
	m.set_shader_parameter("bruit", bruit)
	m.set_shader_parameter("taille", fiche["taille_m"])
	m.set_shader_parameter("couleur", Color(str(fiche["couleur"])))
	m.set_shader_parameter("sens", sens)
	m.set_shader_parameter("alea", randf())
	var dessin := MeshInstance3D.new()
	dessin.mesh = _feuille()
	_poser(dessin, m, fiche["duree_s"])


func etincelles(fiche: Dictionary, sens: Vector3, sol: float) -> void:
	var m := _matiere(GERBE, fiche, ["gravite", "frein", "pose_s", "force"])
	m.set_shader_parameter("couleur", Color(str(fiche["couleur"])))
	m.set_shader_parameter("fin", Color(str(fiche["couleur_fin"])))
	m.set_shader_parameter("sol", sol)
	_poser(_nuee(_feuille(), fiche, sens), m, float(fiche["vie_s"][1]) + float(fiche.get("retard_s", 0.0)))


func debris(fiche: Dictionary, sens: Vector3, sol: float) -> void:
	if _morceau == null:
		_morceau = PrismMesh.new()
		_morceau.size = Vector3.ONE
		_morceau.left_to_right = 0.2
	var m := _matiere(DEBRIS, fiche, ["gravite", "frein"])
	m.set_shader_parameter("couleur", Color(str(fiche["couleur"])))
	m.set_shader_parameter("sol", sol)
	_poser(_nuee(_morceau, fiche, sens), m, float(fiche["vie_s"][1]) + float(fiche.get("retard_s", 0.0)))


func poussiere(fiche: Dictionary, sens: Vector3, bruit: Texture2D) -> void:
	var m := _matiere(SOUFFLE, fiche, ["frein", "montee", "opacite"])
	m.set_shader_parameter("image", load(fiche["image"]))
	m.set_shader_parameter("bruit", bruit)
	m.set_shader_parameter("couleur", Color(str(fiche["couleur"])))
	_poser(_nuee(_feuille(), fiche, sens), m, float(fiche["vie_s"][1]) + float(fiche.get("retard_s", 0.0)))


func _feuille() -> QuadMesh:
	if _plan == null:
		_plan = QuadMesh.new()
	return _plan


func _matiere(dessin: Shader, fiche: Dictionary, cles: Array) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = dessin
	for cle: String in cles:
		if fiche.has(cle):
			m.set_shader_parameter(cle, fiche[cle])
	_matieres.append(m)
	return m


func _poser(dessin: GeometryInstance3D, m: ShaderMaterial, dure: float) -> void:
	dessin.material_override = m
	dessin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dessin.custom_aabb = AABB(Vector3.ONE * -PORTEE_M, Vector3.ONE * PORTEE_M * 2.0)
	add_child(dessin)
	duree_s = maxf(duree_s, dure)


# Des grains tirés au hasard dans un cône : voir gerbe.gdshader pour ce qu'ils portent.
func _nuee(forme: Mesh, fiche: Dictionary, sens: Vector3) -> MultiMeshInstance3D:
	var grains := MultiMesh.new()
	grains.transform_format = MultiMesh.TRANSFORM_3D
	grains.use_custom_data = true
	grains.mesh = forme
	grains.instance_count = int(fiche["nombre"])
	var ouverture := deg_to_rad(float(fiche["ouverture_degres"]))
	var autour: float = fiche.get("autour_m", 0.05)
	var retard: float = fiche.get("retard_s", 0.0)
	for i in grains.instance_count:
		var ou := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * autour
		var vitesse := _dans_un_cone(sens, ouverture) * _entre(fiche["vitesse_m_s"])
		if fiche.get("au_ras_du_sol", false):
			vitesse.y = absf(vitesse.y) * 0.25
			ou.y = absf(ou.y)
		if fiche.get("a_plat", false):
			ou.y = 0.0
		grains.set_instance_transform(i, Transform3D(Basis(vitesse, Vector3.ZERO, Vector3.ZERO), ou))
		grains.set_instance_custom_data(i, Color(_entre(fiche["vie_s"]), _entre(fiche["taille_m"]),
			randf(), randf() * retard))
	var nuee := MultiMeshInstance3D.new()
	nuee.multimesh = grains
	return nuee


static func _entre(bornes: Array) -> float:
	return randf_range(bornes[0], bornes[1])


static func _dans_un_cone(sens: Vector3, ouverture: float) -> Vector3:
	var travers := sens.cross(Vector3.UP if absf(sens.y) < 0.95 else Vector3.RIGHT).normalized()
	return sens.rotated(travers, ouverture * sqrt(randf())).rotated(sens, randf() * TAU)
