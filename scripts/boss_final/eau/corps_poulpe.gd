extends Node3D
## =============================================================================
## corps_poulpe.gd — Le corps du vieux poulpe : la peau, les yeux, le bec
## =============================================================================
## Un vrai poulpe numérisé, à os (auteurs et licences : assets/boss_final/poulpe/
## License.txt). kraken.gd lui demande un geste, d'ouvrir le bec ou d'allumer ses yeux ;
## il ne décide rien. Ses bras tiennent à « attache », qui suit son corps.
## Réglages : « vieux_poulpe » dans boss_final/eau.json. Système « vieux_poulpe ».


const CORNE := preload("res://scripts/boss_final/eau/bec_poulpe.gdshader")


## Le bec s'ouvre par-dessus le geste en cours.
class Bec extends SkeletonModifier3D:
	var os := {}              # os -> degrés, grand ouvert
	var charniere := Vector3.LEFT  # repère du modèle
	var ouvert := 0.0         # de 0 à 1

	func _process_modification_with_delta(_delta: float) -> void:
		var squelette := get_skeleton()
		if squelette == null:
			return
		for i: int in os:
			var axe := (squelette.get_bone_global_rest(i).basis.inverse() * charniere).normalized()
			squelette.set_bone_pose_rotation(i, squelette.get_bone_rest(i).basis.get_rotation_quaternion()
				* Quaternion(axe, deg_to_rad(os[i]) * ouvert))


var lecteur: AnimationPlayer
var oeil: StandardMaterial3D
## Ce qui suit le bas de son corps : ses bras y tiennent.
var attache: Node3D

var _bec: Bec


func preparer(reglages: Dictionary) -> void:
	var modele: Node3D = (load(reglages["corps"]) as PackedScene).instantiate()
	modele.position.y = float(reglages["monte_m"])
	add_child(modele)
	lecteur = modele.find_children("*", "AnimationPlayer", true, false)[0]
	lecteur.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	var squelette: Skeleton3D = modele.find_children("*", "Skeleton3D", true, false)[0]
	squelette.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	_bec = Bec.new()
	_bec.charniere = _vecteur(reglages["charniere"])
	for nom: String in reglages["bec_deg"]:
		_bec.os[squelette.find_bone(nom)] = float(reglages["bec_deg"][nom])
	squelette.add_child(_bec)
	var suit := BoneAttachment3D.new()
	suit.bone_name = "corps"
	squelette.add_child(suit)
	attache = Node3D.new()
	attache.transform = squelette.get_bone_global_rest(squelette.find_bone("corps")).affine_inverse()
	suit.add_child(attache)
	for maille: MeshInstance3D in modele.find_children("Oeil*", "MeshInstance3D", true, false):
		if oeil == null:
			oeil = maille.get_active_material(0).duplicate()
			oeil.emission_enabled = true
			oeil.emission = Color(str(reglages["couleur_lueur"]))
			oeil.emission_energy_multiplier = 0.1
			oeil.disable_fog = true  # dans l'encre, on ne voit qu'eux
		maille.material_override = oeil
	var corne := ShaderMaterial.new()
	corne.shader = CORNE
	for maille: MeshInstance3D in modele.find_children("Bec*", "MeshInstance3D", true, false):
		maille.material_override = corne


## Là où tient ce bras, au repos : +Y le long du bras, +Z du côté des ventouses.
static func racine(fiche: Dictionary) -> Transform3D:
	var le_long := _vecteur(fiche["vers"]).normalized()
	var ventre := _vecteur(fiche["ventre"])
	ventre = (ventre - le_long * ventre.dot(le_long)).normalized()
	return Transform3D(Basis(le_long.cross(ventre), le_long, ventre), _vecteur(fiche["ou"]))


## [param part] : 0 fermé, 1 grand ouvert.
func ouvrir(part: float) -> void:
	_bec.ouvert = part


static func _vecteur(liste: Array) -> Vector3:
	return Vector3(liste[0], liste[1], liste[2])
