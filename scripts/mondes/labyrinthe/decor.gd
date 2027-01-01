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
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const Coffre := preload("res://scenes/coffre.tscn")
const Eau := preload("res://scripts/eau.gdshader")
const IMAGES := "res://assets/lieux/labyrinthe/"
const GNIPA := "res://assets/lieux/gnipa/"
const QUARTIER := 40.0        # m : une même pièce est dessinée par carrés de ce côté
## Au-delà (m), les petites pièces ne se dessinent plus. Compté depuis le milieu d'un quartier.
const PORTEES := {"gravats": 70.0, "vase": 85.0}
const PORTEE_BUSTE := 75.0
const SIMPLIFIE := 0.5        # têtes de 17 000 triangles : leurs versions simples viennent deux fois plus tôt

var bustes: Array[Buste] = []

var _murs: Murs
var _plan: Dictionary
var _sol: float
var _hauteur: Callable        # du sol, en un point
var _lots := {}               # [maillage, matière, quartier] -> [poses]
var _solides: StaticBody3D
var _linteau: Array[Node3D] = []   # les pierres et les têtes de taureau de la porte de la mer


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
	_eboulis(tirage)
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
		noeud.visibility_range_end = PORTEES.get(cle[0], 0.0)  # 0 : toujours
		if cle[0] == "vase":
			noeud.lod_bias = SIMPLIFIE
		if cle[0] == "gravats":
			noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(noeud)
	_lots.clear()


func _boite(ou: Vector3, taille: Vector3, cap := 0.0) -> void:
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = taille
	forme.position = ou + Vector3.UP * taille.y / 2.0
	forme.rotation.y = cap
	_solides.add_child(forme)


func _boite_posee(pose: Transform3D, taille: Vector3) -> void:
	_boite(Vector3.ZERO, taille)
	(_solides.get_child(-1) as Node3D).transform = pose * Transform3D(Basis.IDENTITY, Vector3.UP * taille.y / 2.0)


func _rond(ou: Vector3, rayon: float, haut: float) -> void:
	var forme := CollisionShape3D.new()
	forme.shape = CylinderShape3D.new()
	forme.shape.radius = rayon
	forme.shape.height = haut
	forme.position = ou + Vector3.UP * haut / 2.0
	_solides.add_child(forme)


## Une eau plate faite de ces rectangles (x, z), au repos et profonde.
static func nappe(morceaux: Array, matiere_: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	st.set_color(Color(0.5, 0.5, 1.0))
	for r: Rect2 in morceaux:
		var coins := [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]
		for k: int in [0, 1, 2, 1, 3, 2]:
			st.add_vertex(Vector3(coins[k].x, 0.0, coins[k].y))
	var eau := MeshInstance3D.new()
	eau.mesh = st.commit()
	eau.material_override = matiere_
	eau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return eau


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


# Un linteau, la tête du taureau des deux côtés, deux vasques qui brûlent. Le linteau de la
# porte de la mer (au nord) est fait de pierres à part : un géant qui passe dessous l'arrache.
func _porte(ou: Vector3, dehors: float) -> void:
	var large := _murs.pas - _murs.epais - 0.3
	for k in 3:
		var pose := Transform3D(_tourne(0.0, Vector3(large / 3.0, 2.6, _murs.epais + 0.3)), ou + Vector3((k - 1) * large / 3.0, 5.0, 0.0))
		if dehors > 0.0:
			_semer("margelle", _murs.pierre, pose)
			continue
		var pierre := MeshInstance3D.new()
		pierre.mesh = Murs.maillage(IMAGES + "margelle.glb")
		pierre.material_override = _murs.pierre
		pierre.transform = pose
		add_child(pierre)
		_linteau.append(pierre)
	for sens: float in [dehors, -dehors]:
		var taureau := _modele(IMAGES + "taureau.glb", ou + Vector3(0.0, 4.55, sens * (_murs.epais / 2.0 + 0.55)), 0.0 if sens > 0.0 else PI, 5.0)
		for maille: GeometryInstance3D in taureau.find_children("*", "GeometryInstance3D", true, false):
			maille.lod_bias = SIMPLIFIE
		if dehors < 0.0:
			_linteau.append(taureau)
	for cote: float in [-1.0, 1.0]:
		var la := ou + Vector3(cote * (large / 2.0 + 1.3), 0.0, dehors * 3.4)
		_semer("socle", _murs.pierre, Transform3D(_tourne(0.0, Vector3(1.5, 0.8, 1.5)), la))
		_semer("vasque", _bronze(), Transform3D(_tourne(0.0, Vector3.ONE * 0.8), la + Vector3.UP * 1.05))
		_rond(la, 0.8, 1.7)
		var feu := Marker3D.new()
		add_child(feu)
		feu.position = la + Vector3.UP * 1.45
		Feu.allumer(feu, 1.5)


## Vrai si le linteau de la porte de la mer est encore en place.
func linteau_debout() -> bool:
	return not _linteau.is_empty() and _linteau[0].visible


## Le linteau de la porte de la mer tombe en poussière (Talos passe dessous) ; il reste tombé.
func briser_le_linteau() -> void:
	if not linteau_debout():
		return
	for piece in _linteau:
		piece.visible = false
	var ou: Vector3 = _linteau[0].position + Vector3(_murs.pas / 3.0, 0.0, 0.0)
	Poussiere.souffler(self, ou, Vector3(3.2, 1.2, 1.2), 26, 3.0, Vector3.DOWN * 3.0)
	get_node("/root/Sons").jouer("rocher_casse", to_global(ou))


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
	var haut := bas + float(_plan["rampe_m"])
	for ligne: Array in [
			[Vector2(-6, bas), Vector2(-6, haut)], [Vector2(6, bas), Vector2(6, haut)],
			[Vector2(-16, haut), Vector2(-6, haut)], [Vector2(6, haut), Vector2(16, haut)],
			[Vector2(-16, haut), Vector2(-16, haut + 27)], [Vector2(16, haut), Vector2(16, haut + 27)], [Vector2(-16, haut + 27), Vector2(16, haut + 27)],
			[Vector2(-23, -dz - 2), Vector2(-23, -dz - 48)], [Vector2(23, -dz - 2), Vector2(23, -dz - 48)], [Vector2(-23, -dz - 48), Vector2(23, -dz - 48)]]:
		_muret(ligne[0], ligne[1])


func _muret(de: Vector2, vers: Vector2) -> void:
	var n := ceili(de.distance_to(vers) / 2.4)
	for i in n:
		var a := de.lerp(vers, float(i) / n)
		var b := de.lerp(vers, float(i + 1) / n)
		# Couché le long de la pente : sur la rampe, pas une marche.
		var le_long := Vector3(b.x - a.x, float(_hauteur.call(b.x, b.y)) - float(_hauteur.call(a.x, a.y)), b.y - a.y)
		var x := le_long.normalized()
		var z := x.cross(Vector3.UP).normalized()
		var pose := Transform3D(Basis(x, z.cross(x), z), Vector3((a.x + b.x) / 2.0, (float(_hauteur.call(a.x, a.y)) + float(_hauteur.call(b.x, b.y))) / 2.0 - 0.3, (a.y + b.y) / 2.0))
		_semer("margelle", _murs.pierre, pose * Transform3D(Basis.from_scale(Vector3(le_long.length(), 2.3, 0.8)), Vector3.ZERO))
		_boite_posee(pose, Vector3(le_long.length(), 1.27, 0.8))


# --- Les salles -----------------------------------------------------------------------

func _tour() -> void:
	var ou := _centre("tour")
	_semer("tour", _murs.pierre, Transform3D(Basis.IDENTITY, ou))
	var haut: float = _plan["tour_m"]
	_boite(ou, Vector3(7.0, haut, 7.0))
	_semer("vasque", _bronze(), Transform3D(_tourne(0.0, Vector3.ONE * 2.2), ou + Vector3.UP * (haut - 0.1)))
	var feu := Marker3D.new()
	add_child(feu)
	feu.position = ou + Vector3.UP * (haut + 1.1)
	Feu.allumer(feu, 4.5)


func _colonnes() -> void:
	var rouge := matiere("gres", Color(0.50, 0.11, 0.075), 0.85)
	rouge.normal_scale = 1.0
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
	var noire := ShaderMaterial.new()
	noire.shader = Eau
	noire.set_shader_parameter("eau_claire", Color(0.03, 0.07, 0.07, 0.97))
	noire.set_shader_parameter("eau_profonde", Color(0.015, 0.035, 0.045, 1.0))
	noire.set_shader_parameter("amplitude_vague", 0.0)
	var eau := nappe([Rect2(-2.7, -2.7, 5.4, 5.4)], noire)
	eau.position = ou + Vector3.UP * 0.34
	add_child(eau)
	_coffre("CoffreDuBassin", ou + Vector3(6.2, 0, -6.2), -PI / 4.0)


# Quatorze jeunes gens envoyés ici, et jamais revenus : en cercle, dos à dos. Un seul, au
# hasard, n'est pas mort.
func _les_quatorze(tirage: RandomNumberGenerator) -> void:
	var marbre := Murs.maillage(IMAGES + "buste.glb")
	var vieux := marbre.surface_get_material(0).duplicate() as StandardMaterial3D
	vieux.albedo_color = Color(0.66, 0.60, 0.52)  # deux mille ans de poussière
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
		var tete := MeshInstance3D.new()
		tete.mesh = marbre
		tete.material_override = vieux
		tete.scale = Vector3.ONE * 1.55
		tete.visibility_range_end = PORTEE_BUSTE
		tete.lod_bias = SIMPLIFIE
		buste.add_child(tete)
		bustes.append(buste)


# Du sable ratissé, un arbre mort, des jarres.
func _jardin() -> void:
	var argile := matiere("gres", Color(0.50, 0.24, 0.13), 0.9)
	argile.uv1_scale = Vector3.ONE * 2.0
	var ou := _centre("jardin")
	_modele(GNIPA + "tronc.glb", ou + Vector3(-1.5, -0.2, 1.0), 0.7, 1.3)
	_rond(ou + Vector3(-1.5, 0, 1.0), 0.8, 2.0)
	for pose: Array in [[0.9, -1.6, 0.9, 1.1], [-6.7, -6.6, 0.7, 2.0], [6.6, 6.6, 0.8, 3.0]]:
		_modele(GNIPA + "bloc.glb", ou + Vector3(pose[0], -0.25, pose[1]), pose[3], pose[2])
		_rond(ou + Vector3(pose[0], 0, pose[1]), pose[2], 1.2)
	for pose: Array in [[-6.9, 6.9, 2.6], [-6.0, 7.1, 2.1], [-7.1, 6.0, 1.8], [6.9, -6.8, 2.4], [7.0, -5.9, 1.9]]:
		_semer("vase", argile, Transform3D(_tourne(pose[0], Vector3.ONE * float(pose[2])), ou + Vector3(pose[0], 0, pose[1])))
		_rond(ou + Vector3(pose[0], 0, pose[1]), 0.13 * pose[2], 0.44 * pose[2])


# Le parvis : vide au milieu, sur quarante mètres, pour ce qui viendra s'y battre.
func _parvis() -> void:
	var dz := _murs.long * _murs.pas / 2.0
	for x: float in [-19.0, 19.0]:
		for z: float in [-8.0, -40.0]:
			var ou := Vector3(x, _sol, -dz + z)
			_semer("pilier", _murs.pierre, Transform3D(_tourne(z, Vector3(0.8, 1.0, 0.8)), ou))
			_boite(ou, Vector3(2.0, _murs.haut + 0.7, 2.0))
	_coffre("CoffreDuParvis", Vector3(17.5, _sol, -dz - 24.0), -PI / 2.0)


# [param nom] : son contenu fixe, dans butin.json (« coffre:<nom> »).
func _coffre(nom: String, ou: Vector3, cap: float) -> void:
	var coffre: Node3D = Coffre.instantiate()
	coffre.name = nom
	coffre.position = ou
	coffre.rotation.y = cap
	coffre.get_node("Modele").free()
	var cuve := MeshInstance3D.new()
	cuve.mesh = Murs.maillage(IMAGES + "coffret.glb")
	cuve.material_override = _vert_de_gris()
	coffre.add_child(cuve)
	add_child(coffre)


func _vert_de_gris() -> StandardMaterial3D:
	var m := matiere("gres", Color(0.24, 0.33, 0.27), 0.55)
	m.metallic = 0.55
	m.metallic_specular = 0.5
	return m


# Des éclats de pierre au pied des murs, là où l'on ne marche pas tout droit.
func _eboulis(tirage: RandomNumberGenerator) -> void:
	for passage in _murs.passages:
		for cote: float in [-1.0, 1.0]:
			if tirage.randf() > 0.34:
				continue
			var le_long := tirage.randf_range(1.6, 3.0) * (1.0 if tirage.randf() < 0.5 else -1.0)
			var face := cote * (_murs.epais / 2.0 + tirage.randf_range(0.35, 0.6))
			var ou := Vector2(le_long, face) if passage.travers else Vector2(face, le_long)
			_semer("gravats", _murs.pierre, Transform3D(_tourne((0.0 if passage.travers else PI / 2.0) + tirage.randf_range(-0.3, 0.3),
				Vector3.ONE * tirage.randf_range(0.6, 1.15)), Vector3(passage.ou.x + ou.x, _sol, passage.ou.y + ou.y)))
