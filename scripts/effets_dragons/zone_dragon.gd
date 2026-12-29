extends Node3D
## =============================================================================
## zone_dragon.gd — La zone d'une attaque de dragon : l'annonce, le coup, la trace
## =============================================================================
## Purement visuel : l'attaque décide de la zone, du moment et des morts. Le terrain lui-même
## prévient : l'herbe roussit, se fend et se soulève en mottes, dans la matière du dragon. La
## limite est une fente où la braise perce, et le sol abîmé se perd dans l'herbe : ni trait
## tiré au compas, ni tapis posé. Tout suit le relief. Réglages : effets_dragons.json.
##
##     zone.annoncer(tour, depuis, annonce_s)  # « tour » : le bord exact, en points du monde
##     zone.frapper()                          # le coup tombe ; la zone s'efface toute seule
##     zone.lacher()                           # l'attaque s'arrête : sans coup, tout disparaît
##
## Le bord dessiné est lu dans un relevé (hauteur du sol, distance au bord) fait une fois par
## annonce. Tout se calcule dans un fil : rien ne saccade. Le bord paraît le premier, les mottes
## ensuite : même sur un ordinateur chargé, on sait tout de suite où ne pas rester.

const SolBrise := preload("res://scripts/effets_zone/sol_brise.gd")
const Nuees := preload("res://scripts/effets_dragons/nuees.gd")
const TERRE := preload("res://scripts/effets_dragons/terre.gdshader")
const MOTTES := preload("res://scripts/effets_dragons/mottes.gdshader")
const BORD_DEVANT := preload("res://scripts/effets_dragons/bord_devant.gdshader")
const HERBE := preload("res://assets/matieres/herbe.webp")
const PAS_SOL := 2.0      # un rayon tous les 2 m pour le relief
const PAS_FIN := 0.5      # le relevé donné aux shaders
const MARGE := 2.5        # le relevé dépasse la zone, pour ce qui retombe à côté
const AU_DESSUS := 0.05
const DEHORS := 1.1       # le sol abîmé dépasse la zone et se perd dans l'herbe (bord.gdshaderinc)
const MOTTE_DEHORS := 0.3 # une motte à cheval sur le bord se lève si elle ne sort pas plus
const POSEE := 0.26       # le tirage d'un morceau qui ne se lève jamais, pour « levees » sous 0,98
const BORD_LARGE := 1.6   # bord_devant.gdshader ne dessine rien plus loin du bord
const PROFOND := 12.0     # pas de sol jusque-là : c'est le vide, à côté d'un pont ou d'une île
const RANGS := 4          # zones qui se croisent : la dernière annoncée se dessine au-dessus
const VAPEUR := Color(0.7, 0.75, 0.76)
const GESTES := ["esquiver", "parer", "aucun"]  # comme dans lisere.gdshaderinc

static var _annoncees := 0

var dragon: Node3D         # qui frappe
var fiche := {}            # la ligne de cette attaque
var matiere := {}          # celle de ce dragon
var temps := 0.0           # secondes depuis l'annonce
var age := -1.0            # secondes depuis le coup
var annonce_s := 1.0
var pieces: Array = []
var hasard := RandomNumberGenerator.new()

var _tour := PackedVector2Array()  # le bord, par rapport au nœud
var _origine := Vector2.ZERO
var _portee := 1.0
var _coin := Vector2.ZERO
var _cotes := Vector2i.ONE         # du relevé fin
var _gros := PackedFloat32Array()  # hauteurs, tous les PAS_SOL
var _gros_cotes := Vector2i.ONE
var _manque := PackedByteArray()   # 1 : pas de sol sous ce point de _gros
var _rebords := {}                 # près du vide, le relevé fin : hauteur, ou NAN
var _fines := PackedFloat32Array() # hauteurs, tous les PAS_FIN ; vide quand il y a du sol partout
var _trous := PackedByteArray()    # 1 : le vide, tous les PAS_FIN ; vide quand il y a du sol partout
var _bords := PackedFloat32Array() # mètres jusqu'au bord, tous les PAS_FIN
var _releve: ImageTexture
var _rang := 0
var eau := -1000.0        # hauteur de l'eau, dans le monde : le bord et les flammes restent dessus
var _surface := -1000.0    # la même hauteur, par rapport au nœud
var _tache := -1
var _fait := {}
var _du_sol: Array[ShaderMaterial] = []   # matières qui lisent terre.gdshaderinc
var _nuees: Array[MultiMeshInstance3D] = []      # de l'annonce : elles lisent « temps »
var _du_coup: Array[MultiMeshInstance3D] = []    # du coup : elles lisent « age »
var _finies := false
var _vapeur := {}


func _init() -> void:
	top_level = true
	process_mode = Node.PROCESS_MODE_PAUSABLE
	add_to_group("effets_dragons")
	add_to_group("annonce_sol")


func _exit_tree() -> void:
	if _tache >= 0:
		WorkerThreadPool.wait_for_task_completion(_tache)
		_tache = -1


func annoncer(tour: PackedVector3Array, depuis: Vector3, duree: float) -> void:
	global_transform = Transform3D(Basis.IDENTITY, depuis)
	annonce_s = duree
	hasard.seed = hash(depuis)
	_tour.clear()
	for point in tour:
		_tour.append(Vector2(point.x - depuis.x, point.z - depuis.z))
	_origine = Vector2(fiche.get("origine_x", 0.0), 0.0)
	_portee = 0.1
	for point in _tour:
		_portee = maxf(_portee, point.length())
	_relever_le_sol()
	_tache = WorkerThreadPool.add_task(_travailler, true, "sol d'un dragon")


func frapper() -> void:
	_recevoir()
	age = 0.0
	remove_from_group("annonce_sol")
	for nuage in _nuees:  # ce qui annonçait finit sa vie, rien ne renaît
		nuage.material_override.set_shader_parameter("boucle_s", 0.0)
		nuage.material_override.set_shader_parameter("force", 0.0)
	_frapper()
	if not _vapeur.is_empty():
		nuee_du_coup(Nuees.VAPEUR, Nuees.carre(), _vapeur["jaillit"], {"teinte": VAPEUR, "opacite": 0.75, "large": 1.3})
	_suivre()


func lacher() -> void:
	if age < 0.0:
		queue_free()


func _physics_process(delta: float) -> void:
	temps += delta
	if _tache >= 0 and WorkerThreadPool.is_task_completed(_tache):
		_recevoir()
	if age >= 0.0:
		age += delta
		if age > float(fiche["reste_s"]):
			queue_free()
	_suivre()


func _suivre() -> void:
	var part := clampf(temps / maxf(annonce_s, 0.01), 0.0, 1.0)
	for m in _du_sol:
		m.set_shader_parameter("part", part)
		m.set_shader_parameter("age", age)
	for nuage in _nuees:
		nuage.material_override.set_shader_parameter("temps", temps)
		if age < 0.0:
			nuage.material_override.set_shader_parameter("force", clampf(0.25 + part, 0.0, 1.0))
	for nuage in _du_coup:
		nuage.material_override.set_shader_parameter("temps", age)
	_avancer(part)


# --- À écrire dans une attaque -----------------------------------------------------------

## Dans le fil : remplir des grains à partir de « pieces ». Rend ce que _montrer() attend.
func _semer() -> Dictionary:
	return {}


func _montrer(_grains: Dictionary) -> void:
	pass


func _frapper() -> void:
	pass


func _avancer(_part: float) -> void:
	pass


## Secondes entre le coup et son passage en ce point.
func _quand(_p: Vector3) -> float:
	return 0.0


# --- Le terrain ------------------------------------------------------------------------------

func _relever_le_sol() -> void:
	var cadre := Rect2(_tour[0], Vector2.ZERO)
	for point in _tour:
		cadre = cadre.expand(point)
	cadre = cadre.grow(MARGE)
	_coin = cadre.position
	_gros_cotes = Vector2i((cadre.size / PAS_SOL).ceil()) + Vector2i.ONE
	_cotes = (_gros_cotes - Vector2i.ONE) * roundi(PAS_SOL / PAS_FIN) + Vector2i.ONE
	_gros.resize(_gros_cotes.x * _gros_cotes.y)
	var exclus: Array[RID] = []
	for groupe in ["joueur", "boss", "ennemis"]:
		for corps in get_tree().get_nodes_in_group(groupe):
			if corps is CollisionObject3D:
				exclus.append(corps.get_rid())
	_surface = eau + 0.03 - global_position.y
	var monde := get_world_3d().direct_space_state
	var requete := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.DOWN, 1, exclus)
	_manque.resize(_gros.size())
	for z in _gros_cotes.y:
		for x in _gros_cotes.x:
			var i := z * _gros_cotes.x + x
			var h := _sonder(monde, requete, _coin + Vector2(x, z) * PAS_SOL)
			_manque[i] = int(is_nan(h))
			_gros[i] = 0.0 if is_nan(h) else h
	if _manque.has(1):
		_sonder_les_rebords(monde, requete)


# Hauteur du sol sous ce point, par rapport au nœud ; NAN au-dessus du vide.
func _sonder(monde: PhysicsDirectSpaceState3D, requete: PhysicsRayQueryParameters3D, p: Vector2) -> float:
	var ici := global_position + Vector3(p.x, 0.0, p.y)
	requete.from = ici + Vector3.UP * 5.0
	requete.to = ici + Vector3.DOWN * PROFOND
	var touche := monde.intersect_ray(requete)
	if touche.is_empty():
		return _surface if _surface > -PROFOND else NAN
	return maxf(touche.position.y - global_position.y, _surface)


# Un pont est plus étroit que deux pas du relevé : là où le sol s'arrête, on regarde de plus près.
func _sonder_les_rebords(monde: PhysicsDirectSpaceState3D, requete: PhysicsRayQueryParameters3D) -> void:
	var fin := roundi(PAS_SOL / PAS_FIN)
	for z in _gros_cotes.y - 1:
		for x in _gros_cotes.x - 1:
			var i := z * _gros_cotes.x + x
			var manquent := _manque[i] + _manque[i + 1] + _manque[i + _gros_cotes.x] + _manque[i + _gros_cotes.x + 1]
			if manquent == 0 or manquent == 4:
				continue
			for n in (fin + 1) * (fin + 1):
				var ou := Vector2i(x * fin + n % (fin + 1), z * fin + n / (fin + 1))
				var k := ou.y * _cotes.x + ou.x
				if not _rebords.has(k):
					_rebords[k] = _sonder(monde, requete, _coin + Vector2(ou) * PAS_FIN)


# Dans le fil : le relevé fin, avec ses trous. Au bord du vide, un trou prend la hauteur du sol
# voisin : le dessin reste à plat jusqu'au bout du pont.
func _creuser_les_trous() -> void:
	if not _manque.has(1):
		return
	var fin := roundi(PAS_SOL / PAS_FIN)
	var hauteurs := PackedFloat32Array()
	var trous := PackedByteArray()
	hauteurs.resize(_cotes.x * _cotes.y)
	trous.resize(hauteurs.size())
	for z in _cotes.y:
		for x in _cotes.x:
			var i := z * _cotes.x + x
			var h := _lire(_gros, _gros_cotes, PAS_SOL, _coin + Vector2(x, z) * PAS_FIN)
			if not _rebords.has(i):
				trous[i] = _manque[z / fin * _gros_cotes.x + x / fin]
			elif is_nan(_rebords[i]):
				trous[i] = 1
				h = _sol_voisin(x, z, h)
			else:
				h = _rebords[i]
			hauteurs[i] = h
	_fines = hauteurs
	_trous = trous


func _sol_voisin(x: int, z: int, sinon: float) -> float:
	for loin in range(1, 5):
		for sens: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var ou := Vector2i(x, z) + sens * loin
			if ou.x < 0 or ou.y < 0 or ou.x >= _cotes.x or ou.y >= _cotes.y:
				continue
			var h: float = _rebords.get(ou.y * _cotes.x + ou.x, NAN)
			if not is_nan(h):
				return h
	return sinon


## Le sol sous ce point, par rapport au nœud.
func sol(p: Vector2) -> float:
	if not _fines.is_empty():
		return _lire(_fines, _cotes, PAS_FIN, p)
	return _lire(_gros, _gros_cotes, PAS_SOL, p)


## Rien sous ce point : ni terre ni pierres à y dessiner.
func dans_le_vide(p: Vector2) -> bool:
	if _trous.is_empty():
		return false
	var ou := Vector2i(((p - _coin) / PAS_FIN).round()).clamp(Vector2i.ZERO, _cotes - Vector2i.ONE)
	return _trous[ou.y * _cotes.x + ou.x] == 1


## Comme _au_bord(), en bien plus rapide : à quelques centimètres près, une fois le relevé fait.
func pres_du_bord(p: Vector2) -> float:
	return _lire(_bords, _cotes, PAS_FIN, p)


func _lire(table: PackedFloat32Array, cotes: Vector2i, pas: float, p: Vector2) -> float:
	var q := ((p - _coin) / pas).clamp(Vector2.ZERO, Vector2(cotes) - Vector2(1.001, 1.001))
	var i := int(q.y) * cotes.x + int(q.x)
	var fx := q.x - floorf(q.x)
	return lerpf(lerpf(table[i], table[i + 1], fx), lerpf(table[i + cotes.x], table[i + cotes.x + 1], fx), q.y - floorf(q.y))


# Dans le fil : relevé, morceaux, nappe, mottes et grains.
func _travailler() -> void:
	_creuser_les_trous()
	var grille := _mesurer_le_bord()
	var releve := PackedFloat32Array()
	releve.resize(_cotes.x * _cotes.y * 2)
	for z in _cotes.y:
		for x in _cotes.x:
			var i := z * _cotes.x + x
			releve[i * 2] = sol(_coin + Vector2(x, z) * PAS_FIN)
			releve[i * 2 + 1] = _bords[i]
	var image := Image.create_from_data(_cotes.x, _cotes.y, false, Image.FORMAT_RGF, releve.to_byte_array())
	image.convert(Image.FORMAT_RGH)
	_fait["releve"] = image
	_fait["grille"] = grille
	_montrer_le_bord.call_deferred(image, grille)
	var morceaux := _morceaux_du_sol()
	pieces = morceaux.filter(func(piece: Array) -> bool: return pres_du_bord(piece[1]) > 0.05)
	if pieces.is_empty():
		pieces = morceaux
	var nappe := SolBrise.nappe(morceaux, 0.0)
	var sommets: PackedVector3Array = nappe[Mesh.ARRAY_VERTEX]
	for i in sommets.size():
		sommets[i].y = sol(Vector2(sommets[i].x, sommets[i].z)) + AU_DESSUS
	nappe[Mesh.ARRAY_VERTEX] = sommets
	_fait["nappe"] = nappe
	var levees := float(fiche["levees"])
	_fait["mottes"] = SolBrise.blocs(morceaux.filter(func(piece: Array) -> bool:
		return fposmod(piece[2] * 3.77, 1.0) < levees), float(fiche["epaisseur_m"]), Color.WHITE)
	_fait["grains"] = _semer()
	_fait["vapeur"] = _semer_la_vapeur()


# Mètres jusqu'au bord, partout dans le relevé. Une case loin du bord se devine d'après ses quatre
# coins ; près de lui, on ne mesure que les côtés qui peuvent être les plus proches. Rend de quoi
# dessiner le bord : une grille qui suit le relief, là où il passe.
func _mesurer_le_bord() -> Array:
	var fin := roundi(PAS_SOL / PAS_FIN)
	var coins := PackedFloat32Array()
	for z in _gros_cotes.y:
		for x in _gros_cotes.x:
			coins.append(_au_bord(_coin + Vector2(x, z) * PAS_SOL))
	_bords.resize(_cotes.x * _cotes.y)
	var sommets := PackedVector3Array()
	var indices := PackedInt32Array()
	for z in _gros_cotes.y - 1:
		for x in _gros_cotes.x - 1:
			var ici := _coin + Vector2(x, z) * PAS_SOL
			var i := z * _gros_cotes.x + x
			var a := coins[i]
			var b := coins[i + 1]
			var c := coins[i + _gros_cotes.x]
			var d := coins[i + _gros_cotes.x + 1]
			var pres := minf(minf(absf(a), absf(b)), minf(absf(c), absf(d)))
			var cotes: Array[PackedVector2Array] = []
			if pres < PAS_SOL * 1.3:
				cotes = _cotes_proches(ici + Vector2.ONE * PAS_SOL * 0.5)
			for fz in fin + int(z == _gros_cotes.y - 2):
				for fx in fin + int(x == _gros_cotes.x - 2):
					var p := ici + Vector2(fx, fz) * PAS_FIN
					var bord := lerpf(lerpf(a, b, float(fx) / fin), lerpf(c, d, float(fx) / fin), float(fz) / fin)
					if not cotes.is_empty():
						bord = INF
						for cote in cotes:
							bord = minf(bord, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, cote[0], cote[1])))
						bord = sqrt(bord) * (1.0 if Geometry2D.is_point_in_polygon(p, _tour) else -1.0)
					_bords[(z * fin + fz) * _cotes.x + x * fin + fx] = bord
			if pres < BORD_LARGE + PAS_SOL * 0.71:
				var k := sommets.size()
				for n in 9:
					var p := ici + Vector2(n % 3, n / 3) * PAS_SOL * 0.5
					sommets.append(Vector3(p.x, sol(p) + AU_DESSUS, p.y))
				for n: int in [0, 1, 3, 4]:
					if dans_le_vide(ici + Vector2(n % 3 + 0.5, n / 3 + 0.5) * PAS_SOL * 0.5):
						continue
					indices.append_array([k + n, k + n + 1, k + n + 3, k + n + 1, k + n + 4, k + n + 3])
	var grille := []
	grille.resize(Mesh.ARRAY_MAX)
	grille[Mesh.ARRAY_VERTEX] = sommets
	grille[Mesh.ARRAY_INDEX] = indices
	return grille


# Les côtés dont un point d'une case de PAS_SOL, autour de [param milieu], peut être le plus près.
func _cotes_proches(milieu: Vector2) -> Array[PackedVector2Array]:
	var loins := PackedFloat32Array()
	var pres := INF
	for i in _tour.size():
		loins.append(milieu.distance_to(Geometry2D.get_closest_point_to_segment(milieu, _tour[i], _tour[(i + 1) % _tour.size()])))
		pres = minf(pres, loins[i])
	var cotes: Array[PackedVector2Array] = []
	for i in _tour.size():
		if loins[i] <= pres + PAS_SOL * 1.42:
			cotes.append(PackedVector2Array([_tour[i], _tour[(i + 1) % _tour.size()]]))
	return cotes


# Le sol dessiné, plus large que la zone : les mêmes morceaux, sans les couper à son bord. Ceux
# qui en sortent trop restent posés.
func _morceaux_du_sol() -> Array:
	var tour := PackedVector3Array()
	var agrandi := Geometry2D.offset_polygon(_tour, DEHORS, Geometry2D.JOIN_ROUND)
	for point in (_tour if agrandi.is_empty() else agrandi[0]):
		tour.append(Vector3(point.x, 0.0, point.y))
	var pas := float(fiche["morceau_m"])
	var morceaux := SolBrise.decouper([tour], pas, func(germe: Vector2) -> bool: return pres_du_bord(germe) > -DEHORS - pas * 1.6)
	var poses := morceaux.filter(func(piece: Array) -> bool: return not dans_le_vide(piece[1]))
	if not poses.is_empty():
		morceaux = poses
	for piece: Array in morceaux:
		for point: Vector2 in piece[0]:
			if pres_du_bord(point) < 0.2 - MOTTE_DEHORS and _au_bord(point) < -MOTTE_DEHORS:
				piece[2] = POSEE
				break
	return morceaux


# Mètres jusqu'au bord, négatifs dehors.
func _au_bord(p: Vector2) -> float:
	var pres := INF
	for i in _tour.size():
		pres = minf(pres, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, _tour[i], _tour[(i + 1) % _tour.size()])))
	return sqrt(pres) * (1.0 if Geometry2D.is_point_in_polygon(p, _tour) else -1.0)


# Ce qu'il faut savoir d'abord : où est le bord. Les mottes se soulèvent dessous quand elles sont prêtes.
func _montrer_le_bord(image: Image, grille: Array) -> void:
	if _releve != null:
		return
	_releve = ImageTexture.create_from_image(image)
	_rang = _annoncees % RANGS
	_annoncees += 1
	if fiche["geste"] != "aucun":
		_poser(SolBrise.maillage(grille), BORD_DEVANT, 1 + _rang)
		_suivre()


func _recevoir() -> void:
	if _tache >= 0:
		WorkerThreadPool.wait_for_task_completion(_tache)
		_tache = -1
	if _finies:
		return
	_finies = true
	_montrer_le_bord(_fait["releve"], _fait["grille"])
	_poser(SolBrise.maillage(_fait["nappe"]), TERRE, _rang - RANGS)  # sous les flammes, comme le talus du mur
	_poser(SolBrise.maillage(_fait["mottes"]), MOTTES)
	_montrer(_fait["grains"])
	_vapeur = _fait["vapeur"]
	if not _vapeur.is_empty():
		nuee(Nuees.VAPEUR, Nuees.carre(), _vapeur["monte"], {"teinte": VAPEUR, "boucle_s": 1.5, "opacite": 0.6})
	_fait = {}


func _poser(forme: ArrayMesh, shader: Shader, rang := 0) -> void:
	var noeud := MeshInstance3D.new()
	noeud.mesh = forme
	var m := matiere_du_sol(shader)
	m.render_priority = rang
	noeud.material_override = m
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.custom_aabb = AABB(Vector3(-_portee - 2.0, -6.0, -_portee - 2.0), Vector3(_portee * 2.0 + 4.0, 16.0, _portee * 2.0 + 4.0))
	add_child(noeud)
	_du_sol.append(m)


func matiere_du_sol(shader: Shader) -> ShaderMaterial:
	var m := Nuees.matiere(shader, {"terre": Nuees.TERRE, "herbe": HERBE, "origine": _origine, "portee": _portee})
	donner_le_releve(m)
	for reglages: Dictionary in [matiere["sol"], fiche["sol"]]:
		for nom: String in reglages:
			if not nom.begins_with("_"):
				var valeur: Variant = reglages[nom]
				m.set_shader_parameter(nom, Color(valeur) if valeur is String else valeur)
	m.set_shader_parameter("reste_s", fiche["reste_s"])
	donner_le_bord(m, fiche["geste"], fiche["bord"])
	return m


## Le bord de ce geste, tel qu'il est réglé pour tous les ennemis (effets_zone.json).
static func donner_le_bord(m: ShaderMaterial, geste: String, bord: Dictionary) -> void:
	m.set_shader_parameter("geste", GESTES.find(geste))
	for nom: String in bord:
		var valeur: Variant = bord[nom]
		if valeur is String:
			m.set_shader_parameter("lisere_vif" if nom == "vif" else nom, Color(valeur))
		elif valeur is float:
			m.set_shader_parameter(nom, valeur)


func donner_le_releve(m: ShaderMaterial) -> void:
	m.set_shader_parameter("releve", _releve)
	m.set_shader_parameter("eau", _surface)
	# Le premier point du relevé est au milieu de son pixel.
	var pas := Vector2.ONE * PAS_FIN
	var taille := Vector2(_cotes) * pas
	m.set_shader_parameter("cadre", Vector4(_coin.x - pas.x / 2.0, _coin.y - pas.y / 2.0, 1.0 / taille.x, 1.0 / taille.y))


# --- De quoi semer -----------------------------------------------------------------------------

## Un point du sol frappé, pris au hasard, à la bonne hauteur.
func un_point() -> Vector3:
	var piece: Array = pieces[hasard.randi() % pieces.size()]
	var points: PackedVector2Array = piece[0]
	var p := points[hasard.randi() % points.size()].lerp(piece[1], hasard.randf())
	for i in 4:  # un morceau à cheval sur le bord : on se rapproche de son milieu, qui est dedans
		if pres_du_bord(p) > 0.0:
			break
		p = p.lerp(piece[1], 0.5)
	return Vector3(p.x, sol(p), p.y)


## Un point près du bord, d'un côté ou de l'autre.
func un_point_du_bord() -> Vector3:
	var tout := 0.0
	for i in _tour.size():
		tout += _tour[i].distance_to(_tour[(i + 1) % _tour.size()])
	var reste := hasard.randf() * tout
	var p := _tour[0]
	for i in _tour.size():
		var suivant := _tour[(i + 1) % _tour.size()]
		var long := _tour[i].distance_to(suivant)
		if reste <= long:
			p = _tour[i].move_toward(suivant, reste)
			break
		reste -= long
	p += Vector2.from_angle(hasard.randf() * TAU) * hasard.randf_range(0.0, 0.6)
	return Vector3(p.x, sol(p), p.y)


func loin(p: Vector3) -> float:
	return Vector2(p.x, p.z).length() / _portee


## Des pierres posées sur la zone, pour trembler pendant l'annonce ; une sur trois à cheval sur
## le bord, qu'elles brouillent. Rend leurs places, à relancer au coup : [place, taille, tirage].
func semer_des_pierres(grains: PackedFloat32Array, combien: int) -> Array:
	var places := []
	for i in combien:
		var pierre := [un_point_du_bord() if i % 3 == 0 else un_point(), hasard.randf_range(0.1, 0.34), hasard.randf()]
		Nuees.grain(grains, pierre[0], Vector3.ZERO, 0.0, Nuees.TOUJOURS, pierre[1], Vector3.ZERO, pierre[2])
		places.append(pierre)
	return places


## La poussière qui sort des fentes pendant l'annonce.
func semer_la_poussiere(combien: int) -> PackedFloat32Array:
	var grains := PackedFloat32Array()
	for i in combien:
		Nuees.grain(grains, un_point() + Vector3.UP * 0.1, Vector3(0, hasard.randf_range(0.3, 0.8), 0), hasard.randf_range(0.1, 1.0),
			hasard.randf_range(0.7, 1.2), hasard.randf_range(0.7, 1.4), Vector3(0, 0.4, hasard.randf_range(-0.6, 0.6)), hasard.randf(), 0.8)
	return grains


# Sur l'eau, ni mottes ni fentes : elle fume, puis le coup la fait jaillir en vapeur.
func _semer_la_vapeur() -> Dictionary:
	var mouilles := pieces.filter(func(piece: Array) -> bool: return sol(piece[1]) < _surface + 0.02)
	var combien := roundi(float(fiche.get("vapeur", 0)) * mouilles.size() / maxi(pieces.size(), 1))
	if combien == 0:
		return {}
	var monte := PackedFloat32Array()
	var jaillit := PackedFloat32Array()
	for i in combien:
		var p: Vector2 = mouilles[hasard.randi() % mouilles.size()][1]
		p += Vector2.from_angle(hasard.randf() * TAU) * hasard.randf() * float(fiche["morceau_m"]) * 0.5
		var ici := Vector3(p.x, sol(p) + 0.1, p.y)
		Nuees.grain(monte, ici, Vector3(0, hasard.randf_range(0.1, 0.5), 0), hasard.randf() * 1.0, hasard.randf_range(1.0, 1.5),
			hasard.randf_range(1.1, 2.2), Vector3(0, 0.3, 0), hasard.randf(), 0.5)
		Nuees.grain(jaillit, ici, Vector3(hasard.randf_range(-1, 1), hasard.randf_range(2.5, 6.5), hasard.randf_range(-1, 1)), _quand(ici) + hasard.randf() * 0.15,
			hasard.randf_range(1.6, 3.2), hasard.randf_range(2.6, 5.0), Vector3(0, 1.3, 0), hasard.randf(), 0.9)
	return {"monte": monte, "jaillit": jaillit}


## Une nuée de l'annonce : elle suit « temps » et s'efface avec l'annonce.
func nuee(shader: Shader, forme: Mesh, grains: PackedFloat32Array, reglages := {}) -> MultiMeshInstance3D:
	var nuage := Nuees.nuee(self, shader, forme, grains, reglages)
	_nuees.append(nuage)
	return nuage


## Une nuée du coup : ses naissances se comptent à partir de lui.
func nuee_du_coup(shader: Shader, forme: Mesh, grains: PackedFloat32Array, reglages := {}) -> MultiMeshInstance3D:
	var nuage := Nuees.nuee(self, shader, forme, grains, reglages)
	if shader == Nuees.PIERRES:
		donner_le_releve(nuage.material_override)
	_du_coup.append(nuage)
	return nuage


## Des teintes données en texte, prêtes pour un shader.
func teintes(noms: Dictionary) -> Dictionary:
	var rendu := {}
	for nom: String in noms:
		rendu[nom] = Color(matiere[noms[nom]])
	return rendu
