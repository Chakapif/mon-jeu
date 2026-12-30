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
## Les réunir demande de relire chaque morceau à la carte graphique, à chaque ouverture d'une
## carte. C'est donc fait d'avance (assets/corps_reunis/, écrit par outils/reunir_les_corps.gd) ;
## un corps qui n'y est pas, ou dont les morceaux ont changé, se réunit ici comme avant.

const NOM := "CorpsReuni"
const MARQUE := "morceau_reuni"  # sur chaque morceau caché
const DOSSIER := "res://assets/corps_reunis/"
const TAILLES := &"tailles"  # du corps d'avance : ce que mesuraient ses morceaux
const LIENS := &"liens"      # du corps : les os de sa peau qui portent un sommet

static var _corps := {}  # premier maillage du modèle -> le corps réuni, null s'il ne se réunit pas


static func reunir(modele: Node3D) -> void:
	for os: Skeleton3D in modele.find_children("*", "Skeleton3D", true, false):
		var groupes := {}
		for n: Node in os.get_children():
			if n is MeshInstance3D and n.visible and n.mesh != null and n.skin != null:
				groupes.get_or_add([n.visibility_range_begin, n.visibility_range_end, n.cast_shadow], []).append(n)
		for morceaux: Array in groupes.values():
			_reunir(os, morceaux)


## Les morceaux déjà réunis de ce squelette : un tableau par corps, dans le même ordre.
static func morceaux_reunis(os: Skeleton3D) -> Array:
	var groupes := {}
	for n: Node in os.get_children():
		if n is MeshInstance3D and n.has_meta(MARQUE):
			groupes.get_or_add([n.visibility_range_begin, n.visibility_range_end, n.cast_shadow], []).append(n)
	return groupes.values()


static func _reunir(os: Skeleton3D, morceaux: Array) -> void:
	if morceaux.size() < 2 or not morceaux.all(_se_reunit.bind(morceaux[0])):
		return
	var cle: Mesh = morceaux[0].mesh
	if not _corps.has(cle):
		var d_avance := _lire(morceaux)
		_corps[cle] = d_avance if d_avance != null else assembler(morceaux)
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
		morceau.set_meta(MARQUE, corps.mesh.has_meta(LIENS))  # vrai : ses os sont déjà connus


## Vrai pour la version simple d'un corps, celle du lointain ou celle qui ne fait que l'ombre.
static func version_simple(morceau: GeometryInstance3D) -> bool:
	return morceau.visibility_range_begin > 0.0 \
		or morceau.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


static func _se_reunit(morceau: MeshInstance3D, premier: MeshInstance3D) -> bool:
	return morceau.skin == premier.skin and morceau.transform.is_equal_approx(Transform3D.IDENTITY) \
		and morceau.material_override == null and morceau.layers == premier.layers \
		and morceau.cast_shadow == premier.cast_shadow


## Où se range le corps d'avance de ces morceaux : leur modèle, et leurs noms.
static func chemin(morceaux: Array) -> String:
	var noms := "+".join(morceaux.map(func(m: MeshInstance3D) -> String: return String(m.name)))
	return DOSSIER + "%s-%s.res" % [
		(morceaux[0].mesh.resource_path as String).get_slice("::", 0).get_file().get_basename(), noms.md5_text().left(8)]


## Sommets et indices de chaque surface de chaque morceau : Godot les sait sans rien relire.
static func tailles(morceaux: Array) -> PackedInt32Array:
	var compte := PackedInt32Array()
	for morceau: MeshInstance3D in morceaux:
		for surface in morceau.mesh.get_surface_count():
			compte.append(morceau.mesh.surface_get_array_len(surface))
			compte.append(morceau.mesh.surface_get_array_index_len(surface))
	return compte


## Les liens de leur peau qui portent au moins un sommet.
static func liens(morceaux: Array) -> PackedInt32Array:
	var vus := {}
	for morceau: MeshInstance3D in morceaux:
		for surface in morceau.mesh.get_surface_count():
			var tableaux := morceau.mesh.surface_get_arrays(surface)
			for i in tableaux[Mesh.ARRAY_WEIGHTS].size():
				if tableaux[Mesh.ARRAY_WEIGHTS][i] > 0.0:
					vus[tableaux[Mesh.ARRAY_BONES][i]] = true
	var tous := PackedInt32Array(vus.keys())
	tous.sort()
	return tous


# Dans l'ordre des surfaces du corps.
static func _matieres(morceaux: Array) -> Array[Material]:
	var matieres: Array[Material] = []
	for morceau: MeshInstance3D in morceaux:
		for surface in morceau.mesh.get_surface_count():
			if not morceau.get_active_material(surface) in matieres:
				matieres.append(morceau.get_active_material(surface))
	return matieres


# Le corps fait d'avance, avec les matières du modèle. Null s'il manque ou ne correspond plus.
static func _lire(morceaux: Array) -> ArrayMesh:
	var ou := chemin(morceaux)
	if not morceaux.all(func(m: MeshInstance3D) -> bool: return m.mesh is ArrayMesh) or not ResourceLoader.exists(ou):
		return null
	var corps := load(ou) as ArrayMesh
	var matieres := _matieres(morceaux)
	if corps == null or corps.get_meta(TAILLES, PackedInt32Array()) != tailles(morceaux) \
			or corps.get_surface_count() != matieres.size():
		push_warning("corps_reuni.gd : %s n'est plus à jour, relancer outils/reunir_les_corps.gd" % ou)
		return null
	for i in matieres.size():
		corps.surface_set_material(i, matieres[i])
	return corps


## Une surface par matière. Null si deux morceaux ne sont pas faits des mêmes données.
static func assembler(morceaux: Array) -> ArrayMesh:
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
		if morceau.skin == null or morceau.mesh == null:
			continue
		# Un corps d'avance sait quels os le portent : ses morceaux n'ont pas à être relus.
		if morceau.mesh.has_meta(LIENS):
			for lien: int in morceau.mesh.get_meta(LIENS):
				utiles[_os_du_lien(morceau.skin, lien, os)] = true
			continue
		if morceau.name == NOM or morceau.get_meta(MARQUE, false):
			continue
		for surface in morceau.mesh.get_surface_count():
			var tableaux := morceau.mesh.surface_get_arrays(surface)
			var poids: PackedFloat32Array = tableaux[Mesh.ARRAY_WEIGHTS]
			for i in poids.size():
				if poids[i] > 0.0:
					var lien: int = tableaux[Mesh.ARRAY_BONES][i]
					utiles[_os_du_lien(morceau.skin, lien, os)] = true
	for rang: int in utiles.keys():
		while rang >= 0:
			utiles[rang] = true
			rang = os.get_bone_parent(rang)
	return utiles


static func _os_du_lien(peau: Skin, lien: int, os: Skeleton3D) -> int:
	var nom := peau.get_bind_name(lien)
	return os.find_bone(nom) if nom != "" else peau.get_bind_bone(lien)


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
