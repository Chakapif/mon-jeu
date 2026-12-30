extends "res://scripts/portail_foudre.gd"
## =============================================================================
## portail_ancien.gd — Un passage du Néant : une ruine, et le lieu qu'on y devine
## =============================================================================
## Le portail commun, avec une autre allure : mêmes appels (ouvrir, fermer, endormi), mêmes
## sons. Le cadre est un modèle de pierre. Entre les pierres, une nappe sombre laisse voir
## « lieu » : air, eau, feu, terre, foudre, ou neant (l'entrée du combat).
##
## Matières : passage_pierre, passage_surface et passage_halo. Réglages : decor.json.

const DOSSIER := "res://assets/boss_final/neant/"
const LARGEUR := 3.6      # le passage du modèle, en mètres
const HAUTEUR := 5.0
const ENDORMI := 0.12     # ce qui reste de lumière quand il ne mène nulle part
## Du bord vers le milieu : les anneaux de triangles de la nappe, serrés au bord.
const PARTS := [1.0, 0.93, 0.85, 0.75, 0.62, 0.48, 0.32, 0.16, 0.0]

var lieu := "neant"

var _reglages: Dictionary = ReglagesBossFinal.lire("decor")["portail"]
var _nappe: ShaderMaterial
var _pierre: ShaderMaterial
var _halo: ShaderMaterial
var _voiles: Array[Node3D] = []      # la nappe, puis la lueur
var _eveil := 1.0


func _ready() -> void:
	_arcs = ImmediateMesh.new()  # le portail commun s'en sert ; ici, pas d'arcs
	_corps = Node3D.new()
	_corps.scale = Vector3(largeur / LARGEUR, hauteur / HAUTEUR, largeur / LARGEUR)
	add_child(_corps)
	var teinte := Color(str(_reglages["teinte_du_neant"])) if lieu == "neant" else couleur
	var bruit: Texture2D = load(DOSSIER + "bruit.png")
	_pierre = _faire("passage_pierre", {"teinte": teinte, "bruit": bruit, "roche": load(DOSSIER + "roche.webp"),
		"relief": load(DOSSIER + "roche_relief.webp"), "gravure": load(DOSSIER + "gravure.png")})
	_nappe = _faire("passage_surface", {"teinte": teinte, "bruit": bruit, "vue": load(DOSSIER + "lieu_%s.jpg" % lieu),
		"milieu": Vector2(0.0, HAUTEUR / 2.0), "eclairs": 1.0 if lieu == "foudre" else 0.0})
	_halo = _faire("passage_halo", {"teinte": teinte})
	_dresser_le_cadre()
	_voiles.append(_poser(_tendre_la_nappe(), _nappe, Vector3.ZERO))
	var lueur := QuadMesh.new()
	lueur.size = Vector2(2.6 * HAUTEUR, 3.0 * HAUTEUR)
	_voiles.append(_poser(lueur, _halo, Vector3(0.0, HAUTEUR / 2.0, -0.02)))
	_lumiere = OmniLight3D.new()
	_lumiere.light_color = teinte
	_lumiere.omni_range = hauteur * 2.2
	_lumiere.omni_attenuation = 1.4
	_lumiere.position = Vector3(0.0, hauteur * 0.42, 1.3)
	_lumiere.visible = not endormi
	add_child(_lumiere)
	_eveil = ENDORMI if endormi else 1.0
	_montrer(0.0)
	visible = false
	set_process(false)


func _dresser_le_cadre() -> void:
	_poser(_maillage("portail"), _pierre, Vector3.ZERO).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Le maillage d'un modèle du dossier.
func _maillage(nom: String) -> Mesh:
	var modele: Node = (load(DOSSIER + nom + ".glb") as PackedScene).instantiate()
	var maillage: Mesh = (modele.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	modele.free()
	return maillage


## Les pierres montent du sol et s'assemblent, puis le passage s'ouvre du milieu vers le bord.
func ouvrir() -> void:
	get_node("/root/Debug").noter("portail", "s'ouvre : " + _pour_le_journal())
	visible = true
	set_process(true)
	_jouer(sons_ouverture)
	var animation := create_tween()
	animation.tween_method(_montrer, 0.0, 1.0, duree_ouverture)
	animation.tween_callback(ouvert.emit)


func fermer() -> void:
	get_node("/root/Debug").noter("portail", "se ferme : " + _pour_le_journal())
	var animation := create_tween()
	animation.tween_method(_montrer, 1.0, 0.0, duree_fermeture)
	animation.tween_callback(_eteindre)


# L'avancée de l'ouverture : les pierres d'abord, la nappe ensuite.
func _montrer(avance: float) -> void:
	_pierre.set_shader_parameter("montage", clampf(avance / 0.7, 0.0, 1.0))
	_nappe.set_shader_parameter("ouverture", clampf((avance - 0.4) / 0.6, 0.0, 1.0))
	_lumiere.light_energy = float(_reglages["lumiere"]) * avance
	_eclairer(avance)


func _eclairer(force: float) -> void:
	_nappe.set_shader_parameter("eveil", _eveil)
	_pierre.set_shader_parameter("eveil", _eveil if _eveil > ENDORMI else 0.0)
	_halo.set_shader_parameter("force", float(_reglages["halo"]) * _eveil * force)


func _process(delta: float) -> void:
	var voulu := ENDORMI if endormi else 1.0
	if _eveil != voulu:
		_eveil = move_toward(_eveil, voulu, delta)
		_eclairer(1.0)
	if endormi:
		return
	_crepitement -= delta
	if _crepitement <= 0.0:
		_crepitement = 0.9
		_jouer(sons_crepitement)


# Pas d'éclair tombé du ciel ici : seulement le son.
func _eclair(sons_joues: Array[String]) -> void:
	_jouer(sons_joues)


func _faire(nom: String, valeurs: Dictionary) -> ShaderMaterial:
	var matiere := ShaderMaterial.new()
	matiere.shader = load("res://scripts/boss_final/decor/%s.gdshader" % nom)
	for valeur: String in valeurs:
		matiere.set_shader_parameter(valeur, valeurs[valeur])
	return matiere


func _poser(forme: Mesh, matiere: Material, place: Vector3) -> MeshInstance3D:
	var maille := MeshInstance3D.new()
	maille.mesh = forme
	maille.material_override = matiere
	maille.position = place
	maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_corps.add_child(maille)
	return maille


# Le tour du passage, dans le sens des aiguilles inverse, en mètres.
func _tour() -> PackedVector2Array:
	var rayon := LARGEUR / 2.0
	var tour := PackedVector2Array([Vector2(-rayon, 0.0), Vector2(rayon, 0.0)])
	for i in 25:
		tour.append(Vector2(0.0, HAUTEUR - rayon) + Vector2(rayon, 0.0).rotated(PI * i / 24.0))
	return tour


# La nappe : des anneaux du bord vers le milieu. Le rouge de chaque sommet est sa distance
# au bord, en mètres, au plus 1.
func _tendre_la_nappe() -> ArrayMesh:
	var tour := _tour()
	var bord := PackedVector2Array()
	for i in tour.size():
		for j in 3:
			bord.append(tour[i].lerp(tour[(i + 1) % tour.size()], j / 3.0))
	var milieu := Vector2(0.0, HAUTEUR * 0.45)
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: float in PARTS:
		for point in bord:
			var ici := milieu.lerp(point, part)
			var loin := 1.0
			for i in tour.size():
				var pres := Geometry2D.get_closest_point_to_segment(ici, tour[i], tour[(i + 1) % tour.size()])
				loin = minf(loin, ici.distance_to(pres))
			outil.set_color(Color(loin, loin, loin))
			outil.add_vertex(Vector3(ici.x, ici.y, 0.0))
	for anneau in PARTS.size() - 1:
		for i in bord.size():
			var a := anneau * bord.size() + i
			var b := anneau * bord.size() + (i + 1) % bord.size()
			for sommet: int in [a, b, b + bord.size(), a, b + bord.size(), a + bord.size()]:
				outil.add_index(sommet)
	return outil.commit()
