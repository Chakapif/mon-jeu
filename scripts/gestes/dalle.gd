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

## Augmente à chaque effacement : pour qui garde un calcul sur ce sol.
var changements := 0

## Des zones où rien ne tombe jamais.
var protegees: Array = []

var _cases := {}         # Vector2i -> Array[PackedVector3Array]
var _images := {}        # Vector2i -> MeshInstance3D
var _formes := {}        # Vector2i -> ses formes de collision (shape owner)
var _cachees := {}       # Vector2i -> true
var _matieres := {}      # Color -> matière
var _creer_la_matiere := _pierre  # Color -> une matière neuve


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
		_matieres[couleur] = _creer_la_matiere.call(couleur)
	_images[case].material_override = _matieres[couleur]


func _pierre(couleur: Color) -> Material:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = couleur
	matiere.roughness = 1.0
	return matiere


## Une autre allure. [param creer] : reçoit la couleur d'une case, rend sa matière.
func changer_de_matiere(creer: Callable) -> void:
	_creer_la_matiere = creer
	_matieres.clear()
	for case: Vector2i in _cases:
		peindre(case, teintes[posmod(case.x + case.y, teintes.size())])


# --- Ce qu'une attaque de zone casse -------------------------------------------
# Les attaques ne connaissent que ces trois fonctions, et a_du_sol() : pour casser le sol
# autrement, en morceaux irréguliers par exemple, c'est ici que tout change.

## Vrai si une de ces zones frappe ce point (repère de la dalle, hauteur ignorée).
func frappe(zones: Array, point: Vector3) -> bool:
	var ici := point * Vector3(1, 0, 1)
	return zones.any(func(zone: Array) -> bool:
		return zone.all(func(bord: Plane) -> bool: return not bord.is_point_over(ici)))


## Le sol que ces zones frappent, en morceaux à peindre pendant l'annonce.
func morceaux_frappes(zones: Array, tiennent := []) -> Array:
	var tous := []
	for zone: Array[Plane] in zones:
		tous.append_array(dans_la_zone(zone, tiennent))
	return tous


## Ce sol tombe, pour de bon, sauf dans les zones de [param tiennent] et les « protegees ».
## Renvoie la surface effacée, en m².
func casser(zones: Array, tiennent := []) -> float:
	faire_tomber(morceaux_frappes(zones, tiennent + protegees))
	return garder(restes_sans(zones, tiennent))


# --- La découpe ------------------------------------------------------------------

## Efface la zone. Renvoie la surface effacée, en m².
func effacer(zone: Array[Plane]) -> float:
	return garder(restes_sans([zone]))


## Ce qui resterait si ces zones s'effaçaient : case touchée -> ses morceaux.
## [param tiennent] : des zones où le sol tient quand même, en plus des « protegees ».
func restes_sans(zones: Array, tiennent := []) -> Dictionary:
	var tous := {}
	var solides := protegees + tiennent
	for zone: Array[Plane] in zones:
		for case: Vector2i in _cases:
			var centre := milieu(case)
			if not zone.any(func(bord: Plane) -> bool: return bord.distance_to(centre) > taille_case * 0.71):
				_couper_la_case(tous, case, zone, solides)
	return tous


## Ce que cet écran (Camera3D.get_frustum()) montre de la dalle, en zone.
func zone_vue(ecran: Array) -> Array[Plane]:
	var zone: Array[Plane] = []
	for bord: Plane in ecran:
		var ici := global_transform.affine_inverse() * bord
		var a_plat := ici.normal * Vector3(1, 0, 1)
		if a_plat.length() > 0.001:
			zone.append(Plane(a_plat / a_plat.length(), ici.d / a_plat.length()))
		elif ici.d < 0.0:  # l'écran, bien à plat, passe à côté de la dalle
			return [Plane(Vector3.RIGHT, -10000.0)]
	return zone


## Ces morceaux se détachent et tombent en tournant ; seule leur image tombe.
func faire_tomber(morceaux: Array, duree := 1.6) -> void:
	var par_case := {}
	for morceau: PackedVector3Array in morceaux:
		var milieu_du_morceau := Vector3.ZERO
		for point in morceau:
			milieu_du_morceau += point / morceau.size()
		var case := case_de(milieu_du_morceau)
		par_case[case] = par_case.get(case, []) + [morceau]
	for case: Vector2i in par_case:
		if not _images.has(case):
			continue
		var bloc := MeshInstance3D.new()
		bloc.mesh = _bloc(par_case[case])
		bloc.material_override = _images[case].material_override
		bloc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bloc)
		var depart := bloc.global_transform
		var pivot := to_global(milieu(case))
		var axe := Vector3(randf_range(-1, 1), 0.2, randf_range(-1, 1)).normalized()
		var tour := randf_range(0.6, 1.6)
		var retard := randf_range(0.0, 0.25)
		var chute := bloc.create_tween()
		chute.tween_method(func(temps: float) -> void:
			var bouge := Transform3D(Basis(axe, tour * temps), Vector3.DOWN * 9.0 * temps * temps)
			bloc.global_transform = Transform3D(Basis.IDENTITY, pivot) * bouge * Transform3D(Basis.IDENTITY, -pivot) * depart,
			0.0, duree, duree).set_delay(retard)
		chute.tween_callback(bloc.queue_free)


## Ne laisse que ces morceaux dans ces cases. Renvoie la surface effacée, en m².
func garder(restes: Dictionary) -> float:
	var avant := surface()
	changements += 1
	for case: Vector2i in restes:
		_cases[case] = restes[case]
		_refaire(case)
	return avant - surface()


func morceaux_de(case: Vector2i) -> Array:
	return _cases.get(case, [])


func _couper_la_case(tous: Dictionary, case: Vector2i, zone: Array[Plane], solides: Array) -> void:
	var restes := []
	var touche := false
	for morceau: PackedVector3Array in tous.get(case, _cases[case]):
		var dedans := couper(morceau, zone)
		var retenus := []
		if aire(dedans) <= MORCEAU_MIN or _retirer(dedans, solides, retenus).is_empty():
			restes.append(morceau)
			continue
		touche = true
		restes.append_array(retenus)
		restes.append_array(_autour(morceau, zone))
	if touche:
		tous[case] = restes


# Ce qui dépasse de chaque bord de la zone, l'un après l'autre.
static func _autour(morceau: PackedVector3Array, zone: Array) -> Array:
	var restes := []
	for bord: Plane in zone:
		var dehors := couper(morceau, [-bord])
		if aire(dehors) > MORCEAU_MIN:
			restes.append(dehors)
		morceau = couper(morceau, [bord])
	return restes


# Ce qui tombe de ce morceau, sans ce que les zones [param solides] retiennent.
static func _retirer(morceau: PackedVector3Array, solides: Array, retenus: Array) -> Array:
	var tombent := [morceau]
	for zone: Array in solides:
		var encore := []
		for sien: PackedVector3Array in tombent:
			var retenu := couper(sien, zone)
			if aire(retenu) <= MORCEAU_MIN:
				encore.append(sien)
				continue
			retenus.append(retenu)
			encore.append_array(_autour(sien, zone))
		tombent = encore
	return tombent


## Vrai s'il y a du sol sous ce point (repère de la dalle, hauteur ignorée).
func porte(point: Vector3) -> bool:
	return not _cachees.has(case_de(point)) and a_du_sol(point)


## La même chose, cases cachées comprises : elles vont revenir.
func a_du_sol(point: Vector3) -> bool:
	for morceau: PackedVector3Array in _cases.get(case_de(point), []):
		if Geometry2D.is_point_in_polygon(Vector2(point.x, point.z), a_plat(morceau)):
			return true
	return false


func surface() -> float:
	var total := 0.0
	for case in _cases:
		for morceau in _cases[case]:
			total += aire(morceau)
	return total


## Les morceaux de sol qui sont dans la zone. [param tiennent] : des zones à ne pas compter.
func dans_la_zone(zone: Array[Plane], tiennent := []) -> Array:
	var trouves := []
	for case in _cases:
		for morceau in _cases[case]:
			var dedans := couper(morceau, zone)
			if aire(dedans) > MORCEAU_MIN:
				trouves.append_array(_retirer(dedans, tiennent, []))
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


## Les mêmes, en une image plate à cette hauteur.
func nappe_en_face_de(autre: Node3D, hauteur_m: float) -> ArrayMesh:
	return nappe(en_face_de(autre), hauteur_m)


## Le milieu de chaque case qui a encore du sol à cet endroit.
func places() -> Array:
	return _cases.keys().map(milieu).filter(porte)


# --- Cacher sans effacer ------------------------------------------------------

## Seules restent les cases à l'écran ([param ecran] : Camera3D.get_frustum()). Tourner
## sur place ne fait pas tomber : la case déjà sous les [param pieds] (dans le monde)
## reste aussi. Celle où l'on arrive sans la regarder, elle, n'est pas là.
func ne_montrer_que(ecran: Array, pieds: Array) -> void:
	var rayon := taille_case * 0.75  # la case entière, coins compris
	var sous := pieds.map(func(point: Vector3) -> Vector2i: return case_de(to_local(point)))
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


func montree(case: Vector2i) -> bool:
	return not _cachees.has(case)


func _montrer(case: Vector2i, oui: bool) -> void:
	if oui:
		_cachees.erase(case)
	else:
		_cachees[case] = true
	_images[case].visible = oui
	shape_owner_set_disabled(_formes[case], not oui)


## Toutes les cases s'envolent en tournant, poussées depuis [param centre] (dans le monde) ;
## les plus proches partent d'abord. Seule l'image part : on marche encore sur la dalle.
func voler_en_eclats(centre: Vector3, duree: float) -> void:
	var ici := to_local(centre)
	for case: Vector2i in _images:
		var image: MeshInstance3D = _images[case]
		var place := milieu(case)
		var vers := place - ici
		var elan := (vers.normalized() + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.4) * randf_range(20.0, 45.0)
		var axe := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1.1)).normalized()
		var tours := randf_range(2.0, 6.0)
		var retard := minf(vers.length() / 60.0, 0.5) * duree
		create_tween().tween_method(func(avance: float) -> void:
			image.transform = Transform3D(Basis(axe, tours * avance), place + elan * avance) * Transform3D(Basis.IDENTITY, -place),
			0.0, 1.0, duree - retard).set_delay(retard).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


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


## La case sous ce point (repère de la dalle).
func case_de(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / taille_case), floori(point.z / taille_case))


func _cases_sous(polygone: PackedVector3Array) -> Array:
	var petit := polygone[0]
	var grand := polygone[0]
	for point in polygone:
		petit = petit.min(point)
		grand = grand.max(point)
	var marge := Vector3(0.01, 0.0, 0.01)
	var de := case_de(petit + marge)
	var a := case_de(grand - marge)
	var trouvees := []
	for x in range(de.x, a.x + 1):
		for z in range(de.y, a.y + 1):
			trouvees.append(Vector2i(x, z))
	return trouvees


static func a_plat(polygone: PackedVector3Array) -> PackedVector2Array:
	var plat := PackedVector2Array()
	for point in polygone:
		plat.append(Vector2(point.x, point.z))
	return plat


# --- Image et collision -------------------------------------------------------

func _refaire(case: Vector2i) -> void:
	shape_owner_clear_shapes(_formes[case])
	var bas := Vector3.DOWN * epaisseur
	for morceau: PackedVector3Array in _cases[case]:
		var points := morceau.duplicate()
		for point in morceau:
			points.append(point + bas)
		var forme := ConvexPolygonShape3D.new()
		forme.points = points
		shape_owner_add_shape(_formes[case], forme)
	_images[case].mesh = _bloc(_cases[case])


# Ces morceaux, avec leur épaisseur.
func _bloc(morceaux: Array) -> ArrayMesh:
	var sommets := PackedVector3Array()
	var bas := Vector3.DOWN * epaisseur
	for morceau: PackedVector3Array in morceaux:
		_eventail(sommets, morceau, 0.0, true)
		_eventail(sommets, morceau, -epaisseur, false)
		var direct := _sens(morceau) > 0.0
		for i in morceau.size():
			var a := morceau[i]
			var b := morceau[(i + 1) % morceau.size()]
			# Vu de dehors, dans le sens des aiguilles d'une montre.
			sommets.append_array([a, a + bas, b, b, a + bas, b + bas] if direct
				else [a, b, a + bas, b, b + bas, a + bas])
	return _maillage(sommets)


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
