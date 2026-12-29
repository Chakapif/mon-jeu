extends RefCounted
## =============================================================================
## geste_de_rafale.gd — Tirer à l'arc à toute vitesse, en boucle
## =============================================================================
## Aucun geste de la banque ne tire en boucle. Celui-ci part de deux poses de
## « Ranged_Bow_Draw » (KayKit) : la main à la corde, puis la corde tendue. Il est fait pour
## se lire de dos, à la caméra du jeu : le héros se met de profil, son arc dépasse à gauche,
## et sa main de corde repart loin sur la droite, hors de son dos, à chaque flèche.
##     vie.add_animation(CLIP, fabriquer(vie.get_animation(SOURCE), squelette))

const CLIP := "Rafale_Arc"
const SOURCE := "Ranged_Bow_Draw"
## Dans la source, en secondes.
const A_LA_CORDE := 0.56
const TENDUE := 0.80
## Un aller-retour, en secondes : plus court, on ne voit plus la main bouger.
const CYCLE := 0.16
const TIRE_S := 0.06     # la corde est tendue
const LACHE_S := 0.095   # la main est au plus loin
const RECUL := 0.35      # de combien elle dépasse, en part du chemin
const BRAS := ["upperarm.r", "lowerarm.r", "wrist.r", "hand.r"]
## En degrés autour de la verticale ; positif : vers sa gauche.
const PROFIL := -28.0    # le buste s'efface, l'épaule de l'arc devant
const ARC := 10.0        # l'arc, un peu à gauche de ce qu'il vise
const DEHORS := -62.0    # le bras de corde, quand il lâche


static func fabriquer(source: Animation, squelette: Skeleton3D) -> Animation:
	var tendue := _pose(source, squelette, TENDUE)
	var avant := _pose(source, squelette, A_LA_CORDE)
	_tourner(tendue, squelette, "chest", PROFIL)
	_tourner(tendue, squelette, "head", -PROFIL)
	_tourner(tendue, squelette, "upperarm.l", ARC - PROFIL)
	var a_la_corde := tendue.duplicate()
	for os: String in BRAS:
		var i := squelette.find_bone(os)
		if i >= 0:
			a_la_corde[i] = avant[i]
	_tourner(a_la_corde, squelette, "upperarm.r", ARC - PROFIL)  # la main rejoint l'arc, qui a bougé
	var lachee := tendue.duplicate()
	for os: String in BRAS:
		var i := squelette.find_bone(os)
		if i >= 0:
			lachee[i] = (tendue[i] * Quaternion.IDENTITY.slerp((avant[i] as Quaternion).inverse() * tendue[i], RECUL)).normalized()
	_tourner(lachee, squelette, "upperarm.r", DEHORS)

	var geste := Animation.new()
	geste.length = CYCLE
	geste.loop_mode = Animation.LOOP_LINEAR
	for piste in source.get_track_count():
		var genre := source.track_get_type(piste)
		if not genre in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
			continue
		var chemin := source.track_get_path(piste)
		var os := squelette.find_bone(String(chemin.get_concatenated_subnames()))
		var neuve := geste.add_track(genre)
		geste.track_set_path(neuve, chemin)
		match genre:
			Animation.TYPE_POSITION_3D:
				geste.position_track_insert_key(neuve, 0.0, source.position_track_interpolate(piste, TENDUE))
			Animation.TYPE_SCALE_3D:
				geste.scale_track_insert_key(neuve, 0.0, source.scale_track_interpolate(piste, TENDUE))
			Animation.TYPE_ROTATION_3D:
				if os < 0:
					geste.rotation_track_insert_key(neuve, 0.0, source.rotation_track_interpolate(piste, TENDUE))
					continue
				geste.rotation_track_insert_key(neuve, 0.0, a_la_corde[os])
				geste.rotation_track_insert_key(neuve, TIRE_S, tendue[os])
				geste.rotation_track_insert_key(neuve, LACHE_S, lachee[os])
				geste.rotation_track_insert_key(neuve, CYCLE, a_la_corde[os])
	return geste


# La rotation de chaque os dans son parent, à cet instant de la source.
static func _pose(source: Animation, squelette: Skeleton3D, instant: float) -> Dictionary:
	var pose := {}
	for i in squelette.get_bone_count():
		pose[i] = squelette.get_bone_rest(i).basis.get_rotation_quaternion()
	for piste in source.get_track_count():
		if source.track_get_type(piste) == Animation.TYPE_ROTATION_3D:
			var os := squelette.find_bone(String(source.track_get_path(piste).get_concatenated_subnames()))
			if os >= 0:
				pose[os] = source.rotation_track_interpolate(piste, instant)
	return pose


# Tourne [param os] et ce qu'il porte autour de la verticale du corps.
static func _tourner(pose: Dictionary, squelette: Skeleton3D, os: String, degres: float) -> void:
	var i := squelette.find_bone(os)
	if i < 0:
		return
	var parent := Quaternion.IDENTITY
	var haut := squelette.get_bone_parent(i)
	while haut >= 0:
		parent = (pose[haut] as Quaternion) * parent
		haut = squelette.get_bone_parent(haut)
	pose[i] = (parent.inverse() * Quaternion(Vector3.UP, deg_to_rad(degres)) * parent * (pose[i] as Quaternion)).normalized()
