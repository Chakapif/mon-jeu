class_name BassinCourse
extends SkeletonModifier3D
## =============================================================================
## bassin_course.gd — Le bassin part dans le sens de la marche, comme dans WoW
## =============================================================================
## Passe après l'arbre d'animation (animation_chevalier.gd, qui le règle) :
## tourne le bassin, donc les jambes, vers la direction où le héros avance. Le
## dos rattrape l'écart, et la tête regarde toujours devant.
##
## Il ne connaît que les noms d'os du squelette Rig_Medium. Pour montrer un autre
## modèle avec un RetargetModifier3D, placer celui-ci APRÈS ce nœud.

## Angle du bassin par rapport au héros (radians, positif vers sa gauche).
var angle := 0.0
## Part de cet angle que le buste suit : 0, il reste droit devant.
var part_buste := 0.0
## 1 quand l'arme est en joue : le dos se tient alors comme dans la pose de tir,
## dont le bassin est de côté. Sinon l'arme pointerait à côté en courant.
var visee := 0.0
var bassin_visee := Quaternion.IDENTITY


func _process_modification_with_delta(_delta: float) -> void:
	var squelette := get_skeleton()
	var bassin := squelette.find_bone("hips")
	var dos := squelette.find_bone("spine")
	var tete := squelette.find_bone("head")
	if bassin < 0 or dos < 0 or tete < 0:
		return
	# Les os au-dessus du bassin, dans le repère du squelette.
	var socle := squelette.get_bone_global_pose(squelette.get_bone_parent(bassin)).basis.get_rotation_quaternion()
	var hanches := socle * squelette.get_bone_pose_rotation(bassin)
	var buste := hanches.slerp(bassin_visee, visee) * squelette.get_bone_pose_rotation(dos)
	buste = Quaternion(Vector3.UP, angle * part_buste) * buste
	hanches = Quaternion(Vector3.UP, angle) * hanches
	squelette.set_bone_pose_rotation(bassin, socle.inverse() * hanches)
	squelette.set_bone_pose_rotation(dos, hanches.inverse() * buste)
	var cou := squelette.get_bone_global_pose(squelette.get_bone_parent(tete)).basis.get_rotation_quaternion()
	squelette.set_bone_pose_rotation(tete, cou.inverse() * Quaternion(Vector3.UP, -angle * part_buste)
		* cou * squelette.get_bone_pose_rotation(tete))
