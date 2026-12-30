extends RefCounted
## =============================================================================
## corps_reuni.gd — Le corps d'un squelette, dessiné en une seule fois
## =============================================================================
## Un modèle KayKit est fait de huit ou neuf morceaux (tête, bras, jambes...), chacun
## déformé et dessiné à part : c'est ce qui coûtait le plus cher dans une foule. Ils
## partagent les mêmes os et la même matière, un seul maillage donne la même image.
## Les morceaux d'origine restent là, cachés : ils volent à sa mort (effets_os.gd).
## Un modèle peut apporter une version simple pour l'ombre et le lointain
## (outils/squelettes/loin.py) : on ne réunit que des morceaux vus à la même distance.

const NOM := "CorpsReuni"
const MARQUE := "morceau_reuni"  # sur chaque morceau caché

static var _corps := {}  # premier maillage du modèle -> le corps réuni, null s'il ne se réunit pas


static func reunir(modele: Node3D) -> void:
	for os: Skeleton3D in modele.find_children("*", "Skeleton3D", true, false):
		var groupes := {}
		for n: Node in os.get_children():
			if n is MeshInstance3D and n.visible and n.mesh != null and n.skin != null:
				groupes.get_or_add([n.visibility_range_begin, n.visibility_range_end, n.cast_shadow], []).append(n)
		for morceaux: Array in groupes.values():
			_reunir(os, morceaux)


static func _reunir(os: Skeleton3D, morceaux: Array) -> void:
	if morceaux.size() < 2 or not morceaux.all(_se_reunit.bind(morceaux[0])):
		return
	var cle: Mesh = morceaux[0].mesh
	if not _corps.has(cle):
		_corps[cle] = _maillage(morceaux)
	if _corps[cle] == null:
		return
	var corps := MeshInstance3D.new()
	corps.name = NOM
	corps.mesh = _corps[cle]
	corps.skin = morceaux[0].skin
	corps.cast_shadow = morceaux[0].cast_shadow
	for reglage in ["begin", "begin_margin", "end", "end_margin"]:
		corps.set("visibility_range_" + reglage, morceaux[0].get("visibility_range_" + reglage))
	os.add_child(corps)
	corps.skeleton = NodePath("..")
	for morceau: MeshInstance3D in morceaux:
		morceau.visible = false
		morceau.set_meta(MARQUE, true)


## Vrai pour la version simple d'un corps, celle du lointain ou celle qui ne fait que l'ombre.
static func version_simple(morceau: GeometryInstance3D) -> bool:
	return morceau.visibility_range_begin > 0.0 \
		or morceau.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


static func _se_reunit(morceau: MeshInstance3D, premier: MeshInstance3D) -> bool:
	return morceau.skin == premier.skin and morceau.transform.is_equal_approx(Transform3D.IDENTITY) \
		and morceau.material_override == null and morceau.layers == premier.layers \
		and morceau.cast_shadow == premier.cast_shadow


# Une surface par matière. Null si deux morceaux ne sont pas faits des mêmes données.
static func _maillage(morceaux: Array) -> ArrayMesh:
	var par_matiere := {}
	for morceau: MeshInstance3D in morceaux:
		for surface in morceau.mesh.get_surface_count():
			var matiere := morceau.get_active_material(surface)
			var ajout := morceau.mesh.surface_get_arrays(surface)
			if not par_matiere.has(matiere):
				par_matiere[matiere] = ajout
			elif not _ajouter(par_matiere[matiere], ajout):
				return null
	var importe := ImporterMesh.new()
	for matiere: Material in par_matiere:
		importe.add_surface(Mesh.PRIMITIVE_TRIANGLES, par_matiere[matiere], [], {}, matiere)
	importe.generate_lods(25.0, 60.0, [])  # comme à l'import : moins de détails de loin
	return importe.get_mesh()


static func _ajouter(tout: Array, ajout: Array) -> bool:
	var avant: int = tout[Mesh.ARRAY_VERTEX].size()
	var nouveaux: int = ajout[Mesh.ARRAY_VERTEX].size()
	for genre in Mesh.ARRAY_MAX:
		if (tout[genre] == null) != (ajout[genre] == null):
			return false
		if tout[genre] != null and genre != Mesh.ARRAY_INDEX \
				and tout[genre].size() * nouveaux != ajout[genre].size() * avant:
			return false
	for genre in Mesh.ARRAY_MAX:
		if tout[genre] != null and genre != Mesh.ARRAY_INDEX:
			tout[genre].append_array(ajout[genre])
	for rang: int in ajout[Mesh.ARRAY_INDEX]:
		tout[Mesh.ARRAY_INDEX].append(rang + avant)
	return true


## Les os qui portent un sommet du corps, une arme ou un casque, et tous ceux dont ils
## dépendent. Les autres sont des poignées d'animateur, invisibles.
static func os_utiles(modele: Node3D, os: Skeleton3D) -> Dictionary:
	var utiles := {}
	for attache: BoneAttachment3D in os.find_children("*", "BoneAttachment3D", true, false):
		utiles[os.find_bone(attache.bone_name)] = true
	for morceau: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		if morceau.skin == null or morceau.name == NOM:
			continue
		for surface in morceau.mesh.get_surface_count():
			var tableaux := morceau.mesh.surface_get_arrays(surface)
			var poids: PackedFloat32Array = tableaux[Mesh.ARRAY_WEIGHTS]
			for i in poids.size():
				if poids[i] > 0.0:
					var lien: int = tableaux[Mesh.ARRAY_BONES][i]
					var nom := morceau.skin.get_bind_name(lien)
					utiles[os.find_bone(nom) if nom != "" else morceau.skin.get_bind_bone(lien)] = true
	for rang: int in utiles.keys():
		while rang >= 0:
			utiles[rang] = true
			rang = os.get_bone_parent(rang)
	return utiles


## Retire des gestes ce qui ne se voit pas : les os inutiles, et ce qui reste au repos
## dans tous les gestes. Une seule fois par bibliothèque, partagée par toute la foule.
static func alleger_les_gestes(gestes: AnimationLibrary, modele: Node3D) -> void:
	var squelettes := modele.find_children("*", "Skeleton3D", true, false)
	if gestes == null or squelettes.is_empty():
		return
	var os: Skeleton3D = squelettes[0]
	os.reset_bone_poses()  # ce qu'aucun geste n'écrit plus reste au repos
	if gestes.has_meta(MARQUE):
		return
	gestes.set_meta(MARQUE, true)
	var utiles := os_utiles(modele, os)
	var bouge := {}
	for nom in gestes.get_animation_list():
		var geste := gestes.get_animation(nom)
		for piste in geste.get_track_count():
			if not _au_repos(geste, piste, os):
				bouge[_cle(geste, piste)] = true
	for nom in gestes.get_animation_list():
		var geste := gestes.get_animation(nom)
		for piste in range(geste.get_track_count() - 1, -1, -1):
			var rang := os.find_bone(geste.track_get_path(piste).get_concatenated_subnames())
			if rang >= 0 and not (utiles.has(rang) and bouge.has(_cle(geste, piste))):
				geste.remove_track(piste)


static func _cle(geste: Animation, piste: int) -> String:
	return "%s %d" % [geste.track_get_path(piste), geste.track_get_type(piste)]


static func _au_repos(geste: Animation, piste: int, os: Skeleton3D) -> bool:
	var rang := os.find_bone(geste.track_get_path(piste).get_concatenated_subnames())
	if rang < 0:
		return false
	var repos := os.get_bone_rest(rang)
	for i in geste.track_get_key_count(piste):
		var valeur: Variant = geste.track_get_key_value(piste, i)
		match geste.track_get_type(piste):
			Animation.TYPE_POSITION_3D:
				if not valeur.is_equal_approx(repos.origin):
					return false
			Animation.TYPE_ROTATION_3D:
				if valeur.angle_to(repos.basis.get_rotation_quaternion()) > 0.002:
					return false
			Animation.TYPE_SCALE_3D:
				if not valeur.is_equal_approx(repos.basis.get_scale()):
					return false
			_:
				return false
	return true
