extends RefCounted
## =============================================================================
## arme_en_main.gd — Une arme se tient pareil dans toutes les mains
## =============================================================================
## Les fiches des armes (data/objets.json) disent comment les tenir :
## "rotation_degres" redresse le modèle, "tenue" donne la pose. Servent aussi
## bien au héros (butin_joueur.gd, bucheron.gd) qu'aux PNJ (pnj.gd).

## Le dos et la tête, qui restent libres quand il encaisse un coup.
const BUSTE := ["spine", "chest", "head"]
## Une arme rangée dans le dos : le milieu de sa face contre lui, depuis le buste, et son angle.
const PLACE_AU_DOS := Vector3(0.0, 0.05, -0.2)
const ANGLE_AU_DOS := -145.0
const IMAGES_PAR_SECONDE := 30.0  # finesse des clips KayKit


## Le modèle de [param objet] (une fiche du catalogue), redressé pour la main.
static func modele(objet: Dictionary) -> Node3D:
	var piece := (load(str(objet["modele"])) as PackedScene).instantiate() as Node3D
	redresser(piece, objet)
	return piece


## Place [param piece], déjà redressée, en travers du dos (os « chest ») : à plat, le
## haut derrière l'épaule droite, le bout vers la hanche gauche. Épée, arc ou arbalète :
## le plus long suit le dos, le plus mince est contre lui, à [param place_au_dos].
static func coucher_au_dos(piece: Node3D, place_au_dos := PLACE_AU_DOS) -> void:
	var boite := AABB()
	for maille: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false) + ([piece] if piece is MeshInstance3D else []):
		var place := Transform3D.IDENTITY
		var noeud: Node3D = maille
		while noeud != piece:
			place = noeud.transform * place
			noeud = noeud.get_parent()
		var bords := piece.transform * place * maille.get_aabb()
		boite = bords if boite.size == Vector3.ZERO else boite.merge(bords)
	var long := boite.size.max_axis_index()
	var mince := boite.size.min_axis_index()
	var a_plat := Basis()
	a_plat[long] = Vector3.UP
	a_plat[mince] = Vector3.BACK
	a_plat[3 - long - mince] = Vector3.RIGHT
	if a_plat.determinant() < 0.0:
		a_plat[3 - long - mince] = Vector3.LEFT
	var tour := Basis(Vector3.BACK, deg_to_rad(ANGLE_AU_DOS)) * a_plat
	var milieu := place_au_dos + Vector3.FORWARD * boite.size[mince] / 2.0
	piece.transform = Transform3D(tour, milieu - tour * boite.get_center()) * piece.transform


static func redresser(piece: Node3D, objet: Dictionary) -> void:
	var angles: Array = objet.get("rotation_degres", [])
	if angles.size() == 3:
		piece.rotation_degrees = Vector3(angles[0], angles[1], angles[2])


## La "tenue" de [param objet], {} pour la tenue ordinaire.
static func tenue(objet: Dictionary) -> Dictionary:
	return {} if eteinte(objet) else objet.get("tenue", {})


## Vrai pour une arme à distance là où son système est éteint.
static func eteinte(objet: Dictionary) -> bool:
	return objet.get("combat", "") == "distance" and not Catalogue.systeme_actif("armes_a_distance")


## Fige le haut du corps de [param clip] dans la dernière pose de [param visee] :
## les jambes gardent leur course, l'arme reste pointée devant. Pour les
## personnages sans arbre d'animation ; le héros a changer_de_tenue().
static func tenir_pendant(bibliotheque: AnimationLibrary, clip: String, visee: String) -> void:
	if clip == visee or not bibliotheque.has_animation(clip) or not bibliotheque.has_animation(visee):
		return
	var os := AnimationChevalier.HAUT_DU_CORPS.filter(
		func(nom: String) -> bool: return not (clip.begins_with("Hit_") and nom in BUSTE))
	var anim := bibliotheque.get_animation(clip)
	var pose := bibliotheque.get_animation(visee)
	var fin := pose.length
	for i in range(anim.get_track_count() - 1, -1, -1):
		if String(anim.track_get_path(i).get_concatenated_subnames()) in os:
			anim.remove_track(i)
	for i in pose.get_track_count():
		var chemin := pose.track_get_path(i)
		var nom := String(chemin.get_concatenated_subnames())
		if not nom in os:
			continue
		var genre := pose.track_get_type(i)
		var valeur: Variant
		match genre:
			Animation.TYPE_POSITION_3D: valeur = pose.position_track_interpolate(i, fin)
			Animation.TYPE_ROTATION_3D: valeur = pose.rotation_track_interpolate(i, fin)
			Animation.TYPE_SCALE_3D: valeur = pose.scale_track_interpolate(i, fin)
			_: continue
		var piste := anim.add_track(genre)
		anim.track_set_path(piste, chemin)
		anim.track_insert_key(piste, 0.0, valeur)
		if nom != "spine" or genre != Animation.TYPE_ROTATION_3D:
			continue
		# Le bassin suit les jambes, pas la visée : le dos rattrape l'écart, sinon
		# l'arme pointerait de côté.
		var squelette := String(chemin.get_concatenated_names())
		var dos: Quaternion = bassin(pose, squelette, fin) * (valeur as Quaternion)
		for image in ceili(anim.length * IMAGES_PAR_SECONDE) + 1:
			var t := minf(image / IMAGES_PAR_SECONDE, anim.length)
			anim.rotation_track_insert_key(piste, t, bassin(anim, squelette, t).inverse() * dos)


# L'orientation du bassin dans le squelette, à l'instant t.
static func bassin(anim: Animation, squelette: String, t: float) -> Quaternion:
	var total := Quaternion.IDENTITY
	for os in ["root", "hips"]:
		var piste := anim.find_track(NodePath(squelette + ":" + os), Animation.TYPE_ROTATION_3D)
		if piste >= 0:
			total *= anim.rotation_track_interpolate(piste, t)
	return total
