extends Node3D
## =============================================================================
## murs.gd — Les murs du labyrinthe : lesquels sont debout, et comment ils changent
## =============================================================================
## Un quadrillage de cases. Entre deux cases voisines, un passage : ouvert, ou fermé par
## un mur qui sort de terre. À chaque mugissement, les passages sont tirés à nouveau,
## avec deux promesses :
##   - rien ne change autour d'une case gelée (celles où passe le fil) ;
##   - de n'importe quelle case, on peut toujours aller à toutes les autres.
## La seconde tient parce que les cases sont reliées en arbre (union des cases, passage
## par passage), et qu'un passage gelé garde l'état qui les reliait déjà.
##
##     murs.batir(plan, reglages, hauteur_du_sol)
##     murs.commencer(navigation)      une fois les chemins des ennemis lus
##     murs.mugir()                    la poussière monte, puis les murs bougent
##
## « geler » et « a_menager » sont donnés par le monde : les cases du fil, et les corps
## qu'un mur ne doit pas soulever.

signal mugit
signal bouge(combien: int)

const Calques := preload("res://scripts/calques.gd")
const MODELES := "res://assets/lieux/labyrinthe/mur-%d.glb"
const SOUS_TERRE := 0.5       # m : ce qui recouvre un mur rentré
const PASSE := 0.3            # part sortie de terre au-dessous de laquelle un mur ne barre plus
const MARGE := 0.9            # m : un corps plus près que ça d'un mur l'empêche de se fermer
const POUSSIERES := 10        # au pied des murs les plus proches du héros seulement


## Ce qu'il y a entre deux cases.
class Passage:
	var a: int
	var b: int
	var ou: Vector2           # son milieu
	var travers: bool         # le mur va d'ouest en est : il sépare le nord du sud
	var ouvert := false
	var futur := false
	var haut := 1.0           # 1 : debout ; 0 : sous terre
	var corps: StaticBody3D
	var forme: CollisionShape3D
	var dalle: MeshInstance3D


var passages: Array[Passage] = []
var geler := func() -> Dictionary: return {}
var a_menager := func() -> Array: return []
var tirage := RandomNumberGenerator.new()
var tour := 0
var pierre: Material

var pas := 9.0
var large := 0
var long := 0
var epais := 2.0
var haut := 7.0

var _reglages: Dictionary
var _salles := {}             # case -> nom de la salle
var _fermee := ""
var _pleine := -1             # la case de la tour
var _sol: float
var _navigation: Node
var _annonce := -1.0
var _en_route: Array[Passage] = []
var _poussieres: Array[CPUParticles3D] = []


func batir(plan: Dictionary, reglages: Dictionary, matiere: Material) -> void:
	_reglages = reglages
	pierre = matiere
	pas = plan["pas_m"]
	large = int(plan["large"])
	long = int(plan["long"])
	epais = plan["epais_m"]
	haut = plan["haut_m"]
	_sol = plan["sol_m"]
	_fermee = plan.get("fermee", "")
	_pleine = case_en(int(plan["pleine"][0]), int(plan["pleine"][1]))
	for nom: String in plan["salles"]:
		var s: Array = plan["salles"][nom]
		for j in int(s[3]):
			for i in int(s[2]):
				_salles[case_en(int(s[0]) + i, int(s[1]) + j)] = nom
	for j in long:
		for i in large:
			if i + 1 < large:
				_ajouter(case_en(i, j), case_en(i + 1, j), false)
			if j + 1 < long:
				_ajouter(case_en(i, j), case_en(i, j + 1), true)
	for k in POUSSIERES:
		_poussieres.append(_poussiere())


# --- Le quadrillage -------------------------------------------------------------------

func case_en(colonne: int, rang: int) -> int:
	return rang * large + colonne


## La case de ce point du monde, ou -1 hors de l'enclos.
func case_de(x: float, z: float) -> int:
	var i := floori(x / pas + large / 2.0)
	var j := floori(z / pas + long / 2.0)
	return case_en(i, j) if i >= 0 and j >= 0 and i < large and j < long else -1


func milieu(case: int) -> Vector2:
	@warning_ignore("integer_division")
	return Vector2((case % large - (large - 1) / 2.0) * pas, (case / large - (long - 1) / 2.0) * pas)


func salle(case: int) -> String:
	return _salles.get(case, "")


## Les cases où l'on peut aller depuis celle-ci, murs tels qu'ils sont.
func voisines(case: int) -> Array[int]:
	var trouvees: Array[int] = []
	for p in passages:
		if p.ouvert and (p.a == case or p.b == case):
			trouvees.append(p.b if p.a == case else p.a)
	for autre: int in [case - 1, case + 1, case - large, case + large]:
		if autre != _pleine and salle(case) != "" and salle(case) == salle(autre) \
				and is_equal_approx(milieu(case).distance_to(milieu(autre)), pas):
			trouvees.append(autre)
	return trouvees


## Le chemin le plus court d'une case à l'autre, murs tels qu'ils sont ; vide s'il n'y en a pas.
func trajet(de: int, vers: int) -> Array[int]:
	var venu := {de: -1}
	var file: Array[int] = [de]
	while not file.is_empty() and not venu.has(vers):
		var case: int = file.pop_front()
		for autre in voisines(case):
			if not venu.has(autre):
				venu[autre] = case
				file.append(autre)
	var chemin: Array[int] = []
	if venu.has(vers):
		var case := vers
		while case != -1:
			chemin.push_front(case)
			case = venu[case]
	return chemin


# --- Tirer un nouveau labyrinthe ------------------------------------------------------

## Choisit quels passages seront ouverts (« futur »), sans rien bouger encore.
func tirer(gelees: Dictionary) -> void:
	tour += 1
	var groupes := range(large * long)
	for case: int in _salles:
		for autre: int in [case + 1, case + large]:
			if salle(case) == salle(autre):
				_unir(groupes, case, autre)
	var close := _salle_a_fermer(gelees)
	var libres: Array[Passage] = []
	var de_la_close: Array[Passage] = []
	for p in passages:
		if gelees.has(p.a) or gelees.has(p.b) or p.ouvert and _occupe(p):
			p.futur = p.ouvert
			if p.futur:
				_unir(groupes, p.a, p.b)
		elif close != "" and (salle(p.a) == close or salle(p.b) == close):
			p.futur = false
			de_la_close.append(p)
		else:
			libres.append(p)
	# Au hasard, mais plutôt un passage qui était fermé : que ça change vraiment.
	_relier(groupes, libres, float(_reglages["boucles"]))
	if close != "" and _nombre_de_groupes(groupes, close) > 1:
		_relier(groupes, de_la_close, 0.0)


func _relier(groupes: Array, choix: Array[Passage], boucles: float) -> void:
	var rangs := {}
	for p in choix:
		rangs[p] = tirage.randf() + (0.35 if p.ouvert else 0.0)
	choix.sort_custom(func(p: Passage, q: Passage) -> bool: return rangs[p] < rangs[q])
	for p in choix:
		p.futur = _unir(groupes, p.a, p.b) or tirage.randf() < boucles


# Une fois sur deux, une salle reste close de partout.
func _salle_a_fermer(gelees: Dictionary) -> String:
	if _fermee == "" or tour % 2 == 0:
		return ""
	for case: int in _salles:
		if _salles[case] == _fermee and (gelees.has(case) or _quelqu_un_dans(case)):
			return ""
	return _fermee


func _quelqu_un_dans(case: int) -> bool:
	return (a_menager.call() as Array).any(func(corps: Node3D) -> bool:
		var ici := to_local(corps.global_position)
		return case_de(ici.x, ici.z) == case)


func _racine(groupes: Array, case: int) -> int:
	while groupes[case] != case:
		groupes[case] = groupes[groupes[case]]
		case = groupes[case]
	return case


# Vrai si elles n'étaient pas encore reliées.
func _unir(groupes: Array, a: int, b: int) -> bool:
	var ra := _racine(groupes, a)
	var rb := _racine(groupes, b)
	groupes[ra] = rb
	return ra != rb


func _nombre_de_groupes(groupes: Array, sauf: String) -> int:
	var vus := {}
	for case in large * long:
		if salle(case) != sauf:
			vus[_racine(groupes, case)] = true
	return vus.size()


# Quelqu'un est dans l'ouverture : on ne ferme pas sur lui.
func _occupe(p: Passage) -> bool:
	for corps: Node3D in a_menager.call():
		var d := to_local(corps.global_position)
		var ecart := Vector2(d.x, d.z) - p.ou
		if not p.travers:
			ecart = Vector2(ecart.y, ecart.x)
		if absf(ecart.x) < pas / 2.0 and absf(ecart.y) < epais / 2.0 + MARGE:
			return true
	return false


# --- Bouger ---------------------------------------------------------------------------

## Le premier labyrinthe, posé d'un coup. [param navigation] : la carte des chemins, lue
## avec tous les murs debout ; un passage ouvert y devient un lien.
func commencer(navigation: Node) -> void:
	_navigation = navigation
	tirer({})
	for p in passages:
		p.ouvert = p.futur
		p.haut = 0.0 if p.ouvert else 1.0
		p.forme.disabled = p.ouvert
		_placer(p)
		_dire_aux_ennemis(p)


func mugir() -> void:
	if _annonce >= 0.0 or not _en_route.is_empty():
		return
	tirer(geler.call())
	_annonce = float(_reglages["annonce_s"])
	_soulever_la_poussiere()
	mugit.emit()


func en_mouvement() -> bool:
	return _annonce >= 0.0 or not _en_route.is_empty()


func _physics_process(delta: float) -> void:
	if _annonce >= 0.0:
		_annonce -= delta
		if _annonce < 0.0:
			_partir()
	var duree := float(_reglages["bouge_s"])
	for p: Passage in _en_route.duplicate():
		p.haut = move_toward(p.haut, 0.0 if p.ouvert else 1.0, delta / duree)
		_placer(p)
		if p.ouvert and not p.forme.disabled and p.haut < PASSE:
			p.forme.disabled = true
			_dire_aux_ennemis(p)
		if p.haut == (0.0 if p.ouvert else 1.0):
			_en_route.erase(p)


func _partir() -> void:
	var gelees: Dictionary = geler.call()
	for p in passages:
		if p.futur == p.ouvert:
			continue
		# Depuis l'annonce, le fil est entré là, ou quelqu'un passe : ce mur attendra. Un
		# passage qui devait s'ouvrir s'ouvre toujours : sans lui, une case serait coupée.
		if p.ouvert and (gelees.has(p.a) or gelees.has(p.b) or _occupe(p)):
			continue
		p.ouvert = p.futur
		if not p.ouvert:
			# Il barre dès qu'il sort de terre : personne ne se fait soulever.
			p.forme.disabled = false
			_dire_aux_ennemis(p)
		_en_route.append(p)
	bouge.emit(_en_route.size())


func _placer(p: Passage) -> void:
	var t := smoothstep(0.0, 1.0, p.haut)
	p.dalle.position.y = lerpf(-haut - SOUS_TERRE, 0.0, t)
	if p.haut > 0.0 and p.haut < 1.0:  # il racle
		p.dalle.position.x = sin(p.haut * 90.0) * 0.025
	p.dalle.visible = p.haut > 0.0


func _dire_aux_ennemis(p: Passage) -> void:
	if _navigation == null:
		return
	if p.forme.disabled:
		var sens := (Vector3(0, 0, 1) if p.travers else Vector3(1, 0, 0)) * epais / 2.0
		var ici := Vector3(p.ou.x, _sol, p.ou.y)
		_navigation.relier(p, to_global(ici - sens), to_global(ici + sens))
	else:
		_navigation.delier(p)


# --- Ce qu'on voit --------------------------------------------------------------------

func _ajouter(a: int, b: int, travers: bool) -> void:
	if salle(a) != "" and salle(a) == salle(b):
		return
	var p := Passage.new()
	p.a = a
	p.b = b
	p.travers = travers
	p.ou = (milieu(a) + milieu(b)) / 2.0
	p.corps = StaticBody3D.new()
	p.corps.collision_layer = Calques.DECOR
	p.corps.collision_mask = 0
	p.forme = CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(pas, haut, epais)
	p.forme.shape = boite
	p.forme.position.y = haut / 2.0
	p.corps.add_child(p.forme)
	p.dalle = MeshInstance3D.new()
	p.dalle.mesh = maillage(MODELES % (passages.size() * 7 % 3 + 1))
	p.dalle.material_override = pierre
	p.corps.add_child(p.dalle)
	p.corps.position = Vector3(p.ou.x, _sol, p.ou.y)
	p.corps.rotation.y = (0.0 if travers else PI / 2.0) + (PI if passages.size() % 2 else 0.0)
	add_child(p.corps)
	passages.append(p)


static var _maillages := {}

## Le maillage d'une pièce .glb.
static func maillage(chemin: String) -> Mesh:
	if not _maillages.has(chemin):
		var racine := (load(chemin) as PackedScene).instantiate()
		var trouves := racine.find_children("*", "MeshInstance3D", true, false)
		_maillages[chemin] = (racine if racine is MeshInstance3D else trouves[0]).mesh
		racine.free()
	return _maillages[chemin]


func _soulever_la_poussiere() -> void:
	var corps: Array = a_menager.call()
	if corps.is_empty():
		return
	var ici := to_local(corps[0].global_position)
	var vont := passages.filter(func(p: Passage) -> bool: return p.futur != p.ouvert)
	vont.sort_custom(func(p: Passage, q: Passage) -> bool:
		return p.ou.distance_squared_to(Vector2(ici.x, ici.z)) < q.ou.distance_squared_to(Vector2(ici.x, ici.z)))
	for k in _poussieres.size():
		_poussieres[k].emitting = k < vont.size()
		if k < vont.size():
			_poussieres[k].position = Vector3(vont[k].ou.x, _sol + 0.1, vont[k].ou.y)
			_poussieres[k].rotation.y = 0.0 if vont[k].travers else PI / 2.0


func _poussiere() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * 1.5
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	var rond := GradientTexture2D.new()
	rond.gradient = Gradient.new()
	rond.gradient.colors = PackedColorArray([Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	rond.fill = GradientTexture2D.FILL_RADIAL
	rond.fill_from = Vector2(0.5, 0.5)
	rond.fill_to = Vector2(0.5, 0.0)
	rond.width = 32
	rond.height = 32
	m.albedo_texture = rond
	carre.material = m
	p.mesh = carre
	p.amount = 26
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.0
	p.lifetime = float(_reglages["annonce_s"]) + float(_reglages["bouge_s"]) * 0.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(pas / 2.0 - 1.2, 0.05, epais / 2.0 + 0.3)
	p.direction = Vector3.UP
	p.spread = 35.0
	p.gravity = Vector3(0, -0.15, 0)
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.9
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.5
	var fondu := Gradient.new()
	fondu.colors = PackedColorArray([Color(0.50, 0.41, 0.31, 0.0), Color(0.50, 0.41, 0.31, 0.5), Color(0.50, 0.41, 0.31, 0.0)])
	fondu.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	p.color_ramp = fondu
	add_child(p)
	return p
