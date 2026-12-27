extends StaticBody3D
## =============================================================================
## dalle.gd — Une dalle de sol qu'on efface morceau par morceau
## =============================================================================
## La dalle est faite de polygones convexes à plat, rangés par cases. On marche
## dessus à y = 0, dans son propre repère : quand elle tourne ou se retourne, ses
## trous tournent avec elle.
##
## effacer() coupe les polygones au ras de la zone (Geometry3D.clip_polygon) : le trou
## a exactement la forme annoncée, et chaque reste est encore convexe, donc sert tel
## quel à l'image et à la collision. GridMap, le standard, ne saurait effacer que des
## cases entières.
## ne_montrer_que() cache des cases sans rien effacer : elles reviennent intactes.
##
## Une « zone » est une liste de plans verticaux tournés vers l'extérieur.

const MORCEAU_MIN := 0.05  # m² : en dessous, un reste est oublié
const COTES_DU_DISQUE := 48

var epaisseur := 1.0
var taille_case := 5.0
var teintes: Array[Color] = [Color(0.3, 0.29, 0.36), Color(0.35, 0.34, 0.42)]

var _cases := {}         # Vector2i -> Array[PackedVector3Array]
var _images := {}        # Vector2i -> MeshInstance3D
var _formes := {}        # Vector2i -> ses formes de collision (shape owner)
var _cachees := {}       # Vector2i -> true
var _matieres := {}      # Color -> matière


## Un disque. [param plan] : lignes de « # » (sol) et « . » (vide), étalées sur toute
## la dalle ; vide, la dalle est entière.
func remplir(rayon: float, plan: Array = []) -> void:
	var contour := PackedVector3Array()
	for i in COTES_DU_DISQUE:
		contour.append(Vector3(rayon, 0.0, 0.0).rotated(Vector3.UP, -TAU * i / COTES_DU_DISQUE))
	var moitie := ceili(rayon / taille_case)
	for x in range(-moitie, moitie):
		for z in range(-moitie, moitie):
			var case := Vector2i(x, z)
			if not plan.is_empty() and not _dans_le_plan(milieu(case), rayon, plan):
				continue
			var morceau := couper(contour, rectangle(milieu(case), Vector3.BACK, taille_case, taille_case))
			if aire(morceau) > MORCEAU_MIN:
				_creer_la_case(case, morceau)


func _creer_la_case(case: Vector2i, morceau: PackedVector3Array) -> void:
	_cases[case] = [morceau]
	_formes[case] = create_shape_owner(self)
	var image := MeshInstance3D.new()
	image.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(image)
	_images[case] = image
	peindre(case, teintes[posmod(case.x + case.y, teintes.size())])
	_refaire(case)


func _dans_le_plan(centre: Vector3, rayon: float, plan: Array) -> bool:
	var ligne := clampi(int((centre.z + rayon) / (2.0 * rayon) * plan.size()), 0, plan.size() - 1)
	var texte: String = plan[ligne]
	return texte[clampi(int((centre.x + rayon) / (2.0 * rayon) * texte.length()), 0, texte.length() - 1)] == "#"


func cases() -> Array:
	return _cases.keys()


func milieu(case: Vector2i) -> Vector3:
	return Vector3((case.x + 0.5) * taille_case, 0.0, (case.y + 0.5) * taille_case)


func peindre(case: Vector2i, couleur: Color) -> void:
	if not _matieres.has(couleur):
		var matiere := StandardMaterial3D.new()
		matiere.albedo_color = couleur
		matiere.roughness = 1.0
		_matieres[couleur] = matiere
	_images[case].material_override = _matieres[couleur]


## Efface la zone. Renvoie la surface effacée, en m².
func effacer(zone: Array[Plane]) -> float:
	var efface := 0.0
	for case: Vector2i in _cases:
		var restes := []
		var touche := false
		for morceau: PackedVector3Array in _cases[case]:
			var dedans := couper(morceau, zone)
			if aire(dedans) <= MORCEAU_MIN:
				restes.append(morceau)
				continue
			touche = true
			efface += aire(dedans)
			# Ce qui dépasse de chaque bord de la zone, l'un après l'autre.
			dedans = morceau
			for bord in zone:
				var dehors := couper(dedans, [-bord])
				if aire(dehors) > MORCEAU_MIN:
					restes.append(dehors)
				dedans = couper(dedans, [bord])
		if touche:
			_cases[case] = restes
			_refaire(case)
	return efface


## Vrai s'il y a du sol sous ce point (repère de la dalle, hauteur ignorée).
func porte(point: Vector3) -> bool:
	var case := _case_de(point)
	if _cachees.has(case):
		return false
	for morceau: PackedVector3Array in _cases.get(case, []):
		if Geometry2D.is_point_in_polygon(Vector2(point.x, point.z), _a_plat(morceau)):
			return true
	return false


func surface() -> float:
	var total := 0.0
	for case in _cases:
		for morceau in _cases[case]:
			total += aire(morceau)
	return total


## Les morceaux de sol qui sont dans la zone.
func dans_la_zone(zone: Array[Plane]) -> Array:
	var trouves := []
	for case in _cases:
		for morceau in _cases[case]:
			var dedans := couper(morceau, zone)
			if aire(dedans) > MORCEAU_MIN:
				trouves.append(dedans)
	return trouves


## Les morceaux de cette dalle qui ont du sol de [param autre] en face d'eux.
func en_face_de(autre: Node3D) -> Array:
	var vers_moi: Transform3D = global_transform.affine_inverse() * autre.global_transform
	var trouves := []
	for case in autre._cases:
		for sien: PackedVector3Array in autre._cases[case]:
			var ici := PackedVector3Array()
			for point in sien:
				ici.append((vers_moi * point) * Vector3(1, 0, 1))
			var zone := contour_en_zone(ici)
			for voisine in _cases_sous(ici):
				for morceau in _cases.get(voisine, []):
					var commun := couper(morceau, zone)
					if aire(commun) > MORCEAU_MIN:
						trouves.append(commun)
	return trouves


## Le milieu de chaque case qui a encore du sol à cet endroit.
func places() -> Array:
	return _cases.keys().map(milieu).filter(porte)


# --- Cacher sans effacer ------------------------------------------------------

## Seules restent les cases à l'écran ([param ecran] : Camera3D.get_frustum()). Tourner
## sur place ne fait pas tomber : la case déjà sous les [param pieds] (dans le monde)
## reste aussi. Celle où l'on arrive sans la regarder, elle, n'est pas là.
func ne_montrer_que(ecran: Array, pieds: Array) -> void:
	var rayon := taille_case * 0.75  # la case entière, coins compris
	var sous := pieds.map(func(point: Vector3) -> Vector2i: return _case_de(to_local(point)))
	for case: Vector2i in _cases:
		var centre := to_global(milieu(case))
		var vue := ecran.all(func(bord: Plane) -> bool: return bord.distance_to(centre) < rayon)
		if vue == _cachees.has(case) and (vue or case not in sous):
			_montrer(case, vue)


## Cache tout ce qui est à moins de [param rayon] de ce point du monde.
func cacher_autour(point: Vector3, rayon: float) -> void:
	var ici := to_local(point) * Vector3(1, 0, 1)
	for case: Vector2i in _cases:
		if milieu(case).distance_to(ici) <= rayon:
			_montrer(case, false)


func tout_montrer() -> void:
	for case in _cachees.keys():
		_montrer(case, true)


func nombre_de_cases_montrees() -> int:
	return _cases.size() - _cachees.size()


func _montrer(case: Vector2i, oui: bool) -> void:
	if oui:
		_cachees.erase(case)
	else:
		_cachees[case] = true
	_images[case].visible = oui
	shape_owner_set_disabled(_formes[case], not oui)


# --- Polygones ----------------------------------------------------------------

## Rectangle à plat, [param largeur] en travers de [param sens], [param longueur] le long.
static func rectangle(centre: Vector3, sens: Vector3, largeur: float, longueur: float) -> Array[Plane]:
	var long := (sens * Vector3(1, 0, 1)).normalized()
	var travers := long.cross(Vector3.UP)
	return [
		Plane(long, centre + long * longueur / 2.0), Plane(-long, centre - long * longueur / 2.0),
		Plane(travers, centre + travers * largeur / 2.0), Plane(-travers, centre - travers * largeur / 2.0)]


## Le polygone, comme zone.
static func contour_en_zone(polygone: PackedVector3Array) -> Array[Plane]:
	var zone: Array[Plane] = []
	var centre := Vector3.ZERO
	for point in polygone:
		centre += point / polygone.size()
	for i in polygone.size():
		var bord := polygone[(i + 1) % polygone.size()] - polygone[i]
		if bord.length_squared() < 0.000001:
			continue
		var plan := Plane(bord.cross(Vector3.UP).normalized(), polygone[i])
		zone.append(-plan if plan.is_point_over(centre) else plan)
	return zone


static func couper(polygone: PackedVector3Array, zone: Array) -> PackedVector3Array:
	for bord in zone:
		if polygone.size() < 3:
			return PackedVector3Array()
		polygone = Geometry3D.clip_polygon(polygone, bord)
	return polygone


static func aire(polygone: PackedVector3Array) -> float:
	return absf(_sens(polygone)) / 2.0


## Une image plate de ces morceaux, à [param hauteur] au-dessus du sol.
static func nappe(morceaux: Array, hauteur: float) -> ArrayMesh:
	var sommets := PackedVector3Array()
	for morceau in morceaux:
		_eventail(sommets, morceau, hauteur, true)
	return _maillage(sommets)


func _case_de(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / taille_case), floori(point.z / taille_case))


func _cases_sous(polygone: PackedVector3Array) -> Array:
	var petit := polygone[0]
	var grand := polygone[0]
	for point in polygone:
		petit = petit.min(point)
		grand = grand.max(point)
	var marge := Vector3(0.01, 0.0, 0.01)
	var de := _case_de(petit + marge)
	var a := _case_de(grand - marge)
	var trouvees := []
	for x in range(de.x, a.x + 1):
		for z in range(de.y, a.y + 1):
			trouvees.append(Vector2i(x, z))
	return trouvees


static func _a_plat(polygone: PackedVector3Array) -> PackedVector2Array:
	var plat := PackedVector2Array()
	for point in polygone:
		plat.append(Vector2(point.x, point.z))
	return plat


# --- Image et collision -------------------------------------------------------

func _refaire(case: Vector2i) -> void:
	shape_owner_clear_shapes(_formes[case])
	var sommets := PackedVector3Array()
	var bas := Vector3.DOWN * epaisseur
	for morceau: PackedVector3Array in _cases[case]:
		var points := morceau.duplicate()
		for point in morceau:
			points.append(point + bas)
		var forme := ConvexPolygonShape3D.new()
		forme.points = points
		shape_owner_add_shape(_formes[case], forme)
		_eventail(sommets, morceau, 0.0, true)
		_eventail(sommets, morceau, -epaisseur, false)
		var direct := _sens(morceau) > 0.0
		for i in morceau.size():
			var a := morceau[i]
			var b := morceau[(i + 1) % morceau.size()]
			# Vu de dehors, dans le sens des aiguilles d'une montre.
			sommets.append_array([a, a + bas, b, b, a + bas, b + bas] if direct
				else [a, b, a + bas, b, b + bas, a + bas])
	_images[case].mesh = _maillage(sommets)


# Deux fois l'aire, positive si le polygone tourne dans le sens direct vu d'en haut.
static func _sens(polygone: PackedVector3Array) -> float:
	var somme := 0.0
	for i in range(2, polygone.size()):
		somme += (polygone[i - 1] - polygone[0]).cross(polygone[i] - polygone[0]).y
	return somme


# Le polygone en triangles, visibles d'en haut ou d'en bas.
static func _eventail(sommets: PackedVector3Array, polygone: PackedVector3Array, y: float,
		vers_le_haut: bool) -> void:
	var haut := Vector3.UP * y
	var direct := (_sens(polygone) > 0.0) != vers_le_haut
	for i in range(2, polygone.size()):
		sommets.append(polygone[0] + haut)
		sommets.append(polygone[i - 1 if direct else i] + haut)
		sommets.append(polygone[i if direct else i - 1] + haut)


static func _maillage(sommets: PackedVector3Array) -> ArrayMesh:
	var maillage := ArrayMesh.new()
	if sommets.is_empty():
		return maillage
	var normales := PackedVector3Array()
	normales.resize(sommets.size())
	for i in range(0, sommets.size(), 3):
		# Les faces de Godot tournent dans le sens des aiguilles d'une montre.
		var normale := (sommets[i + 2] - sommets[i]).cross(sommets[i + 1] - sommets[i]).normalized()
		normales[i] = normale
		normales[i + 1] = normale
		normales[i + 2] = normale
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = sommets
	tableaux[Mesh.ARRAY_NORMAL] = normales
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	return maillage
