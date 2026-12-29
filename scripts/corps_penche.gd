extends SkeletonModifier3D
## =============================================================================
## corps_penche.gd — Un grand corps qui se penche en avant pour passer sous une arche
## =============================================================================
## Posé et réglé par infernal.gd. Il passe après l'animation, quelle qu'elle soit : il
## marche donc en se penchant.

const CorpsSonne := preload("res://scripts/corps_sonne.gd")

var os := {}               ## nom de l'os -> degrés vers l'avant
var part := 0.0            ## de 0, debout, à 1, penché
var avant := Vector3.BACK  ## où il regarde, dans le monde


func _process_modification_with_delta(_delta: float) -> void:
	var squelette := get_skeleton()
	if squelette == null or part <= 0.0:
		return
	var vers_lui := squelette.global_basis.orthonormalized().inverse()
	var cote := (vers_lui * Vector3.UP).cross(vers_lui * avant).normalized()  # penche vers l'avant
	for nom: String in os:
		var rang := squelette.find_bone(nom)
		if rang >= 0:
			CorpsSonne._tourner(squelette, rang, Quaternion(cote, deg_to_rad(os[nom]) * smoothstep(0.0, 1.0, part)))
