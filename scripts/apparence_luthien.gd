extends Node3D
## =============================================================================
## apparence_luthien.gd — Luthien, faite à partir du Mage de KayKit
## =============================================================================
## Script de scenes/luthien.tscn, qui se charge comme un modèle ("modele" de
## pnjs.json). Le Mage sans son chapeau, avec ses propres couleurs, des oreilles
## d'elfe, des cheveux jusqu'à la taille et les paupières mi-closes.
##
## La texture de KayKit est une grille de 8 cases sur 4 : une case, une couleur, en
## dégradé du haut vers le bas. On en fabrique une autre : ni le fichier ni la
## matière du Mage ne changent, le magicien du héros garde les siens.

const ApparenceHeros := preload("res://scripts/apparence_heros.gd")
const PEAU := Color("f4eae4")
const PAUPIERES := Color("8f86a0")
const CHEVEUX := Vector2i(1, 0)
## Case (colonne, ligne) -> [haut, bas].
const COULEURS := {
	Vector2i(0, 0): ["fbf3ec", "e4d6d2"],  # visage
	Vector2i(7, 2): ["fbf3ec", "e4d6d2"],  # mains
	Vector2i(1, 0): ["2c2830", "000000"],  # cheveux, sourcils
	Vector2i(2, 0): ["28343a", "000000"],  # yeux
	Vector2i(0, 1): ["d6d5d3", "77777c"],  # robe, manches
	Vector2i(4, 0): ["f2f2f0", "9c9ca4"],  # bords de la robe et des manches
	Vector2i(7, 1): ["4a4e60", "1c2030"],  # col, jambes
	Vector2i(2, 1): ["36468a", "111838"],  # cape
	Vector2i(5, 0): ["36468a", "111838"],  # ceinture
	Vector2i(3, 0): ["e4e8ee", "7f8894"],  # boucle, boutons
	Vector2i(3, 2): ["3c4056", "12141f"],  # bottes
	Vector2i(2, 2): ["3c4056", "12141f"],  # livre à la ceinture
	Vector2i(0, 2): ["ffffff", "aab8be"],  # ses pages
}
## Le bas de la case du visage n'habille que la bouche.
const LEVRES := Color("7a2238")
const DEBUT_LEVRES := 0.78
const TAILLE_CASE := Vector2i(32, 64)
## Mèches en fuseau, depuis l'os de la tête : [haut, bas, demi-largeur]. Le haut se
## cache sous les cheveux du Mage, et elles se recouvrent.
const MECHES := [
	[Vector3(0.0, 0.25, -0.35), Vector3(0.0, -0.78, -0.6), 0.22],
	[Vector3(-0.2, 0.25, -0.33), Vector3(-0.17, -0.64, -0.57), 0.22],
	[Vector3(0.2, 0.25, -0.33), Vector3(0.17, -0.64, -0.57), 0.22],
	[Vector3(-0.38, 0.2, -0.24), Vector3(-0.32, -0.48, -0.48), 0.18],
	[Vector3(0.38, 0.2, -0.24), Vector3(0.32, -0.48, -0.48), 0.18],
]
const EPAISSEUR_MECHE := 0.11
const MENTON_LEVE := 0.12  # radians


# Elle regarde de haut : la tête un peu en arrière, dans tous ses gestes.
class MentonLeve extends SkeletonModifier3D:
	func _process_modification_with_delta(_delta: float) -> void:
		var squelette := get_skeleton()
		var tete := squelette.find_bone("head")
		squelette.set_bone_pose_rotation(tete,
			squelette.get_bone_pose_rotation(tete) * Quaternion(Vector3.RIGHT, -MENTON_LEVE))


static var _matiere: StandardMaterial3D


func _ready() -> void:
	var squelette: Skeleton3D = find_children("*", "Skeleton3D", true, false)[0]
	for morceau: MeshInstance3D in squelette.find_children("*", "MeshInstance3D", false, false):
		if morceau.name == "Mage_Hat":
			morceau.visible = false
		else:
			morceau.material_override = _ses_couleurs(morceau)
	squelette.add_child(ApparenceHeros.creer_oreilles(PEAU))
	squelette.add_child(_creer_les_cheveux())
	squelette.add_child(_creer_les_paupieres())
	squelette.add_child(MentonLeve.new())


static func _ses_couleurs(morceau: MeshInstance3D) -> StandardMaterial3D:
	if _matiere == null:
		_matiere = morceau.get_active_material(0).duplicate()
		_matiere.albedo_texture = _fabriquer_la_texture()
	return _matiere


static func _fabriquer_la_texture() -> ImageTexture:
	var image := Image.create(TAILLE_CASE.x * 8, TAILLE_CASE.y * 4, false, Image.FORMAT_RGB8)
	for case: Vector2i in COULEURS:
		var haut := Color(COULEURS[case][0])
		var bas := Color(COULEURS[case][1])
		for y in TAILLE_CASE.y:
			var part := y / float(TAILLE_CASE.y - 1)
			var couleur := LEVRES if case == Vector2i.ZERO and part > DEBUT_LEVRES else haut.lerp(bas, part)
			image.fill_rect(Rect2i(case * TAILLE_CASE + Vector2i(0, y), Vector2i(TAILLE_CASE.x, 1)), couleur)
	return ImageTexture.create_from_image(image)


static func _sur_la_tete(nom: String) -> BoneAttachment3D:
	var attache := BoneAttachment3D.new()
	attache.name = nom
	attache.bone_name = "head"
	return attache


# Les cheveux du Mage s'arrêtent aux épaules : des mèches les prolongent.
static func _creer_les_cheveux() -> BoneAttachment3D:
	var attache := _sur_la_tete("CheveuxLongs")
	var matiere := _matiere.duplicate() as StandardMaterial3D
	# Le même dégradé que ses cheveux, racines claires et pointes noires.
	matiere.uv1_scale = Vector3(0.8 / 8.0, 1.6 / 4.0, 1.0)
	matiere.uv1_offset = Vector3((CHEVEUX.x + 0.1) / 8.0, (CHEVEUX.y + 0.1) / 4.0, 0.0)
	var forme := SphereMesh.new()
	forme.radius = 1.0
	forme.height = 2.0
	forme.radial_segments = 10
	forme.rings = 6
	forme.material = matiere
	for meche: Array in MECHES:
		var de: Vector3 = meche[0]
		var vers: Vector3 = meche[1]
		var haut := (de - vers) / 2.0
		var cote := haut.cross(Vector3.BACK).normalized()
		var noeud := MeshInstance3D.new()
		noeud.mesh = forme
		noeud.transform = Transform3D(
			Basis(cote * float(meche[2]), haut, cote.cross(haut).normalized() * EPAISSEUR_MECHE), (de + vers) / 2.0)
		attache.add_child(noeud)
	return attache


# Le regard hautain : le haut des yeux est caché.
static func _creer_les_paupieres() -> BoneAttachment3D:
	var attache := _sur_la_tete("Paupieres")
	var forme := SphereMesh.new()
	forme.radius = 1.0
	forme.height = 2.0
	forme.radial_segments = 12
	forme.rings = 6
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = PAUPIERES
	forme.material = matiere
	for cote in [-1.0, 1.0]:
		var paupiere := MeshInstance3D.new()
		paupiere.mesh = forme
		paupiere.scale = Vector3(0.09, 0.05, 0.05)
		paupiere.position = Vector3(0.195 * cote, 0.4, 0.388)
		paupiere.rotation = Vector3(0.0, 0.45 * cote, -0.12 * cote)
		attache.add_child(paupiere)
	return attache
