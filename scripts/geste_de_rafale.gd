extends RefCounted
## =============================================================================
## geste_de_rafale.gd — Tirer à l'arc à toute vitesse, en boucle
## =============================================================================
## Aucun geste de la banque ne tire en boucle. Celui-ci est fait de deux poses de
## « Ranged_Bow_Draw » (KayKit) : la main à la corde, puis la corde tendue. Tout le corps
## tient la pose de visée ; seul le bras droit va et vient, et dépasse un peu en lâchant.
##     lecteur.get_animation_library("vie").add_animation(CLIP, fabriquer(source))

const CLIP := "Rafale_Arc"
const SOURCE := "Ranged_Bow_Draw"
## Dans la source, en secondes.
const A_LA_CORDE := 0.56
const TENDUE := 0.80
## Un aller-retour, en secondes : plus court, on ne voit plus la main bouger.
const CYCLE := 0.16
const TIRE_S := 0.075    # la corde est tendue
const LACHE_S := 0.10    # la main part en arrière
const RECUL := 0.45      # de combien elle dépasse, en part du chemin
const BRAS := ["upperarm.r", "lowerarm.r", "wrist.r", "hand.r"]
## Le buste accompagne à peine, pour que le corps vive.
const BUSTE := {"chest": 0.10, "spine": 0.06}


static func fabriquer(source: Animation) -> Animation:
	var geste := Animation.new()
	geste.length = CYCLE
	geste.loop_mode = Animation.LOOP_LINEAR
	for piste in source.get_track_count():
		var genre := source.track_get_type(piste)
		if not genre in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
			continue
		var chemin := source.track_get_path(piste)
		var os := String(chemin.get_concatenated_subnames())
		var neuve := geste.add_track(genre)
		geste.track_set_path(neuve, chemin)
		match genre:
			Animation.TYPE_POSITION_3D:
				geste.position_track_insert_key(neuve, 0.0, source.position_track_interpolate(piste, TENDUE))
			Animation.TYPE_SCALE_3D:
				geste.scale_track_insert_key(neuve, 0.0, source.scale_track_interpolate(piste, TENDUE))
			Animation.TYPE_ROTATION_3D:
				var tendue := source.rotation_track_interpolate(piste, TENDUE)
				var a_la_corde := source.rotation_track_interpolate(piste, A_LA_CORDE)
				if BUSTE.has(os):
					a_la_corde = tendue.slerp(a_la_corde, float(BUSTE[os]))
				elif not os in BRAS:
					geste.rotation_track_insert_key(neuve, 0.0, tendue)
					continue
				var plus_loin := tendue * Quaternion.IDENTITY.slerp(a_la_corde.inverse() * tendue, RECUL)
				geste.rotation_track_insert_key(neuve, 0.0, a_la_corde)
				geste.rotation_track_insert_key(neuve, TIRE_S, tendue)
				geste.rotation_track_insert_key(neuve, LACHE_S, plus_loin.normalized())
				geste.rotation_track_insert_key(neuve, CYCLE, a_la_corde)
	return geste
