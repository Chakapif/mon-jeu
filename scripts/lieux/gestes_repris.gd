extends RefCounted
## =============================================================================
## gestes_repris.gd — Donne à un squelette réaliste un geste qu'il n'a pas dans son fichier
## =============================================================================
## Les squelettes réalistes ont les os du jeu, dans le même sens au repos, mais pas les
## mêmes longueurs. Un geste KayKit leur va donc une fois ses rotations gardées, ses
## déplacements retirés, et celui du bassin mis à la longueur de leurs jambes.
##
##     GestesRepris.charger(roi.lecteur, roi.modele_racine, "trone",
##         ["Sit_Chair_Idle", "Sit_Chair_StandUp"], ["Sit_Chair_Idle"])
##     roi.lecteur.play("trone/Sit_Chair_Idle")

const HANCHES := "hips"
const BASSIN_D_ORIGINE := Vector3(0.0, 0.406, 0.0)  # du modèle qui apporte les gestes, au repos


static func charger(lecteur: AnimationPlayer, modele: Node, bibliotheque: String, noms: Array, en_boucle: Array) -> bool:
	if not AnimationsKayKit.charger(lecteur, modele, bibliotheque, noms, en_boucle):
		return false
	var os: Skeleton3D = modele.find_children("*", "Skeleton3D", true, false)[0]
	var bassin := os.get_bone_rest(os.find_bone(HANCHES)).origin
	var gestes := lecteur.get_animation_library(bibliotheque)
	for nom in gestes.get_animation_list():
		var geste := gestes.get_animation(nom)
		for piste in range(geste.get_track_count() - 1, -1, -1):
			var sorte := geste.track_get_type(piste)
			if sorte == Animation.TYPE_SCALE_3D or sorte == Animation.TYPE_POSITION_3D \
					and geste.track_get_path(piste).get_concatenated_subnames() != HANCHES:
				geste.remove_track(piste)
			elif sorte == Animation.TYPE_POSITION_3D:
				for cle in geste.track_get_key_count(piste):
					var ecart: Vector3 = geste.track_get_key_value(piste, cle) - BASSIN_D_ORIGINE
					geste.track_set_key_value(piste, cle, bassin + ecart * bassin.y / BASSIN_D_ORIGINE.y)
	return true
