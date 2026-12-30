extends "res://scripts/mondes/monde_visite.gd"
## =============================================================================
## clairiere.gd — La clairière de Garlon : de la neige, six sapins, un étang gelé
## =============================================================================
## Ce que tous les mondes partagent est dans monde_visite.gd ; le relief vient de
## outils/mondes/clairiere_relief.py. Le lieu donne au combat (garlon/garlon.gd) :
##
##   sapins              ceux dont la neige peut tomber (sapin_charge.gd)
##   traces              les empreintes (traces.gd) : empreinte(...)
##   sur_la_glace(x, z)  rien ne s'y marque
##   tempete(part)       0 : soleil bas ; 1 : le vent efface tout, plus une ombre
##
## Aucun texte à l'arrivée : la première apparition du cavalier montre la règle.

const SapinCharge := preload("res://scripts/mondes/garlon/sapin_charge.gd")
const Traces := preload("res://scripts/mondes/garlon/traces.gd")
const Poudre := preload("res://scripts/mondes/garlon/poudre.gd")
const Feu := preload("res://scripts/mondes/feu.gd")

const BRUIT := "res://assets/lieux/gnipa/bruit.webp"
const NEIGE := "res://assets/lieux/clairiere/neige.webp"
const NEIGE_RELIEF := "res://assets/lieux/clairiere/neige_relief.webp"
const ROCHERS := "res://assets/lieux/gnipa/"
const SCAN := preload("res://scripts/mondes/scan_neige.gdshader")
const DUREE_TEMPETE := 4.0  # s pour que le temps tourne

var sapins: Array[SapinCharge] = []
var traces: Traces

var _sol: Image
var _force_du_soleil := 1.0
var _brume := 0.0
var _tempete := 0.0

@onready var _soleil: DirectionalLight3D = $Soleil


func _init() -> void:
	nom = "clairiere"


func _ready() -> void:
	batir_le_sol()
	_sol = Monde.image(nom, "matieres.png")
	_force_du_soleil = _soleil.light_energy
	_planter_les_sapins()
	_planter_la_foret()
	_dresser_les_rochers()
	traces = Traces.new()
	var teinte: Array = _donnees["matieres"]["base"]["teinte"]
	traces.material_override.set_shader_parameter("neige", load(NEIGE))
	traces.material_override.set_shader_parameter("teinte", Vector4(teinte[0], teinte[1], teinte[2], teinte[3]))
	add_child(traces)
	_faire_neiger()


# Sans texte, et sans ennemis : rien que le combat.
func entrer(heros: CharacterBody3D) -> void:
	_heros = heros
	_sur = heros.global_position
	_brume = _ambiance().fog_density
	_accueillir_le_boss()


# --- Pour le combat -------------------------------------------------------------

func sur_la_glace(x: float, z: float) -> bool:
	var ou := ((Vector2(x, z) - terrain.relief.coin) / terrain.relief.pas).round()
	return _sol.get_pixelv(ou.clamp(Vector2.ZERO, Vector2(_sol.get_size() - Vector2i.ONE))).a > 0.5


## Le sol en ce point, dans le repère de la clairière.
func sol(ici: Vector2) -> Vector3:
	return Vector3(ici.x, terrain.hauteur(ici.x, ici.y), ici.y)


func empreinte(ici: Vector2, cap: float, taille: Vector2, profondeur: float, duree_s: float, sang := 0.0) -> void:
	if sur_la_glace(ici.x, ici.y):
		return
	var pente := Vector3(terrain.hauteur(ici.x - 0.5, ici.y) - terrain.hauteur(ici.x + 0.5, ici.y), 1.0,
		terrain.hauteur(ici.x, ici.y - 0.5) - terrain.hauteur(ici.x, ici.y + 0.5))
	traces.marquer(sol(ici), pente.normalized(), cap, taille, profondeur, duree_s, sang)


## Le temps tourne peu à peu ; [param tout_de_suite] pour recommencer un combat.
func tempete(part: float, tout_de_suite := false) -> void:
	if tout_de_suite:
		_changer_le_temps(part)
		return
	create_tween().tween_method(_changer_le_temps, _tempete, part, DUREE_TEMPETE)


func _changer_le_temps(part: float) -> void:
	_tempete = part
	_soleil.light_energy = _force_du_soleil * lerpf(1.0, 0.22, part)
	_soleil.shadow_enabled = part < 0.6  # plus de soleil, plus d'ombre
	var ambiance := _ambiance()
	if ambiance != null:
		ambiance.fog_density = _brume * lerpf(1.0, 2.6, part)
	var regles := $Neige.process_material as ParticleProcessMaterial
	regles.direction = Vector3(lerpf(0.4, 3.2, part), -1.0, lerpf(0.1, 0.9, part)).normalized()
	regles.initial_velocity_min = lerpf(1.4, 9.0, part)
	regles.initial_velocity_max = lerpf(2.6, 14.0, part)


func _ambiance() -> Environment:
	return _heros.camera_rig.spring_arm.get_node("Camera3D").environment if _heros != null else null


# --- Les arbres -----------------------------------------------------------------

# [param image] : celle des branches, ou celle des panneaux du lointain.
func _matiere_de_sapin(image := SapinCharge.IMAGE) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SapinCharge.NUANCIER
	m.set_shader_parameter("image", load(image))
	m.set_shader_parameter("bruit", load(BRUIT))
	return m


func _planter_les_sapins() -> void:
	var fiche: Dictionary = _donnees["sapin"]
	var du_tas := StandardMaterial3D.new()
	du_tas.albedo_texture = load(NEIGE)
	du_tas.albedo_color = Color(0.72, 0.77, 0.86)
	du_tas.normal_enabled = true
	du_tas.normal_texture = load(NEIGE_RELIEF)
	du_tas.uv1_triplanar = true
	du_tas.uv1_scale = Vector3.ONE * 0.35
	du_tas.roughness = 1.0
	du_tas.metallic_specular = 0.1
	for lieu: Dictionary in Monde.lieux(nom):
		if not String(lieu["id"]).begins_with("sapin_"):
			continue
		var sapin := SapinCharge.new()
		sapin.name = String(lieu["id"]).capitalize().replace(" ", "")
		sapin.position = sol(Vector2(lieu["x"], lieu["z"]))
		add_child(sapin)
		sapin.preparer(float(fiche["taille"]), float(fiche["tronc_m"]), _matiere_de_sapin(), du_tas)
		sapins.append(sapin)


# Les arbres du tour, tirés au sort toujours pareils. Deux dessins pour tous : les premiers rangs en
# version légère, le reste en panneaux croisés, comme la lande au loin (assets/nature/SOURCES.md).
func _planter_la_foret() -> void:
	var fiche: Dictionary = _donnees["foret"]
	var hasard := RandomNumberGenerator.new()
	hasard.seed = int(fiche["graine"])
	var places: Array[Vector2] = []
	var libres := [Vector2($Arrivee.position.x, $Arrivee.position.z), Vector2($Retour.position.x, $Retour.position.z)]
	for essai in int(fiche["nombre"]) * 12:
		if places.size() >= int(fiche["nombre"]):
			break
		var ou := Vector2.from_angle(hasard.randf() * TAU) * sqrt(lerpf(pow(fiche["de_m"], 2.0), pow(fiche["a_m"], 2.0), hasard.randf()))
		if places.all(func(p: Vector2) -> bool: return p.distance_to(ou) > float(fiche["ecart_m"])) \
				and libres.all(func(p: Vector2) -> bool: return p.distance_to(ou) > 6.0):
			places.append(ou)
	var limite := float(fiche["panneaux_a_m"])
	_dessiner_des_arbres("Foret", SapinCharge.LEGER, _matiere_de_sapin(),
		places.filter(func(p: Vector2) -> bool: return p.length() < limite), hasard)
	var au_loin := _matiere_de_sapin("res://assets/nature/panneaux.webp")
	au_loin.set_shader_parameter("densite", 36.0)
	au_loin.set_shader_parameter("fondu", 0.34)
	au_loin.set_shader_parameter("vent", 0.0)
	_dessiner_des_arbres("ForetAuLoin", SapinCharge.LOIN, au_loin,
		places.filter(func(p: Vector2) -> bool: return p.length() >= limite), hasard)


func _dessiner_des_arbres(nom_du_dessin: String, modele: String, matiere: Material, places: Array, hasard: RandomNumberGenerator) -> void:
	var fiche: Dictionary = _donnees["foret"]
	var arbres := MultiMesh.new()
	arbres.transform_format = MultiMesh.TRANSFORM_3D
	arbres.use_custom_data = true
	arbres.use_colors = true  # sinon la couleur des points est fausse (voir traces.gd)
	arbres.mesh = SapinCharge.maille(modele)
	arbres.instance_count = places.size()
	for i in places.size():
		var taille := hasard.randf_range(fiche["taille"][0], fiche["taille"][1])
		var base := Basis(Vector3.UP, hasard.randf() * TAU).scaled(Vector3(taille, taille * hasard.randf_range(0.9, 1.2), taille))
		arbres.set_instance_color(i, Color.WHITE)
		arbres.set_instance_transform(i, Transform3D(base, sol(places[i]) + Vector3.DOWN * 0.2))
		arbres.set_instance_custom_data(i, Color(hasard.randf_range(fiche["neige"][0], fiche["neige"][1]), hasard.randf_range(0.8, 1.1), 0.0, 0.0))
	var foret := MultiMeshInstance3D.new()
	foret.name = nom_du_dessin
	foret.multimesh = arbres
	foret.material_override = matiere
	foret.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(foret)


# La paroi du tour, en roches scannées, de face vers le milieu. Leur ombre couvrirait la
# clairière, et la sienne avec : elles n'en font pas.
func _dresser_les_rochers() -> void:
	for fiche: Dictionary in _donnees["rochers"]:
		var modele := (load(ROCHERS + fiche["modele"] + ".glb") as PackedScene).instantiate() as Node3D
		var ou := Vector2.from_angle(deg_to_rad(fiche["angle"])) * float(fiche["loin_m"])
		var t: Array = fiche["taille"]
		modele.name = "Rocher"
		modele.position = Vector3(ou.x, float(fiche["y"]), ou.y)
		modele.basis = Basis(Vector3.UP, atan2(-ou.x, -ou.y)).scaled_local(Vector3(t[0], t[1], t[2]))
		add_child(modele)
		for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
			maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var d_origine := maille.mesh.surface_get_material(0) as BaseMaterial3D
			var m := ShaderMaterial.new()
			m.shader = SCAN
			m.set_shader_parameter("couleur", d_origine.albedo_texture)
			m.set_shader_parameter("relief", d_origine.normal_texture)
			m.set_shader_parameter("neige", load(NEIGE))
			m.set_shader_parameter("bruit", load(BRUIT))
			m.set_shader_parameter("dessus", 0.55)
			maille.material_override = m
			# Les faces déjà à leur taille : Godot déconseille d'étirer une forme qui bloque.
			var corps := StaticBody3D.new()
			corps.name = "Paroi"
			var porte := CollisionShape3D.new()
			var forme := ConcavePolygonShape3D.new()
			forme.set_faces((global_transform.affine_inverse() * maille.global_transform) * maille.mesh.get_faces())
			porte.shape = forme
			corps.add_child(porte)
			add_child(corps)


# La neige suit le héros, comme à Gnipa.
func _faire_neiger() -> void:
	var neige := GPUParticles3D.new()
	neige.name = "Neige"
	neige.amount = 500
	neige.lifetime = 4.0
	neige.preprocess = 4.0
	neige.local_coords = false
	neige.visibility_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 40, 80))
	var regles := ParticleProcessMaterial.new()
	regles.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	regles.emission_box_extents = Vector3(24, 3, 24)
	regles.direction = Vector3(0.4, -1, 0.1)
	regles.spread = 12.0
	regles.gravity = Vector3.ZERO
	regles.initial_velocity_min = 1.4
	regles.initial_velocity_max = 2.6
	neige.process_material = regles
	var flocon := QuadMesh.new()
	flocon.size = Vector2.ONE * 0.055
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(0.92, 0.95, 1.0, 0.8)
	m.albedo_texture = Feu.lueur()
	flocon.material = m
	neige.draw_pass_1 = flocon
	add_child(neige)


func _process(_delta: float) -> void:
	if _heros != null and is_instance_valid(_heros):
		# Dans la tempête, elle vient de côté : la boîte se place au vent.
		$Neige.global_position = _heros.global_position + Vector3(-14.0 * _tempete, 8.0, -4.0 * _tempete)
