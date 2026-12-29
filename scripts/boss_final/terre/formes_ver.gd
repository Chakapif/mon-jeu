extends RefCounted
## =============================================================================
## formes_ver.gd — Les morceaux du Ver
## =============================================================================
## La tête et les anneaux sont des modèles : leur chemin est dans terre.json
## (« modele_tete », « modele_anneau »). Ils font 1 m de rayon et l'anneau 1 m de
## long, centré ; l'avant vers +Z. Chemin vide : les formes simples d'ici.

## Une fumée filmée, en 8 images sur 8 (la même que les annonces, effets_zone/).
const FUMEE := preload("res://assets/effets/unity_labs/fumee_8x8.webp")

const COTES := 12

static var _fumee: StandardMaterial3D
static var _matieres := {}


static func reglages() -> Dictionary:
	return ReglagesBossFinal.lire("terre")


static func couleur(nom: String, opacite := 1.0) -> Color:
	return Color(Color(str(reglages()["couleurs"][nom])), opacite)


## Une matière par couleur, partagée par tous les morceaux.
static func matiere(teinte: Color, lueur := 0.0) -> StandardMaterial3D:
	var cle := "%s %.2f" % [teinte.to_html(), lueur]
	if not _matieres.has(cle):
		var neuve := StandardMaterial3D.new()
		neuve.albedo_color = teinte
		neuve.roughness = 0.95
		if teinte.a < 1.0:
			neuve.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if lueur > 0.0:
			neuve.emission_enabled = true
			neuve.emission = teinte
			neuve.emission_energy_multiplier = lueur
		_matieres[cle] = neuve
	return _matieres[cle]


## La peau des modèles, pour les formes simples : [param fois], combien de fois l'image
## fait le tour et la hauteur. Un peu éclaircie (« peau_eclat »), sinon les racines,
## brunes elles aussi, ne s'y voient plus.
static func peau(fois: Vector2) -> StandardMaterial3D:
	var fiche: Dictionary = reglages()["ver"]
	if str(fiche["peau"]) == "":
		return matiere(Color(str(fiche["couleur"])))
	var cle := "peau %v" % fois
	if not _matieres.has(cle):
		var neuve := StandardMaterial3D.new()
		var eclat := float(fiche["peau_eclat"])
		neuve.albedo_color = Color(eclat, eclat, eclat)
		neuve.albedo_texture = load(str(fiche["peau"]))
		neuve.uv1_scale = Vector3(fois.x, fois.y, 1.0)
		neuve.roughness = 0.95
		_matieres[cle] = neuve
	return _matieres[cle]


static func maille(forme: Mesh, teinte: Material) -> MeshInstance3D:
	var noeud := MeshInstance3D.new()
	noeud.mesh = forme
	noeud.material_override = teinte
	return noeud


# Un modèle mis à la taille voulue, dans un repère qu'on peut poser et tourner.
static func _modele(chemin: String, taille: Vector3) -> Node3D:
	var racine := Node3D.new()
	var modele: Node3D = (load(chemin) as PackedScene).instantiate()
	modele.scale = taille
	racine.add_child(modele)
	return racine


## Un anneau du corps, à douze côtés. [param effile] : 1, un tuyau droit (son dos,
## où l'on court) ; moins, il se resserre vers l'avant.
static func anneau(rayon: float, longueur: float, effile := 0.88) -> Node3D:
	var fiche: Dictionary = reglages()["ver"]
	# Son dos garde la forme simple, avec la même peau : c'est un sol, plat là où l'on
	# court (dos_a).
	if str(fiche["modele_anneau"]) != "" and effile < 1.0:
		return _modele(fiche["modele_anneau"], Vector3(rayon, rayon, longueur))
	var racine := Node3D.new()
	var tonneau := CylinderMesh.new()
	tonneau.top_radius = rayon * effile
	tonneau.bottom_radius = rayon
	tonneau.height = longueur
	tonneau.radial_segments = COTES
	tonneau.rings = 1
	var corps := maille(tonneau, peau(Vector2(2.0, 2.0)))  # le côté prend la moitié d'une image
	corps.basis = Basis(Vector3.BACK, PI / COTES) * Basis(Vector3.RIGHT, PI / 2.0)  # un côté plat en haut
	racine.add_child(corps)
	var bague := TorusMesh.new()
	bague.inner_radius = rayon * 0.82
	bague.outer_radius = rayon * lerpf(1.02, 1.08, 1.0 if effile < 1.0 else 0.0)
	bague.rings = 24
	bague.ring_segments = 6
	var pli := maille(bague, matiere(Color(str(fiche["couleur"])).darkened(0.35)))
	pli.rotation.x = PI / 2.0
	pli.position.z = -longueur * 0.5
	racine.add_child(pli)
	return racine


## La tête : pas d'yeux, une gueule ronde pleine de dents.
## [param modele] : non au bout du dos, où l'on voit l'arrière, ouvert sur le modèle.
static func tete(rayon: float, modele := true) -> Node3D:
	var fiche: Dictionary = reglages()["ver"]
	if modele and str(fiche["modele_tete"]) != "":
		return _modele(fiche["modele_tete"], Vector3.ONE * rayon)
	var racine := Node3D.new()
	var boule := SphereMesh.new()
	boule.radius = rayon * 1.1
	boule.height = rayon * 2.4
	boule.radial_segments = 14
	boule.rings = 8
	racine.add_child(maille(boule, peau(Vector2(2.0, 1.0))))
	var gueule := CylinderMesh.new()
	gueule.top_radius = rayon * 0.85
	gueule.bottom_radius = rayon * 0.5
	gueule.height = rayon * 0.5
	gueule.radial_segments = 14
	var trou := maille(gueule, matiere(Color("2a0f0c")))
	trou.rotation.x = PI / 2.0
	trou.position.z = rayon * 0.95
	racine.add_child(trou)
	var pointe := CylinderMesh.new()
	pointe.top_radius = 0.0
	pointe.bottom_radius = rayon * 0.13
	pointe.height = rayon * 0.55
	pointe.radial_segments = 5
	for i in 8:
		var angle := i * TAU / 8.0
		var dent := maille(pointe, matiere(Color("e9dcc0")))
		dent.position = Vector3(cos(angle) * rayon * 0.75, sin(angle) * rayon * 0.75, rayon * 1.2)
		dent.basis = Basis(Vector3(-sin(angle), cos(angle), 0.0), 0.5) * Basis(Vector3.RIGHT, PI / 2.0)
		racine.add_child(dent)
	return racine


## La queue : une pointe qui balaie.
static func queue(rayon: float, longueur: float) -> Node3D:
	var racine := Node3D.new()
	var nombre := 6
	for i in nombre:
		var part := 1.0 - float(i) / nombre
		var morceau := anneau(rayon * part, longueur / nombre)
		morceau.position.z = (i + 0.5) * longueur / nombre
		racine.add_child(morceau)
	return racine


## Un rond plat posé au sol, de rayon 1 : on l'agrandit.
static func rond(teinte: Color, lueur := 0.0) -> MeshInstance3D:
	var forme := CylinderMesh.new()
	forme.top_radius = 1.0
	forme.bottom_radius = 1.0
	forme.height = 0.04
	forme.radial_segments = 40
	forme.rings = 0
	var noeud := maille(forme, matiere(teinte, lueur))
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return noeud


## Un nœud de racines : une boule et des bras couchés.
static func racines(rayon: float, bras: float) -> Node3D:
	var racine := Node3D.new()
	var bois := matiere(couleur("racines"))
	var boule := SphereMesh.new()
	boule.radius = rayon
	boule.height = rayon * 1.8
	boule.radial_segments = 8
	boule.rings = 5
	var coeur := maille(boule, bois)
	coeur.position.y = rayon * 0.6
	racine.add_child(coeur)
	var tige := CylinderMesh.new()
	tige.top_radius = 0.05
	tige.bottom_radius = rayon * 0.35
	tige.height = 1.0
	tige.radial_segments = 6
	for i in 6:
		var brin := maille(tige, bois)
		# Deux longs bras barrent la largeur ; les autres sont courts.
		var angle := i * PI / 3.0
		var longueur := bras if i % 3 == 0 else rayon * 2.0
		brin.scale.y = longueur
		brin.rotation = Vector3(0.0, -angle, -PI / 2.0 + 0.06)
		brin.position = Vector3(cos(angle), 0.0, sin(angle)) * longueur * 0.5 + Vector3.UP * 0.25
		racine.add_child(brin)
	return racine


## Un petit ver qui rampe vers +Z : le grand en miniature, la tête d'abord.
static func petit_ver(rayon: float) -> Node3D:
	var racine := Node3D.new()
	racine.add_child(tete(rayon))
	for i in 5:
		racine.add_child(anneau(rayon * lerpf(0.95, 0.4, i / 4.0), rayon))
	return racine


## Une grosse goutte d'acide de rayon [param rayon], et sa traîne vers le haut.
static func goutte(rayon: float) -> Node3D:
	var racine := Node3D.new()
	var acide := matiere(couleur("acide"), 1.6)
	var boule := SphereMesh.new()
	boule.radius = rayon
	boule.height = rayon * 2.0
	boule.radial_segments = 14
	boule.rings = 7
	racine.add_child(maille(boule, acide))
	var pointe := CylinderMesh.new()
	pointe.top_radius = 0.0
	pointe.bottom_radius = rayon * 0.8
	pointe.height = rayon * 2.2
	pointe.radial_segments = 10
	var traine := maille(pointe, acide)
	traine.position.y = rayon * 1.5
	racine.add_child(traine)
	return racine


## L'acide qui s'écrase : une couronne qui s'ouvre et disparaît, sans rien laisser.
static func eclaboussure(parent: Node3D, point: Vector3, rayon: float) -> void:
	var couronne := TorusMesh.new()
	couronne.inner_radius = 0.75
	couronne.outer_radius = 1.0
	couronne.rings = 24
	couronne.ring_segments = 6
	var noeud := maille(couronne, matiere(couleur("acide"), 1.6))
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(noeud)
	noeud.global_position = point + Vector3.UP * 0.2
	noeud.scale = Vector3(0.3, 2.0, 0.3) * rayon
	var fin := noeud.create_tween()
	fin.tween_property(noeud, "scale", Vector3(rayon, 0.05, rayon), 0.35).set_ease(Tween.EASE_OUT)
	fin.tween_callback(noeud.queue_free)


## La griffe du mur : une lame d'os couchée au sol, la pointe à l'origine et la racine
## à [param longueur] mètres vers +Z. Elle luit un peu : on la suit des yeux.
static func griffe(longueur: float, hauteur: float) -> Node3D:
	var racine := Node3D.new()
	var os := matiere(Color("f3ead2"), 0.45)
	var sombre := matiere(Color("4a2a20"))
	var rayon := hauteur / 2.0
	var lame := CylinderMesh.new()
	lame.top_radius = rayon * 0.45
	lame.bottom_radius = rayon
	lame.height = longueur
	lame.radial_segments = 8
	var corps := maille(lame, os)
	corps.rotation.x = -PI / 2.0
	corps.position = Vector3(0.0, rayon, longueur / 2.0)
	racine.add_child(corps)
	# Des crochets tout du long : elle racle le sol.
	var crochet := CylinderMesh.new()
	crochet.top_radius = 0.0
	crochet.bottom_radius = 0.26
	crochet.height = hauteur * 1.1
	crochet.radial_segments = 6
	var nombre := int(longueur / 1.6)
	for i in nombre:
		var dent := maille(crochet, os)
		dent.position = Vector3(0.0, hauteur * 0.4, (i + 0.7) * longueur / nombre)
		dent.rotation.x = 0.5
		racine.add_child(dent)
	var attache := SphereMesh.new()
	attache.radius = hauteur
	attache.height = hauteur * 1.6
	var base := maille(attache, sombre)
	base.position = Vector3(0.0, hauteur * 0.6, longueur)
	racine.add_child(base)
	return racine


## Un torrent d'acide couché, de l'origine à [param longueur] mètres vers +Z.
static func torrent(demi_largeur: float, longueur: float) -> Node3D:
	var racine := Node3D.new()
	var acide := matiere(Color(couleur("acide"), 0.8), 1.2)
	var coeur := matiere(couleur("acide").lightened(0.25), 1.0)
	# Plusieurs filets serrés : on voit qu'il est plein, et qu'il file tout droit.
	for i in 5:
		var filet := CylinderMesh.new()
		filet.top_radius = demi_largeur * 0.3
		filet.bottom_radius = demi_largeur * 0.16
		filet.height = longueur
		filet.radial_segments = 8
		var tuyau := maille(filet, coeur if i % 2 == 0 else acide)
		tuyau.rotation.x = PI / 2.0
		tuyau.position = Vector3((i - 2) * demi_largeur * 0.37, demi_largeur * 0.22 + 0.3 * (i % 2), longueur / 2.0)
		tuyau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		racine.add_child(tuyau)
	return racine


## Un paquet de sable qui vole, et la traîne qu'il laisse.
static func paquet_de_sable(rayon: float) -> Node3D:
	var racine := Node3D.new()
	var sable := couleur("sable")
	for traine: bool in [false, true]:
		var bouffee := QuadMesh.new()
		bouffee.size = Vector2.ONE * rayon * 1.7
		bouffee.material = _de_fumee()
		var nuee := CPUParticles3D.new()
		nuee.mesh = bouffee
		nuee.amount = 34 if traine else 16
		nuee.anim_offset_max = 1.0
		nuee.anim_speed_max = 0.4
		nuee.lifetime = 0.9 if traine else 0.35
		nuee.preprocess = 0.0 if traine else 0.35
		nuee.local_coords = not traine
		nuee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		nuee.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		nuee.emission_sphere_radius = rayon * 0.45
		nuee.spread = 180.0
		nuee.initial_velocity_max = rayon * 0.5
		nuee.gravity = Vector3.DOWN * (5.0 if traine else 0.0)
		nuee.angle_max = 360.0
		nuee.scale_amount_min = 0.5 if traine else 0.7
		nuee.scale_amount_max = 1.0
		var voile := Gradient.new()
		voile.colors = [Color(sable, 0.0), Color(sable.darkened(0.25), 0.5 if traine else 0.9), Color(sable, 0.0)]
		voile.offsets = [0.0, 0.2, 1.0]
		nuee.color_ramp = voile
		racine.add_child(nuee)
	return racine


## Un grain de sable, de la taille d'un gravier : à quelques faces, jamais un cube.
static func grain(taille: float, teinte: Color) -> SphereMesh:
	var un := SphereMesh.new()
	un.radius = taille / 2.0
	un.height = taille
	un.radial_segments = 5
	un.rings = 1
	un.material = matiere(teinte)
	return un


## La poussière qui flotte au ras du sol, sur [param rayon] mètres. Éteinte.
static func poussiere(rayon: float, bouffees: int, taille: float) -> CPUParticles3D:
	var bouffee := QuadMesh.new()
	bouffee.size = Vector2.ONE * taille
	bouffee.material = _de_fumee()
	var nuee := CPUParticles3D.new()
	nuee.mesh = bouffee
	nuee.amount = bouffees
	nuee.anim_offset_max = 1.0
	nuee.anim_speed_max = 0.4
	nuee.lifetime = 1.2
	nuee.emitting = false
	nuee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nuee.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	nuee.emission_box_extents = Vector3(rayon, 0.1, rayon)
	nuee.direction = Vector3.UP
	nuee.spread = 60.0
	nuee.initial_velocity_max = 1.2
	nuee.gravity = Vector3.ZERO
	nuee.angle_max = 360.0
	nuee.scale_amount_min = 0.6
	var sable := couleur("sable")
	var voile := Gradient.new()
	voile.colors = [Color(sable, 0.0), Color(sable.darkened(0.1), 0.32), Color(sable, 0.0)]
	voile.offsets = [0.0, 0.3, 1.0]
	nuee.color_ramp = voile
	return nuee


## Des filets de sable qui retombent d'un corps, sur [param rayon] mètres autour. Éteint.
static func sable_qui_retombe(rayon: float) -> CPUParticles3D:
	var bouffee := QuadMesh.new()
	bouffee.size = Vector2(0.35, 0.9)
	bouffee.material = _de_fumee()
	var pluie := CPUParticles3D.new()
	pluie.mesh = bouffee
	pluie.amount = 46
	pluie.anim_offset_max = 1.0
	pluie.anim_speed_max = 0.4
	pluie.lifetime = 0.8
	pluie.emitting = false
	pluie.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pluie.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	pluie.emission_sphere_radius = rayon
	pluie.spread = 8.0
	pluie.direction = Vector3.DOWN
	pluie.initial_velocity_max = 0.8
	pluie.gravity = Vector3.DOWN * 7.0
	pluie.scale_amount_min = 0.5
	pluie.scale_amount_max = 1.4
	var sable := couleur("sable")
	var voile := Gradient.new()
	voile.colors = [Color(sable, 0.0), Color(sable.darkened(0.15), 0.6), Color(sable, 0.0)]
	voile.offsets = [0.0, 0.2, 1.0]
	pluie.color_ramp = voile
	return pluie


static func _de_fumee() -> StandardMaterial3D:
	if _fumee == null:
		_fumee = StandardMaterial3D.new()
		_fumee.albedo_texture = FUMEE
		_fumee.albedo_color = Color(1.6, 1.6, 1.6)  # ses images sont grises
		_fumee.vertex_color_use_as_albedo = true
		_fumee.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_fumee.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_fumee.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_fumee.billboard_keep_scale = true
		_fumee.particles_anim_h_frames = 8
		_fumee.particles_anim_v_frames = 8
		_fumee.particles_anim_loop = true
	return _fumee


## Le sable soulevé : il s'écarte en rond, jusqu'à [param rayon] mètres, et retombe seul.
static func nuage(parent: Node3D, point: Vector3, rayon: float, bouffees := 26) -> void:
	var bouffee := QuadMesh.new()
	bouffee.size = Vector2.ONE * rayon * 0.9
	bouffee.material = _de_fumee()
	var nuee := CPUParticles3D.new()
	nuee.mesh = bouffee
	nuee.amount = bouffees
	nuee.anim_offset_max = 1.0
	nuee.anim_speed_max = 0.4
	nuee.lifetime = 1.5
	nuee.one_shot = true
	nuee.explosiveness = 0.95
	nuee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nuee.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	nuee.emission_ring_axis = Vector3.UP
	nuee.emission_ring_radius = rayon * 0.35
	nuee.emission_ring_inner_radius = 0.0
	nuee.emission_ring_height = 0.3
	nuee.direction = Vector3.UP
	nuee.spread = 90.0
	nuee.flatness = 0.5
	nuee.initial_velocity_min = rayon * 0.4
	nuee.initial_velocity_max = rayon * 1.1
	nuee.damping_min = rayon * 0.6
	nuee.damping_max = rayon * 0.9
	nuee.gravity = Vector3.DOWN * 0.6
	nuee.angle_max = 360.0
	nuee.angular_velocity_min = -25.0
	nuee.angular_velocity_max = 25.0
	var gonfle := Curve.new()
	gonfle.add_point(Vector2(0.0, 0.35))
	gonfle.add_point(Vector2(1.0, 1.0))
	nuee.scale_amount_curve = gonfle
	nuee.scale_amount_min = 0.7
	nuee.scale_amount_max = 1.2
	var sable := couleur("sable")
	var voile := Gradient.new()
	voile.colors = [Color(sable, 0.0), Color(sable.darkened(0.1), 0.55), Color(sable, 0.0)]
	voile.offsets = [0.0, 0.12, 1.0]
	nuee.color_ramp = voile
	nuee.finished.connect(nuee.queue_free)
	parent.add_child(nuee)
	nuee.global_position = point + Vector3.UP * 0.4
	nuee.reset_physics_interpolation()
	nuee.emitting = true


## Hauteur du dos à [param x] mètres de son axe, comptée depuis l'axe du corps.
static func dos_a(x: float, rayon: float) -> float:
	var pas := TAU / COTES
	var angle := asin(clampf(x / rayon, -0.98, 0.98))
	var milieu := roundf(angle / pas) * pas  # le côté sur lequel on est
	return (rayon * cos(pas / 2.0) - x * sin(milieu)) / cos(milieu)
