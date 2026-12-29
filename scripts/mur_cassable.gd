extends Node3D
## =============================================================================
## mur_cassable.gd — Un pan de mur qui se fissure, puis se perce
## =============================================================================
##     MurCassable.rendre_cassable(pan, Catalogue.reglages_murs())
##     var mur := MurCassable.de(corps_touche)
##     if mur != null: mur.encaisser(1, point, direction)
## Posé sur un pan droit du château (StaticBody3D de chateau.tscn : une courtine et
## un contrefort au milieu). Chaque moitié du pan compte ses coups. L'entaille
## grandit à chacun ; au dernier, elle descend jusqu'au sol : on passe, les tirs
## aussi, et les ennemis en tiennent compte (navigation_ennemis.gd, ouvrir_passage()).
## Le contrefort et les pans voisins restent debout, aucune position ne change.
##
## Un autre château peut faire son pan en plusieurs modèles, la courtine en premier : la
## cassure prend sa pierre. S'il est plus épais au pied, la métadonnée « profil_m » du
## pan dit de combien : des points (hauteur, demi-épaisseur), du bas vers le haut. Si son
## image de pierre est posée à la main, « image_m » dit combien de mètres elle couvre.
##
## Rien n'est enregistré ici : etat() et remettre() servent à qui veut le faire.
## reparer() refait le mur tout de suite.
##
## Tout ce qui frappe un mur peut s'en servir : une charge, une météorite... Un autre
## corps qui a est_perce() et encaisser() se frappe pareil : une porte.

## Il a pris un coup et tient encore [param reste] coups de ce côté.
signal fissure(reste: int)
signal perce
## Il a pris un coup, ou il est réparé.
signal change

const Decoupe := preload("res://scripts/decoupe_maillage.gd")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Arche := preload("res://scripts/arche_chateau.gd")
const Calques := preload("res://scripts/calques.gd")
const GROUPE := "murs_cassables"
const NOM := "Cassable"
const OU := &"cassable"     # métadonnée d'un corps : où est son mur, s'il n'est pas dessous
const AU_DESSUS := 3.0      # m de vide taillés plus haut que la courtine
const PROFIL := "profil_m"
const IMAGE := "image_m"
const FISSURE := Color(0.2, 0.18, 0.155)  # le creux d'une fente, jamais noir
const ARETE := Color(0.78, 0.74, 0.68)     # son bord éclaté, plus clair que le mur

var reglages: Dictionary
var pan: StaticBody3D

var _coups := {-1: 0, 1: 0}  # par moitié : gauche et droite du contrefort
var _maille: MeshInstance3D  # la courtine, ou tout le pan
var _entier: Mesh
var _morceaux := {}  # chaque modèle du pan -> son maillage entier
var _courtine: CollisionShape3D
var _arche := {}  # "x" le long du pan et "ouverture" en m, s'il porte une porte de côté
var _refaits: Array[Node] = []  # collisions, tranches, fissures et gravats posés


## Rend [param corps] cassable. null si ce n'est pas un pan droit.
static func rendre_cassable(corps: StaticBody3D, fiche: Dictionary) -> Node:
	var mailles := corps.find_children("*", "MeshInstance3D", true, false)
	var courtine := corps.get_node_or_null("Collision") as CollisionShape3D
	if mailles.is_empty() or courtine == null or not courtine.shape is BoxShape3D:
		push_warning("mur_cassable.gd : %s n'est pas un pan droit" % corps.name)
		return null
	var mur: Node3D = (load("res://scripts/mur_cassable.gd") as GDScript).new()
	mur.name = NOM
	mur.reglages = fiche
	mur.pan = corps
	mur._maille = mailles[0]
	mur._entier = mailles[0].mesh
	for maille: MeshInstance3D in mailles:
		mur._morceaux[maille] = maille.mesh
	mur._courtine = courtine
	corps.add_child(mur)
	mur.add_to_group(GROUPE)
	mur.add_to_group(Navigation.OUVERTURES)
	return mur


## Ce qui se casse dans ce corps : le mur qu'il porte, ou lui-même ; sinon null.
static func de(corps: Node) -> Node:
	if corps == null or corps.has_method("est_perce"):
		return corps
	return corps.get_node_or_null(corps.get_meta(OU, NodePath(NOM)))


## Un gros passerait-il par la brèche ? Pas par une porte.
func assez_large_pour_un_gros() -> bool:
	return true


## Le mur encore debout entre [param depuis] et [param vers], à [param portee] mètres
## au plus : {"mur", "point"}, vide s'il n'y en a pas ou si autre chose est devant.
static func en_travers(qui: Node3D, depuis: Vector3, vers: Vector3, portee: float, hauteur := 2.0) -> Dictionary:
	var depart := depuis + Vector3.UP * hauteur
	var direction := vers - depuis
	direction.y = 0.0
	var requete := PhysicsRayQueryParameters3D.create(depart,
		depart + direction.limit_length(portee), Calques.DECOR)
	for joueur in qui.get_tree().get_nodes_in_group("joueur"):
		requete.exclude += [joueur.get_rid()]
	var touche := qui.get_world_3d().direct_space_state.intersect_ray(requete)
	var mur := de(touche.get("collider"))
	if mur != null and not mur.assez_large_pour_un_gros():
		mur = mur.get("mur_autour")  # une porte de côté : le mur où elle est percée
	if mur == null or mur.est_perce():
		return {}
	return {"mur": mur, "point": touche["position"]}


func est_perce() -> bool:
	return _coups.values().any(func(n: int) -> bool: return n >= int(reglages["coups"]))


## Les coups déjà pris par la moitié la plus proche de [param point].
func coups_du_cote(point: Vector3) -> int:
	return _coups[_cote(point)]


func _cote(point: Vector3) -> int:
	return 1 if pan.to_local(point).x >= 0.0 else -1


## Perce une arche pour une porte de côté (porte_du_chateau.gd). [param x] : le long du
## pan. Cette moitié-là ne se casse plus : c'est la porte qui cède. L'autre, si.
## [param deja_faite] : le modèle a déjà son arche, seules les collisions s'ouvrent.
func ouvrir_une_arche(x: float, ouverture: Vector2, deja_faite := false) -> void:
	_arche = {"x": x, "ouverture": ouverture, "a_percer": not deja_faite}
	if not deja_faite:
		pan.add_child(Arche.construire(x, ouverture))
	_refaire()


## Faux là où le pan porte une porte.
func casse_ici(point: Vector3) -> bool:
	return _arche.is_empty() or _cote(point) != cote_de_l_arche()


func cote_de_l_arche() -> int:
	return 1 if _arche["x"] >= 0.0 else -1


## La moitié à ouvrir pour qui veut passer en [param point] : celle-ci, ou l'autre si une
## porte y est percée.
func moitie_a_ouvrir(point: Vector3) -> int:
	return _cote(point) if casse_ici(point) else -cote_de_l_arche()


## Au sol, en face de cette moitié, à [param recul] mètres du mur, du même côté que
## [param depuis].
func en_face(moitie: int, depuis: Vector3, recul: float) -> Vector3:
	var devant := signf(pan.to_local(depuis).z) * recul
	return milieu(moitie) + pan.global_basis.z.normalized() * devant


## [param force] coups d'un choc reçu en [param point], venant de [param direction].
## Renvoie vrai si le mur vient de se percer.
func encaisser(force: int, point: Vector3, direction: Vector3) -> bool:
	var cote := _cote(point)
	var maximum := int(reglages["coups"])
	if force <= 0 or _coups[cote] >= maximum or not casse_ici(point):
		return false
	_coups[cote] = mini(_coups[cote] + force, maximum)
	_refaire()
	var ouvert: bool = _coups[cote] >= maximum
	_eclats(cote, direction, ouvert)
	get_node("/root/Debug").noter("combat", "%s : %s" % [pan.name,
		"percé" if ouvert else "fissuré, encore %d coup(s)" % (maximum - _coups[cote])])
	if ouvert:
		perce.emit()
	else:
		fissure.emit(maximum - _coups[cote])
	change.emit()
	return ouvert


## Le mur redevient entier, tout de suite. [param cote] : une moitié seulement, -1 à
## gauche du contrefort, 1 à droite.
func reparer(cote := 0) -> void:
	for lequel: int in _coups:
		if cote in [0, lequel]:
			_coups[lequel] = 0
	_refaire()
	change.emit()


## Les coups pris à gauche et à droite du contrefort.
func etat() -> Array[int]:
	return [_coups[-1], _coups[1]]


## Comme si ces coups avaient déjà été donnés : sans bruit, ni éclats.
func remettre(coups: Array) -> void:
	for i in 2:
		_coups[[-1, 1][i]] = clampi(int(coups[i]), 0, int(reglages["coups"]))
	_refaire()


## Au sol, dans l'épaisseur du mur, au milieu de la brèche de ce côté.
func milieu(cote: int) -> Vector3:
	return pan.to_global(Vector3(cote * float(reglages["centre_m"]), 0.0, 0.0))


# --- Ce qu'on voit et ce qui arrête -------------------------------------------------

func _refaire() -> void:
	for piece in _refaits:
		piece.get_parent().remove_child(piece)  # son nom est repris tout de suite
		piece.queue_free()
	_refaits.clear()
	var profils: Array[PackedVector2Array] = []
	var trous: Array[Vector2] = []  # largeurs ouvertes au sol, de gauche à droite
	if not _arche.is_empty():
		var demi: float = _arche["ouverture"].x / 2.0
		trous.append(Vector2(_arche["x"] - demi, _arche["x"] + demi))
	for cote: int in [-1, 1]:
		if _coups[cote] == 0:
			continue
		var part: float = float(_coups[cote]) / int(reglages["coups"])
		var profil := _profil(cote, part)
		profils.append(profil)
		_poser(_tranche(profil))
		_poser(_pierres_arrachees(profil))
		if part < 1.0:
			_poser(_fissures(cote, part))
		else:
			var centre: float = cote * float(reglages["centre_m"])
			var demi: float = float(reglages["largeur_m"]) / 2.0
			trous.append(Vector2(centre - demi, centre + demi))
			_poser(_gravats(cote))
	for maille: MeshInstance3D in _morceaux:
		_tailler(maille, _morceaux[maille], profils)
	trous.sort()
	_ouvrir_les_collisions(trous)
	ouvrir_les_chemins()


# Retire d'un modèle du pan l'arche et les entailles qui le touchent.
func _tailler(maille: MeshInstance3D, entier: Mesh, profils: Array[PackedVector2Array]) -> void:
	var vers := maille.global_transform.affine_inverse() * pan.global_transform
	var ici := vers.affine_inverse() * entier.get_aabb()
	var volumes: Array[Array] = []
	if _arche.get("a_percer", false):
		volumes.append(Arche.volume(_arche["x"], _arche["ouverture"], vers))
	for profil in profils:
		var xs := Array(profil).map(func(p: Vector2) -> float: return p.x)
		if ici.end.x > xs.min() and ici.position.x < xs.max():
			volumes.append_array(_volumes(profil, vers))
	if volumes.is_empty():
		maille.mesh = entier
		return
	maille.mesh = Decoupe.retirer(entier, volumes)
	for s in entier.get_surface_count():
		if maille.get_surface_override_material(s) == null:  # sinon, une matière déjà choisie pour lui
			maille.set_surface_override_material(s, entier.surface_get_material(s))


func _poser(piece: Node3D) -> void:
	add_child(piece)
	_refaits.append(piece)


## Le bord de l'entaille, de gauche à droite : x le long du pan, y en hauteur.
## [param part] : 1 quand elle atteint le sol.
func _profil(cote: int, part: float) -> PackedVector2Array:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash([pan.name, cote])
	var haut := taille_courtine().y
	var centre: float = cote * float(reglages["centre_m"])
	var demi: float = float(reglages["largeur_m"]) / 2.0
	var bord := demi * (0.35 + 0.65 * part) if part < 1.0 else demi + 0.7
	var fond := haut * (1.0 - 0.75 * part) if part < 1.0 else -0.5
	var points := PackedVector2Array([Vector2(centre - bord, haut)])
	if part >= 1.0:
		# Jusqu'au sol sur toute la largeur du passage, les côtés en dents.
		for hauteur: float in [0.62, 0.3, -0.1]:
			points.append(Vector2(centre - demi - 0.7 * maxf(hauteur, 0.0) + hasard.randf_range(-0.12, 0.0), haut * hauteur))
		for hauteur: float in [-0.1, 0.34, 0.7]:
			points.append(Vector2(centre + demi + 0.7 * maxf(hauteur, 0.0) + hasard.randf_range(0.0, 0.12), haut * hauteur))
	else:
		var pas := 6
		for i in range(1, pas):
			var t := float(i) / pas * 2.0 - 1.0
			var y := lerpf(fond, haut, absf(t)) + hasard.randf_range(-0.35, 0.35)
			points.append(Vector2(centre + t * bord + hasard.randf_range(-0.12, 0.12), clampf(y, 0.6, haut - 0.1)))
	points.append(Vector2(centre + bord, haut))
	return points


## Longueur, hauteur et épaisseur de la courtine.
func taille_courtine() -> Vector3:
	return (_courtine.shape as BoxShape3D).size


# De l'axe du mur à une face, à cette hauteur.
func _demi_epaisseur(hauteur: float) -> float:
	var profil: PackedVector2Array = pan.get_meta(PROFIL, PackedVector2Array())
	if profil.is_empty():
		return taille_courtine().z / 2.0
	for i in range(1, profil.size()):
		if hauteur < profil[i].x:
			return remap(maxf(hauteur, profil[0].x), profil[i - 1].x, profil[i].x, profil[i - 1].y, profil[i].y)
	return profil[-1].y


# Le bord de l'entaille, avec un point de plus là où l'épaisseur du mur change.
func _suivre_l_epaisseur(bord: PackedVector2Array) -> PackedVector2Array:
	var points := PackedVector2Array([bord[0]])
	for i in range(1, bord.size()):
		var parts: Array[float] = []
		for cran in pan.get_meta(PROFIL, PackedVector2Array()) as PackedVector2Array:
			var part := inverse_lerp(bord[i - 1].y, bord[i].y, cran.x)
			if part > 0.0 and part < 1.0:
				parts.append(part)
		parts.sort()
		for part in parts:
			points.append(bord[i - 1].lerp(bord[i], part))
		points.append(bord[i])
	return points


func _volumes(profil: PackedVector2Array, vers: Transform3D) -> Array[Array]:
	var volumes: Array[Array] = []
	var haut := taille_courtine().y + AU_DESSUS
	var epaisseur := maxf(_demi_epaisseur(0.0), _demi_epaisseur(haut)) + 0.4
	for i in profil.size() - 1:
		var a := profil[i]
		var b := profil[i + 1]
		volumes.append(Decoupe.prisme(PackedVector3Array([Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0),
			Vector3(b.x, haut, 0), Vector3(a.x, haut, 0)]), Vector3.BACK, -epaisseur, epaisseur, vers))
	return volumes


# Le modèle est creux : la pierre se voit dans l'épaisseur de l'entaille.
func _tranche(bord: PackedVector2Array) -> MeshInstance3D:
	var profil := _suivre_l_epaisseur(bord)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profil.size() - 1:
		var a := profil[i]
		var b := profil[i + 1]
		var za := _demi_epaisseur(a.y)
		var zb := _demi_epaisseur(b.y)
		var normale := Vector3(a.y - b.y, b.x - a.x, 0).normalized()
		for p: Vector3 in [Vector3(a.x, a.y, za), Vector3(a.x, a.y, -za), Vector3(b.x, b.y, -zb),
				Vector3(a.x, a.y, za), Vector3(b.x, b.y, -zb), Vector3(b.x, b.y, zb)]:
			st.set_normal(normale)
			st.add_vertex(p)
	var piece := MeshInstance3D.new()
	piece.name = "Tranche"
	piece.mesh = st.commit()
	piece.material_override = _pierre(0.12)
	return piece


# La pierre du mur, image comprise, plus claire de [param de_plus] : une cassure
# fraîche. Une teinte peut dépasser 1 (ambiance_matieres.gd) : on la multiplie.
func _pierre(de_plus: float) -> BaseMaterial3D:
	var modele := _entier.surface_get_material(0) as BaseMaterial3D
	var matiere: BaseMaterial3D = modele.duplicate() if modele != null else StandardMaterial3D.new()
	var teinte := matiere.albedo_color * (1.0 + de_plus)
	matiere.albedo_color = Color(teinte, 1.0)
	matiere.vertex_color_use_as_albedo = false  # ce qu'on ajoute n'a pas de couleurs par point
	if pan.has_meta(IMAGE):
		matiere.uv1_triplanar = true
		matiere.uv1_world_triplanar = true
		matiere.uv1_scale = Vector3.ONE / float(pan.get_meta(IMAGE))
	return matiere


# Des fentes qui partent du bord de l'entaille et traversent le mur : fines, brisées,
# ramifiées, d'une largeur jamais égale. La lumière du mur les éclaire aussi.
func _fissures(cote: int, part: float) -> MeshInstance3D:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash([pan.name, cote, "fissures"])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bord := _profil(cote, part)
	for i in range(1, bord.size() - 1):
		_fente(st, hasard, bord[i], _cap_de_fente(bord, i) + hasard.randf_range(-0.3, 0.3), hasard.randf_range(1.3, 3.2) * (0.6 + part),
			hasard.randf_range(0.03, 0.06), 2)
	var piece := MeshInstance3D.new()
	piece.name = "Fissures"
	piece.mesh = st.commit()
	var matiere := StandardMaterial3D.new()
	matiere.vertex_color_use_as_albedo = true
	matiere.vertex_color_is_srgb = true
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.roughness = 1.0
	matiere.metallic_specular = 0.0
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	piece.material_override = matiere
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return piece


# À gauche de l'entaille elles vont à gauche, au milieu vers le bas.
func _cap_de_fente(bord: PackedVector2Array, i: int) -> float:
	return lerpf(-PI * 0.95, -PI * 0.05, float(i) / (bord.size() - 1))


# Une fente et ses branches. [param large] : au départ, en mètres ; elle s'affine jusqu'au bout.
func _fente(st: SurfaceTool, hasard: RandomNumberGenerator, depart: Vector2, angle: float,
		longueur: float, large: float, branches: int) -> void:
	var centre: float = signf(depart.x) * float(reglages["centre_m"])
	var points := PackedVector2Array([depart])
	var largeurs := PackedFloat32Array([large])
	var fait := 0.0
	var cap := angle
	while fait < longueur:
		var pas := hasard.randf_range(0.07, 0.24)
		# Elle zigzague autour de sa direction, comme une pierre qui cède grain par grain.
		cap = lerpf(cap, angle, 0.5) + hasard.randf_range(-0.75, 0.75)
		var suite := points[-1] + Vector2(cos(cap), sin(cap)) * pas
		if suite.y < 0.05 or absf(suite.x - centre) > 3.5:
			break
		fait += pas
		points.append(suite)
		largeurs.append(maxf(large * (1.0 - fait / longueur) * hasard.randf_range(0.45, 1.3), 0.004))
		if branches > 0 and hasard.randf() < 0.16:
			var cote_branche := 1.0 if hasard.randf() < 0.5 else -1.0
			_fente(st, hasard, suite, cap + cote_branche * hasard.randf_range(0.5, 1.1),
				(longueur - fait) * hasard.randf_range(0.3, 0.7), largeurs[-1] * 0.7, branches - 1)
	if points.size() < 2:
		return
	# D'abord la pierre abîmée autour, puis l'arête éclatée du dessus, puis le creux.
	var efface := Color(FISSURE, 0.0)
	_ruban(st, points, largeurs, [-1.7, 0.0, 1.7], [efface, Color(FISSURE, 0.45), efface])
	_ruban(st, points, largeurs, [0.4, 1.0], [Color(ARETE, 0.6), Color(ARETE, 0.2)])
	var pente := Color(FISSURE.lightened(0.16), 0.75)  # ses bords descendent vers le fond
	_ruban(st, points, largeurs, [-0.55, 0.0, 0.55], [pente, Color(FISSURE, 0.95), pente])


# Un ruban le long de la fente, sur les deux faces du mur. [param crans] : ses lignes, en
# largeurs de fente, du bas vers le haut du mur ; [param couleurs] : une par ligne.
func _ruban(st: SurfaceTool, points: PackedVector2Array, largeurs: PackedFloat32Array,
		crans: Array[float], couleurs: Array[Color]) -> void:
	var vers_le_haut := 1.0 if (points[-1] - points[0]).orthogonal().y >= 0.0 else -1.0
	var lignes: Array[PackedVector3Array] = []
	for k in points.size():
		var travers := (points[mini(k + 1, points.size() - 1)] - points[maxi(k - 1, 0)]).orthogonal().normalized()
		var ligne := PackedVector3Array()
		for cran in crans:
			var p := points[k] + travers * vers_le_haut * largeurs[k] * cran * _ebreche(points[k], cran)
			ligne.append(Vector3(p.x, p.y, _demi_epaisseur(p.y) + 0.02))
		lignes.append(ligne)
	for face: float in [1.0, -1.0]:
		st.set_normal(Vector3(0, 0, face))
		for k in points.size() - 1:
			for b in crans.size() - 1:
				for coin: Vector2i in [Vector2i(0, b), Vector2i(0, b + 1), Vector2i(1, b + 1),
						Vector2i(0, b), Vector2i(1, b + 1), Vector2i(1, b)]:
					st.set_color(couleurs[coin.y])
					st.add_vertex(lignes[k + coin.x][coin.y] * Vector3(1, 1, face))


# Aucun bord n'est droit : chaque point s'écarte plus ou moins, toujours pareil au même endroit.
static func _ebreche(point: Vector2, cran: float) -> float:
	return 0.55 + 0.9 * fposmod(sin(point.x * 91.7 + point.y * 47.3 + signf(cran) * 5.1) * 437.5, 1.0)


# Bas dans le passage, plus gros de chaque côté : rien n'y arrête les pieds.
func _gravats(cote: int) -> MultiMeshInstance3D:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash([pan.name, cote, "gravats"])
	var centre: float = cote * float(reglages["centre_m"])
	var demi: float = float(reglages["largeur_m"]) / 2.0
	var tas := MultiMesh.new()
	tas.transform_format = MultiMesh.TRANSFORM_3D
	tas.mesh = _moellon(Vector3(1.0, 0.7, 0.8))
	tas.instance_count = 90
	for i in tas.instance_count:
		var x := hasard.randf_range(-1.0, 1.0)
		var au_bord := absf(x) > 0.72
		var taille := hasard.randf_range(0.4, 1.0) if au_bord else hasard.randf_range(0.1, 0.32)
		var ou := Vector3(centre + x * (demi + 0.2), taille * 0.2, hasard.randf_range(-2.6, 2.6))
		tas.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(hasard.randf_range(-0.4, 0.4),
			hasard.randf() * TAU, hasard.randf_range(-0.4, 0.4))).scaled(Vector3.ONE * taille), ou))
	var piece := MultiMeshInstance3D.new()
	piece.name = "Gravats"
	piece.multimesh = tas
	piece.material_override = _pierre(0.06)
	return piece


# Le mur est fait de rangs de pierres : au bord de l'entaille, certaines dépassent, d'autres
# manquent. À hauteur d'homme elles dépassent peu : le passage reste celui des collisions.
func _pierres_arrachees(profil: PackedVector2Array) -> MultiMeshInstance3D:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash([pan.name, profil[0].x, "pierres arrachées"])
	var places: Array[Transform3D] = []
	for i in profil.size() - 1:
		var a := profil[i]
		var b := profil[i + 1]
		var vers_le_vide := Vector2(a.y - b.y, b.x - a.x).normalized()
		var fait := 0.0
		while fait < a.distance_to(b):
			var ici := a.move_toward(b, fait)
			fait += hasard.randf_range(0.3, 0.48)
			if ici.y < 0.1:
				continue
			var sort := 0.12 if ici.y < 2.4 else 0.42
			var demi := _demi_epaisseur(ici.y)
			var z := -demi
			while z < demi - 0.15:
				var taille := Vector3(hasard.randf_range(0.5, 1.0), hasard.randf_range(0.28, 0.46), hasard.randf_range(0.45, 0.85))
				taille.z = minf(taille.z, demi - z)
				var milieu_z := z + taille.z / 2.0
				z += taille.z
				if hasard.randf() < 0.22:
					continue  # celle-là est tombée
				var demi_pierre := absf(vers_le_vide.x) * taille.x / 2.0 + absf(vers_le_vide.y) * taille.y / 2.0
				var ou := ici + vers_le_vide * (hasard.randf_range(0.02, sort) - demi_pierre)
				places.append(Transform3D(Basis.from_euler(Vector3(hasard.randf_range(-0.06, 0.06),
					hasard.randf_range(-0.12, 0.12), hasard.randf_range(-0.09, 0.09))) * Basis.from_scale(taille),
					Vector3(ou.x, ou.y, milieu_z)))
	var rangs := MultiMesh.new()
	rangs.transform_format = MultiMesh.TRANSFORM_3D
	rangs.mesh = _moellon(Vector3.ONE)
	rangs.instance_count = places.size()
	for i in places.size():
		rangs.set_instance_transform(i, places[i])
	var piece := MultiMeshInstance3D.new()
	piece.name = "PierresArrachees"
	piece.multimesh = rangs
	piece.material_override = _pierre(0.06)
	return piece


# Une pierre mal équarrie : huit coins de travers et des faces planes.
func _moellon(taille: Vector3) -> ArrayMesh:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 7
	var coins: Array[Vector3] = []
	for i in 8:
		var coin := Vector3(-0.5 if i & 1 == 0 else 0.5, -0.5 if i & 2 == 0 else 0.5, -0.5 if i & 4 == 0 else 0.5)
		coins.append((coin - coin * Vector3(hasard.randf(), hasard.randf(), hasard.randf()) * 0.3) * taille)
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_smooth_group(-1)  # des arêtes nettes
	for face: Array in [[0, 1, 3, 2], [5, 4, 6, 7], [4, 0, 2, 6], [1, 5, 7, 3], [2, 3, 7, 6], [4, 5, 1, 0]]:
		for i: int in [0, 1, 2, 0, 2, 3]:  # dans le sens des aiguilles, vu de dehors
			outil.set_uv(Vector2(i & 1, i >> 1))
			outil.add_vertex(coins[face[i]])
	outil.generate_normals()
	outil.generate_tangents()
	return outil.commit()


# Des pierres qui sautent dans le sens du coup, et de la poussière.
func _eclats(cote: int, direction: Vector3, ouvert: bool) -> void:
	var ou := Vector3(cote * float(reglages["centre_m"]), taille_courtine().y * (0.45 if ouvert else 0.6), 0)
	var pousse := pan.global_basis.orthonormalized().inverse() * direction.normalized()
	var large: float = float(reglages["largeur_m"]) * (0.5 if ouvert else 0.25)
	var haut := taille_courtine().y
	# Un nuage qui emplit la brèche et part avec le coup, un autre qui roule au sol.
	Poussiere.souffler(self, ou, Vector3(large, haut * 0.35, 0.8), 26 if ouvert else 9, 2.6 if ouvert else 1.3, pousse * 2.5)
	if ouvert:
		Poussiere.souffler(self, Vector3(ou.x, 0.7, 0), Vector3(large, 0.3, 1.4), 18, 2.2, pousse * 1.5, 3.4)
	_pierraille(ou, Vector3(float(reglages["largeur_m"]) * (0.45 if ouvert else 0.2), haut * 0.35, 0.6),
		46 if ouvert else 16, Vector2(0.4, 1.5), pousse + Vector3.UP * 0.7, Vector2(3.0, 9.0))


## Un coup arrive dans [param duree] secondes : sur les deux faces, la poussière sort des
## pierres et des gravillons tombent. Ils ne blessent personne.
func fremir(cote: int, duree: float) -> void:
	var haut := taille_courtine().y
	var large := float(reglages["largeur_m"]) * 0.35
	for face: float in [-1.0, 1.0]:
		var ou := Vector3(cote * float(reglages["centre_m"]), haut * 0.6, face * (_demi_epaisseur(haut * 0.6) + 0.12))
		Poussiere.souffler(self, ou, Vector3(large, haut * 0.3, 0.1), 9, 0.8, Vector3.BACK * face * 0.5, duree + 1.2)
		_pierraille(ou, Vector3(large, haut * 0.3, 0.05), 22, Vector2(0.08, 0.3), Vector3(0.0, -0.4, face), Vector2(0.2, 1.2), 0.25)


# Des pierres qui partent de [param ou], repère du mur. [param tailles] et [param elan] : du
# plus petit au plus grand. [param ensemble] : 1, toutes à la fois ; 0, l'une après l'autre.
func _pierraille(ou: Vector3, demi: Vector3, combien: int, tailles: Vector2, vers: Vector3, elan: Vector2, ensemble := 0.95) -> void:
	var pierres := CPUParticles3D.new()
	var bloc := _moellon(Vector3(0.45, 0.32, 0.38))
	var pierre := _pierre(0.06)
	pierre.uv1_world_triplanar = false  # l'image tourne avec la pierre qui vole
	bloc.surface_set_material(0, pierre)
	pierres.mesh = bloc
	pierres.amount = combien
	pierres.lifetime = 1.6
	pierres.one_shot = true
	pierres.explosiveness = ensemble
	pierres.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	pierres.emission_box_extents = demi
	pierres.direction = vers
	pierres.spread = 35.0
	pierres.gravity = Vector3.DOWN * 16.0
	pierres.initial_velocity_min = elan.x
	pierres.initial_velocity_max = elan.y
	pierres.angular_velocity_min = -300.0
	pierres.angular_velocity_max = 300.0
	pierres.scale_amount_min = tailles.x
	pierres.scale_amount_max = tailles.y
	pierres.position = ou
	add_child(pierres)
	pierres.finished.connect(pierres.queue_free)
	pierres.emitting = true


# La courtine devient autant de blocs qu'il en reste.
func _ouvrir_les_collisions(trous: Array[Vector2]) -> void:
	_courtine.disabled = not trous.is_empty()
	if trous.is_empty():
		return
	var taille := taille_courtine()
	var debut := -taille.x / 2.0
	for trou: Vector2 in trous + [Vector2(taille.x / 2.0, taille.x / 2.0)]:
		_bloc(Vector3((debut + trou.x) / 2.0, taille.y / 2.0, 0), Vector3(trou.x - debut, taille.y, taille.z))
		debut = trou.y
	if not _arche.is_empty():
		var ouverture: Vector2 = _arche["ouverture"]
		_bloc(Vector3(_arche["x"], (ouverture.y + taille.y) / 2.0, 0), Vector3(ouverture.x, taille.y - ouverture.y, taille.z))


func _bloc(centre: Vector3, taille: Vector3) -> void:
	var bloc := BoxShape3D.new()
	bloc.size = taille
	var forme := CollisionShape3D.new()
	forme.shape = bloc
	forme.position = centre
	pan.add_child(forme)
	_refaits.append(forme)


## Pour les ennemis ordinaires et pour les gros. Une carte des chemins qui vient de
## naître l'appelle aussi (navigation_ennemis.gd).
func ouvrir_les_chemins() -> void:
	var face := pan.global_basis * Vector3(0, 0, taille_courtine().z / 2.0)
	var bord := pan.global_basis * Vector3(float(reglages["largeur_m"]) / 2.0, 0, 0)
	for navigation: Node in get_tree().get_nodes_in_group(Navigation.GROUPE):
		for cote: int in _coups:
			var cle := "%s %d" % [pan.get_path(), cote]
			if _coups[cote] >= int(reglages["coups"]):
				navigation.ouvrir_passage(cle, milieu(cote), face, bord)
			else:
				navigation.fermer_passage(cle)
