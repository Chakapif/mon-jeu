extends "res://scripts/mondes/monde_visite.gd"
## =============================================================================
## pont_des_sabres.gd — Le pont des mille sabres : plaine inondée, lune énorme, pont de bois
## =============================================================================
## Ce que tous les mondes partagent (arrivée, ennemis, boss) est dans monde_visite.gd.
## Réglages : data/mondes/pont_des_sabres/monde.json. Pièces, images et relief viennent de
## outils/mondes/pont_des_sabres_*.py. Système « pont_des_sabres » : éteint, le monde n'existe pas.
##
## La règle du lieu : un sabre planté s'arrache. Le coup suivant fait trois fois plus mal,
## puis la lame casse. Les guerriers morts font pareil.
##     lames_plantees.gd     les centaines de sabres, et lequel est à portée
##     lame_du_heros.gd      celui que le héros arrache
##     lame_de_l_ennemi.gd   celui qu'arrache un guerrier mort
##     mort_des_sabres.gd    les ennemis de ce monde
##
## Au milieu, au repère « Boss », Benkei attend : son combat est dans benkei/benkei.gd, nommé par
## la clé « boss » de monde.json. Pendant qu'il se bat, les bouts du pont sont barrés de lances
## (barrer()) et les autres morts regardent sans bouger (calmer_les_morts()).

const LamesPlantees := preload("res://scripts/mondes/lames_plantees.gd")
const LameDuHeros := preload("res://scripts/mondes/lame_du_heros.gd")
const LameDeLEnnemi := preload("res://scripts/mondes/lame_de_l_ennemi.gd")
const Calques := preload("res://scripts/calques.gd")
const Remplacements := preload("res://scripts/remplacements.gd")
const MORT := preload("res://scenes/mondes/mort_des_sabres.tscn")

const IMAGES := "res://assets/lieux/pont_des_sabres/"
const DEMI_LONGUEUR := 17.0   # m, comme dans pont_des_sabres_pieces.py
const DEMI_LARGEUR := 2.42    # jusqu'à la rambarde
const FLECHE := 3.2
const DESSUS := 0.05          # l'épaisseur des planches au-dessus de leur axe
const PANS := 17              # morceaux droits qui portent l'arche
const RAMBARDE := 1.2
const BARRIERE_X := 16.2      # m du milieu : les lances qui ferment le pont
## La lune du ciel (ambiance.tres) et sa lumière viennent du même endroit.
const LUNE_VERS := Vector3(0.90, 0.39, -0.19)

var lames: LamesPlantees
var lame_du_heros: LameDuHeros

static var _matieres := {}


func _init() -> void:
	nom = "pont_des_sabres"
	reperes.merge({"boss": "Boss", "pont": "Pont/Anneau"})


func _ready() -> void:
	batir_le_sol()
	for repere: Marker3D in [$Boss, $Pont/Anneau]:
		repere.position.y = tablier(repere.position.x)
	$Lune.basis = Basis.looking_at(-LUNE_VERS)
	_habiller_le_sol()
	_poser_le_pont()
	_poser_le_decor(JSON.parse_string(FileAccess.get_file_as_string(Monde.DONNEES + nom + "/decor.json")))
	lames = LamesPlantees.new()
	lames.name = "Lames"
	add_child(lames)
	lames.planter(self, _donnees["semis"])
	_faire_flotter_la_poussiere()
	tracer_les_chemins()


# --- Le voyage --------------------------------------------------------------------

func entrer(heros: CharacterBody3D) -> void:
	lame_du_heros = LameDuHeros.new()
	lame_du_heros.name = "LameDuHeros"
	lame_du_heros.configurer(self, heros, lames, _donnees["lame"])
	add_child(lame_du_heros)
	super(heros)


func sortir(qui: CharacterBody3D) -> void:
	super(qui)
	if lame_du_heros != null:
		lame_du_heros.lacher()


## benkei.gd trouve le reste tout seul.
func arene() -> Array:
	return []


## Les deux bouts du pont se hérissent de lances, ou se rouvrent.
func barrer(oui: bool) -> void:
	for bout: float in [-1.0, 1.0]:
		var nom_du_bout := "Barriere%d" % int(bout)
		var barriere := $Pont.get_node_or_null(nom_du_bout) as Node3D
		if barriere == null and oui:
			barriere = _batir_la_barriere(nom_du_bout, bout * BARRIERE_X)
		if barriere == null:
			continue
		barriere.get_node("Corps").collision_layer = Calques.ARBRES if oui else 0
		var monte := barriere.create_tween()
		monte.tween_property(barriere.get_node("Lances"), "position:y", 0.0 if oui else -3.4, 0.35)


func _batir_la_barriere(son_nom: String, x: float) -> Node3D:
	var barriere := Node3D.new()
	barriere.name = son_nom
	$Pont.add_child(barriere)
	barriere.position = Vector3(x, tablier(x), 0.0)
	var lances := MultiMesh.new()
	lances.transform_format = MultiMesh.TRANSFORM_3D
	lances.mesh = piece("naginata")
	lances.instance_count = 11
	for i in lances.instance_count:
		# Le modèle a la pointe en bas : on le retourne, pointe au ciel.
		var penche := Basis.from_euler(Vector3(PI + 0.09 * sin(i * 2.3), i * 1.7, 0.09 * cos(i * 1.9)))
		lances.set_instance_transform(i, Transform3D(penche.scaled(Vector3.ONE * 1.1), Vector3(0.0, 2.5, lerpf(-2.3, 2.3, i / 10.0))))
	var vue := MultiMeshInstance3D.new()
	vue.name = "Lances"
	vue.multimesh = lances
	vue.material_override = matiere("acier")
	vue.position.y = -3.4
	barriere.add_child(vue)
	var corps := StaticBody3D.new()
	corps.name = "Corps"
	corps.collision_mask = 0
	barriere.add_child(corps)
	_boite(corps, Vector3(0.3, 6.0, DEMI_LARGEUR * 2.0), Transform3D(Basis(), Vector3.UP * 3.0))
	return barriere


## Le duel ne regarde que deux personnes : les morts qui restent n'attaquent plus.
func calmer_les_morts() -> void:
	for ennemi in ennemis:
		if is_instance_valid(ennemi) and ennemi.est_vivant():
			ennemi.oublier_joueur()
			ennemi.distance_detection = 0.0


## Là où remettre le héros s'il tombe.
func garder_sa_place(point: Vector3) -> void:
	_sur = point


# --- Les hauteurs -----------------------------------------------------------------

## Le dessus du pont, à [param x] de son milieu.
static func tablier(x: float) -> float:
	return FLECHE * (1.0 - pow(x / DEMI_LONGUEUR, 2.0)) + DESSUS


static func sur_le_pont(x: float, z: float) -> bool:
	return absf(x) <= DEMI_LONGUEUR and absf(z) <= DEMI_LARGEUR


## Là où l'on marche : le pont, sinon le sol.
func hauteur(x: float, z: float) -> float:
	return tablier(x) if sur_le_pont(x, z) else super(x, z)


# --- Les ennemis ------------------------------------------------------------------

func _creer(id: String) -> CharacterBody3D:
	var mort := MORT.instantiate() as CharacterBody3D
	mort.id_pnj = id
	return mort


func _ennemi_ne(ennemi: CharacterBody3D) -> void:
	if _donnees["fiches"][ennemi.id_pnj].get("arrache", false):
		LameDeLEnnemi.donner(ennemi, self, _donnees["lame_ennemie"])


## Par combien multiplier le coup que reçoit [param cible] en ce moment : trois si le héros
## frappe avec un sabre arraché, sinon un.
func facteur_de_la_lame(cible: Node3D) -> float:
	return lame_du_heros.facteur(cible) if lame_du_heros != null else 1.0


# --- Le décor ---------------------------------------------------------------------

# Le terrain commun, avec nos matières : la sienne n'a pas de reflet, et il fait nuit.
func _habiller_le_sol() -> void:
	var niveau: float = _donnees["terrain"]["niveau_eau"]
	terrain.matiere.shader = load("res://scripts/mondes/pont_sol.gdshader")
	terrain.matiere.set_shader_parameter("bruit", load(IMAGES + "bruit.webp"))
	terrain.matiere.set_shader_parameter("niveau_eau", niveau)
	var eau := ShaderMaterial.new()
	eau.shader = load("res://scripts/mondes/pont_eau.gdshader")
	eau.set_shader_parameter("ondes", load(IMAGES + "ondes.webp"))
	(terrain.get_node("Eau") as MeshInstance3D).material_override = eau


## La matière d'une pièce : « bois » pour le pont, « acier » pour les sabres.
static func matiere(sorte: String) -> ShaderMaterial:
	if _matieres.has(sorte):
		return _matieres[sorte]
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/mondes/piece_lune.gdshader")
	for image: Array in [["corps", "bois"], ["corps_relief", "bois_relief"], ["fer", "fer"], ["bruit", "bruit"]]:
		m.set_shader_parameter(image[0], load(IMAGES + image[1] + ".webp"))
	var reglages: Dictionary = {
		"bois": {"teinte": Vector3(0.40, 0.23, 0.18), "metres": 2.2, "rugueux": 0.6, "relief": 1.2,
			"fer_teinte": Vector3(0.26, 0.40, 0.31), "fer_rugueux": 0.4},
		"acier": {"teinte": Vector3(0.030, 0.026, 0.028), "metres": 0.3, "rugueux": 0.7, "relief": 0.3,
			"fer_teinte": Vector3(2.1, 2.2, 2.4), "fer_rugueux": 0.38},
	}[sorte]
	for nom_du_reglage: String in reglages:
		m.set_shader_parameter(nom_du_reglage, reglages[nom_du_reglage])
	_matieres[sorte] = m
	return m


## Le maillage d'une pièce de ce lieu : « pont », « sabre_a », « naginata »…
static func piece(fichier: String) -> Mesh:
	var racine := (load(IMAGES + fichier + ".glb") as PackedScene).instantiate()
	var maille := (racine.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	racine.free()
	return maille


## La même en deux fois moins de triangles, pour les centaines qui sont plantées : la tresse du
## manche ne se voit que dans une main. Pas encore fabriquée : la pièce entière.
static func piece_legere(fichier: String) -> Mesh:
	return piece(fichier + "_leger" if ResourceLoader.exists(IMAGES + fichier + "_leger.glb") else fichier)


func _poser_le_pont() -> void:
	var vue := MeshInstance3D.new()
	vue.name = "Bois"
	vue.mesh = piece("pont")
	vue.material_override = matiere("bois")
	$Pont.add_child(vue)
	# L'arche est faite de pans droits. Les rambardes arrêtent les corps et les tirs, pas la
	# caméra : même calque que les arbres.
	var planches := _corps_fixe("Planches", Calques.DECOR)
	var rambardes := _corps_fixe("Rambardes", Calques.ARBRES)
	for i in PANS:
		var a := lerpf(-DEMI_LONGUEUR, DEMI_LONGUEUR, float(i) / PANS)
		var b := lerpf(-DEMI_LONGUEUR, DEMI_LONGUEUR, float(i + 1) / PANS)
		var de := Vector3(a, tablier(a), 0.0)
		var vers := Vector3(b, tablier(b), 0.0)
		var axe := (vers - de).normalized()
		var haut := Vector3(-axe.y, axe.x, 0.0)
		var pose := Transform3D(Basis(axe, haut, Vector3.BACK), (de + vers) / 2.0)
		var long := de.distance_to(vers) + 0.04
		_boite(planches, Vector3(long, 0.4, DEMI_LARGEUR * 2.0 + 0.3), pose.translated_local(Vector3.DOWN * 0.2))
		for cote: float in [-1.0, 1.0]:
			_boite(rambardes, Vector3(long, RAMBARDE, 0.2), pose.translated_local(Vector3(0.0, RAMBARDE / 2.0, cote * DEMI_LARGEUR)))
	for x in range(-3, 4):
		for z: float in [-1.9, 0.0, 1.9]:
			var haut_du_pilier := tablier(x * 4.2) - 0.4
			var pilier := CylinderShape3D.new()
			pilier.radius = 0.21
			pilier.height = haut_du_pilier + 2.5
			_forme(rambardes, pilier, Transform3D(Basis(), Vector3(x * 4.2, haut_du_pilier - pilier.height / 2.0, z)))


func _corps_fixe(son_nom: String, calque: int) -> StaticBody3D:
	var corps := StaticBody3D.new()
	corps.name = son_nom
	corps.collision_layer = calque
	corps.collision_mask = 0
	$Pont.add_child(corps)
	return corps


func _boite(corps: StaticBody3D, taille: Vector3, pose: Transform3D) -> void:
	var boite := BoxShape3D.new()
	boite.size = taille
	_forme(corps, boite, pose)


func _forme(corps: StaticBody3D, forme: Shape3D, pose: Transform3D) -> void:
	var porte := CollisionShape3D.new()
	porte.shape = forme
	porte.transform = pose
	corps.add_child(porte)


# Les gros rochers au pied des collines : decor.json.
func _poser_le_decor(rochers: Array) -> void:
	var peau := StandardMaterial3D.new()
	peau.albedo_texture = load("res://assets/nature/rocher.webp")
	peau.albedo_color = Color(0.5, 0.52, 0.55)
	peau.normal_enabled = true
	peau.normal_texture = load("res://assets/nature/rocher_relief.webp")
	peau.roughness = 0.75
	var peau_remplacee := peau.duplicate() as StandardMaterial3D  # pour l'image d'un rocher remplacé
	peau_remplacee.albedo_texture = load("res://assets/nature/namaqua/namaqua.webp")
	peau_remplacee.normal_texture = load("res://assets/nature/namaqua/namaqua_relief.webp")
	for fiche: Dictionary in rochers:
		var rocher := (load(Remplacements.chemin(fiche["modele"])) as PackedScene).instantiate() as Node3D
		for maille: MeshInstance3D in rocher.find_children("*", "MeshInstance3D", true, false):
			maille.material_override = peau_remplacee if Remplacements.remplace(fiche["modele"]) else peau
		$Decor.add_child(rocher)
		var x: float = fiche["x"]
		var z: float = fiche["z"]
		rocher.position = Vector3(x, hauteur(x, z) - float(fiche["enfonce"]), z)
		rocher.rotation_degrees.y = fiche["cap"]
		rocher.scale = Vector3.ONE * float(fiche["taille"])
		var corps := StaticBody3D.new()
		corps.collision_mask = 0
		var boule := SphereShape3D.new()
		boule.radius = fiche["rayon"]
		$Decor.add_child(corps)
		corps.position = rocher.position + Vector3.UP * float(fiche["enfonce"]) * 0.6
		_forme(corps, boule, Transform3D.IDENTITY)


# De la poussière dans la lumière de la lune, autour du héros seulement.
func _faire_flotter_la_poussiere() -> void:
	var grains := GPUParticles3D.new()
	grains.name = "Poussiere"
	grains.amount = 90
	grains.lifetime = 9.0
	grains.preprocess = 9.0
	grains.local_coords = false
	grains.visibility_aabb = AABB(Vector3(-18, -8, -18), Vector3(36, 16, 36))
	var regles := ParticleProcessMaterial.new()
	regles.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	regles.emission_box_extents = Vector3(12, 3, 12)
	regles.direction = Vector3(0.4, -0.2, 0.2)
	regles.spread = 60.0
	regles.gravity = Vector3.ZERO
	regles.initial_velocity_min = 0.1
	regles.initial_velocity_max = 0.45
	grains.process_material = regles
	var degrade := Gradient.new()
	degrade.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.0)])
	var rond := GradientTexture2D.new()
	rond.gradient = degrade
	rond.fill = GradientTexture2D.FILL_RADIAL
	rond.fill_from = Vector2(0.5, 0.5)
	rond.fill_to = Vector2(0.5, 0.0)
	rond.width = 32
	rond.height = 32
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(0.85, 0.80, 0.82, 0.55)
	m.albedo_texture = rond
	var grain := QuadMesh.new()
	grain.size = Vector2.ONE * 0.03
	grain.material = m
	grains.draw_pass_1 = grain
	add_child(grains)


func _process(_delta: float) -> void:
	if _heros != null:
		$Poussiere.global_position = _heros.global_position + Vector3.UP * 2.0
