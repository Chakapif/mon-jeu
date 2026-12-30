extends RefCounted
## =============================================================================
## effets_heros.gd — Ce qu'on voit des coups du héros
## =============================================================================
## Coup d'épée, flèche, carreau, dash, parade, impact. Purement visuel. Système
## « effets_heros », carte d'essai seulement ; éteint, l'ancien dessin revient.
##
## Allure voulue : réaliste et sobre. Du métal, de l'os, de la poussière, des traînées
## fines et presque transparentes ; ni étoiles ni gros arcs colorés.
##
## Tout est décrit dans bdd/data/effets_heros.json : un effet est une liste de morceaux
## (eclat, etincelles, debris, poussiere), chacun facultatif. N'importe quel combat peut
## donc s'en servir, ou ajouter le sien, sans toucher au code :
##     EffetsHeros.jouer(monde, "impact_os", point, sens_du_coup)

const EffetBref := preload("res://scripts/effets_heros/effet_bref.gd")
const Trainee := preload("res://scripts/effets_heros/trainee.gd")
const POUSSIERE_DOUCE := preload("res://scripts/particule_douce.gdshader")
const ANNONCE := "res://scenes/effets_zone/annonce.tscn"
const MARQUEUR := "res://scripts/effets_heros/marqueur_cible.gd"  # il se sert de ce script-ci
const EFFETS_OS := "res://scripts/effets_os.gd"  # les éclats d'os y volent tous, dans un seul dessin
const SYSTEME := "effets_heros"
const GROUPE := "effets_heros"

static var _bruit: NoiseTexture2D
static var _vus := {}          # effets déjà écrits dans le fichier de partie


static func actifs() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func reglages() -> Dictionary:
	return Catalogue.reglages_effets_heros()


## Joue l'effet [param nom] au point [param point] du monde. [param sens] : le sens du
## coup. [param sol] : hauteur du sol, où débris et étincelles s'arrêtent. Trop d'effets à la
## fois : le plus ancien s'efface. Renvoie le nœud, ou null si le nom est inconnu.
static func jouer(monde: Node, nom: String, point: Vector3, sens := Vector3.UP, sol := -1000.0) -> Node3D:
	var fiche: Dictionary = reglages()["effets"].get(nom, {})
	if fiche.is_empty():
		push_warning("effets_heros.gd : effet inconnu « %s »" % nom)
		return null
	var en_cours := monde.get_tree().get_nodes_in_group(GROUPE).filter(
		func(e: Node) -> bool: return not e.is_queued_for_deletion())
	while en_cours.size() >= int(reglages()["maximum"]):
		en_cours.pop_front().queue_free()
	_noter(monde, nom)
	var effet := EffetBref.new()
	effet.name = "Effet_" + nom
	effet.add_to_group(GROUPE)
	monde.add_child(effet, true)
	effet.global_position = point
	effet.reset_physics_interpolation()
	sens = sens.normalized() if sens.length() > 0.01 else Vector3.UP
	if fiche.has("eclat"):
		effet.eclat(fiche["eclat"], sens, bruit())
	if fiche.has("etincelles"):
		effet.etincelles(fiche["etincelles"], _tourner(sens, fiche["etincelles"]), sol)
	if fiche.has("debris") and fiche["debris"].get("forme", "") == "os":
		var debris: Dictionary = fiche["debris"]
		(load(EFFETS_OS) as GDScript).pour(monde).arracher(debris, point, _tourner(sens, debris), sol)
	elif fiche.has("debris"):
		effet.debris(fiche["debris"], _tourner(sens, fiche["debris"]), sol)
	if fiche.has("poussiere"):
		effet.poussiere(fiche["poussiere"], _tourner(sens, fiche["poussiere"]), bruit())
	return effet


# Dans le fichier de partie, une fois par effet : [combat] effet vu : impact_os
static func _noter(monde: Node, nom: String) -> void:
	if not _vus.has(nom):
		_vus[nom] = true
		monde.get_node("/root/Debug").noter("combat", "effet vu : %s" % nom)


# « vers_haut » relève la gerbe ; « rebours » la renvoie d'où vient le coup.
static func _tourner(sens: Vector3, fiche: Dictionary) -> Vector3:
	var vers := -sens if fiche.get("rebours", false) else sens
	return (vers + Vector3.UP * float(fiche.get("vers_haut", 0.0))).normalized()


## La gerbe du coup reçu par [param cible] : os, corps ou décor.
## [param sort] : un sort qui a son propre impact (« tirs.impacts »), quelle que soit la matière.
static func impact(monde: Node, cible: Node, point: Vector3, sens: Vector3, fort: bool, sort := "") -> Node3D:
	var sol := (cible as Node3D).global_position.y if cible is CharacterBody3D else -1000.0
	var propre: Dictionary = reglages()["tirs"].get("impacts", {})
	if propre.has(sort):
		return jouer(monde, propre[sort], point, sens, sol)
	var nom := "impact_" + matiere(cible)
	if fort and reglages()["effets"].has(nom + "_fort"):
		nom += "_fort"
	return jouer(monde, nom, point, sens, sol)


## Ce que le coup arrache : selon le début de l'identifiant du personnage touché.
static func matiere(cible: Node) -> String:
	if not cible.has_method("subir_degats"):
		return "decor"
	var id := str(cible.get("id_pnj"))
	for debut: String in reglages()["matieres"]:
		if id.begins_with(debut):
			return reglages()["matieres"][debut]
	return "corps"


## Un ruban de lame : [param bords] renvoie [garde, pointe], ou [] entre deux coups.
static func trainee_de_lame(parent: Node, bords: Callable) -> Trainee:
	var trainee := _trainee("lame", bords)
	trainee.seule = false
	parent.add_child(trainee, true)
	return trainee


## Celle d'une main qui va très vite : [param ou] renvoie [sa place], ou [] quand elle s'arrête.
static func trainee_de_main(monde: Node3D, nom: String, ou: Callable) -> Trainee:
	var trainee := _trainee(nom, ou)
	monde.add_child(trainee, true)
	return trainee


## La traînée d'un projectile du héros. Elle lui survit le temps de s'effacer.
static func suivre(monde: Node3D, projectile: Node3D, nom: String) -> Trainee:
	var lien: WeakRef = weakref(projectile)  # il disparaît avant sa traînée
	var trainee := _trainee(nom, func() -> Array:
		var suivi := lien.get_ref() as Node3D
		return [] if suivi == null or suivi.is_queued_for_deletion() \
			else [suivi.get_global_transform_interpolated().origin])
	monde.add_child(trainee, true)
	return trainee


## Quelle traînée pour ce tir : flèche, carreau, lame lancée... "" : aucune.
static func nom_du_tir(capacite: Dictionary) -> String:
	if capacite.get("effet_visuel", "") != "":
		return ""  # le feu et la foudre ont leur propre dessin
	var fiche: Dictionary = reglages()["tirs"]
	if fiche["par_sort"].has(capacite.get("id", "")):
		return fiche["par_sort"][capacite["id"]]
	var nom: String = fiche["par_geste"].get(capacite.get("animation", ""), fiche["autre"])
	return nom + "_fort" if tir_fort(capacite) else nom


static func tir_fort(capacite: Dictionary) -> bool:
	return capacite.get("id", "") in reglages()["tirs"]["forts"]


## Une esquive : la poussière du départ, l'air fendu pendant [param duree] secondes, puis la
## poussière du freinage. En l'air, seulement l'air fendu. [param onde] : de combien ces
## filets d'air ondulent (m).
static func dash(monde: Node3D, heros: CharacterBody3D, sens: Vector3, duree: float, onde := 0.0) -> void:
	_poussiere_du_dash("dash", heros, sens)
	var minuteur := heros.get_tree().create_timer(duree, false)
	var cote := sens.cross(Vector3.UP).normalized()
	var lien: WeakRef = weakref(heros)
	minuteur.timeout.connect(func() -> void: _poussiere_du_dash("dash_arrivee", lien.get_ref(), sens))
	for place: Array in reglages()["dash_filets"]:
		var ecart := cote * float(place[0]) + Vector3.UP * float(place[1])
		monde.add_child(_trainee("dash", func() -> Array:
			var suivi := lien.get_ref() as Node3D
			if suivi == null or minuteur.time_left <= 0.0:
				return []
			# Chaque filet a sa phase, d'après sa hauteur : ils se croisent au lieu de se suivre.
			var phase := TAU * minuteur.time_left / duree + float(place[1]) * 4.0
			return [suivi.get_global_transform_interpolated().origin + ecart
				+ (Vector3.UP * sin(phase) + cote * cos(phase)) * onde]), true)


static func _poussiere_du_dash(nom: String, heros: CharacterBody3D, sens: Vector3) -> void:
	if heros != null and heros.is_inside_tree() and heros.is_on_floor():
		jouer(heros.get_parent(), nom, heros.global_position + Vector3.UP * 0.1, sens, heros.global_position.y)


## Le sol qui cède sous un gros coup annoncé, à la place d'un disque de couleur vive : la même
## annonce en relief que celle des boss (effets_zone/), en pierre.
## [param zone] : le disque d'effets_danger.gd, à la taille exacte de ce qui touche ; il reste
## là pour ceux qui cherchent les zones, sans être dessiné. Rend l'effet : frapper() quand le
## coup tombe, annuler() s'il est coupé.
static func annoncer(zone: MeshInstance3D, centre: Vector3, rayon: float, duree: float, parable: bool) -> Node3D:
	zone.layers = 0
	var effet: Node3D = (load(ANNONCE) as PackedScene).instantiate()
	effet.geste = "parer" if parable else "esquiver"
	effet.relief = effet.relief_du_monde(zone.get_parent())  # la zone part au coup
	zone.get_parent().add_child(effet)
	var sol: Array = effet.rond(rayon)
	effet.annoncer(Transform3D(Basis.IDENTITY, centre), sol[0], sol[1], centre)
	effet.create_tween().tween_method(effet.suivre, 0.0, 1.0, duree)
	return effet


static func _trainee(nom: String, bords: Callable) -> Trainee:
	var trainee := Trainee.new()
	trainee.name = "Trainee_" + nom
	trainee.regler(reglages()["trainees"][nom], bruit())
	trainee.bords = bords
	return trainee


## La poussière que soulève sa course : [param particules] la reçoit à la place des cubes.
static func adoucir(particules: CPUParticles3D) -> void:
	var fiche: Dictionary = reglages()["course"]
	var matiere := ShaderMaterial.new()
	matiere.shader = POUSSIERE_DOUCE
	matiere.set_shader_parameter("image", load(fiche["image"]))
	var feuille := QuadMesh.new()
	feuille.material = matiere
	particules.mesh = feuille
	particules.lifetime = fiche["vie_s"]
	particules.angle_max = 360.0
	particules.scale_amount_min = fiche["taille_m"] * 0.6
	particules.scale_amount_max = fiche["taille_m"]
	var gonfle := Curve.new()
	gonfle.add_point(Vector2(0.0, 0.35))
	gonfle.add_point(Vector2(1.0, 1.0))
	particules.scale_amount_curve = gonfle
	var couleur := Color(str(fiche["couleur"]))
	var teinte := Gradient.new()
	teinte.set_color(0, Color(couleur, fiche["opacite"]))
	teinte.set_color(1, Color(couleur, 0.0))
	particules.color_ramp = teinte


## Le même bruit pour tous : fabriqué une fois par Godot, il se répète sans couture.
static func bruit() -> Texture2D:
	if _bruit == null:
		var source := FastNoiseLite.new()
		source.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		source.frequency = 0.03
		source.fractal_octaves = 4
		_bruit = NoiseTexture2D.new()
		_bruit.width = 256
		_bruit.height = 256
		_bruit.seamless = true
		_bruit.generate_mipmaps = true
		_bruit.noise = source
	return _bruit


## Dessine chaque effet une fois, sous le sol devant la caméra : le premier vrai coup ne
## fait pas de saccade.
static func prechauffer(monde: Node3D, lieu: Vector3) -> void:
	var deja := _vus.duplicate()
	for nom in ["impact_os_fort", "parade", "dash"]:
		_vus[nom] = true  # personne ne les voit
		jouer(monde, nom, lieu)
	var temoin := Node3D.new()
	temoin.position = lieu
	monde.add_child(temoin)
	var zone := MeshInstance3D.new()
	zone.mesh = QuadMesh.new()
	temoin.add_child(zone)
	annoncer(zone, lieu, 1.0, 0.2, true)
	var marqueur: Node3D = load(MARQUEUR).new()
	temoin.add_child(marqueur)
	marqueur.preparer(lieu)
	_vus = deja
	suivre(monde, temoin, "fleche")
	var geste := temoin.create_tween()
	geste.tween_property(temoin, "position", lieu + Vector3.RIGHT, 0.2)
	geste.tween_callback(temoin.queue_free)
