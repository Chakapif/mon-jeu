extends "res://scripts/mur_cassable.gd"
## =============================================================================
## mur_de_tour.gd — La grande tour s'ouvre d'un coup de tête : un trou dans un seul mur
## =============================================================================
##     var mur := MurDeTour.ouvrir_a(batiment, reglages["tour"])
## Un mur cassable (mur_cassable.gd) pour un bâtiment ouvert (batiment_ouvert.gd), avec
## les mêmes coups, fissures, poussière et réparation. Trois différences :
##   - un seul endroit cède, loin de la porte et de l'escalier ; la tour, elle, ne tombe
##     jamais, et sa porte sert toujours : personne n'y est enfermé ;
##   - le trou a un haut, et traverse deux murs, celui du dehors et celui de la salle ;
##   - la salle est plus haute que la cour : les pierres tombées font une pente.
##
## Repère : x le long du mur, +z vers le dehors, y = 0 au sol de la salle. Place et taille
## sont dans data/chateau_cassable.json (« tour ») ; un autre château les change avec la
## métadonnée « tour_cassable » de son bâtiment.

const META := &"tour_cassable"
const SEUIL := 0.04  # m : le bas du trou, juste au-dessus du sol de la salle
const FENTES_LIBRES := 0.5  # m autour du trou où quelqu'un gênerait la réparation

var batiment: Node3D  ## batiment_ouvert.gd
var _batisse: StaticBody3D  # la grande tour, dehors
var _fermees: Array[CollisionShape3D] = []  # remplacées tant que le trou est là


## null si [param le_batiment] n'est pas encore ouvert.
static func ouvrir_a(le_batiment: Node3D, fiche: Dictionary) -> Node3D:
	if not le_batiment.ouvert:
		return null
	var tour: StaticBody3D = le_batiment.get_parent()
	fiche = fiche.merged(tour.get_meta(META, {}), true)
	var repere := StaticBody3D.new()
	repere.name = "Mur_Tour"
	repere.collision_layer = 0
	repere.collision_mask = 0
	repere.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(fiche["cap_degres"])),
		Vector3(fiche["place_m"][0], fiche["place_m"][1], fiche["place_m"][2]))
	if fiche.has(IMAGE):
		repere.set_meta(IMAGE, fiche[IMAGE])
	tour.add_child(repere)
	var mur: Node3D = (load("res://scripts/mur_de_tour.gd") as GDScript).new()
	mur.name = NOM
	mur.reglages = fiche
	mur.pan = repere
	mur.batiment = le_batiment
	mur._batisse = tour
	mur.bouts_tenus = false
	mur._entier = mur._pierre_de(tour)
	for maille: MeshInstance3D in tour.find_children("*", "MeshInstance3D", true, false):
		if maille.mesh != null and maille.is_visible_in_tree():
			mur._detacher(maille)
	repere.add_child(mur)
	tour.set_meta(OU, NodePath("Mur_Tour/" + NOM))
	mur.add_to_group(Navigation.OUVERTURES)
	return mur


# Une tour a trop de triangles pour être retaillée à chaque coup : ceux que le trou peut
# toucher passent dans un modèle à part, posé au même endroit.
func _detacher(maille: MeshInstance3D) -> void:
	var ici: AABB = maille.global_transform.affine_inverse() * pan.global_transform * _zone()
	if not ici.intersects(maille.get_aabb()):
		return
	var parts := Decoupe.separer(maille.mesh, ici)
	if parts[0].get_surface_count() == 0:
		return
	var pres: MeshInstance3D = maille.duplicate(0)
	for enfant in pres.get_children():
		enfant.free()
	pres.name = maille.name + "QuiCede"
	pres.mesh = parts[0]
	maille.add_sibling(pres)
	maille.mesh = parts[1]
	_morceaux[pres] = pres.mesh


# La pierre des bords du trou : celle du plus gros modèle du dehors.
func _pierre_de(tour: Node3D) -> Mesh:
	var modele: MeshInstance3D = null
	for maille: MeshInstance3D in tour.get_node("Mesh").find_children("*", "MeshInstance3D", true, false):
		if modele == null or maille.get_aabb().get_volume() > modele.get_aabb().get_volume():
			modele = maille
	return modele.mesh


# --- Un seul endroit cède ----------------------------------------------------------------

# Un seul morceau, la moitié 1 : ni tour au milieu, ni bouts de mur qui tombent avec elle.
func _piece_en(_x: float) -> int:
	return RIEN if est_perce() else 1


func _est_tombee(piece: int) -> bool:
	return piece == 1 and est_perce()


func _solidite(_piece: int) -> int:
	return int(reglages["coups"])


func _tasser() -> Array[int]:
	return []


## Un choc ailleurs sur la tour ne lui fait rien.
func encaisser(force: int, point: Vector3, direction: Vector3) -> bool:
	return casse_ici(point) and super(force, point, direction)


func _cote(_point: Vector3) -> int:
	return 1


## Vrai devant ce mur-là, à la largeur du trou.
func casse_ici(point: Vector3) -> bool:
	var ici := pan.to_local(point)
	return ici.z > -1.0 and absf(ici.x) <= float(reglages["largeur_m"]) / 2.0 + 0.6


func moitie_a_ouvrir(_point: Vector3) -> int:
	return 1


## Toujours du dehors.
func en_face(moitie: int, _depuis: Vector3, recul: float) -> Vector3:
	return milieu(moitie) + pan.global_basis.z.normalized() * recul


## Vrai si on peut tourner autour pour se mettre en face (elephant.gd).
func se_contourne() -> bool:
	return true


## Personne ne reste pris dedans : qui est dans le trou est remis à côté, du côté où il est.
func reparer(cote := PARTOUT) -> void:
	super(cote)
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		var ici := pan.to_local(joueur.global_position)
		var demi := _demi_epaisseur(0.0) + FENTES_LIBRES
		if absf(ici.x) < float(reglages["largeur_m"]) / 2.0 + FENTES_LIBRES and absf(ici.z) < demi and ici.y > -1.5 and ici.y < taille_courtine().y:
			ici.z = demi if ici.z > 0.0 else -demi
			ici.y = maxf(ici.y, 0.05)
			joueur.global_position = pan.to_global(ici)
			joueur.reset_physics_interpolation()


# --- Ce qu'on voit -----------------------------------------------------------------------

# Percé : un seul trou, son tour entier d'un trait.
func _trous() -> Array[Dictionary]:
	if not est_perce():
		return []
	var demi: float = float(reglages["largeur_m"]) / 2.0
	return [{"sol": Vector2(-demi, demi), "bords": [{"points": _profil(1, 1.0), "pierre": true, "arrache": true}]}]


# Une torche contre ce mur s'en va quand il s'ouvre.
func _cacher_ce_qui_ne_tient_plus() -> void:
	for accroche: Node3D in get_tree().get_nodes_in_group(ACCROCHES) if is_inside_tree() else []:
		if _zone().grow(0.5).has_point(pan.to_local(accroche.global_position)):
			accroche.visible = not est_perce()


func taille_courtine() -> Vector3:
	return Vector3(float(reglages["largeur_m"]) + 2.0, float(reglages["hauteur_m"]), _demi_epaisseur(0.0) * 2.0)


func _demi_epaisseur(_hauteur: float) -> float:
	return float(reglages["epaisseur_m"]) / 2.0


# Ce que le trou peut toucher.
func _zone() -> AABB:
	var demi: float = float(reglages["largeur_m"]) / 2.0
	return AABB(Vector3(-demi - 0.2, SEUIL, -_demi_epaisseur(0.0) - 0.4),
		Vector3(demi * 2.0 + 0.4, float(reglages["hauteur_m"]) + 0.2, _demi_epaisseur(0.0) * 2.0 + 0.8))


## Tout le tour du trou, le vide à gauche. Percé, il descend jusqu'au sol de la salle, qui
## reste entier.
func _profil(cote: int, part: float) -> PackedVector2Array:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash([_batisse.name, cote])
	var haut := float(reglages["hauteur_m"])
	var demi: float = float(reglages["largeur_m"]) / 2.0
	var points := PackedVector2Array()
	if part < 1.0:
		var rayon := Vector2(demi, haut / 2.0) * (0.25 + 0.5 * part)
		for i in 9:
			points.append(Vector2(0.0, haut * 0.5) + Vector2.from_angle(-PI * 0.75 + TAU * i / 9.0) * rayon * hasard.randf_range(0.75, 1.15))
	else:
		points.append_array([Vector2(-demi, SEUIL), Vector2(demi, SEUIL)])
		var pas := 8
		for i in pas + 1:
			var x := lerpf(1.0, -1.0, float(i) / pas)
			points.append(Vector2(x * demi, haut * (1.0 - 0.3 * pow(absf(x), 2.4))) + Vector2(hasard.randf_range(-0.08, 0.08), hasard.randf_range(-0.16, 0.1)))
	points.append(points[0])
	return points


# En étoile autour de son milieu : chaque morceau est un triangle, donc convexe.
func _volumes(profil: PackedVector2Array, vers: Transform3D) -> Array[Array]:
	var volumes: Array[Array] = []
	var centre := _centre_du_trou(profil)
	var epaisseur := _demi_epaisseur(0.0) + 0.4
	for i in profil.size() - 1:
		volumes.append(Decoupe.prisme(PackedVector3Array([Vector3(centre.x, centre.y, 0),
			Vector3(profil[i].x, profil[i].y, 0), Vector3(profil[i + 1].x, profil[i + 1].y, 0)]), Vector3.BACK, -epaisseur, epaisseur, vers))
	return volumes


static func _centre_du_trou(profil: PackedVector2Array) -> Vector2:
	var somme := Vector2.ZERO
	for i in profil.size() - 1:  # le dernier point est le premier
		somme += profil[i] / (profil.size() - 1)
	return somme


# Tout autour, vers l'extérieur du trou.
func _cap_de_fente(bord: PackedVector2Array, i: int) -> float:
	return (bord[i] - _centre_du_trou(bord)).angle()


# Les pierres tombées, en pente jusqu'à la cour : de gros morceaux dehors, quelques-uns dans
# la salle. Seule la pente porte ; les pierres n'arrêtent personne.
func _gravats(cote: int) -> MultiMeshInstance3D:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash([_batisse.name, cote, "gravats"])
	var demi: float = float(reglages["largeur_m"]) / 2.0
	var bas := -float(reglages["sol_m"])
	var bord := float(reglages["socle_m"])
	var pied := bord + float(reglages["pente_m"])
	var tas := MultiMesh.new()
	tas.transform_format = MultiMesh.TRANSFORM_3D
	tas.mesh = _moellon(Vector3(1.0, 0.7, 0.8))
	tas.instance_count = 170
	for i in tas.instance_count:
		var x := hasard.randf_range(-1.0, 1.0)
		var z := hasard.randf_range(-_demi_epaisseur(0.0) - 1.6, pied + 0.7)
		var taille := hasard.randf_range(0.5, 1.0) if absf(x) > 0.75 and z > 0.0 else hasard.randf_range(0.18, 0.5)
		var y := clampf(remap(z, bord, pied, 0.0, bas), bas, 0.0)
		# Enfoncée dans la pente : seul le dessus dépasse, sous les pieds aussi.
		tas.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(hasard.randf_range(-0.5, 0.5),
			hasard.randf() * TAU, hasard.randf_range(-0.5, 0.5))).scaled(Vector3.ONE * taille),
			Vector3(x * (demi + 0.5), y - taille * (0.0 if absf(x) > 0.75 else 0.18), z)))
	var piece := MultiMeshInstance3D.new()
	piece.name = "Gravats"
	piece.multimesh = tas
	piece.material_override = _pierre(0.06)
	return piece


# --- Ce qui arrête ------------------------------------------------------------------------

func _ouvrir_les_collisions(trous: Array[Vector2]) -> void:
	for forme in _fermees:
		forme.disabled = false
	_fermees.clear()
	if trous.is_empty():
		return
	var demi: float = float(reglages["largeur_m"]) / 2.0
	var haut: float = float(reglages["hauteur_m"]) * 0.88  # sous le cintre
	# Juste au-dessus du sol de la salle : il n'est pas entamé, et il ne reste pas de marche.
	var trou := AABB(Vector3(-demi, 0.015, -_demi_epaisseur(0.0) - 0.4), Vector3(demi * 2.0, haut, _demi_epaisseur(0.0) * 2.0 + 0.8))
	for corps: StaticBody3D in [_batisse, batiment.get_node("Corps")]:
		for forme: CollisionShape3D in corps.find_children("*", "CollisionShape3D", false, false):
			if not forme.disabled:
				_percer_une_forme(corps, forme, trou)
	# Entre les deux murs, le vide se ferme : ni pied ni tête ne s'y coince.
	var fond := _demi_epaisseur(0.0) * 2.0
	_bloc(Vector3(-demi - 0.1, haut / 2.0, 0), Vector3(0.2, haut, fond))
	_bloc(Vector3(demi + 0.1, haut / 2.0, 0), Vector3(0.2, haut, fond))
	_bloc(Vector3(0, haut + 0.1, 0), Vector3(demi * 2.0 + 0.4, 0.2, fond))
	_poser_la_pente(demi)


# [param trou] est dans le repère de ce mur. Une boîte devient les boîtes qui en
# restent ; une coque, ses faces découpées.
func _percer_une_forme(corps: StaticBody3D, forme: CollisionShape3D, trou: AABB) -> void:
	var vers := pan.global_transform.affine_inverse() * forme.global_transform
	var ici := vers * forme.shape.get_debug_mesh().get_aabb()
	if not ici.intersects(trou):
		return
	if forme.shape is BoxShape3D:  # toutes sont d'équerre avec ce mur
		for reste: AABB in _autour(ici, trou):
			if reste.size[reste.size.min_axis_index()] > 0.02:
				var boite := BoxShape3D.new()
				boite.size = reste.size
				_ajouter(corps, boite, Transform3D(Basis.IDENTITY, reste.get_center()))
	elif forme.shape is ConcavePolygonShape3D:
		var points := PackedVector3Array()
		var faces := (forme.shape as ConcavePolygonShape3D).get_faces()
		var volume: Array[Array] = [Decoupe.boite(trou)]
		for t in range(0, faces.size(), 3):
			var morceaux := Decoupe._hors_des_volumes(PackedVector3Array([vers * faces[t], vers * faces[t + 1], vers * faces[t + 2]]), volume)
			for morceau in morceaux:
				for k in range(1, morceau.size() - 1):
					points.append_array([morceau[0], morceau[k], morceau[k + 1]])
		var solide := ConcavePolygonShape3D.new()
		solide.set_faces(points)
		_ajouter(corps, solide, Transform3D.IDENTITY)
	else:
		return  # un escalier : il reste entier
	forme.disabled = true
	_fermees.append(forme)


# Ce qui reste de [param boite] autour de [param trou] : six morceaux au plus.
static func _autour(boite: AABB, trou: AABB) -> Array[AABB]:
	var restes: Array[AABB] = []
	for axe in 3:
		var avant := boite
		avant.size[axe] = trou.position[axe] - boite.position[axe]
		if avant.size[axe] > 0.0:
			restes.append(avant)
			boite.size[axe] -= avant.size[axe]
			boite.position[axe] = trou.position[axe]
		var apres := boite
		apres.position[axe] = trou.end[axe]
		apres.size[axe] = boite.end[axe] - trou.end[axe]
		if apres.size[axe] > 0.0:
			restes.append(apres)
			boite.size[axe] -= apres.size[axe]
	return restes


# [param place] : dans le repère de ce mur.
func _ajouter(corps: StaticBody3D, solide: Shape3D, place: Transform3D) -> void:
	var forme := CollisionShape3D.new()
	forme.shape = solide
	forme.transform = corps.global_transform.affine_inverse() * pan.global_transform * place
	corps.add_child(forme)
	_refaits.append(forme)


func _bloc(centre: Vector3, taille: Vector3) -> void:
	var boite := BoxShape3D.new()
	boite.size = taille
	_ajouter(_batisse, boite, Transform3D(Basis.IDENTITY, centre))


# De la salle à la cour, sous les pierres.
func _poser_la_pente(demi: float) -> void:
	var bord := float(reglages["socle_m"])  # elle part du bord du socle, sans marche
	var pied := bord + float(reglages["pente_m"])
	var bas := -float(reglages["sol_m"])
	var coin := PackedVector3Array()
	for x: float in [-demi - 0.5, demi + 0.5]:
		coin.append_array([Vector3(x, 0, bord - 0.1), Vector3(x, bas - 0.1, pied), Vector3(x, bas - 0.1, bord - 0.1)])
	var solide := ConvexPolygonShape3D.new()
	solide.points = coin
	_ajouter(_batisse, solide, Transform3D.IDENTITY)
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_smooth_group(-1)
	for i: int in [0, 1, 4, 0, 4, 3, 0, 2, 1, 3, 4, 5]:
		outil.set_uv(Vector2(coin[i].x, coin[i].z) * 0.5)
		outil.add_vertex(coin[i])
	outil.generate_normals()
	outil.generate_tangents()
	var vue := MeshInstance3D.new()
	vue.name = "Pente"
	vue.mesh = outil.commit()
	vue.material_override = _pierre(-0.12)
	(vue.material_override as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	_poser(vue)


# --- Les chemins des ennemis -----------------------------------------------------------------

## Comme une porte du château (porte_du_chateau.gd) : un infernal se penche pour entrer.
func laisse_passer() -> bool:
	return est_perce()


func hauteur_ici(point: Vector3, pres: float) -> float:
	var ici := pan.to_local(point)
	return float(reglages["hauteur_m"]) if absf(ici.x) < float(reglages["largeur_m"]) / 2.0 + pres / 2.0 \
		and absf(ici.y) < 2.0 and absf(ici.z) < _demi_epaisseur(0.0) + pres else INF


## Du pied de la pente à la salle. Trop étroit pour un éléphant : il ouvre, il n'entre pas.
## Rien tant que la tour est fermée aux ennemis (batiment_ouvert.gd, laisse_entrer).
func ouvrir_les_chemins() -> void:
	var cle := "tour %s" % pan.get_path()
	var dehors := Vector3(0, -float(reglages["sol_m"]), float(reglages["socle_m"]) + float(reglages["pente_m"]) + 0.1)
	var dedans := Vector3(0, 0, -_demi_epaisseur(0.0) - 0.1)
	var travers := pan.global_basis * ((dehors - dedans) * Vector3(0, 0, 0.5))
	for navigation: Node in get_tree().get_nodes_in_group(Navigation.GROUPE):
		if est_perce() and batiment.ennemis_entrent:
			navigation.ouvrir_passage(cle, pan.to_global((dehors + dedans) / 2.0), travers,
				pan.global_basis.x.normalized() * float(reglages["largeur_m"]) / 2.0)
		else:
			navigation.fermer_passage(cle)
