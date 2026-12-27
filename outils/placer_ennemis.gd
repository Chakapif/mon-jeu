extends SceneTree
## =============================================================================
## placer_ennemis.gd — Calcule les postes des ennemis d'après la carte
## =============================================================================
##   godot --headless --path . --script res://outils/placer_ennemis.gd
##
## 1. Mesure la surface utile sur une grille (zone jouable moins eau, pentes,
##    décors, endroits inaccessibles à pied, château, départ, passage).
## 2. Nombre de groupes = surface utile / espacement².
## 3. Répartit les groupes régulièrement, puis y met 1 à 3 ennemis.
##
## Réglages : scripts/bdd/data/placement_ennemis.json (même graine = même
## résultat). Résultat : scripts/bdd/data/postes_ennemis.json, lu au lancement
## par scripts/bulle_ennemis.gd. Les ennemis de main.tscn (porte du château)
## restent à leur place et comptent comme un groupe.
##
## Option : `-- <fichier.json>` écrit aussi la grille (pour dessiner la carte).

const Calques := preload("res://scripts/calques.gd")
const REGLAGES := "res://scripts/bdd/data/placement_ennemis.json"
const SORTIE := "res://scripts/bdd/data/postes_ennemis.json"

const DEMI_COTE := 245.0  # murs invisibles
const CHATEAU := Rect2(51.0, -39.0, 78.0, 78.0)  # x, z, comme verifier_monde.gd
const PORTE := Vector2(60.0, -10.0)
const DEPART := Vector2(0.0, 0.0)
const MARGE_DECOR := 0.5  # rayon d'un ennemi
const HAUTEUR_ARBRE := 3.0  # plus haut : on passe dessous, seul le tronc gêne
const RAYON_TRONC := 1.2

# Classe d'une case. L'ordre est celui des retraits annoncés.
enum { UTILE, EAU, PENTE, DECOR, INACCESSIBLE, ZONE_CHATEAU, ZONE_DEPART, COULOIR }
const NOMS := ["utile", "lac et rivière", "pentes trop raides", "décors et troncs",
	"inaccessible à pied", "château et sa marge", "autour du départ", "passage départ-porte"]

var _r: Dictionary
var _pas: float
var _n: int                    # cases par côté
var _cases := PackedByteArray()
var _hauteurs := PackedFloat32Array()
var _scene: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_r = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
	_pas = _r["pas_grille"]
	_n = int(2.0 * DEMI_COTE / _pas)
	_cases.resize(_n * _n)
	_hauteurs.resize(_n * _n)
	_scene = load("res://scenes/main.tscn").instantiate()
	# Seul le monde est mesuré : ni ennemis ajoutés, ni bulle.
	var bulle := _scene.get_node_or_null("BulleEnnemis")
	if bulle != null:
		bulle.free()
	root.add_child(_scene)
	for i in 5:
		await physics_frame

	_mesurer_terrain()
	_retirer_eau()
	# L'accès se juge sur les collisions, avant les emprises visibles : on passe
	# sous les feuillages.
	_retirer_inaccessible()
	_retirer_decors()
	_retirer_zones()

	var postes := _placer()
	var f := FileAccess.open(SORTIE, FileAccess.WRITE)
	var lignes := PackedStringArray()
	for p in postes:
		lignes.append("\t" + JSON.stringify(p))
	f.store_string("[\n" + ",\n".join(lignes) + "\n]\n")
	f.close()

	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		var g := FileAccess.open(args[0], FileAccess.WRITE)
		g.store_string(JSON.stringify({"n": _n, "cases": Array(_cases), "postes": postes,
			"porte": _postes_de_la_porte().map(func(v): return [v.x, v.y])}))
	quit()


func _centre(i: int) -> Vector2:
	return Vector2(-DEMI_COTE + (i % _n + 0.5) * _pas, -DEMI_COTE + (i / _n + 0.5) * _pas)


func _case_de(p: Vector2) -> int:
	var x := clampi(int((p.x + DEMI_COTE) / _pas), 0, _n - 1)
	var z := clampi(int((p.y + DEMI_COTE) / _pas), 0, _n - 1)
	return z * _n + x


## Un rayon vertical par case : hauteur et pente du sol, ou obstacle au-dessus.
func _mesurer_terrain() -> void:
	var sol: Node = _scene.get_node("Terrain/Sol")
	var espace := root.world_3d.direct_space_state
	var pente_min := cos(deg_to_rad(_r["pente_max"]))
	for i in _cases.size():
		var c := _centre(i)
		var requete := PhysicsRayQueryParameters3D.create(
			Vector3(c.x, 200.0, c.y), Vector3(c.x, -100.0, c.y), Calques.OBSTACLES)
		var exclus: Array[RID] = []
		var encombree := false
		for essai in 8:
			requete.exclude = exclus
			var touche := espace.intersect_ray(requete)
			if touche.is_empty():
				_cases[i] = INACCESSIBLE
				break
			if touche.collider == sol:
				_hauteurs[i] = touche.position.y
				if touche.normal.y < pente_min:
					_cases[i] = PENTE
				elif encombree:
					_cases[i] = DECOR
				break
			# Le joueur et les ennemis posés dans la scène ne sont pas du décor.
			if not touche.collider is CharacterBody3D:
				encombree = true
			exclus.append(touche.rid)


func _retirer_eau() -> void:
	var eau: MeshInstance3D = _scene.get_node("Terrain/Eau")
	var faces := eau.mesh.get_faces()
	for t in range(0, faces.size(), 3):
		var a: Vector3 = eau.global_transform * faces[t]
		var b: Vector3 = eau.global_transform * faces[t + 1]
		var c: Vector3 = eau.global_transform * faces[t + 2]
		var triangle := PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)])
		var niveau := maxf(a.y, maxf(b.y, c.y)) - 0.05
		_marquer_rectangle(minf(a.x, minf(b.x, c.x)), maxf(a.x, maxf(b.x, c.x)),
			minf(a.z, minf(b.z, c.z)), maxf(a.z, maxf(b.z, c.z)), func(i: int):
				if _hauteurs[i] < niveau and Geometry2D.is_point_in_polygon(_centre(i), triangle):
					_cases[i] = EAU)


## Appelle "action" pour chaque case dont le centre est dans le rectangle.
func _marquer_rectangle(x0: float, x1: float, z0: float, z1: float, action: Callable) -> void:
	for z in range(maxi(int((z0 + DEMI_COTE) / _pas), 0), mini(int((z1 + DEMI_COTE) / _pas) + 1, _n)):
		for x in range(maxi(int((x0 + DEMI_COTE) / _pas), 0), mini(int((x1 + DEMI_COTE) / _pas) + 1, _n)):
			var c := _centre(z * _n + x)
			if c.x >= x0 and c.x <= x1 and c.y >= z0 and c.y <= z1:
				action.call(z * _n + x)


## Emprise au sol de tout ce qui se voit (certains buissons sont sans collision).
func _retirer_decors() -> void:
	for groupe in _scene.get_children():
		if not String(groupe.name).begins_with("Decors") and groupe.name != &"ForestFar":
			continue
		for noeud in groupe.find_children("*", "Node3D", true, false) + [groupe]:
			if noeud is MeshInstance3D and noeud.mesh != null:
				_retirer_emprise(noeud.global_transform * noeud.mesh.get_aabb())
			elif noeud is MultiMeshInstance3D and noeud.multimesh != null:
				# Sans fenêtre, seul le "buffer" donne les positions (12 nombres
				# par instance, en 3 lignes), voir verifier_monde.gd.
				var mm: MultiMesh = noeud.multimesh
				var tampon := mm.buffer
				var pas_tampon := tampon.size() / maxi(mm.instance_count, 1)
				for k in mm.instance_count:
					var d := k * pas_tampon
					var t := Transform3D(
						Basis(Vector3(tampon[d], tampon[d + 4], tampon[d + 8]),
							Vector3(tampon[d + 1], tampon[d + 5], tampon[d + 9]),
							Vector3(tampon[d + 2], tampon[d + 6], tampon[d + 10])),
						Vector3(tampon[d + 3], tampon[d + 7], tampon[d + 11]))
					_retirer_emprise(noeud.global_transform * t * mm.mesh.get_aabb())


func _retirer_emprise(boite: AABB) -> void:
	if boite.size.y > HAUTEUR_ARBRE:
		var milieu := boite.get_center()
		boite = AABB(Vector3(milieu.x - RAYON_TRONC, boite.position.y, milieu.z - RAYON_TRONC),
			Vector3(2.0 * RAYON_TRONC, boite.size.y, 2.0 * RAYON_TRONC))
	_marquer_rectangle(boite.position.x - MARGE_DECOR, boite.end.x + MARGE_DECOR,
		boite.position.z - MARGE_DECOR, boite.end.z + MARGE_DECOR, func(i: int):
			if _cases[i] == UTILE:
				_cases[i] = DECOR)


## Ne garde que ce qui est relié au départ, de case voisine en case voisine.
func _retirer_inaccessible() -> void:
	var atteint := PackedByteArray()
	atteint.resize(_cases.size())
	var file: Array[int] = [_case_de(DEPART)]
	atteint[file[0]] = 1
	var tete := 0
	while tete < file.size():
		var i := file[tete]
		tete += 1
		var x := i % _n
		for v in [i - _n, i + _n, i - 1 if x > 0 else -1, i + 1 if x < _n - 1 else -1]:
			if v >= 0 and v < _cases.size() and atteint[v] == 0 and _cases[v] == UTILE:
				atteint[v] = 1
				file.append(v)
	for i in _cases.size():
		if _cases[i] == UTILE and atteint[i] == 0:
			_cases[i] = INACCESSIBLE


func _retirer_zones() -> void:
	var chateau := CHATEAU.grow(_r["marge_chateau"])
	for i in _cases.size():
		if _cases[i] != UTILE:
			continue
		var c := _centre(i)
		if chateau.has_point(c):
			_cases[i] = ZONE_CHATEAU
		elif c.distance_to(DEPART) < _r["rayon_depart"]:
			_cases[i] = ZONE_DEPART
		elif c.distance_to(Geometry2D.get_closest_point_to_segment(c, DEPART, PORTE)) \
				< _r["largeur_couloir"] * 0.5:
			_cases[i] = COULOIR


func _postes_de_la_porte() -> Array:
	return _scene.get_node("Ennemis").get_children().map(
		func(e): return Vector2(e.position.x, e.position.z))


func _placer() -> Array:
	var libres: Array[Vector2] = []
	var comptes := []
	comptes.resize(NOMS.size())
	comptes.fill(0)
	for i in _cases.size():
		comptes[_cases[i]] += 1
		if _cases[i] == UTILE:
			libres.append(_centre(i))

	var aire := _pas * _pas
	print("Zone jouable : %d m² (%d x %d m)" % [_cases.size() * aire, _n * _pas, _n * _pas])
	for k in range(1, NOMS.size()):
		print("  - %-24s %7d m²" % [NOMS[k], comptes[k] * aire])
	var surface: float = comptes[UTILE] * aire
	var espacement: float = _r["espacement_groupes"]
	var nombre := roundi(surface / (espacement * espacement))
	print("Surface utile : %d m²" % surface)
	print("Groupes : %d / %d² = %.1f -> %d" % [surface, espacement, surface / (espacement * espacement), nombre])

	var alea := RandomNumberGenerator.new()
	alea.seed = int(_r["graine"])
	var porte := _postes_de_la_porte()
	var centre_porte := Vector2.ZERO
	for p in porte:
		centre_porte += p / porte.size()

	var centres := _repartir(libres, centre_porte, nombre, alea)

	# Les plus proches du départ reçoivent les variantes les plus simples.
	var groupes := centres.slice(1)
	groupes.sort_custom(func(a, b): return a.distance_to(DEPART) < b.distance_to(DEPART))
	var zones: Array = _r["variantes_par_zone"]
	var tour := []
	tour.resize(zones.size())
	tour.fill(0)
	var postes := []
	var total := porte.size()
	for g in groupes.size():
		var zone: int = g * zones.size() / groupes.size()
		var taille := alea.randi_range(int(_r["taille_groupe_min"]), int(_r["taille_groupe_max"]))
		var membres: Array[Vector2] = [groupes[g]]
		var angle := alea.randf() * TAU
		for essai in 24:
			if membres.size() >= taille:
				break
			var p: Vector2 = groupes[g] + Vector2.from_angle(angle + essai * 2.4) \
				* float(_r["ecart_dans_le_groupe"]) * (1.0 + essai / 8)
			if _cases[_case_de(p)] == UTILE \
					and membres.all(func(m): return m.distance_to(p) > 2.0):
				membres.append(p)
		for k in membres.size():
			var variantes: Array = zones[zone]
			postes.append({"groupe": g + 1, "pnj": variantes[tour[zone] % variantes.size()],
				"x": snappedf(membres[k].x, 0.01), "y": snappedf(_sol(membres[k]), 0.01),
				"z": snappedf(membres[k].y, 0.01), "angle": snappedf(alea.randf() * TAU, 0.01)})
			tour[zone] += 1
		total += membres.size()

	_resumer(centres, total)
	return postes


## Hauteur exacte du sol, au rayon.
func _sol(p: Vector2) -> float:
	var requete := PhysicsRayQueryParameters3D.create(
		Vector3(p.x, 200.0, p.y), Vector3(p.x, -100.0, p.y), Calques.DECOR)
	var touche := root.world_3d.direct_space_state.intersect_ray(requete)
	return touche.position.y if not touche.is_empty() else 0.0


## Points éloignés les uns des autres, puis régularisés : chacun est ramené au
## milieu des cases dont il est le plus proche. Le premier (la porte) est fixe.
func _repartir(libres: Array[Vector2], fixe: Vector2, nombre: int,
		alea: RandomNumberGenerator) -> Array:
	var centres: Array[Vector2] = [fixe]
	var ecart := PackedFloat32Array()
	ecart.resize(libres.size())
	for i in libres.size():
		ecart[i] = libres[i].distance_squared_to(fixe) * (1.0 + alea.randf() * 0.05)
	while centres.size() < nombre:
		var loin := 0
		for i in libres.size():
			if ecart[i] > ecart[loin]:
				loin = i
		centres.append(libres[loin])
		for i in libres.size():
			ecart[i] = minf(ecart[i], libres[i].distance_squared_to(libres[loin]))

	for tour in 12:
		var sommes: Array[Vector2] = []
		sommes.resize(centres.size())
		sommes.fill(Vector2.ZERO)
		var comptes := PackedInt32Array()
		comptes.resize(centres.size())
		for p in libres:
			var proche := 0
			for k in range(1, centres.size()):
				if p.distance_squared_to(centres[k]) < p.distance_squared_to(centres[proche]):
					proche = k
			sommes[proche] += p
			comptes[proche] += 1
		for k in range(1, centres.size()):
			if comptes[k] == 0:
				continue
			var but: Vector2 = sommes[k] / comptes[k]
			var choix: Vector2 = centres[k]
			var meilleur := INF
			for p in libres:
				if p.distance_squared_to(but) < meilleur:
					meilleur = p.distance_squared_to(but)
					choix = p
			centres[k] = choix
	return centres


func _resumer(centres: Array, total: int) -> void:
	var minimum := INF
	var somme := 0.0
	var chateau_min := INF
	for i in centres.size():
		var proche := INF
		for j in centres.size():
			if i != j:
				proche = minf(proche, centres[i].distance_to(centres[j]))
		minimum = minf(minimum, proche)
		somme += proche
		var c: Vector2 = centres[i]
		var bord := c.clamp(CHATEAU.position, CHATEAU.end)
		chateau_min = minf(chateau_min, c.distance_to(bord))
	print("Squelettes : %d en %d groupes (porte comprise)" % [total, centres.size()])
	print("Distance entre groupes voisins : minimale %.1f m, moyenne %.1f m" % [minimum, somme / centres.size()])
	print("Distance du groupe le plus proche à l'enceinte du château : %.1f m" % chateau_min)
	if minimum < float(_r["espacement_minimal"]):
		push_error("Groupes trop serrés : %.1f m" % minimum)
