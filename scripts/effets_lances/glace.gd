extends RefCounted
## =============================================================================
## glace.gd — De la glace qui perce le sol en touffes serrées, et qui casse
## =============================================================================
## Un seul maillage par effet. Les lames suivent des fentes tordues parties du point
## d'impact : jamais seules, jamais à intervalles réguliers. Chacune a des flancs
## inégaux, une arête cassée, et elle est faite de morceaux entiers (dessus, dessous et
## tranches) : glace.gdshader n'a plus qu'à les séparer quand elle éclate.
## Un bloc de glace tout fait ne saurait ni sortir du sol, ni tenir dans la zone exacte,
## ni se briser ; seule sa matière vient d'ailleurs (assets/effets/glace/).
##
## Ce que chaque sommet donne au shader :
##   UV      : place en travers d'un flanc (0 à 1, les arêtes aux deux bouts), et hauteur
##   UV2     : épaisseur (m), et rang de sortie (0 à 1)
##   CUSTOM0 : pied de la lame, et son tirage
##   CUSTOM1 : milieu du morceau, et son tirage

const ELAN := 1.06  # la lame dépasse un peu sa taille en jaillissant

var _hasard := RandomNumberGenerator.new()
var _limite := 0.0  # rien ne sort de la zone
var _points := PackedVector3Array()
var _normales := PackedVector3Array()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _pieds := PackedFloat32Array()
var _milieux := PackedFloat32Array()
var _bord := 0.0

var _pied := Vector3.ZERO  # la lame en cours
var _tirage := 0.0
var _rang := 0.0
var _milieu := Vector3.ZERO  # le morceau en cours
var _tirage_du_morceau := 0.0


## [param fentes] : combien partent du centre. [param haut] : la plus grande lame (m).
## [param serre] : lames par touffe. Méta « bord » : jusqu'où va la glace, à plat.
func semer(fentes: int, rayon: float, haut: float, serre: int, graine: int) -> ArrayMesh:
	_hasard.seed = graine
	_limite = rayon - 0.15
	for touffe: Array in _touffes(fentes, rayon):
		_touffe(touffe[0], touffe[1] * haut, touffe[2], serre, touffe[0].length() / rayon)
	var donnees := []
	donnees.resize(Mesh.ARRAY_MAX)
	donnees[Mesh.ARRAY_VERTEX] = _points
	donnees[Mesh.ARRAY_NORMAL] = _normales
	donnees[Mesh.ARRAY_TEX_UV] = _uv
	donnees[Mesh.ARRAY_TEX_UV2] = _uv2
	donnees[Mesh.ARRAY_CUSTOM0] = _pieds
	donnees[Mesh.ARRAY_CUSTOM1] = _milieux
	var maille := ArrayMesh.new()
	maille.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, donnees, [], {},
		(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
	# Le shader la fait sauter et retomber : la boîte garde de la place autour.
	maille.custom_aabb = AABB(Vector3(-rayon, -1.0, -rayon), Vector3(rayon * 2.0, haut + 2.0, rayon * 2.0))
	maille.set_meta("bord", _bord)
	return maille


# [place, force (0 à 1), sens de la fente] : une grosse touffe près du centre, puis de
# plus petites le long de fentes qui zigzaguent, avec des trous.
func _touffes(fentes: int, rayon: float) -> Array:
	var toutes := [[_cap(_hasard.randf() * TAU) * rayon * 0.07, 1.0, _cap(_hasard.randf() * TAU)]]
	for i in fentes:
		var angle := TAU * (i + _hasard.randf_range(-0.36, 0.36)) / fentes
		var ou := _cap(angle) * rayon * _hasard.randf_range(0.12, 0.3)
		var longue := rayon * _hasard.randf_range(0.62, 0.93)
		while ou.length() < longue:
			if _hasard.randf() < 0.78:
				var loin := ou.length() / rayon
				toutes.append([ou, lerpf(0.95, 0.34, loin) * _hasard.randf_range(0.5, 1.05), _cap(angle)])
			angle += _hasard.randf_range(-0.42, 0.42)
			ou += _cap(angle) * rayon * _hasard.randf_range(0.075, 0.23)
	return toutes


# Une grande lame, des moyennes collées contre elle, et des éclats à leur pied.
func _touffe(ou: Vector3, haut: float, fente: Vector3, serre: int, loin: float) -> void:
	var dehors := ou.normalized() if ou.length() > 0.05 else _cap(_hasard.randf() * TAU)
	var penche_ensemble := dehors * _hasard.randf_range(0.0, 0.5) + _au_hasard(0.25)
	for i in serre:
		var part := 1.0 if i == 0 else _hasard.randf_range(0.5, 0.82) if i < 3 else _hasard.randf_range(0.14, 0.45)
		var ecart := Vector3.ZERO
		if i > 0:  # étalées le long de la fente plutôt qu'en rond
			ecart = fente * _hasard.randf_range(-0.2, 0.2) + fente.cross(Vector3.UP) * _hasard.randf_range(-0.09, 0.09)
			ecart *= 0.5 + haut * 0.55
		var vers := (Vector3.UP + penche_ensemble + ecart * _hasard.randf_range(0.8, 2.6) + _au_hasard(0.2)).normalized()
		_rang = clampf(loin * 0.8 + _hasard.randf() * 0.2, 0.0, 1.0)
		_lame(ou + ecart, vers, haut * part, clampf(haut * part * _hasard.randf_range(0.11, 0.2), 0.03, 0.27), i < 3)


# Une lame : un prisme irrégulier, un peu tordu, dont le bout est cassé de biais.
func _lame(pied: Vector3, vers: Vector3, haut: float, large: float, grande: bool) -> void:
	for essai in 6:  # elle dépasserait : plus petite
		var pointe := pied + vers * haut * ELAN
		if maxf(Vector2(pointe.x, pointe.z).length(), Vector2(pied.x, pied.z).length()) + large * 1.3 < _limite:
			break
		if essai == 5:
			return
		haut *= 0.72
		large *= 0.85
	_pied = pied + Vector3.DOWN * 0.05
	_tirage = _hasard.randf()
	var cotes := _hasard.randi_range(5, 7) if grande else _hasard.randi_range(4, 5)
	var x := vers.cross(_cap(_hasard.randf() * TAU)).normalized()
	var z := x.cross(vers)
	var plate := _hasard.randf_range(0.5, 0.95)  # souvent plus large qu'épaisse
	var tour: Array[Vector3] = []
	for i in cotes:
		var angle := TAU * (i + _hasard.randf_range(-0.32, 0.32)) / cotes
		tour.append((x * cos(angle) + z * sin(angle) * plate) * _hasard.randf_range(0.74, 1.12))
	var crans := [0.0, _hasard.randf_range(0.2, 0.36), _hasard.randf_range(0.5, 0.66), _hasard.randf_range(0.78, 0.88), 1.0] if grande \
		else [0.0, _hasard.randf_range(0.35, 0.6), 1.0]
	var bout := _hasard.randf_range(0.03, 0.12) if _hasard.randf() < 0.45 else _hasard.randf_range(0.2, 0.46)
	var biais := _cap(_hasard.randf() * TAU) * _hasard.randf_range(0.5, 1.5)
	var devie := (x * _hasard.randf_range(-1, 1) + z * _hasard.randf_range(-1, 1)) * large * 0.5
	var anneaux: Array[PackedVector3Array] = []
	for k in crans.size():
		var t: float = crans[k]
		var gros := lerpf(1.0, 0.62, t) if k < crans.size() - 1 else bout
		var centre := _pied + vers * haut * t + devie * sin(t * PI) * t
		var anneau := PackedVector3Array()
		for cote in tour:
			var point := centre + cote * large * gros * _hasard.randf_range(0.88, 1.1)
			if k == crans.size() - 1:  # la cassure, de biais
				point += vers * cote.dot(biais) * large * (0.4 + bout)
			elif k > 0:
				point += vers * _hasard.randf_range(-0.06, 0.06) * haut
			anneau.append(point)
		anneaux.append(anneau)
	for k in crans.size() - 1:
		_morceau(anneaux[k], anneaux[k + 1], crans[k], crans[k + 1], large, k > 0)


# Un morceau fermé entre deux cassures.
func _morceau(bas: PackedVector3Array, haut: PackedVector3Array, t0: float, t1: float, large: float, fond: bool) -> void:
	var dessous := _moyenne(bas)
	var dessus := _moyenne(haut)
	_milieu = (dessous + dessus) * 0.5
	_tirage_du_morceau = _hasard.randf()
	var n := bas.size()
	for i in n:
		var j := (i + 1) % n
		var a := Vector2(0.0, t0)
		var b := Vector2(1.0, t0)
		var c := Vector2(1.0, t1)
		var d := Vector2(0.0, t1)
		# La diagonale change de sens : les facettes ne se répètent pas.
		if _hasard.randf() < 0.5:
			_face(bas[i], bas[j], haut[j], a, b, c, large)
			_face(bas[i], haut[j], haut[i], a, c, d, large)
		else:
			_face(bas[i], bas[j], haut[i], a, b, d, large)
			_face(bas[j], haut[j], haut[i], b, c, d, large)
		_face(dessus, haut[i], haut[j], Vector2(0.5, t1), d, d, large)
		if fond:
			_face(dessous, bas[i], bas[j], Vector2(0.5, t0), a, a, large)


func _face(a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, large: float) -> void:
	var normale := (c - a).cross(b - a)
	if normale.length_squared() < 1e-10:
		return
	normale = normale.normalized()
	if normale.dot((a + b + c) / 3.0 - _milieu) < 0.0:  # Godot : l'endroit tourne comme une montre
		normale = -normale
		var p := b
		b = c
		c = p
		var u := ub
		ub = uc
		uc = u
	for coin: Array in [[a, ua], [b, ub], [c, uc]]:
		var point: Vector3 = coin[0]
		_points.append(point)
		_normales.append(normale)
		_uv.append(coin[1])
		_uv2.append(Vector2(large, _rang))
		_pieds.append_array([_pied.x, _pied.y, _pied.z, _tirage])
		_milieux.append_array([_milieu.x, _milieu.y, _milieu.z, _tirage_du_morceau])
		_bord = maxf(_bord, Vector2(point.x, point.z).length())


func _moyenne(points: PackedVector3Array) -> Vector3:
	var somme := Vector3.ZERO
	for p in points:
		somme += p
	return somme / points.size()


func _cap(angle: float) -> Vector3:
	return Vector3(cos(angle), 0.0, sin(angle))


func _au_hasard(jusqu: float) -> Vector3:
	return _cap(_hasard.randf() * TAU) * _hasard.randf() * jusqu
