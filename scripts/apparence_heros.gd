extends Node
## =============================================================================
## apparence_heros.gd — Le héros a l'allure de sa tenue (#239)
## =============================================================================
## Posé sous Player par main.gd avec le système « styles ». Les personnages KayKit
## ont tous les mêmes os : on garde le squelette du chevalier (animations, armes en
## main) et on change seulement ce qui l'habille. Modèles dans styles.json
## (« modeles »). Casque, chapeau et couronne se voient dès qu'on les porte, avec
## toutes les tenues.

const DOSSIER := "res://assets/kaykit/adventurers/Characters/gltf/%s.glb"
const COURONNE := "res://assets/quaternius/objets/couronne.glb"
## Morceaux qui suivent l'objet porté sur la tête.
const COIFFES := {"Knight_Helmet": "casque", "Knight_HelmetVisor": "casque", "Mage_Hat": "chapeau_magicien"}
## Les oreilles de l'elfe : le pack n'en a pas, deux cônes suffisent.
const PEAU := Color(0.93, 0.72, 0.6)
## Trop beau pour qui n'a encore rien.
const JAMAIS := ["Rogue_Cape"]

var _squelette: Skeleton3D
var _habits := {}  # style -> [MeshInstance3D]
var _couronne: BoneAttachment3D
var _oreilles: BoneAttachment3D
var _chapeau: MeshInstance3D
var _sa_taille: Skin         # le chapeau, à la tête du magicien
var _grande_taille: Skin     # le même, pour les autres têtes

@onready var _joueur: Node = get_node("/root/Joueur")


func _ready() -> void:
	name = "Apparence"
	var trouves := get_parent().get_node("Knight").find_children("*", "Skeleton3D", true, false)
	if trouves.is_empty():
		push_warning("apparence_heros.gd : squelette introuvable")
		return
	_squelette = trouves[0]
	var modeles: Dictionary = Styles.reglages()["modeles"]
	var siens := _siens()  # avant d'y accrocher ceux des autres
	for style in modeles:
		_habits[style] = siens if modeles[style] == "Knight" else _emprunter(modeles[style])
	_poser_la_couronne()
	_poser_les_oreilles()
	_preparer_le_chapeau()
	_joueur.style_change.connect(_habiller)
	_habiller()


func _siens() -> Array:
	return _squelette.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D)


# Les maillages d'un autre personnage, accrochés à notre squelette : la peau
# retrouve ses os par leur nom.
func _emprunter(nom: String) -> Array:
	var autre := (load(DOSSIER % nom) as PackedScene).instantiate()
	var habits: Array = []
	for maillage: MeshInstance3D in autre.find_children("*", "MeshInstance3D", true, false):
		maillage.owner = null
		maillage.get_parent().remove_child(maillage)
		_squelette.add_child(maillage)
		maillage.skeleton = NodePath("..")
		habits.append(maillage)
	autre.free()
	return habits


func _poser_la_couronne() -> void:
	if not ResourceLoader.exists(COURONNE):
		push_warning("apparence_heros.gd : couronne absente, %s" % COURONNE)
		return
	_couronne = BoneAttachment3D.new()
	_couronne.name = "Couronne"
	_couronne.bone_name = "head"
	_squelette.add_child(_couronne)
	var modele := (load(COURONNE) as PackedScene).instantiate() as Node3D
	modele.scale = Vector3.ONE * 0.72
	modele.position = Vector3(0.0, 1.02, -0.04)
	_couronne.add_child(modele)


func _poser_les_oreilles() -> void:
	_oreilles = creer_oreilles(PEAU)
	_squelette.add_child(_oreilles)


## Une paire d'oreilles d'elfe, à accrocher au squelette d'un personnage KayKit.
static func creer_oreilles(peau: Color) -> BoneAttachment3D:
	var oreilles := BoneAttachment3D.new()
	oreilles.name = "Oreilles"
	oreilles.bone_name = "head"
	var pointe := CylinderMesh.new()
	pointe.top_radius = 0.0
	pointe.bottom_radius = 0.1
	pointe.height = 0.42
	pointe.radial_segments = 6
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = peau
	pointe.material = matiere
	for cote in [-1.0, 1.0]:
		var oreille := MeshInstance3D.new()
		oreille.mesh = pointe
		oreille.scale = Vector3(1.0, 1.0, 0.45)
		oreille.position = Vector3(0.56 * cote, 0.46, -0.06)
		oreille.rotation = Vector3(-0.35, 0.0, -0.95 * cote)
		oreilles.add_child(oreille)
	return oreilles


# Il est taillé pour la tête du magicien : les cheveux des autres le traverseraient.
# On l'agrandit depuis l'os de la tête, il la suit donc dans tous ses gestes.
func _preparer_le_chapeau() -> void:
	_chapeau = _squelette.get_node_or_null("Mage_Hat")
	if _chapeau == null or _chapeau.skin == null:
		return
	_sa_taille = _chapeau.skin
	_grande_taille = _sa_taille.duplicate()
	var taille := Transform3D(Basis.from_scale(Vector3.ONE * float(Styles.reglages()["chapeau_sur_une_autre_tete"])), Vector3.ZERO)
	for i in _grande_taille.get_bind_count():
		_grande_taille.set_bind_pose(i, taille * _grande_taille.get_bind_pose(i))


func _habiller() -> void:
	if _squelette == null:
		return
	var equipement: Equipement = _joueur.personnage.equipement
	var style := Styles.style_de(equipement)
	var tete := Styles.sans_rarete(equipement.obtenir("casque"))
	for autre in _habits:
		for maillage: MeshInstance3D in _habits[autre]:
			var nom := String(maillage.name)
			maillage.visible = COIFFES[nom] == tete if COIFFES.has(nom) else autre == style and nom not in JAMAIS
	if _grande_taille != null:
		_chapeau.skin = _sa_taille if style == "mage" else _grande_taille
	_oreilles.visible = style == "elfe" and tete != "casque"
	if _couronne != null:
		_couronne.visible = tete == "couronne_elfe"
