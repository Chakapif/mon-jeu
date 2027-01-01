extends SubViewport
## =============================================================================
## heros_en_vitrine.gd — Le héros en 3D, avec ce qu'il porte, pour une fenêtre
## =============================================================================
## Une petite scène à part, sans décor : le même corps et le même habillage qu'en jeu
## (apparence_heros.gd), ses objets en main, et un œil devant lui. Rien ne s'y dessine
## et rien n'y bouge tant qu'on n'a pas appelé allumer(true).
##
## Comme sur un portrait, il présente ses objets de face, l'arme droite et le bouclier
## vers nous : dans sa pose de jeu, on les verrait par la pointe et par la tranche. L'arme
## est toujours dans sa main droite, même l'arc : chacun reste du côté de sa carte.

const ApparenceHeros := preload("res://scripts/apparence_heros.gd")
const CORPS := "res://assets/kaykit/adventurers/Characters/gltf/Knight.glb"
const REPOS := "Idle_A"
const OS_PORTEUR := {"arme": "handslot.r", "bouclier": "handslot.l", "casque": "head", "torse": "chest"}
const MAINS := ["arme", "bouclier"]
## Où finit le trait de la tête et du torse, depuis leur os. Coiffé, il finit plus haut.
const REPERES := {"casque": Vector3(0.0, 0.92, 0.3), "torse": Vector3(0.05, 0.02, 0.3)}
const REPERE_COIFFE := Vector3(0.0, 1.12, 0.2)
## Comment se présente un objet : ses angles (couché, tourné, penché, en degrés) et sa place
## depuis la main. Les modèles sont debout et de face, sauf ceux nommés ici.
const PRESENTER := {
	"arme": [Vector3(0, 18, 16), Vector3(-0.06, 0.04, 0.14)],
	"bouclier": [Vector3(0, 28, 0), Vector3(0.08, 0.1, 0.2)],
	"bow_withString": [Vector3(90, 180, -5), Vector3(-0.1, 0.22, 0.14)],
	"crossbow_1handed": [Vector3(-90, 198, 2), Vector3(0.0, -0.05, 0.3)],
	"axe_1handed": [Vector3(0, 50, 2), Vector3(0.0, 0.04, 0.14)],
	"spellbook_closed": [Vector3(0, -62, -8), Vector3(0.04, 0.12, 0.2)],
}
const MAIN := {"arme": "hand.r", "bouclier": "hand.l"}
## L'œil : de trois quarts, assez loin pour ne pas déformer.
const DEGRES := 18.0
const MILIEU := 1.3        # la hauteur visée, en mètres
const HAUTEUR_VUE := 3.26  # ce que l'image montre de haut, en mètres : le plus large chapeau y tient
const LUMIERES := [[Vector3(-0.54, -0.6, -0.59), 0.85], [Vector3(0.75, -0.45, -0.48), 0.25]]
const LUMIERE_AMBIANTE := Color(0.85, 0.85, 0.9)

var _squelette: Skeleton3D
var _oeil := Camera3D.new()
var _tenus := {}     # emplacement -> l'objet montré
var _attaches := {}  # emplacement -> BoneAttachment3D
var _coiffe := false


func _init() -> void:
	name = "HerosEnVitrine"
	own_world_3d = true
	transparent_bg = true
	gui_disable_input = true
	msaa_3d = Viewport.MSAA_4X
	allumer(false)


func _ready() -> void:
	var scene := Node3D.new()
	add_child(scene)
	var corps := (load(CORPS) as PackedScene).instantiate() as Node3D
	corps.name = "Knight"  # le nom que cherche apparence_heros.gd
	scene.add_child(corps)
	_squelette = corps.find_children("*", "Skeleton3D", true, false)[0]
	_faire_respirer(scene, corps)
	if Styles.actif():
		scene.add_child(ApparenceHeros.new())
	_eclairer(scene)
	_poser_l_oeil(scene)


## Vrai : il se dessine et respire. Faux : il ne coûte plus rien.
func allumer(oui: bool) -> void:
	render_target_update_mode = UPDATE_ALWAYS if oui else UPDATE_DISABLED
	process_mode = PROCESS_MODE_INHERIT if oui else PROCESS_MODE_DISABLED


## Met en main l'arme et l'objet de la main gauche. Le corps et la coiffe suivent seuls.
func armer(equipement: Equipement) -> void:
	_coiffe = equipement.obtenir("casque") != ""
	for emplacement: String in MAINS:
		var cle := equipement.obtenir(emplacement)
		if _tenus.get(emplacement, "") == cle:
			continue
		_tenus[emplacement] = cle
		if _attaches.has(emplacement):
			_attaches[emplacement].free()
			_attaches.erase(emplacement)
		var objet := Catalogue.obtenir_objet(cle)
		if str(objet.get("modele", "")) != "":
			_attaches[emplacement] = _accrocher(emplacement, objet)


## Le point de l'image où se voit ce qu'il porte à cet [param emplacement].
func point(emplacement: String) -> Vector2:
	if _attaches.has(emplacement):
		return _oeil.unproject_position(_attaches[emplacement].get_child(0).global_position)
	var repere: Vector3 = REPERE_COIFFE if emplacement == "casque" and _coiffe else REPERES.get(emplacement, Vector3.ZERO)
	return _oeil.unproject_position(_squelette.global_transform * _pose(OS_PORTEUR[emplacement]) * repere)


func _pose(os: String) -> Transform3D:
	return _squelette.get_bone_global_pose(_squelette.find_bone(os))


func _accrocher(emplacement: String, objet: Dictionary) -> BoneAttachment3D:
	var attache := BoneAttachment3D.new()
	attache.name = "Equipement_" + emplacement
	attache.bone_name = OS_PORTEUR[emplacement]
	_squelette.add_child(attache)
	var modele := (load(str(objet["modele"])) as PackedScene).instantiate() as Node3D
	var pose: Array = PRESENTER.get(str(objet["modele"]).get_file().get_basename(), PRESENTER[emplacement])
	var angles: Vector3 = pose[0] * PI / 180.0
	var de_face := Basis(Vector3.BACK, angles.z) * Basis(Vector3.UP, angles.y) * Basis(Vector3.RIGHT, angles.x)
	modele.transform = _pose(OS_PORTEUR[emplacement]).affine_inverse() * Transform3D(de_face, _pose(MAIN[emplacement]).origin + (pose[1] as Vector3))
	attache.add_child(modele)
	return attache


func _faire_respirer(scene: Node3D, corps: Node3D) -> void:
	var lecteur := AnimationPlayer.new()
	scene.add_child(lecteur)
	lecteur.root_node = lecteur.get_path_to(corps)
	AnimationsKayKit.charger(lecteur, corps, "", [REPOS], [REPOS], [AnimationsKayKit.FICHIERS_ANIMATIONS[0]])
	lecteur.play(REPOS)
	lecteur.advance(0.0)


func _eclairer(scene: Node3D) -> void:
	for lumiere: Array in LUMIERES:
		var soleil := DirectionalLight3D.new()
		soleil.basis = Basis.looking_at(lumiere[0])
		soleil.light_energy = lumiere[1]
		scene.add_child(soleil)


func _poser_l_oeil(scene: Node3D) -> void:
	var ambiance := Environment.new()
	ambiance.background_mode = Environment.BG_CLEAR_COLOR
	ambiance.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambiance.ambient_light_color = LUMIERE_AMBIANTE
	ambiance.ambient_light_energy = 0.75
	_oeil.environment = ambiance
	_oeil.projection = Camera3D.PROJECTION_ORTHOGONAL
	_oeil.size = HAUTEUR_VUE
	var vers := Vector3(0.0, 0.08, 1.0).rotated(Vector3.UP, deg_to_rad(DEGRES)).normalized()
	_oeil.basis = Basis.looking_at(-vers)
	_oeil.position = Vector3.UP * MILIEU + vers * 8.0
	scene.add_child(_oeil)
	_oeil.make_current()
