extends Node3D
## =============================================================================
## demonstration.gd — Les zones d'attaque, une à une, sans combat ni dégâts
## =============================================================================
## Pour juger et régler les effets : scenes/effets_zone/demonstration.tscn. Une dalle, le
## héros, une silhouette de Sauron. montrer(nom, faux) rejoue le dessin d'avant ;
## montrer(nom, vrai) le nouveau. Les tailles de zone sont celles de ses attaques.
## Lancée seule, la scène les enchaîne.

signal montree

const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const SolBrise := preload("res://scripts/effets_zone/sol_brise.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const ORDRE := ["ombre", "cercle", "vide", "neant", "griffe"]
const CERCLE := {"rayon": 9.0, "hauteur": 0.8, "epaisseur": 0.4, "nombre": 28}
const ANNONCE_S := 2.5
const RAYON_DALLE := 25.0
const COTES_DU_ROND := 12  # comme zone_ronde() de magie.gd
const CASE := 5.0
const ROUGE := Color(1.0, 0.165, 0.122)
const JAUNE := Color(1.0, 0.824, 0.122)
const ROI := "res://scripts/boss_final/sorcier/corps_sorcier.gd"
const HAUTEUR_DU_SORCIER := 4.0  # au milieu des duels ; les zones sont celles de cette taille
const PLACE_DU_SORCIER := Vector3(0.0, 0.0, -9.0)
const GESTES_DU_ROI := {"ombre": "frappe", "vide": "grand_sort", "neant": "rayon", "griffe": "grand_sort", "cercle": "grand_sort"}
const GESTES := {"ombre": "Staff_Attack", "vide": "Spell2", "neant": "Staff_Attack", "griffe": "Spell2", "cercle": "Spell2"}

## La matière d'une vraie dalle, à donner avant d'entrer en scène ; sinon un damier.
var matiere_du_sol: Material

## Le héros sort des zones rouges et pare les jaunes, comme dans un vrai duel.
var joueur: CharacterBody3D
var sorcier: Node3D
var en_cours := ""
var temps := 0.0          # depuis l'annonce
var apres_s := 1.8        # ce qu'on regarde encore après le coup
var teintes := [Color(0.3, 0.29, 0.36), Color(0.35, 0.34, 0.42)]  # à changer avant d'entrer en scène

var _nouveau := true
var _effet: Node3D        # effet_zone.gd, ou cercle.gd
var _dessins: Array = []  # l'ancien dessin
var _zones: Array = []
var _frappe := false
var _pare := false
var _cote := ""
var _sol := {}            # Vector2i -> [morceaux], comme gestes/dalle.gd
var _images := {}
var _matieres: Array = []


func _ready() -> void:
	_poser_la_lumiere()
	_poser_le_sol()
	joueur = load("res://scenes/player.tscn").instantiate()
	add_child(joueur)
	# Le roi déchu dès qu'il est là, l'ancien sorcier en attendant.
	sorcier = load(ROI).new() if ResourceLoader.exists(ROI) else load("res://assets/quaternius/sorcier/sorcier.glb").instantiate()
	add_child(sorcier)
	sorcier.position = PLACE_DU_SORCIER
	sorcier.scale = Vector3.ONE * 1.6
	if sorcier.has_method("a_l_echelle"):
		sorcier.scale = Vector3.ONE * HAUTEUR_DU_SORCIER / float(ReglagesBossFinal.lire("corps_sorcier")["hauteur_m"])
		sorcier.a_l_echelle(sorcier.scale.y)
	_jouer("Idle_Attacking")
	replacer()
	if get_tree().current_scene == self:
		_tout_enchainer()


func _tout_enchainer() -> void:
	await get_tree().create_timer(3.0).timeout
	while is_inside_tree():
		for nom in ORDRE:
			montrer(nom)
			await montree
			await get_tree().create_timer(1.0).timeout


## Le héros revient au milieu et le sol est entier.
func replacer() -> void:
	_remplir()
	Input.action_release("pas_gauche")
	OutilsJoueur.poser(joueur, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 0.0)))


func montrer(nom: String, nouveau := true) -> void:
	en_cours = nom
	_nouveau = nouveau
	temps = 0.0
	_frappe = false
	_pare = false
	_zones = zones_de(nom)
	_jouer(GESTES[nom], nom)
	if nom == "cercle":
		_annoncer_le_cercle()
		return
	var morceaux := []
	for zone: Array in _zones:
		morceaux.append_array(sol_dans(zone))
	if nom == "griffe":
		var rond: Array = EffetZone.rond(2.2)
		_zones = rond[0]
		morceaux = rond[1]
	if nouveau:
		_effet = load("res://scenes/effets_zone/%s.tscn" % nom).instantiate()
		_effet.teinte_du_sol = _teinte
		add_child(_effet)
		_effet.annoncer(Transform3D.IDENTITY, _zones, morceaux, sorcier.global_position)
	else:
		_annoncer_comme_avant(nom, morceaux)


## Celles de ses attaques, à 4 m de haut (bdd/data/boss_final/sorcier.json).
func zones_de(nom: String) -> Array:
	var depuis := PLACE_DU_SORCIER
	match nom:
		"ombre":
			return [-24.0, 0.0, 24.0].map(func(angle: float) -> Array[Plane]:
				return EffetZone.bande(depuis, Vector3.BACK.rotated(Vector3.UP, deg_to_rad(angle)), 3.0, 18.0)[0][0])
		"vide":
			var zone: Array[Plane] = []
			for i in COTES_DU_ROND:
				zone.append(Plane(Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 0.5) / COTES_DU_ROND), 5.0 * cos(PI / COTES_DU_ROND)))
			return [zone]
		"neant":
			return EffetZone.bande(depuis, Vector3.BACK, 4.0, 20.0)[0]
	return []


func _process(delta: float) -> void:
	if en_cours == "":
		return
	temps += delta
	var part := minf(temps / ANNONCE_S, 1.0)
	if not _frappe:
		_bouger_le_heros(part)
		if en_cours == "cercle":
			_suivre_le_cercle(part)
		elif _nouveau:
			if en_cours == "neant":
				_effet.foyer = depart_des_sorts()
			if en_cours == "griffe":
				_effet.global_position = joueur.global_position * Vector3(1, 0, 1)
			_effet.suivre(part)
		else:
			_suivre_comme_avant(part)
		if part >= 1.0:
			_frapper()
	elif _nouveau and en_cours == "neant" and is_instance_valid(_effet):
		_effet.foyer = depart_des_sorts()
	if _frappe and temps > ANNONCE_S + apres_s:
		en_cours = ""
		_jouer("Idle_Attacking")
		montree.emit()


## D'où partent ses sorts, dans le monde : la pointe de son épée, sinon le bout du bâton
## (le coin le plus haut de sa forme). La zone qui blesse, elle, part toujours de ses pieds.
func depart_des_sorts() -> Vector3:
	for nom in ["depart_des_sorts", "pointe"]:
		if sorcier.has_method(nom):
			return sorcier.call(nom)
	var baton: MeshInstance3D = sorcier.find_child("Wizard_Staff*", true, false)
	var forme := baton.get_aabb()
	var haut := Vector3.DOWN * 1000.0
	for i in 3:
		for bout in [-0.5, 0.5]:
			var axe := Vector3.ZERO
			axe[i] = forme.size[i] * bout
			var ici := baton.global_transform * (forme.get_center() + axe)
			if ici.y > haut.y:
				haut = ici
	return haut


# Hors du rouge juste à temps ; sous le jaune, bouclier.
func _bouger_le_heros(part: float) -> void:
	if en_cours == "cercle":
		if part > 0.9 and not _pare:
			_pare = true
			Input.action_press("sauter")
	elif en_cours == "griffe":
		if part > 0.84 and not _pare:
			_pare = true
			OutilsJoueur.combat(joueur).lancer("blocage")
	elif part > 0.7 and not Input.is_action_pressed("pas_gauche") and _dedans(joueur.global_position, 1.0):
		Input.action_press("pas_gauche")
	elif not _dedans(joueur.global_position, 1.0):
		Input.action_release("pas_gauche")


func _dedans(point: Vector3, marge := 0.0) -> bool:
	return _zones.any(func(zone: Array) -> bool:
		return zone.all(func(bord: Plane) -> bool: return bord.distance_to(point * Vector3(1, 0, 1)) < marge))


func _frapper() -> void:
	_frappe = true
	Input.action_release("pas_gauche")
	Input.action_release("sauter")
	if en_cours == "cercle":
		_retirer_les_dessins()
		if _nouveau:
			_effet.frapper()
		return
	var casse := en_cours != "griffe"
	if casse:
		for zone: Array in _zones:
			_retirer(zone)
	if _nouveau:
		var autour := []
		if casse:
			for zone: Array in _zones:
				autour.append_array(sol_dans(EffetZone.elargir(zone)))
		_effet.frapper(autour)
	else:
		_frapper_comme_avant()


# --- Le dessin d'avant : magie.gd, ombre.gd, vide.gd et neant.gd du Sorcier -------------------

func _annoncer_comme_avant(nom: String, morceaux: Array) -> void:
	if nom == "griffe":
		var disque := CylinderMesh.new()
		disque.top_radius = 2.2
		disque.bottom_radius = 2.2
		disque.height = 0.02
		_dessiner(disque, Color(JAUNE, 0.5)).position.y = EffetZone.AU_SOL
		for i in 3:
			_dessiner(_cone(0.16, 0.0, 1.6), JAUNE)
		return
	var sommets := PackedVector3Array()
	for morceau: PackedVector3Array in morceaux:
		for i in range(2, morceau.size()):
			for n in [0, i - 1, i]:
				sommets.append(morceau[n] + Vector3.UP * EffetZone.AU_SOL)
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = sommets
	var nappe := ArrayMesh.new()
	nappe.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	_dessiner(nappe, Color(ROUGE, 0.45))
	if nom == "vide":
		var boule := SphereMesh.new()
		boule.radius = 0.5
		boule.height = 1.0
		_dessiner(boule, Color.BLACK).position.y = 1.0


func _suivre_comme_avant(part: float) -> void:
	if en_cours == "vide":
		_dessins[1].scale = Vector3.ONE * lerpf(0.5, 3.0, part)
	elif en_cours == "griffe":
		var haut := lerpf(3.2, 0.8, (part - 0.9) / 0.1) if part >= 0.9 else 3.2
		_dessins[0].position = joueur.position * Vector3(1, 0, 1) + Vector3.UP * EffetZone.AU_SOL
		for i in 3:
			_dessins[i + 1].position = joueur.position + Vector3((i - 1) * 0.55, haut, 0.0)


func _frapper_comme_avant() -> void:
	_retirer_les_dessins()
	if en_cours == "vide":
		EffetsSorts.explosion(self, Vector3.UP * EffetZone.AU_SOL, 5.0)
	elif en_cours == "ombre":
		var foret := Node3D.new()
		add_child(foret)
		for angle in [-24.0, 0.0, 24.0]:
			for i in int(18.0 / 1.6):
				var lance := MeshInstance3D.new()
				lance.mesh = _cone(0.0, 0.22, 2.5)
				lance.material_override = _aplat(Color("1a0f2e"))
				lance.position = PLACE_DU_SORCIER + Vector3.BACK.rotated(Vector3.UP, deg_to_rad(angle)) * (i + 1) * 1.6
				foret.add_child(lance)
		foret.position.y -= 2.5
		var montee := foret.create_tween()
		montee.tween_property(foret, "position:y", 2.5 * 1.4, 0.08).as_relative()
		montee.tween_interval(0.35)
		montee.tween_property(foret, "position:y", -2.5 * 1.6, 0.25).as_relative()
		montee.tween_callback(foret.queue_free)


func _retirer_les_dessins() -> void:
	for dessin: Node in _dessins:
		dessin.queue_free()
	_dessins.clear()


# Le cercle suit le héros et se referme sur lui : ni zone, ni sol qui part.
func _annoncer_le_cercle() -> void:
	if _nouveau:
		_effet = load("res://scenes/effets_zone/cercle.tscn").instantiate()
		add_child(_effet)
		_effet.garder_visible = sorcier
		_effet.annoncer(CERCLE["rayon"], CERCLE["hauteur"], CERCLE["epaisseur"])
	else:
		var anneau := TorusMesh.new()
		anneau.inner_radius = 0.94
		anneau.outer_radius = 1.0
		_dessiner(anneau, ROUGE)
		for i in CERCLE["nombre"]:
			_dessiner(_cone(0.0, 0.14, CERCLE["hauteur"]), ROUGE)
	_suivre_le_cercle(0.0)


func _suivre_le_cercle(part: float) -> void:
	var centre := joueur.global_position * Vector3(1, 0, 1)
	var rayon: float = CERCLE["rayon"] * (1.0 - part)
	if _nouveau:
		_effet.suivre(centre, rayon)
		return
	_dessins[0].position = centre
	_dessins[0].scale = Vector3(maxf(rayon, 0.05), 1.0, maxf(rayon, 0.05))
	for i in CERCLE["nombre"]:
		_dessins[i + 1].position = centre + Vector3.UP * CERCLE["hauteur"] / 2.0 \
			+ Vector3.RIGHT.rotated(Vector3.UP, TAU * i / CERCLE["nombre"]) * rayon


func _dessiner(forme: Mesh, teinte: Color) -> MeshInstance3D:
	var image := MeshInstance3D.new()
	image.mesh = forme
	image.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	image.material_override = _aplat(teinte)
	add_child(image)
	_dessins.append(image)
	return image


static func _aplat(teinte: Color) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = teinte
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	if teinte.a < 1.0:
		matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return matiere


static func _cone(haut: float, bas: float, hauteur: float) -> CylinderMesh:
	var forme := CylinderMesh.new()
	forme.top_radius = haut
	forme.bottom_radius = bas
	forme.height = hauteur
	return forme


# --- Le décor ------------------------------------------------------------------------

func _poser_la_lumiere() -> void:
	var noir := Environment.new()  # le ciel du Néant (ossature/dalle_neant.gd)
	noir.background_mode = Environment.BG_COLOR
	noir.background_color = Color(0.01, 0.0, 0.02)
	noir.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	noir.ambient_light_color = Color(0.62, 0.55, 0.8)
	noir.ambient_light_energy = 0.8
	var monde := WorldEnvironment.new()
	monde.environment = noir
	add_child(monde)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	soleil.light_energy = 1.2
	soleil.shadow_enabled = true
	soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	soleil.directional_shadow_max_distance = 70.0
	add_child(soleil)


func _poser_le_sol() -> void:
	var corps := StaticBody3D.new()  # plat et sans trou : ici, on ne tombe pas
	var forme := CollisionShape3D.new()
	forme.shape = WorldBoundaryShape3D.new()
	corps.add_child(forme)
	add_child(corps)
	for teinte: Color in teintes:
		var pierre := StandardMaterial3D.new()
		pierre.albedo_color = teinte
		pierre.roughness = 1.0
		_matieres.append(matiere_du_sol if matiere_du_sol != null else pierre)


func _teinte(point: Vector3) -> Color:
	return teintes[posmod(floori(point.x / CASE) + floori(point.z / CASE), 2)]


func _remplir() -> void:
	var disque := PackedVector2Array()
	for i in 48:
		disque.append(Vector2.RIGHT.rotated(TAU * i / 48.0) * RAYON_DALLE)
	for x in range(-5, 5):
		for y in range(-5, 5):
			var coin := Vector2(x, y) * CASE
			var case := Geometry2D.intersect_polygons(disque, PackedVector2Array([coin, coin + Vector2(CASE, 0.0),
				coin + Vector2(CASE, CASE), coin + Vector2(0.0, CASE)]))
			_sol[Vector2i(x, y)] = case
			_dessiner_la_case(Vector2i(x, y))


func sol_dans(zone: Array) -> Array:
	var trouves := []
	for case: Array in _sol.values():
		for morceau: PackedVector2Array in case:
			for bord: Plane in zone:
				if morceau.size() > 2:
					morceau = SolBrise._couper(morceau, Vector2(bord.normal.x, bord.normal.z) * bord.d, Vector2(bord.normal.x, bord.normal.z))
			if morceau.size() > 2 and absf(SolBrise._aire(morceau)) > 0.05:
				var points := PackedVector3Array()
				for point in morceau:
					points.append(Vector3(point.x, 0.0, point.y))
				trouves.append(points)
	return trouves


func _retirer(zone: Array) -> void:
	for case: Vector2i in _sol:
		var restes := []
		for morceau: PackedVector2Array in _sol[case]:
			for bord: Plane in zone:
				var normale := Vector2(bord.normal.x, bord.normal.z)
				if morceau.size() < 3:
					break
				var dehors := SolBrise._couper(morceau, normale * bord.d, -normale)
				if dehors.size() > 2 and absf(SolBrise._aire(dehors)) > 0.05:
					restes.append(dehors)
				morceau = SolBrise._couper(morceau, normale * bord.d, normale)
		_sol[case] = restes
		_dessiner_la_case(case)


func _dessiner_la_case(case: Vector2i) -> void:
	if not _images.has(case):
		_images[case] = MeshInstance3D.new()
		_images[case].material_override = _matieres[posmod(case.x + case.y, 2)]
		_images[case].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_images[case])
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for morceau: PackedVector2Array in _sol[case]:
		for i in morceau.size():
			var a := Vector3(morceau[i].x, 0.0, morceau[i].y)
			var suivant := morceau[(i + 1) % morceau.size()]
			var b := Vector3(suivant.x, 0.0, suivant.y)
			if i > 0 and i < morceau.size() - 1:
				outil.set_normal(Vector3.UP)
				for point in [Vector3(morceau[0].x, 0.0, morceau[0].y), a, b]:
					outil.add_vertex(point)
			outil.set_normal((b - a).cross(Vector3.UP).normalized())
			for point in [a, a + Vector3.DOWN, b, b, a + Vector3.DOWN, b + Vector3.DOWN]:
				outil.add_vertex(point)
	_images[case].mesh = outil.commit()


func _jouer(geste: String, attaque := "") -> void:
	if sorcier.has_method("jouer"):
		sorcier.jouer(GESTES_DU_ROI.get(attaque, "attente"), ANNONCE_S if attaque != "" else 0.0)
		return
	var lecteur: AnimationPlayer = sorcier.find_child("AnimationPlayer", true, false)
	lecteur.play("CharacterArmature|" + geste, 0.2)
