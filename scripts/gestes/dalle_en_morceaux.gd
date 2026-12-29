extends "res://scripts/gestes/dalle.gd"
## =============================================================================
## dalle_en_morceaux.gd — Une dalle qui casse par morceaux irréguliers
## =============================================================================
## S'utilise comme dalle.gd. Mais un morceau que touche une attaque tombe en entier : la
## cassure suit la pierre, pas la forme de l'attaque. Le découpage vient de pavage.gd ; une
## « case » est ici un morceau, Vector2i(son numéro, 0).
##
##   var plan := dalle.numeros_frappes(zones, tiennent)   # fixé à l'annonce
##   dalle.contours(plan)                                 # à allumer
##   dalle.casser_ceux(plan, zones)                       # les mêmes tombent
##
## Une seule liste dit ce qu'on voit, ce qui porte et ce qui est tombé. Le dessin est un seul
## maillage, fait une fois : « etat », une petite image, dit à la carte graphique où en est
## chaque morceau (morceaux.gdshaderinc). Rien n'est refait pendant le combat.
##
## Un groupe de morceaux qui ne touche plus la partie principale devient un îlot
## (ilot_de_dalle.gd), qui flotte d'un bloc. Un morceau sous une zone de « protegees » (le pied
## d'une arche) ne tombe jamais, et son groupe ne bouge pas.

## Ces morceaux viennent de tomber.
signal tombes(numeros: PackedInt32Array)
signal ilot_detache(ilot: Node3D)

const Pavage := preload("res://scripts/gestes/pavage.gd")
const Ilot := preload("res://scripts/gestes/ilot_de_dalle.gd")
const LARGE := 64            # de l'image « etat », comme dans morceaux.gdshaderinc
const LIGNES := 3            # par morceau, dans cette image
const ILOTS_MAX := 31        # au-delà, un groupe détaché reste où il est
const DEBOUT := -1.0
const DISPARU := 0.0         # tombé depuis longtemps : l'horloge part de DEPART
const DEPART := 10.0
const CHUTE_S := 1.8         # le temps de le perdre de vue
const PRES_DU_SOL_M := 0.35  # un corps plus haut ne pèse pas sur un îlot

## Ceux qui pèsent sur les îlots : [[corps, poids], ...]. Le héros pèse 1.
var charges: Array = []
var pavage: Pavage
## Son rang -> l'îlot.
var ilots := {}

var _reglages: Dictionary
var _reglages_des_ilots: Dictionary
var _miroir := false
# Par numéro de morceau.
var _tours: Array[PackedVector3Array] = []
var _plats: Array[PackedVector2Array] = []    # les mêmes, à plat
var _collisions: Array[ConvexPolygonShape3D] = []
var _en_face: Array[PackedInt32Array] = []   # le morceau derrière chacun de ses côtés, ou -1
var _milieux: Array[Vector3] = []
var _triangles: Array[PackedVector2Array] = []   # le milieu et deux coins, vus de dessus
var _aires := PackedFloat32Array()
var _rayons := PackedFloat32Array()
var _debout := PackedByteArray()
var _corps := PackedInt32Array()             # 0 : la partie fixe ; sinon le rang de son îlot
var _pres_de := {}                           # carreau de sol -> les morceaux qui le touchent
var _surface := 0.0
var _loin_du_milieu := 0.0                   # jusqu'où va la dalle
var _sous_une_arche := {}
var _allumes := {}
var _arches_vues := -1
var _dessin := MeshInstance3D.new()
var _matiere: ShaderMaterial
var _suivent: Array[ShaderMaterial] = []
var _etat: Image
var _etat_vu := ImageTexture.new()
var _places: Image
var _places_vues := ImageTexture.new()
var _etat_change := false
var _horloge := DEPART
var _fin_des_chutes := 0.0


## [param reglages] : ceux de pavage.gd. [param miroir] : la dalle d'en face, retournée, dont
## chaque morceau est juste en face du même numéro.
func _init(reglages := {}, reglages_des_ilots := {}, miroir := false) -> void:
	_reglages = reglages
	_reglages_des_ilots = reglages_des_ilots
	_miroir = miroir
	process_physics_priority = -10  # les îlots bougent avant ceux qu'ils portent


func remplir(rayon: float, plan: Array = []) -> void:
	pavage = Pavage.new(rayon, _reglages)
	taille_case = float(pavage.reglages["taille_m"])
	var nombre := pavage.morceaux.size()
	_etat = Image.create_empty(LARGE, maxi(ceili(float(nombre) / LARGE), 1) * LIGNES, false, Image.FORMAT_RGBAF)
	_places = Image.create_empty(2, ILOTS_MAX + 1, false, Image.FORMAT_RGBAF)
	for rang in ILOTS_MAX + 1:
		_places.set_pixel(0, rang, Color(0.0, 0.0, 0.0, 1.0))
	var hasard := RandomNumberGenerator.new()
	hasard.seed = nombre
	for i in nombre:
		_ajouter(i, plan, rayon, hasard)
	_etat_vu.set_image(_etat)
	_places_vues.set_image(_places)
	_dessin.name = "Pierre"
	_dessin.mesh = _tailler()
	_dessin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# La carte graphique déplace les morceaux : le dessin déborde de son maillage.
	var large := rayon + 30.0
	_dessin.custom_aabb = AABB(Vector3(-large, -60.0, -large), Vector3(large, 60.0, large) * 2.0)
	add_child(_dessin)
	changer_de_matiere(_creer_la_matiere)


func _ajouter(i: int, plan: Array, rayon: float, hasard: RandomNumberGenerator) -> void:
	var plat := pavage.morceaux[i]
	var en_face := pavage.derriere[i]
	var tour := PackedVector3Array()
	var n := plat.size()
	if _miroir:
		var autres := PackedInt32Array()
		for j in n:
			tour.append(Vector3(plat[n - 1 - j].x, 0.0, -plat[n - 1 - j].y))
			autres.append(en_face[posmod(n - 2 - j, n)])
		en_face = autres
	else:
		for point in plat:
			tour.append(Vector3(point.x, 0.0, point.y))
	var milieu_plat := Pavage.milieu_de(plat)
	if _miroir:
		milieu_plat.y = -milieu_plat.y
	var centre := Vector3(milieu_plat.x, 0.0, milieu_plat.y)
	var loin := 0.0
	for point in tour:
		loin = maxf(loin, point.distance_to(centre))
		_loin_du_milieu = maxf(_loin_du_milieu, point.length())
	_tours.append(tour)
	_plats.append(a_plat(tour))
	_en_face.append(en_face)
	_milieux.append(centre)
	_aires.append(aire(tour))
	var triangles := PackedVector2Array()
	for j in n:
		triangles.append_array([milieu_plat, _plats[i][j], _plats[i][(j + 1) % n]])
	_triangles.append(triangles)
	_rayons.append(loin)
	_corps.append(0)
	var debout := plan.is_empty() or _dans_le_plan(centre, rayon, plan)
	_debout.append(1 if debout else 0)
	_ecrire(i, DEBOUT if debout else DISPARU)
	_etat.set_pixelv(_point(i) + Vector2i.DOWN, Color(0.0, 0.0, 0.0, hasard.randf()))
	_collisions.append(_tailler_la_collision(i))
	if not debout:
		_cases[cle(i)] = []
		return
	_cases[cle(i)] = [tour]
	_surface += _aires[i]
	for carreau in _carreaux(tour):
		_pres_de.get_or_add(carreau, []).append(i)
	_formes[cle(i)] = _porter(self, i)


static func cle(numero: int) -> Vector2i:
	return Vector2i(numero, 0)


static func _point(i: int) -> Vector2i:
	return Vector2i(i % LARGE, (i / LARGE) * LIGNES)


func _carreaux(tour: PackedVector3Array) -> Array:
	var boite := AABB(tour[0], Vector3.ZERO)
	for point in tour:
		boite = boite.expand(point)
	var trouves := []
	for x in range(floori(boite.position.x / taille_case), floori(boite.end.x / taille_case) + 1):
		for z in range(floori(boite.position.z / taille_case), floori(boite.end.z / taille_case) + 1):
			trouves.append(Vector2i(x, z))
	return trouves


# Une seule forme par morceau, sans ses creux : elle dépasse du bord de quelques centimètres,
# en faveur du joueur. Découpée au plus juste, il en faudrait trois fois plus.
func _tailler_la_collision(i: int) -> ConvexPolygonShape3D:
	var points := PackedVector3Array()
	for point in Geometry2D.convex_hull(_plats[i]):
		points.append(Vector3(point.x, 0.0, point.y))
		points.append(Vector3(point.x, -epaisseur, point.y))
	var forme := ConvexPolygonShape3D.new()
	forme.points = points
	return forme


# [param corps] porte maintenant ce morceau.
func _porter(corps: CollisionObject3D, i: int) -> int:
	var proprietaire := corps.create_shape_owner(corps)
	corps.shape_owner_add_shape(proprietaire, _collisions[i])
	return proprietaire


# Il ne porte plus rien. Désactiver coûte moins que retirer : les autres gardent leur rang.
func _lacher(i: int) -> void:
	repere_de(i).shape_owner_set_disabled(_formes[cle(i)], true)


# --- Un morceau ------------------------------------------------------------------

func combien() -> int:
	return _tours.size()


func est_debout(i: int) -> bool:
	return _debout[i] == 1


func milieu(case: Vector2i) -> Vector3:
	return _milieux[case.x]


## Le morceau debout sous ce point (repère de la dalle, hauteur ignorée), là où il est en ce
## moment s'il est sur un îlot. -1 : du vide.
func morceau_sous(point: Vector3) -> int:
	for rang: int in ilots:
		var i := _morceau_a(ilots[rang].transform.affine_inverse() * (point * Vector3(1, 0, 1)), rang)
		if i >= 0:
			return i
	return _morceau_a(point, 0)


func _morceau_a(point: Vector3, corps: int) -> int:
	var ici := Vector2(point.x, point.z)
	for i: int in _pres_de.get(Vector2i(floori(point.x / taille_case), floori(point.z / taille_case)), []):
		if _debout[i] == 1 and _corps[i] == corps and _milieux[i].distance_squared_to(Vector3(point.x, 0.0, point.z)) <= _rayons[i] * _rayons[i] \
				and Geometry2D.is_point_in_polygon(ici, _plats[i]):
			return i
	return -1


## Vrai si aucun de ces morceaux n'est tombé. -1 : du vide.
func tous_debout(numeros: PackedInt32Array) -> bool:
	for i in numeros:
		if i < 0 or _debout[i] == 0:
			return false
	return true


func case_de(point: Vector3) -> Vector2i:
	return cle(morceau_sous(point))


func a_du_sol(point: Vector3) -> bool:
	return morceau_sous(point) >= 0


func porte(point: Vector3) -> bool:
	var i := morceau_sous(point)
	return i >= 0 and not _cachees.has(cle(i))


## Le milieu de chaque morceau debout, là où il est en ce moment.
func places() -> Array:
	var debout := range(_tours.size()).filter(func(i: int) -> bool: return _debout[i] == 1 and not _cachees.has(cle(i)))
	return debout.map(func(i: int) -> Vector3: return _milieux[i] if _corps[i] == 0 else ilots[_corps[i]].transform * _milieux[i])


func surface() -> float:
	return _surface


## La hauteur du dessus à cet endroit, dans le repère de la dalle : 0, sauf sur un îlot.
func hauteur(point: Vector3) -> float:
	var i := morceau_sous(point)
	if i < 0 or _corps[i] == 0:
		return 0.0
	var place: Transform3D = ilots[_corps[i]].transform
	var dessus := Plane(place.basis.y, place.origin)
	var la: Variant = dessus.intersects_ray(Vector3(point.x, 100.0, point.z), Vector3.DOWN)
	return la.y if la != null else 0.0


## Le nœud qui porte ce morceau : la dalle, ou son îlot. Une annonce posée dessus bouge avec lui.
func repere_de(i: int) -> CollisionObject3D:
	return ilots.get(_corps[i], self)


## À quoi ces morceaux tiennent : 0 la dalle, sinon le numéro de leur îlot. -1 : l'un est tombé,
## ou ils ne tiennent pas ensemble.
func tenus_par(numeros: PackedInt32Array) -> int:
	if numeros.is_empty() or not tous_debout(numeros):
		return -1
	for i in numeros:
		if _corps[i] != _corps[numeros[0]]:
			return -1
	return _corps[numeros[0]]


## Ces morceaux, rangés par nœud qui les porte : [[le nœud, leurs contours], ...].
func par_repere(numeros: PackedInt32Array) -> Array:
	var ranges := {}
	for i in numeros:
		ranges.get_or_add(repere_de(i), []).append(_tours[i])
	return ranges.keys().map(func(porteur: Node3D) -> Array: return [porteur, ranges[porteur]])


## Tout le sol debout, vu de dessus, sans compter le mouvement des îlots : trois points par triangle.
func triangles_debout() -> PackedVector2Array:
	var tous := PackedVector2Array()
	for i in _tours.size():
		if _debout[i] == 1 and not _cachees.has(cle(i)):
			tous.append_array(_triangles[i])
	return tous


## Le bord du sol : [d'un point, à l'autre, vers le vide], pour chaque bout de côté.
func bords_libres() -> Array:
	var bords := []
	for i in _tours.size():
		if _debout[i] == 0:
			continue
		var tour := _tours[i]
		for j in tour.size():
			var lui := _en_face[i][j]
			if lui < 0 or _debout[lui] == 0:
				var b := tour[(j + 1) % tour.size()]
				bords.append([tour[j], b, _vers_dehors(tour[j], b, _milieux[i])])
	return bords


static func _vers_dehors(a: Vector3, b: Vector3, dedans: Vector3) -> Vector3:
	var dehors := (b - a).cross(Vector3.UP).normalized()
	return -dehors if dehors.dot(a - dedans) < 0.0 else dehors


# --- Ce qu'une attaque de zone casse -----------------------------------------------

## Les numéros des morceaux debout que ces zones touchent, sauf ceux que touche une zone de
## [param tiennent].
func numeros_frappes(zones: Array, tiennent := []) -> PackedInt32Array:
	var trouves := PackedInt32Array()
	var par_corps := {0: [_dessiner_les_zones(zones), _dessiner_les_zones(tiennent)]}
	for rang: int in ilots:
		var vers_lui: Transform3D = ilots[rang].transform.affine_inverse()
		par_corps[rang] = [_dessiner_les_zones(_deplacer(zones, vers_lui)), _dessiner_les_zones(_deplacer(tiennent, vers_lui))]
	for i in _tours.size():
		if _debout[i] == 0:
			continue
		var siennes: Array = par_corps[_corps[i]]
		if _une_touche(siennes[0], i) and not _une_touche(siennes[1], i):
			trouves.append(i)
	return trouves


# Les mêmes zones, vues d'un îlot un peu déplacé et un peu penché : leurs bords restent droits.
static func _deplacer(zones: Array, vers_lui: Transform3D) -> Array:
	return zones.map(func(zone: Array) -> Array[Plane]:
		var ici: Array[Plane] = []
		for bord: Plane in zone:
			var plan := vers_lui * bord
			var droit := plan.normal * Vector3(1, 0, 1)
			ici.append(Plane(droit / droit.length(), plan.d / droit.length()))
		return ici)


# Chaque zone, avec son contour à plat : [ses bords, son contour].
func _dessiner_les_zones(zones: Array) -> Array:
	var large := 2.0 * _loin_du_milieu
	var tout := PackedVector3Array([Vector3(-large, 0, -large), Vector3(large, 0, -large), Vector3(large, 0, large), Vector3(-large, 0, large)])
	return zones.map(func(zone: Array) -> Array: return [zone, a_plat(couper(tout, zone))])


func _une_touche(dessinees: Array, i: int) -> bool:
	for dessinee: Array in dessinees:
		if _touche(dessinee[0], dessinee[1], i):
			return true
	return false


func _touche(zone: Array, contour: PackedVector2Array, i: int) -> bool:
	if contour.size() < 3:
		return false
	var loin := -INF
	for bord: Plane in zone:
		loin = maxf(loin, bord.distance_to(_milieux[i]))
	if loin > _rayons[i]:
		return false
	if loin < -_rayons[i]:
		return true
	var total := 0.0
	for partie in Geometry2D.intersect_polygons(_plats[i], contour):
		total += Pavage.aire(partie)
	return total > MORCEAU_MIN


## Leurs contours, à peindre. Dans le repère de la dalle au repos : voir repere_de().
func contours(numeros: PackedInt32Array) -> Array:
	return Array(numeros).map(func(i: int) -> PackedVector3Array: return _tours[i])


## Vrai si le morceau sous ce point est touché. Au-dessus du vide : si une zone passe là.
func frappe(zones: Array, point: Vector3) -> bool:
	var i := morceau_sous(point)
	if i < 0:
		var ici := point * Vector3(1, 0, 1)
		return zones.any(func(zone: Array) -> bool:
			return zone.all(func(bord: Plane) -> bool: return not bord.is_point_over(ici)))
	var siennes := zones if _corps[i] == 0 else _deplacer(zones, ilots[_corps[i]].transform.affine_inverse())
	return _une_touche(_dessiner_les_zones(siennes), i)


func morceaux_frappes(zones: Array, tiennent := []) -> Array:
	return contours(numeros_frappes(zones, tiennent))


func dans_la_zone(zone: Array[Plane], tiennent := []) -> Array:
	return morceaux_frappes([zone], tiennent)


func casser(zones: Array, tiennent := []) -> float:
	return casser_ceux(numeros_frappes(zones, tiennent), zones)


func effacer(zone: Array[Plane]) -> float:
	return casser([zone])


## Ces morceaux tombent, pour de bon, sauf le pied des arches. Ceux que [param zones] ne fait
## qu'effleurer partent un court instant après les autres ; mais plus aucun ne porte.
## Renvoie la surface partie, en m².
func casser_ceux(numeros: PackedInt32Array, zones := []) -> float:
	_reperer_les_arches()
	var partis := PackedInt32Array()
	var perdu := 0.0
	for i in numeros:
		if _debout[i] == 0 or _sous_une_arche.has(i):
			continue
		partis.append(i)
		perdu += _aires[i]
		_debout[i] = 0
		_cases[cle(i)] = []
		_lacher(i)
		var au_coeur := zones.is_empty() or zones.any(func(zone: Array) -> bool:
			return zone.all(func(bord: Plane) -> bool: return not bord.is_point_over(_milieux[i])))
		var debut := _horloge + (randf_range(0.0, 0.08) if au_coeur else randf_range(0.10, 0.30))
		_ecrire(i, debut)
	if partis.is_empty():
		return 0.0
	_surface -= perdu
	_fin_des_chutes = _horloge + 0.35 + CHUTE_S
	_detacher()
	changements += 1
	tombes.emit(partis)
	return perdu


func _reperer_les_arches() -> void:
	if _arches_vues == protegees.size():
		return
	_arches_vues = protegees.size()
	_sous_une_arche.clear()
	var pieds := _dessiner_les_zones(protegees)
	for i in _tours.size():
		if _une_touche(pieds, i):
			_sous_une_arche[i] = true


# --- Les îlots ----------------------------------------------------------------------

# Chaque groupe qui ne touche plus la partie principale flotte à part.
func _detacher() -> void:
	var anciens := ilots.keys()
	var gardes := {}                 # le corps dont le plus grand groupe est déjà vu
	for groupe in pavage.groupes(est_debout):
		var corps := _corps[groupe[0]]
		if not gardes.has(corps):    # rangés par surface : le premier est le plus grand
			gardes[corps] = true
			if corps > 0:
				ilots[corps].rester(groupe)
			continue
		if corps == 0 and Array(groupe).any(func(i: int) -> bool: return _sous_une_arche.has(i)):
			continue
		_faire_un_ilot(groupe, corps)
	for rang: int in anciens:
		if not gardes.has(rang):  # tout est tombé
			ilots[rang].queue_free()
			ilots.erase(rang)


func _faire_un_ilot(groupe: PackedInt32Array, ancien: int) -> void:
	var rang := 1
	while ilots.has(rang):
		rang += 1
	if rang > ILOTS_MAX:
		return
	var ilot := Ilot.new(self, groupe, _reglages_des_ilots, ilots.get(ancien))
	ilot.name = "Ilot_%d" % rang
	add_child(ilot)
	for i in groupe:
		_lacher(i)
		_corps[i] = rang
		_formes[cle(i)] = _porter(ilot, i)
		_ecrire(i, DEBOUT)
	ilots[rang] = ilot
	ilot_detache.emit(ilot)


# Qui pèse sur quel îlot ; puis chacun avance.
func _physics_process(delta: float) -> void:
	if ilots.is_empty() or collision_layer == 0:  # un demi-tour les emporte tels quels
		for rang: int in ilots:
			ilots[rang].collision_layer = collision_layer
		return
	var dessus := {}
	for charge: Array in charges:
		if not is_instance_valid(charge[0]):
			continue
		var ici := to_local(charge[0].global_position)
		var i := morceau_sous(ici)
		if i < 0 or _corps[i] == 0:
			continue
		# Un îlot qui cède vite sous ses pieds ne l'a pas quitté pour autant.
		var assez := PRES_DU_SOL_M * (3.0 if ilots[_corps[i]].porte_deja(charge[0]) else 1.0)
		if absf(ici.y - hauteur(ici)) < assez:
			dessus.get_or_add(_corps[i], []).append([charge[0], ici, float(charge[1])])
	for rang: int in ilots:
		ilots[rang].collision_layer = collision_layer
		ilots[rang].avancer(delta, dessus.get(rang, []))


## La distance de ce groupe au sol le plus proche qui n'en fait pas partie. [param assez] :
## inutile de chercher plus loin.
func ecart_autour(groupe: PackedInt32Array, assez: float) -> float:
	var dedans := {}
	for i in groupe:
		dedans[i] = true
	var loin := assez
	var siens: Array[Vector2] = []
	var boite := Rect2(_plat(_milieux[groupe[0]]), Vector2.ZERO)
	for i in groupe:
		for j in _tours[i].size():
			var lui := _en_face[i][j]
			if lui < 0 or _debout[lui] == 0:
				siens.append(_plat(_tours[i][j]))
				boite = boite.expand(siens[-1])
	for i in _tours.size():
		if _debout[i] == 0 or dedans.has(i) or not boite.grow(loin + _rayons[i]).has_point(_plat(_milieux[i])):
			continue
		var tour := _plats[i]
		for point in siens:
			if point.distance_to(_plat(_milieux[i])) > loin + _rayons[i]:
				continue
			for j in tour.size():
				loin = minf(loin, point.distance_to(Geometry2D.get_closest_point_to_segment(point, tour[j], tour[(j + 1) % tour.size()])))
	return loin


static func _plat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)


## [milieu, surface, rayon] de ce groupe.
func mesurer(groupe: PackedInt32Array) -> Array:
	var total := 0.0
	var centre := Vector3.ZERO
	for i in groupe:
		total += _aires[i]
		centre += _milieux[i] * _aires[i]
	centre /= maxf(total, 0.001)
	var loin := 0.0
	for i in groupe:
		loin = maxf(loin, _milieux[i].distance_to(centre) + _rayons[i] * 0.5)
	return [centre, total, loin]


# --- Les deux dalles, l'une en face de l'autre ------------------------------------------

## Les morceaux qui ont le leur en face, sur l'autre dalle : le même numéro.
func numeros_en_face_de(autre: Node3D) -> PackedInt32Array:
	var trouves := PackedInt32Array()
	for i in mini(_tours.size(), autre.combien()):
		if _debout[i] == 1 and autre.est_debout(i):
			trouves.append(i)
	return trouves


func en_face_de(autre: Node3D) -> Array:
	return contours(numeros_en_face_de(autre))


func nappe_en_face_de(autre: Node3D, hauteur_m: float) -> ArrayMesh:
	return nappe_de(numeros_en_face_de(autre), hauteur_m)


# --- L'image ---------------------------------------------------------------------------

func peindre(case: Vector2i, couleur: Color) -> void:
	var ou := _point(case.x) + Vector2i.DOWN
	var avant := _etat.get_pixelv(ou)
	var lineaire := couleur.srgb_to_linear()
	if avant.r != lineaire.r or avant.g != lineaire.g or avant.b != lineaire.b:
		_etat.set_pixelv(ou, Color(lineaire.r, lineaire.g, lineaire.b, avant.a))
		_etat_change = true


## Ces morceaux s'allument, eux seuls : ils vont tomber. [param force] : de 0 à 1. À rappeler
## à chaque image si on veut : rien n'est redessiné.
func allumer(numeros: PackedInt32Array, force: float) -> void:
	var encore := {}
	for i in numeros:
		if _debout[i] == 1:
			encore[i] = true
			_etat.set_pixelv(_point(i) + Vector2i(0, 2), Color(force, 0.0, 0.0, 0.0))
	for i: int in _allumes:
		if not encore.has(i):
			_etat.set_pixelv(_point(i) + Vector2i(0, 2), Color(0.0, 0.0, 0.0, 0.0))
	if not encore.is_empty() or not _allumes.is_empty():
		_etat_change = true
	_allumes = encore


func changer_de_matiere(creer: Callable) -> void:
	_creer_la_matiere = creer
	_suivent.erase(_matiere)
	_matiere = creer.call(Color.BLACK)
	suivre(_matiere)
	_dessin.material_override = _matiere
	for i in _tours.size():
		peindre(cle(i), teintes[i % teintes.size()])


func _pierre(_couleur: Color) -> Material:
	var matiere := ShaderMaterial.new()
	matiere.shader = preload("res://scripts/gestes/dalle_en_morceaux.gdshader")
	return matiere


func _ecrire(i: int, debut: float) -> void:
	_etat.set_pixelv(_point(i), Color(debut, _corps[i], _milieux[i].x, _milieux[i].z))
	_etat_change = true


func _process(delta: float) -> void:
	if _horloge < _fin_des_chutes:
		_horloge += delta
		for matiere in _suivent:
			matiere.set_shader_parameter("horloge", _horloge)
	if _etat_change:
		_etat_change = false
		_etat_vu.update(_etat)
	if ilots.is_empty():
		return
	var vers_moi := get_global_transform_interpolated().affine_inverse()
	for rang: int in ilots:
		var place: Transform3D = vers_moi * ilots[rang].get_global_transform_interpolated()
		var q := place.basis.get_rotation_quaternion()
		_places.set_pixel(0, rang, Color(q.x, q.y, q.z, q.w))
		_places.set_pixel(1, rang, Color(place.origin.x, place.origin.y, place.origin.z, 0.0))
	_places_vues.update(_places)


## Cette matière se sert de morceaux.gdshaderinc : elle suivra les îlots et les chutes.
func suivre(matiere: ShaderMaterial) -> void:
	matiere.set_shader_parameter("etat", _etat_vu)
	matiere.set_shader_parameter("places", _places_vues)
	matiere.set_shader_parameter("morceaux", _tours.size())
	matiere.set_shader_parameter("epaisseur", epaisseur)
	matiere.set_shader_parameter("chute_s", CHUTE_S)
	matiere.set_shader_parameter("horloge", _horloge)
	if matiere not in _suivent:
		_suivent.append(matiere)


## Une image plate de ces morceaux, pour une matière qui les suit.
func nappe_de(numeros: PackedInt32Array, hauteur_m: float) -> ArrayMesh:
	var points := PackedVector3Array()
	var qui := PackedVector2Array()
	for i in numeros:
		var tour := _tours[i]
		var direct := _sens(tour) > 0.0
		for j in tour.size():
			var a := tour[j]
			var b := tour[(j + 1) % tour.size()]
			for point: Vector3 in ([_milieux[i], b, a] if direct else [_milieux[i], a, b]):
				points.append(point + Vector3.UP * hauteur_m)
				qui.append(Vector2(i, 0.0))
	var maillage := ArrayMesh.new()
	if points.is_empty():
		return maillage
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = points
	tableaux[Mesh.ARRAY_TEX_UV2] = qui
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	return maillage


## Tout s'envole en tournant, poussé depuis [param centre] (dans le monde) ; les morceaux les
## plus proches partent d'abord. Seule l'image part : on marche encore sur la dalle.
func voler_en_eclats(centre: Vector3, duree: float) -> void:
	_matiere.set_shader_parameter("eclat_centre", to_local(centre))
	create_tween().tween_method(func(part: float) -> void: _matiere.set_shader_parameter("eclat", part), 0.0, 1.0, duree)


# Le dessus, le tour et le dessous de chaque morceau. UV2 : son numéro, et la distance à son
# bord. Le dessous est de la roche arrachée, en pointes ; on ne le touche pas, la collision
# reste une plaque.
func _tailler() -> ArrayMesh:
	var points := PackedVector3Array()
	var normales := PackedVector3Array()
	var uv2 := PackedVector2Array()
	var triangles := PackedInt32Array()
	var roche := FastNoiseLite.new()
	roche.seed = _tours.size()
	roche.frequency = 0.22
	for i in _tours.size():
		var tour := _tours[i]
		var n := tour.size()
		var direct := _sens(tour) > 0.0
		var pres := INF
		for j in n:
			pres = minf(pres, _plat(_milieux[i]).distance_to(Geometry2D.get_closest_point_to_segment(
				_plat(_milieux[i]), _plats[i][j], _plats[i][(j + 1) % n])))
		for face in 2:
			var ici := points.size()
			points.append(_milieux[i] if face == 0 else _dessous(roche, _milieux[i], 1.9))
			uv2.append(Vector2(i, pres))
			for point in tour:
				points.append(point if face == 0 else _dessous(roche, point, 1.0))
				uv2.append(Vector2(i, 0.0))
			for j in n + 1:
				normales.append(Vector3.UP if face == 0 else Vector3.DOWN)
			for j in n:
				var a := ici + 1 + j
				var b := ici + 1 + (j + 1) % n
				# Les faces de Godot tournent dans le sens des aiguilles d'une montre.
				triangles.append_array([ici, b, a] if direct == (face == 0) else [ici, a, b])
		for j in n:
			var ici := points.size()
			var a := tour[j]
			var b := tour[(j + 1) % n]
			var dehors := _vers_dehors(a, b, _milieux[i])
			points.append_array([a, b, _dessous(roche, a, 1.0), _dessous(roche, b, 1.0)])
			for coin in 4:
				normales.append(dehors)
				uv2.append(Vector2(i, 0.0))
			triangles.append_array([ici, ici + 2, ici + 1, ici + 1, ici + 2, ici + 3] if direct
				else [ici, ici + 1, ici + 2, ici + 1, ici + 3, ici + 2])
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = points
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_TEX_UV2] = uv2
	tableaux[Mesh.ARRAY_INDEX] = triangles
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	return maillage


# Le bas de la roche sous ce point : le même pour deux voisins, donc aucune fente entre eux.
func _dessous(roche: FastNoiseLite, point: Vector3, pointe: float) -> Vector3:
	var gros := 0.5 + 0.5 * roche.get_noise_2d(point.x, point.z)
	var fin := 0.5 + 0.5 * roche.get_noise_2d(point.x * 7.0 + 90.0, point.z * 7.0)
	return point + Vector3.DOWN * epaisseur * (0.35 + 1.1 * gros + 0.6 * fin) * pointe


# --- Cacher sans effacer : voir dalle.gd --------------------------------------------------

func _montrer(case: Vector2i, oui: bool) -> void:
	if _debout[case.x] == 0:
		return
	if oui:
		_cachees.erase(case)
	else:
		_cachees[case] = true
	_ecrire(case.x, DEBOUT if oui else DISPARU)
	repere_de(case.x).shape_owner_set_disabled(_formes[case], not oui)
