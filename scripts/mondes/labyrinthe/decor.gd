extends Node3D
## =============================================================================
## decor.gd — Ce qui ne bouge pas dans le labyrinthe : piliers, enceinte, salles
## =============================================================================
## Tout est bâti d'après le plan (data/mondes/labyrinthe/monde.json) avec les pièces de
## outils/mondes/labyrinthe.py. Une même pièce répétée ne coûte qu'un dessin par quartier.

const Murs := preload("res://scripts/mondes/labyrinthe/murs.gd")
const Buste := preload("res://scripts/mondes/labyrinthe/buste.gd")
const Feu := preload("res://scripts/mondes/feu.gd")
const Calques := preload("res://scripts/calques.gd")
const Coffre := preload("res://scenes/coffre.tscn")
const IMAGES := "res://assets/lieux/labyrinthe/"
const GNIPA := "res://assets/lieux/gnipa/"
const QUARTIER := 40.0        # m : une même pièce est dessinée par carrés de ce côté

var bustes: Array[Buste] = []

var _murs: Murs
var _plan: Dictionary
var _sol: float
var _hauteur: Callable        # du sol, en un point
var _lots := {}               # [maillage, matière, quartier] -> [poses]
var _solides: StaticBody3D


static func matiere(nom: String, teinte := Color.WHITE, rugueux := 0.92) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(IMAGES + nom + ".webp")
	m.normal_enabled = true
	m.normal_texture = load(IMAGES + nom + "_relief.webp")
	m.normal_scale = 1.4
	m.vertex_color_use_as_albedo = true
	m.albedo_color = teinte
	m.roughness = rugueux
	m.metallic_specular = 0.25
	return m


func batir(plan: Dictionary, murs: Murs, hauteur: Callable, tirage: RandomNumberGenerator) -> void:
	_plan = plan
	_murs = murs
	_sol = plan["sol_m"]
	_hauteur = hauteur
	_solides = StaticBody3D.new()
	_solides.collision_layer = Calques.DECOR
	_solides.collision_mask = 0
	add_child(_solides)
	_piliers()
	_enceinte()
	_garde_corps()
	_tour()
	_colonnes()
	_bassin()
	_les_quatorze(tirage)
	_jardin()
	_parvis()
	_dessiner_les_lots()


# --- Poser ----------------------------------------------------------------------------

func _semer(piece: String, matiere_: Material, pose: Transform3D) -> void:
	var quartier := Vector2i((Vector2(pose.origin.x, pose.origin.z) / QUARTIER).floor())
	var cle := [piece, matiere_, quartier]
	if not _lots.has(cle):
		_lots[cle] = []
	_lots[cle].append(pose)


func _dessiner_les_lots() -> void:
	for cle: Array in _lots:
		var poses: Array = _lots[cle]
		var lot := MultiMesh.new()
		lot.transform_format = MultiMesh.TRANSFORM_3D
		lot.mesh = Murs.maillage(IMAGES + cle[0] + ".glb")
		lot.instance_count = poses.size()
		for i in poses.size():
			lot.set_instance_transform(i, poses[i])
		var noeud := MultiMeshInstance3D.new()
		noeud.multimesh = lot
		noeud.material_override = cle[1]
		add_child(noeud)
	_lots.clear()


func _boite(ou: Vector3, taille: Vector3, cap := 0.0) -> void:
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = taille
	forme.position = ou + Vector3.UP * taille.y / 2.0
	forme.rotation.y = cap
	_solides.add_child(forme)


func _rond(ou: Vector3, rayon: float, haut: float) -> void:
	var forme := CollisionShape3D.new()
	forme.shape = CylinderShape3D.new()
	forme.shape.radius = rayon
	forme.shape.height = haut
	forme.position = ou + Vector3.UP * haut / 2.0
	_solides.add_child(forme)


static func _tourne(cap: float, taille := Vector3.ONE) -> Basis:
	return Basis(Vector3.UP, cap) * Basis.from_scale(taille)


# Le milieu d'une salle, au sol.
func _centre(salle: String) -> Vector3:
	var s: Array = _plan["salles"][salle]
	var a := _murs.milieu(_murs.case_en(int(s[0]), int(s[1])))
	var b := _murs.milieu(_murs.case_en(int(s[0] + s[2]) - 1, int(s[1] + s[3]) - 1))
	return Vector3((a.x + b.x) / 2.0, _sol, (a.y + b.y) / 2.0)


func _modele(chemin: String, ou: Vector3, cap: float, taille: float) -> Node3D:
	var modele := (load(chemin) as PackedScene).instantiate() as Node3D
	add_child(modele)
	modele.transform = Transform3D(_tourne(cap, Vector3.ONE * taille), ou)
	return modele


# --- L'enclos -------------------------------------------------------------------------

# Un pilier à chaque croisée, sauf au milieu d'une salle.
func _piliers() -> void:
	var cote: float = _murs.epais + 0.6
	for j in range(_murs.long + 1):
		for i in range(_murs.large + 1):
			if i > 0 and j > 0 and i < _murs.large and j < _murs.long:
				var autour := [[i - 1, j - 1], [i, j - 1], [i - 1, j], [i, j]].map(func(c: Array) -> String:
					return _murs.salle(_murs.case_en(c[0], c[1])))
				if autour[0] != "" and autour.count(autour[0]) == 4:
					continue
			var ou := Vector3((i - _murs.large / 2.0) * _murs.pas, _sol, (j - _murs.long / 2.0) * _murs.pas)
			_semer("pilier", _murs.pierre, Transform3D(_tourne((i * 3 + j * 5) % 4 * PI / 2.0), ou))
			_boite(ou, Vector3(cote, _murs.haut + 0.7, cote))


# Le mur du tour, et ses deux portes au milieu des bords sud et nord.
func _enceinte() -> void:
	var dx := _murs.large * _murs.pas / 2.0
	var dz := _murs.long * _murs.pas / 2.0
	var k := 0
	for i in _murs.large:
		var x := (i - (_murs.large - 1) / 2.0) * _murs.pas
		for z: float in [-dz, dz]:
			@warning_ignore("integer_division")
			if i == _murs.large / 2:
				_porte(Vector3(x, _sol, z), signf(z))
			else:
				_mur_fixe(Vector3(x, _sol, z), 0.0, k)
			k += 1
	for j in _murs.long:
		for x: float in [-dx, dx]:
			_mur_fixe(Vector3(x, _sol, (j - (_murs.long - 1) / 2.0) * _murs.pas), PI / 2.0, k)
			k += 1


func _mur_fixe(ou: Vector3, cap: float, k: int) -> void:
	_semer("mur-%d" % (k % 3 + 1), _murs.pierre, Transform3D(_tourne(cap + PI * (k % 2)), ou))
	_boite(ou, Vector3(_murs.pas, _murs.haut, _murs.epais), cap)


# Un linteau, la tête du taureau des deux côtés, deux vasques qui brûlent.
func _porte(ou: Vector3, dehors: float) -> void:
	var large := _murs.pas - _murs.epais - 0.3
	for k in 3:
		_semer("margelle", _murs.pierre, Transform3D(_tourne(0.0, Vector3(large / 3.0, 2.6, _murs.epais + 0.3)),
			ou + Vector3((k - 1) * large / 3.0, 5.0, 0.0)))
	for sens: float in [dehors, -dehors]:
		_modele(IMAGES + "taureau.glb", ou + Vector3(0.0, 4.55, sens * (_murs.epais / 2.0 + 0.55)), 0.0 if sens > 0.0 else PI, 5.0)
	for cote: float in [-1.0, 1.0]:
		var la := ou + Vector3(cote * (large / 2.0 + 1.3), 0.0, dehors * 3.4)
		_semer("socle", _murs.pierre, Transform3D(_tourne(0.0, Vector3(1.5, 0.8, 1.5)), la))
		_semer("vasque", _bronze(), Transform3D(_tourne(0.0, Vector3.ONE * 0.8), la + Vector3.UP * 1.05))
		_rond(la, 0.8, 1.7)
		var feu := Marker3D.new()
		add_child(feu)
		feu.position = la + Vector3.UP * 1.45
		Feu.allumer(feu, 1.5)


var _metal: StandardMaterial3D

func _bronze() -> StandardMaterial3D:
	if _metal == null:
		_metal = StandardMaterial3D.new()
		_metal.albedo_color = Color(0.32, 0.23, 0.13)
		_metal.metallic = 0.8
		_metal.roughness = 0.45
	return _metal


# Un muret suit le bord de la terrasse, de la rampe et du parvis.
func _garde_corps() -> void:
	var dz := _murs.long * _murs.pas / 2.0
	var bas := dz + 4.0
	var haut := dz + 33.0
	for ligne: Array in [
			[Vector2(-6, bas - 2), Vector2(-6, haut)], [Vector2(6, bas - 2), Vector2(6, haut)],
			[Vector2(-16, haut), Vector2(-6, haut)], [Vector2(6, haut), Vector2(16, haut)],
			[Vector2(-16, haut), Vector2(-16, haut + 27)], [Vector2(16, haut), Vector2(16, haut + 27)], [Vector2(-16, haut + 27), Vector2(16, haut + 27)],
			[Vector2(-23, -dz - 2), Vector2(-23, -dz - 48)], [Vector2(23, -dz - 2), Vector2(23, -dz - 48)], [Vector2(-23, -dz - 48), Vector2(23, -dz - 48)]]:
		_muret(ligne[0], ligne[1])


func _muret(de: Vector2, vers: Vector2) -> void:
	var n := ceili(de.distance_to(vers) / 2.4)
	var long := de.distance_to(vers) / n
	var cap := -(vers - de).angle()
	for i in n:
		var p := de.lerp(vers, (i + 0.5) / n)
		var ou := Vector3(p.x, _hauteur.call(p.x, p.y) - 0.3, p.y)
		_semer("margelle", _murs.pierre, Transform3D(_tourne(cap, Vector3(long, 2.4, 0.8)), ou))
		_boite(ou, Vector3(long, 1.32, 0.8), cap)


# --- Les salles -----------------------------------------------------------------------

func _tour() -> void:
	var ou := _centre("tour")
	_semer("tour", _murs.pierre, Transform3D(Basis.IDENTITY, ou))
	_boite(ou, Vector3(7.0, 21.0, 7.0))
	_semer("vasque", _bronze(), Transform3D(_tourne(0.0, Vector3.ONE * 2.2), ou + Vector3.UP * 20.9))
	var feu := Marker3D.new()
	add_child(feu)
	feu.position = ou + Vector3.UP * 22.2
	Feu.allumer(feu, 4.5)


func _colonnes() -> void:
	var rouge := matiere("gres", Color(0.72, 0.16, 0.10), 0.7)
	rouge.normal_scale = 0.4
	var noir := matiere("gres", Color(0.10, 0.10, 0.12), 0.6)
	for x: float in [-6.2, -2.1, 2.1, 6.2]:
		for z: float in [-2.0, 2.0]:
			var ou := _centre("colonnes") + Vector3(x, 0, z)
			for bout: Array in [["colonne-fut", rouge], ["colonne-coussin", noir], ["colonne-dalle", _murs.pierre]]:
				_semer(bout[0], bout[1], Transform3D(_tourne(x), ou))
			_rond(ou, 0.62, 5.8)


# Une eau noire et plate entre quatre margelles ; le coffre est derrière.
func _bassin() -> void:
	var ou := _centre("bassin")
	for k in 6:
		for cote: Array in [[Vector3(k - 2.5, 0, -3), 0.0], [Vector3(k - 2.5, 0, 3), 0.0], [Vector3(-3, 0, k - 2.5), PI / 2.0], [Vector3(3, 0, k - 2.5), PI / 2.0]]:
			_semer("margelle", _murs.pierre, Transform3D(_tourne(cote[1]), ou + cote[0]))
	for cote: Array in [[Vector3(0, 0, -3), Vector3(7, 0.55, 1)], [Vector3(0, 0, 3), Vector3(7, 0.55, 1)], [Vector3(-3, 0, 0), Vector3(1, 0.55, 7)], [Vector3(3, 0, 0), Vector3(1, 0.55, 7)]]:
		_boite(ou + cote[0], cote[1])
	var eau := MeshInstance3D.new()
	eau.mesh = PlaneMesh.new()
	eau.mesh.size = Vector2(5.4, 5.4)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.03, 0.055, 0.06)
	m.roughness = 0.06
	m.metallic_specular = 0.9
	eau.material_override = m
	eau.position = ou + Vector3.UP * 0.34
	eau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(eau)
	_coffre(ou + Vector3(6.2, 0, -6.2), -PI / 4.0)


# Quatorze jeunes gens envoyés ici, et jamais revenus : en cercle, dos à dos. Un seul, au
# hasard, n'est pas mort.
func _les_quatorze(tirage: RandomNumberGenerator) -> void:
	var marbre: PackedScene = load(IMAGES + "buste.glb")
	var vivant := tirage.randi() % 14
	for k in 14:
		var cap := k * TAU / 14.0
		var ou := _centre("statues") + Vector3(sin(cap), 0.0, cos(cap)) * 2.8
		_semer("socle", _murs.pierre, Transform3D(_tourne(cap), ou))
		_rond(ou, 0.55, 2.0)
		var buste := Buste.new()
		buste.vivant = k == vivant
		buste.position = ou + Vector3.UP * 1.33
		buste.rotation.y = cap
		add_child(buste)
		var tete := marbre.instantiate() as Node3D
		tete.scale = Vector3.ONE * 1.55
		buste.add_child(tete)
		bustes.append(buste)


# Du sable ratissé, un arbre mort, des jarres.
func _jardin() -> void:
	var ou := _centre("jardin")
	_modele(GNIPA + "tronc.glb", ou + Vector3(-1.5, -0.2, 1.0), 0.7, 1.3)
	_rond(ou + Vector3(-1.5, 0, 1.0), 0.8, 2.0)
	for pose: Array in [[0.9, -1.6, 0.9, 1.1], [-6.7, -6.6, 0.7, 2.0], [6.6, 6.6, 0.8, 3.0]]:
		_modele(GNIPA + "bloc.glb", ou + Vector3(pose[0], -0.25, pose[1]), pose[3], pose[2])
		_rond(ou + Vector3(pose[0], 0, pose[1]), pose[2], 1.2)
	for pose: Array in [[-6.9, 6.9, 2.6], [-6.0, 7.1, 2.1], [-7.1, 6.0, 1.8], [6.9, -6.8, 2.4], [7.0, -5.9, 1.9]]:
		_modele(IMAGES + "vase.glb", ou + Vector3(pose[0], 0, pose[1]), pose[0], pose[2])
		_rond(ou + Vector3(pose[0], 0, pose[1]), 0.13 * pose[2], 0.44 * pose[2])


# Le parvis : vide au milieu, sur quarante mètres, pour ce qui viendra s'y battre.
func _parvis() -> void:
	var dz := _murs.long * _murs.pas / 2.0
	for x: float in [-19.0, 19.0]:
		for z: float in [-8.0, -40.0]:
			var ou := Vector3(x, _sol, -dz + z)
			_semer("pilier", _murs.pierre, Transform3D(_tourne(z, Vector3(0.8, 1.0, 0.8)), ou))
			_boite(ou, Vector3(2.0, _murs.haut + 0.7, 2.0))
	_coffre(Vector3(17.5, _sol, -dz - 24.0), -PI / 2.0)


func _coffre(ou: Vector3, cap: float) -> void:
	var coffre: Node3D = Coffre.instantiate()
	coffre.position = ou
	coffre.rotation.y = cap
	add_child(coffre)
