extends SkeletonModifier3D
## =============================================================================
## pose_talos.gd — Après le geste joué : les pieds de Talos là où le combat les met, son buste penché, sa main vers son but
## =============================================================================
## Posé sous le Skeleton3D par corps_talos.gd, qui règle ses valeurs à chaque image. Le geste (AnimationPlayer) donne
## le haut du corps ; ici, le bassin se décale vers la jambe qui porte, les jambes rejoignent leurs chevilles, et un bras
## peut suivre un point. Talos est une machine : chaque pièce tourne d'un bloc, et cuisse et jambe (bras et avant-bras)
## plient dans un seul plan, autour de l'axe de leur charnière, qui est penché sur ce modèle. La cinématique inverse de
## Godot (TwoBoneIK3D) n'a pas été essayée sur ce squelette : c'est ce point, l'axe penché, qui a fait écrire ce calcul,
## le même que celui des gestes (outils/talos/mannequin.py).

const COTES: Array[String] = ["g", "d"]

## Où vont les chevilles (gauche, droite), dans le monde, et combien chaque pied est sur la pointe (radians).
var chevilles: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var pointes: Array[float] = [0.0, 0.0]
var jambes := false
## Le bassin, décalé dans le repère du modèle (mètres du modèle).
var decale := Vector3.ZERO
## Le buste penché en avant, de 0 à 1, et ce que cela fait tourner (degrés).
var penche := 0.0
var penche_bassin_deg := 14.0
var penche_torse_deg := 40.0
## Où vont les poignets (gauche, droite), dans le monde, et de combien chaque bras suit (0 : le geste seul).
var poignets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var suit: Array[float] = [0.0, 0.0]
## Ce qui manquait pour atteindre le but à la dernière image (mètres du modèle) : une jambe tendue à fond n'arrive pas.
var manque := {}

var _os := {}


func _process_modification() -> void:
	var squelette := get_skeleton()
	if squelette == null:
		return
	if _os.is_empty():
		for i in squelette.get_bone_count():
			_os[squelette.get_bone_name(i)] = i
	if not _os.has("bassin"):
		return
	var vers_modele := squelette.global_transform.affine_inverse()
	var bassin: int = _os["bassin"]
	var pose := squelette.get_bone_global_pose(bassin)
	pose.origin += decale
	if penche > 0.0:
		pose.basis = Basis(Vector3.RIGHT, deg_to_rad(penche_bassin_deg) * penche) * pose.basis
	squelette.set_bone_global_pose(bassin, pose)
	if penche > 0.0:
		var torse: int = _os["torse"]
		var buste := squelette.get_bone_global_pose(torse)
		buste.basis = Basis(Vector3.RIGHT, deg_to_rad(penche_torse_deg) * penche) * buste.basis
		squelette.set_bone_global_pose(torse, buste)
	for i in 2:
		var c := COTES[i]
		if suit[i] > 0.001:
			var ici := squelette.get_bone_global_pose(_os["main_" + c]).origin
			_plier(squelette, "bras_" + c, "avant_bras_" + c, "main_" + c, ici.lerp(vers_modele * poignets[i], clampf(suit[i], 0.0, 1.0)))
		if jambes:
			var pied: int = _os["pied_" + c]
			var arrive := _plier(squelette, "cuisse_" + c, "jambe_" + c, "pied_" + c, vers_modele * chevilles[i])
			squelette.set_bone_global_pose(pied, Transform3D(Basis(Vector3.RIGHT, pointes[i]) * squelette.get_bone_global_rest(pied).basis, arrive))


# Deux pièces bout à bout rejoignent [param but] (repère du modèle) en pliant dans un plan. Rend où arrive le bout.
func _plier(squelette: Skeleton3D, haut: String, bas: String, bout: String, but: Vector3) -> Vector3:
	var a: int = _os[haut]
	var b: int = _os[bas]
	var c: int = _os[bout]
	var repos_a := squelette.get_bone_global_rest(a)
	var repos_b := squelette.get_bone_global_rest(b)
	var v1 := repos_b.origin - repos_a.origin
	var v2 := squelette.get_bone_global_rest(c).origin - repos_b.origin
	var l1 := v1.length()
	var l2 := v2.length()
	var charniere := v1.cross(v2).normalized()
	var depart := squelette.get_bone_global_pose(a).origin
	var ecart := but - depart
	var d := clampf(ecart.length(), absf(l1 - l2) * 1.02 + 0.001, (l1 + l2) * 0.999)
	manque[bout] = maxf(ecart.length() - d, 0.0)
	var u := ecart.normalized() if ecart.length() > 0.0001 else Vector3.DOWN
	# Le plan de pliage : celui du repos, tourné le moins possible. Le parent (bassin, buste) l'emmène avec lui.
	var parent := squelette.get_bone_global_pose(squelette.get_bone_parent(a)).basis.orthonormalized() if squelette.get_bone_parent(a) >= 0 else Basis.IDENTITY
	var voulue := parent * charniere
	var n := voulue - u * voulue.dot(u)
	n = n.normalized() if n.length() > 0.00001 else u.cross(Vector3(0.3, 0.5, 0.8)).normalized()
	var avance := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var coude := sqrt(maxf(l1 * l1 - avance * avance, 0.0))
	var milieu := depart + u * avance + u.cross(n) * coude
	var fin := depart + u * d
	var tour_a := _repere(milieu - depart, n) * _repere(v1, charniere).transposed()
	var tour_b := _repere(fin - milieu, n) * _repere(v2, charniere).transposed()
	squelette.set_bone_global_pose(a, Transform3D(tour_a * repos_a.basis, depart))
	squelette.set_bone_global_pose(b, Transform3D(tour_b * repos_b.basis, milieu))
	return fin


func _repere(a: Vector3, n: Vector3) -> Basis:
	var x := a.normalized()
	return Basis(x, n, x.cross(n))
