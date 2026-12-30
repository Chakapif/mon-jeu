extends Node3D
## =============================================================================
## corps_griffon.gd — Le corps du Griffon : on lit son attaque à sa silhouette
## =============================================================================
## Avant d'aigle, arrière de lion, 15 m d'envergure, en volumes simples. Il
## regarde vers +Z ; l'origine est au milieu du corps. Une posture par intention :
##   « vol »      ailes à demi ouvertes, il plane
##   « fleche »   ailes collées au corps, droit vers le ciel : un trait (piqué)
##   « chute »    la même flèche, bec vers le bas
##   « ailes »    dressé, ailes grandes ouvertes : une croix immense (rafale)
##   « souffle »  il les rabat d'un coup
##   « plante »   bec dans la pierre, croupe en l'air, il se débat
##   « serres »   cabré en l'air, pattes en avant (les griffes)
##   « couve »    posé, ailes refermées devant lui comme un bouclier (au Nid)
##   « sonne »    affalé, ailes à plat : on peut frapper
##   « salut »    posé, ailes repliées, tête basse
##
## Un vrai modèle plus tard : « modele » dans air.json, et « animations » (posture
## -> nom du clip). Les postures simples ne servent alors plus.

const SPECTRE := preload("res://scripts/boss_final/air/spectre.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const PELAGE := Color(0.72, 0.5, 0.25)
const PLUMAGE := Color(0.93, 0.89, 0.8)
const AILE := Color(0.5, 0.34, 0.2)
const BOUT := Color(0.24, 0.17, 0.14)
const OR := Color(0.98, 0.72, 0.15)
const OEIL := Color(1.0, 0.35, 0.1)

## Angles en degrés : corps (x), épaules (levées, avancées), coudes, cou, pattes,
## queue ; battement : ampleur et vitesse.
const POSTURES := {
	"vol": {"corps": 0, "leve": 12, "avance": 0, "coude": -14, "cou": 10, "pattes": 50, "queue": 0, "bat": 24, "allure": 5},
	"fleche": {"corps": -90, "leve": -12, "avance": -84, "coude": -6, "cou": 0, "pattes": 80, "queue": 0, "bat": 0, "allure": 0},
	"chute": {"corps": 90, "leve": -12, "avance": -84, "coude": -6, "cou": 0, "pattes": 80, "queue": 0, "bat": 0, "allure": 0},
	"ailes": {"corps": -62, "leve": 16, "avance": 0, "coude": 8, "cou": 55, "pattes": 10, "queue": 25, "bat": 5, "allure": 3},
	"souffle": {"corps": -40, "leve": -20, "avance": 55, "coude": -20, "cou": 40, "pattes": 10, "queue": 30, "bat": 30, "allure": 22},
	"plante": {"corps": 55, "leve": 30, "avance": -20, "coude": -30, "cou": 20, "pattes": 20, "queue": -50, "bat": 34, "allure": 17},
	"serres": {"corps": -38, "leve": 40, "avance": 12, "coude": 12, "cou": 50, "pattes": -65, "queue": 15, "bat": 12, "allure": 9},
	"couve": {"corps": 4, "leve": -6, "avance": 88, "coude": -4, "cou": 55, "pattes": 0, "queue": 35, "bat": 0, "allure": 0},
	"sonne": {"corps": 6, "leve": -16, "avance": -8, "coude": 6, "cou": 40, "pattes": 85, "queue": -10, "bat": 3, "allure": 3},
	"salut": {"corps": 14, "leve": -16, "avance": -80, "coude": -8, "cou": 48, "pattes": 0, "queue": 20, "bat": 0, "allure": 0},
}

var posture := ""
var _voulue: Dictionary = POSTURES["vol"]
var _angles: Dictionary = (POSTURES["vol"] as Dictionary).duplicate()
var _vivacite := 6.0  # par seconde : plus grand, plus vite
var _temps := 0.0

var _tronc: Node3D
var _cou: Node3D
var _epaules: Array[Node3D] = []
var _coudes: Array[Node3D] = []
var _pattes: Array[Node3D] = []
var _queue: Node3D
var _lecteur: AnimationPlayer
var _clips := {}
var _lueurs: CPUParticles3D
var _matieres := {}


func _init(fiche: Dictionary = {}) -> void:
	name = "Corps"
	scale = Vector3.ONE * float(fiche.get("echelle", 1.0))
	var chemin: String = fiche.get("modele", "")
	if chemin != "" and ResourceLoader.exists(chemin):
		var modele: Node = (load(chemin) as PackedScene).instantiate()
		add_child(modele)
		_clips = fiche.get("animations", {})
		var lecteurs := modele.find_children("*", "AnimationPlayer", true, false)
		_lecteur = lecteurs[0] if not lecteurs.is_empty() else null
	else:
		_assembler()
	poser("vol")


## Passe à [param nom] en [param duree_s] environ.
func poser(nom: String, duree_s := 0.5) -> void:
	if nom == posture:
		return
	posture = nom
	_voulue = POSTURES[nom]
	_vivacite = 4.0 / maxf(duree_s, 0.02)
	if _lecteur != null and _lecteur.has_animation(_clips.get(nom, "")):
		_lecteur.play(_clips[nom], 0.2)


## Le fantôme : le même corps, en fumée de cette couleur, on voit au travers.
func devenir_fantome(couleur: Color) -> void:
	for maille: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		var avant := maille.material_override
		for rang in maille.mesh.get_surface_count():
			var peau: Material = avant if avant != null else maille.get_active_material(rang)
			var fumee := ShaderMaterial.new()
			fumee.shader = SPECTRE
			fumee.set_shader_parameter("bruit", BRUIT)
			fumee.set_shader_parameter("couleur", couleur)
			if peau is BaseMaterial3D and peau.albedo_texture != null:
				fumee.set_shader_parameter("image", peau.albedo_texture)
				if peau.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					fumee.set_shader_parameter("seuil", 0.4)
			maille.set_surface_override_material(rang, fumee)
		maille.material_override = null
		maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Un coup vient de s'arrêter sur ses ailes : elles brillent un instant.
func briller() -> void:
	var eclat := StandardMaterial3D.new()
	eclat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eclat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	eclat.albedo_color = Color(1.0, 0.95, 0.7, 0.7)
	for maille: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		maille.material_overlay = eclat
	var fondu := create_tween()
	fondu.tween_property(eclat, "albedo_color:a", 0.0, 0.25)
	fondu.tween_callback(func() -> void:
		for maille: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
			if maille.material_overlay == eclat:
				maille.material_overlay = null)


## Il reprend de la vie : des lueurs vertes montent haut, à voir du Roc.
func montrer_le_soin(oui: bool) -> void:
	if _lueurs == null:
		if not oui:
			return
		var rond := GradientTexture2D.new()
		rond.gradient = Gradient.new()
		rond.gradient.offsets = PackedFloat32Array([0.0, 0.12, 0.35, 1.0])
		rond.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.22), Color(1, 1, 1, 0)])
		rond.fill = GradientTexture2D.FILL_RADIAL
		rond.fill_from = Vector2(0.5, 0.5)
		rond.fill_to = Vector2(1.0, 0.5)
		var lueur := StandardMaterial3D.new()
		lueur.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lueur.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		lueur.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		lueur.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		lueur.vertex_color_use_as_albedo = true
		lueur.albedo_texture = rond
		lueur.albedo_color = Color(0.3, 0.95, 0.45)
		var grain := QuadMesh.new()
		grain.size = Vector2.ONE * 1.5  # sa lueur comprise
		grain.material = lueur
		var fondu := Gradient.new()  # elles naissent et meurent en douceur
		fondu.offsets = PackedFloat32Array([0.0, 0.15, 0.6, 1.0])
		fondu.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
		_lueurs = CPUParticles3D.new()
		_lueurs.mesh = grain
		_lueurs.amount = 40
		_lueurs.lifetime = 2.4
		_lueurs.color_ramp = fondu
		_lueurs.scale_amount_min = 0.35
		_lueurs.scale_amount_max = 1.1
		_lueurs.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_lueurs.emission_sphere_radius = 3.0
		_lueurs.direction = Vector3.UP
		_lueurs.spread = 8.0
		_lueurs.gravity = Vector3.ZERO
		_lueurs.initial_velocity_min = 4.0
		_lueurs.initial_velocity_max = 6.0
		add_child(_lueurs)
	_lueurs.emitting = oui


## Encombrement de la silhouette, dans le repère du corps : sert aux tests.
func encombrement() -> AABB:
	var boite := AABB()
	var vide := true
	for maille: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		var place := Transform3D.IDENTITY
		var noeud: Node3D = maille
		while noeud != self:
			place = noeud.transform * place
			noeud = noeud.get_parent()
		var ici := place * maille.mesh.get_aabb()
		boite = ici if vide else boite.merge(ici)
		vide = false
	return boite


func _process(delta: float) -> void:
	_temps += delta
	if _tronc == null:
		return
	var part := 1.0 - exp(-_vivacite * delta)
	for cle: String in _voulue:
		_angles[cle] = lerpf(_angles[cle], float(_voulue[cle]), part)
	var battement: float = _angles["bat"] * sin(_temps * float(_voulue["allure"]))
	_tronc.rotation_degrees.x = _angles["corps"]
	_cou.rotation_degrees.x = _angles["cou"]
	_queue.rotation_degrees.x = _angles["queue"] + sin(_temps * 2.3) * 8.0
	for i in 2:
		var cote := 1.0 if i == 0 else -1.0
		_epaules[i].rotation_degrees = Vector3(0.0, -_angles["avance"] * cote,
			(_angles["leve"] + battement) * cote)
		_coudes[i].rotation_degrees.z = (_angles["coude"] + battement * 0.6) * cote
	for patte in _pattes:
		patte.rotation_degrees.x = _angles["pattes"]


# --- Assemblage -----------------------------------------------------------------

func _assembler() -> void:
	_tronc = _noeud(self, Vector3.ZERO)
	# Lion : ventre, croupe, queue à pinceau.
	_volume(_tronc, _boule(), Vector3(0.0, 0.0, -0.4), Vector3(1.7, 1.7, 3.6), PELAGE)
	_volume(_tronc, _boule(), Vector3(0.0, -0.05, -1.8), Vector3(1.8, 1.8, 1.9), PELAGE)
	_queue = _noeud(_tronc, Vector3(0.0, 0.3, -2.6))
	_volume(_queue, _boite_simple(), Vector3(0.0, 0.0, -1.3), Vector3(0.18, 0.18, 2.6), PELAGE)
	_volume(_queue, _boule(), Vector3(0.0, 0.0, -2.8), Vector3(0.5, 0.5, 0.9), BOUT)
	# Aigle : poitrail et tête clairs, bec d'or.
	_volume(_tronc, _boule(), Vector3(0.0, 0.1, 1.0), Vector3(2.0, 2.0, 2.2), PLUMAGE)
	_cou = _noeud(_tronc, Vector3(0.0, 0.5, 1.7))
	_volume(_cou, _boule(), Vector3(0.0, 0.15, 0.4), Vector3(1.1, 1.1, 1.6), PLUMAGE)
	_volume(_cou, _boule(), Vector3(0.0, 0.3, 1.2), Vector3(1.15, 1.1, 1.3), PLUMAGE)
	var bec := _volume(_cou, _pointe(), Vector3(0.0, 0.15, 2.15), Vector3(0.6, 1.2, 0.7), OR)
	bec.rotation_degrees.x = 100.0
	for cote: float in [1.0, -1.0]:
		_volume(_cou, _boule(), Vector3(0.45 * cote, 0.5, 1.55), Vector3(0.25, 0.25, 0.25), OEIL, true)
		var oreille := _volume(_cou, _pointe(), Vector3(0.35 * cote, 1.0, 0.85), Vector3(0.25, 0.7, 0.2), PLUMAGE)
		oreille.rotation_degrees = Vector3(-25.0, 0.0, -12.0 * cote)
		_assembler_l_aile(cote)
		_assembler_la_patte(Vector3(0.6 * cote, -0.7, 1.1), OR)
		_assembler_la_patte(Vector3(0.6 * cote, -0.6, -1.7), PELAGE)


func _assembler_l_aile(cote: float) -> void:
	var epaule := _noeud(_tronc, Vector3(0.7 * cote, 0.6, 0.7))
	_epaules.append(epaule)
	_volume(epaule, _boite_simple(), Vector3(1.6 * cote, 0.0, 0.2), Vector3(3.3, 0.3, 0.6), AILE)
	_volume(epaule, _boite_simple(), Vector3(1.6 * cote, -0.05, -0.8), Vector3(3.1, 0.12, 1.8), PLUMAGE.darkened(0.15))
	var coude := _noeud(epaule, Vector3(3.2 * cote, 0.0, 0.0))
	_coudes.append(coude)
	_volume(coude, _boite_simple(), Vector3(1.5 * cote, 0.0, 0.15), Vector3(3.0, 0.25, 0.45), AILE)
	for i in 6:
		# Les grandes plumes, de plus en plus écartées vers le bout.
		var plume := _volume(coude, _boite_simple(), Vector3((0.5 + 0.55 * i) * cote, -0.05, -1.0 - 0.05 * i),
			Vector3(0.5, 0.08, 2.2 - 0.1 * i), BOUT if i > 2 else AILE.lightened(0.15))
		plume.rotation_degrees.y = -9.0 * i * cote


func _assembler_la_patte(place: Vector3, couleur: Color) -> void:
	var patte := _noeud(_tronc, place)
	_pattes.append(patte)
	_volume(patte, _boite_simple(), Vector3(0.0, -0.6, 0.0), Vector3(0.38, 1.3, 0.42), couleur)
	for i in 3:
		var griffe := _volume(patte, _pointe(), Vector3((i - 1) * 0.2, -1.3, 0.25), Vector3(0.16, 0.5, 0.16), BOUT)
		griffe.rotation_degrees.x = 120.0


func _noeud(parent: Node3D, place: Vector3) -> Node3D:
	var noeud := Node3D.new()
	noeud.position = place
	parent.add_child(noeud)
	return noeud


func _volume(parent: Node3D, forme: PrimitiveMesh, place: Vector3, taille: Vector3, couleur: Color,
		lumineux := false) -> MeshInstance3D:
	var volume := MeshInstance3D.new()
	volume.mesh = forme
	volume.position = place
	volume.scale = taille
	if not _matieres.has(couleur):
		var matiere := StandardMaterial3D.new()
		matiere.albedo_color = couleur
		matiere.roughness = 0.85
		if lumineux:
			matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_matieres[couleur] = matiere
	volume.material_override = _matieres[couleur]
	parent.add_child(volume)
	return volume


# Des formes d'un mètre, mises à la taille voulue par « scale ».
func _boule() -> PrimitiveMesh:
	var forme := SphereMesh.new()
	forme.radial_segments = 20
	forme.rings = 10
	return forme


func _boite_simple() -> PrimitiveMesh:
	return BoxMesh.new()


func _pointe() -> PrimitiveMesh:
	var forme := CylinderMesh.new()
	forme.top_radius = 0.0
	forme.bottom_radius = 0.5
	forme.height = 1.0
	forme.radial_segments = 8
	return forme
