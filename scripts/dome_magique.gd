extends Node3D
## =============================================================================
## dome_magique.gd — La barrière violette tendue entre quatre tours
## =============================================================================
## Posé par ambiance.gd (système dome_magique). Tout est dans la partie « dome »
## de bdd/data/ambiance.json : la forme, la place des tours, les couleurs.
##
## Nœuds : TourNord, TourEst, TourSud, TourOuest (corps solides), et un pan de
## dôme par tour : PanNord, PanEst, PanSud, PanOuest. On entre dans les tours et on
## monte au sommet avec le système « tours_du_dome » (tour_du_dome.gd).
##
## Pour un combat autour des tours : le groupe « dome_magique » donne ce nœud,
##   eteindre_pan("Nord"), rallumer_pan("Nord"), pan_allume("Nord")
## et le signal pan_change. Un pan éteint ne change rien d'autre que l'image.
##
## Le dôme n'est qu'une lumière : il ne bloque ni tir, ni clic, ni caméra, ni
## dragon. Seul le héros est arrêté, au-dessus de « arret_du_joueur_m » : plus bas
## les murs du bord de la carte suffisent, plus haut on tomberait dans le vide.

signal pan_change(nom: String, allume: bool)

const Calques := preload("res://scripts/calques.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const PAN := preload("res://scripts/dome_magique.gdshader")
const RAYON := preload("res://scripts/dome_rayon.gdshader")
const INTERIEUR := "res://scenes/tour_du_dome.tscn"
const GROUPE := &"dome_magique"
## Les dragons ne comptent pas ces nœuds comme un relief à survoler.
const PAS_UN_OBSTACLE := &"pas_un_obstacle"
const COTES := ["Nord", "Est", "Sud", "Ouest"]
const COLONNES := 24
const RANGS := 20

var reglages: Dictionary
## Le sol, pour poser les tours dessus. Dans un monde, c'est monde.gd qui le donne.
var sol: MeshInstance3D

var _allumes := {}
var _animations := {}
var _lueurs := {}  # tour du Nord : ce que vaut la lueur de son cristal, avant de respirer
var _enveloppe: ConvexPolygonShape3D  # les murs d'une tour, à sa taille


func _ready() -> void:
	add_to_group(GROUPE)
	var bruit := NoiseTexture2D.new()
	bruit.width = 256
	bruit.height = 256
	bruit.seamless = true
	bruit.generate_mipmaps = true
	bruit.noise = FastNoiseLite.new()
	(bruit.noise as FastNoiseLite).frequency = 0.012
	var hauteurs := _hauteurs_du_sol()
	var faces := PackedVector3Array()
	for i in COTES.size():
		_construire_tour(i, hauteurs[i])
		faces.append_array(_construire_pan(i, bruit))
		_allumes[COTES[i]] = true
	if reglages["arret_du_joueur_m"] > 0.0:
		_arreter_le_joueur(faces)
	set_process(not _lueurs.is_empty())


func _process(_delta: float) -> void:
	for nom: String in _lueurs:
		_briller(_part(nom), nom)


func pan_allume(nom: String) -> bool:
	return _allumes.get(nom, false)


## Le pan se défait du sommet vers la tour, dont le cristal s'éteint.
func eteindre_pan(nom: String) -> void:
	_regler_pan(nom, false)


func rallumer_pan(nom: String) -> void:
	_regler_pan(nom, true)


func _regler_pan(nom: String, allume: bool) -> void:
	if not nom in COTES:
		push_warning("dome_magique.gd : pan inconnu « %s »" % nom)
		return
	if _allumes[nom] == allume:
		return
	_allumes[nom] = allume
	if _animations.get(nom) != null:
		_animations[nom].kill()
	var pan: MeshInstance3D = get_node("Pan" + nom)
	pan.visible = true
	var animation := create_tween()
	_animations[nom] = animation
	animation.tween_method(_montrer.bind(nom), _part(nom), 1.0 if allume else 0.0,
			float(reglages["duree_extinction_s"]))
	if not allume:
		animation.tween_callback(pan.hide)
	pan_change.emit(nom, allume)


func _part(nom: String) -> float:
	return get_node("Pan" + nom).material_override.get_shader_parameter("allume")


# [param part] : 1 allumé, 0 éteint.
func _montrer(part: float, nom: String) -> void:
	get_node("Pan" + nom).material_override.set_shader_parameter("allume", part)
	var tour := get_node("Tour" + nom)
	tour.get_node("Rayon").material_override.set_shader_parameter("allume", part)
	_briller(part, nom)


# Le cristal d'une tour du Nord respire, sa lueur avec lui ; une tour après l'autre.
func _briller(part: float, nom: String) -> void:
	var tour := get_node("Tour" + nom)
	var matiere: BaseMaterial3D = tour.get_node("Cristal").material_override
	if not _lueurs.has(nom):
		matiere.emission_energy_multiplier = part * float(reglages["eclat_cristal"])
		return
	var r: Dictionary = reglages["tour_du_nord"]["cristal"]
	var tours_faits := Time.get_ticks_msec() / 1000.0 / float(r["pulsation_s"]) + COTES.find(nom) / 4.0
	var force := part * float(r["eclat"]) * (1.0 + float(r["pulsation"]) * sin(TAU * tours_faits))
	matiere.emission_energy_multiplier = _lueurs[nom]["veines"] * force
	tour.get_node("Lueur/Lumiere").light_energy = _lueurs[nom]["lumiere"] * force
	tour.get_node("Lueur/Halo").material_override.set_shader_parameter("force", minf(_lueurs[nom]["halo"] * force, 1.0))


## Où est une tour, au sol (x, z).
func place_de_la_tour(nom: String) -> Vector2:
	var place: Array = reglages["tours"][nom]
	return Vector2(place[0], place[1])


# Le point du sol le plus bas sous chaque tour : aucune ne flotte.
func _hauteurs_du_sol() -> Array[float]:
	var bas: Array[float] = [INF, INF, INF, INF]
	var rayon: float = reglages["rayon_tour_m"]
	var places := COTES.map(place_de_la_tour)
	if sol == null:
		for i in 4:
			for angle in 16:
				var p: Vector2 = places[i] + Vector2.from_angle(angle * TAU / 16.0) * rayon + Vector2(position.x, position.z)
				bas[i] = minf(bas[i], Monde.hauteur(Monde.ouvert, p.x, p.y))
		return bas
	for sommet: Vector3 in sol.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		for i in 4:
			if absf(sommet.x - places[i].x) <= rayon and absf(sommet.z - places[i].y) <= rayon:
				bas[i] = minf(bas[i], sommet.y)
	return bas


func _construire_tour(i: int, y: float) -> void:
	var nom: String = COTES[i]
	var place := place_de_la_tour(nom)
	var tour := StaticBody3D.new()
	tour.name = "Tour" + nom
	tour.collision_layer = Calques.DECOR
	tour.collision_mask = 0
	tour.position = Vector3(place.x, y, place.y)
	tour.rotation.y = atan2(-place.x, -place.y)  # la porte regarde la carte
	add_child(tour)

	var echelle: Array = reglages["echelle_tour"]
	var taille := Vector3(echelle[0], echelle[1], echelle[2])
	var modele: MeshInstance3D
	if Catalogue.systeme_actif("tours_du_nord"):  # vieille pierre, bois et ardoise
		taille = Vector3.ONE
		modele = _maillage(reglages["tour_du_nord"]["modele"])
		tour.set_meta("interieur", reglages["tour_du_nord"]["interieur"])
	else:
		modele = _maillage(reglages["modele_tour"])
		for s in modele.mesh.get_surface_count():
			modele.set_surface_override_material(s, _pierre(modele.mesh.surface_get_material(s)))
	modele.name = "Modele"
	modele.scale = taille
	# Le même rangement que les bâtiments du château : tour_du_dome.gd l'ouvre.
	var vue := Node3D.new()
	vue.name = "Mesh"
	vue.add_child(modele)
	tour.add_child(vue)
	# La même enveloppe que ce qu'on voit. Une forme ne se met pas à l'échelle :
	# ce sont ses points qu'on agrandit.
	if _enveloppe == null:  # la même pour les quatre tours
		_enveloppe = modele.mesh.create_convex_shape(true, true)
		var points := _enveloppe.points
		for k in points.size():
			points[k] *= taille
		_enveloppe.points = points
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = _enveloppe.duplicate()  # tour_du_dome.gd change celle de sa tour
	tour.add_child(collision)

	var haut := modele.mesh.get_aabb().end.y * taille.y
	var cristal := _maillage(reglages["modele_cristal"])
	cristal.name = "Cristal"
	cristal.scale = Vector3.ONE * float(reglages["hauteur_cristal_m"]) / cristal.mesh.get_aabb().size.y
	cristal.position.y = haut - float(reglages["creneaux_m"])
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = _couleur()
	matiere.roughness = 0.25
	matiere.emission_enabled = true
	matiere.emission = _couleur()
	if Catalogue.systeme_actif("tours_du_nord"):  # sombre, veiné de lumière au lieu d'un violet uni
		matiere = load(reglages["tour_du_nord"]["cristal"]["matiere"]).duplicate()
		var lueur: Node3D = load(reglages["tour_du_nord"]["cristal"]["lueur"]).instantiate()
		lueur.position.y = haut
		var halo: MeshInstance3D = lueur.get_node("Halo")
		halo.material_override = halo.mesh.surface_get_material(0).duplicate()  # chaque tour respire à son heure
		tour.add_child(lueur)
		_lueurs[nom] = {"veines": matiere.emission_energy_multiplier, "lumiere": lueur.get_node("Lumiere").light_energy,
			"halo": halo.material_override.get_shader_parameter("force")}
	cristal.material_override = matiere
	tour.add_child(cristal)
	_briller(1.0, nom)

	# Du cristal au point d'attache du pan.
	var depart := tour.position + Vector3.UP * (haut + 2.0)
	var arrivee := _point(_azimut(i), _part_a_la_hauteur(reglages["attache_m"]))
	var tube := CylinderMesh.new()
	tube.top_radius = 2.2
	tube.bottom_radius = 0.7
	tube.height = depart.distance_to(arrivee)
	tube.radial_segments = 12
	tube.rings = 0
	tube.cap_top = false
	tube.cap_bottom = false
	var rayon := MeshInstance3D.new()
	rayon.name = "Rayon"
	rayon.mesh = tube
	rayon.material_override = _lumiere(RAYON)
	if Catalogue.systeme_actif("tours_du_nord"):
		rayon.material_override.set_shader_parameter("force", reglages["tour_du_nord"]["rayon"])
	rayon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rayon.add_to_group(PAS_UN_OBSTACLE)
	tour.add_child(rayon)
	var axe := (arrivee - depart).normalized()
	var cote := axe.cross(Vector3.UP).normalized()
	rayon.global_transform = global_transform * Transform3D(
			Basis(cote, axe, cote.cross(axe)), (depart + arrivee) / 2.0)
	if Catalogue.systeme_actif("tours_du_dome"):
		var interieur := (load(INTERIEUR) as PackedScene).instantiate()
		interieur.orientation_degres = tour.rotation_degrees.y
		interieur.nom = "tour %s du dôme" % nom.to_lower()
		tour.add_child(interieur)


# Le premier maillage d'un modèle, avec ses matières.
func _maillage(chemin: String) -> MeshInstance3D:
	var modele := (load(chemin) as PackedScene).instantiate()
	var trouves := modele.find_children("*", "MeshInstance3D", true, false)
	var noeud := MeshInstance3D.new()
	noeud.mesh = (modele if modele is MeshInstance3D else trouves[0]).mesh
	modele.free()
	return noeud


# Agrandi, le modèle serait tout lisse : on ajoute à une copie de sa matière une
# image de pierres, par la couche de détail des matières de Godot.
func _pierre(origine: BaseMaterial3D) -> BaseMaterial3D:
	var r: Dictionary = reglages["pierre_tour"]
	var matiere := origine.duplicate() as BaseMaterial3D
	matiere.albedo_color = Color(r["teinte"][0], r["teinte"][1], r["teinte"][2])
	matiere.detail_enabled = true
	matiere.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	matiere.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	matiere.detail_albedo = load(r["image"])
	matiere.uv2_triplanar = true
	matiere.uv2_world_triplanar = true
	matiere.uv2_scale = Vector3.ONE / float(r["taille_m"])
	return matiere


func _couleur() -> Color:
	return Color(reglages["couleur"][0], reglages["couleur"][1], reglages["couleur"][2])


func _lumiere(code: Shader) -> ShaderMaterial:
	var matiere := ShaderMaterial.new()
	matiere.shader = code
	matiere.set_shader_parameter("couleur", _couleur())
	matiere.set_shader_parameter("allume", 1.0)
	# Dessiné avant les autres transparences : le dôme est toujours derrière.
	matiere.render_priority = Material.RENDER_PRIORITY_MIN
	return matiere


# Direction du milieu d'un pan : celle de sa tour.
func _azimut(i: int) -> float:
	var place := place_de_la_tour(COTES[i])
	return atan2(place.x, -place.y)


# Un point du dôme. [param azimut] : 0 vers le nord ; [param part] : 0 au pied, 1
# au sommet. Carré (coins ronds) en bas comme la carte, rond en haut.
func _point(azimut: float, part: float) -> Vector3:
	var forme: Dictionary = reglages["forme"]
	var angle := part * PI / 2.0
	var bombe := 2.0 / float(forme["bombe"])
	var carre := lerpf(forme["carre_au_pied"], 2.0, part)
	var x := sin(azimut)
	var z := -cos(azimut)
	var bord := float(forme["demi_cote_m"]) / pow(pow(absf(x), carre) + pow(absf(z), carre), 1.0 / carre)
	var large := bord * pow(maxf(cos(angle), 0.0), bombe)
	var pied: float = forme["pied_m"]
	return Vector3(x * large, pied + (float(forme["hauteur_m"]) - pied) * pow(sin(angle), bombe), z * large)


# La part (0 à 1) où le dôme atteint cette hauteur.
func _part_a_la_hauteur(hauteur: float) -> float:
	var forme: Dictionary = reglages["forme"]
	var pied: float = forme["pied_m"]
	var h := (hauteur - pied) / (float(forme["hauteur_m"]) - pied)
	return asin(pow(clampf(h, 0.0, 1.0), float(forme["bombe"]) / 2.0)) / (PI / 2.0)


# Un quart de dôme. Rend ses triangles, pour la limite du joueur.
func _construire_pan(i: int, bruit: Texture2D) -> PackedVector3Array:
	var azimut := _azimut(i)
	# Il s'arrête à mi-chemin des deux tours voisines : ni trou ni recouvrement, même si
	# les quatre tours ne sont pas à angle droit.
	var gauche := wrapf(azimut - _azimut((i + 3) % 4), 0.0, TAU) / 2.0
	var droite := wrapf(_azimut((i + 1) % 4) - azimut, 0.0, TAU) / 2.0
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hauteur := float(reglages["forme"]["hauteur_m"])
	var demi := float(reglages["forme"]["demi_cote_m"])
	for r in RANGS + 1:
		var part := float(r) / RANGS
		for c in COLONNES + 1:
			var u := 2.0 * c / COLONNES - 1.0
			outil.set_uv(Vector2(u, part))
			outil.set_uv2(Vector2(u * demi, part * (hauteur + demi)))
			outil.add_vertex(_point(azimut + u * (gauche if u < 0.0 else droite), part))
	for r in RANGS:
		for c in COLONNES:
			var a := r * (COLONNES + 1) + c
			var b := a + COLONNES + 1
			for k in [a, b, a + 1, a + 1, b, b + 1]:
				outil.add_index(k)
	var pan := MeshInstance3D.new()
	pan.name = "Pan" + COTES[i]
	pan.mesh = outil.commit()
	var matiere := _lumiere(PAN)
	matiere.set_shader_parameter("bruit", bruit)
	matiere.set_shader_parameter("force", reglages["force"])
	matiere.set_shader_parameter("vitesse", reglages["vitesse"])
	matiere.set_shader_parameter("attache", _part_a_la_hauteur(reglages["attache_m"]))
	pan.material_override = matiere
	pan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pan.add_to_group(PAS_UN_OBSTACLE)
	add_child(pan)
	return pan.mesh.get_faces()


func _arreter_le_joueur(faces: PackedVector3Array) -> void:
	var bas: float = reglages["arret_du_joueur_m"]
	var gardees := PackedVector3Array()
	for k in range(0, faces.size(), 3):
		if maxf(faces[k].y, maxf(faces[k + 1].y, faces[k + 2].y)) > bas:
			gardees.append_array(faces.slice(k, k + 3))
	var forme := ConcavePolygonShape3D.new()
	forme.backface_collision = true
	forme.set_faces(gardees)
	var limite := StaticBody3D.new()
	limite.name = "LimiteDuJoueur"
	limite.collision_layer = Calques.DOME
	limite.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = forme
	limite.add_child(collision)
	add_child(limite)
	_prevenir_le_joueur.call_deferred()


func _prevenir_le_joueur() -> void:
	var joueur := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if joueur != null:
		joueur.collision_mask |= Calques.DOME
