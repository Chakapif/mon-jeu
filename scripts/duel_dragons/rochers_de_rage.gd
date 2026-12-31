extends Node
## =============================================================================
## rochers_de_rage.gd — Les grands rochers que Cethiel, seule, fait sortir du sol
## =============================================================================
## Quand Vorndrak s'est retiré ou qu'il est mort, elle n'a plus que sa charge rageuse pour
## ouvrir sa roche (duel_dragons.gd). Dans sa rage, elle fait sortir « nombre » rochers
## autour du combat, puis « ensuite » quand il n'en reste plus. Une braise au sol annonce
## chacun. On l'attire contre l'un d'eux : elle s'y fracasse et il se brise (mineur.gd).
## Tant qu'il tient, il arrête aussi son souffle, comme n'importe quel mur.
##
## Jamais sous le joueur, ni dans l'eau, sur une maison ou sur le chemin des îles. Tout
## rentre sous terre dès qu'elle n'est plus seule contre lui : sa mort, celle du joueur, sa
## fuite. Réglages : « rochers » de duel_dragons.json.

const Arbres := preload("res://scripts/arbres.gd")
const Calques := preload("res://scripts/calques.gd")
const Effets := preload("res://scripts/effets_danger.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const BRAISE := Color(1.0, 0.42, 0.12, 0.85)
const MODELES := "res://assets/nature/%s.glb"
const Remplacements := preload("res://scripts/remplacements.gd")
const NUEES := "res://scripts/effets_dragons/nuees.gd"
const DEGAGE := 1.0  # m de vide voulus autour d'un rocher

var duel: Node  # duel_dragons.gd
var tirage := RandomNumberGenerator.new()
var _annonces: Array[Dictionary] = []  # {place, temps, modele, bord}
var _rochers: Array[StaticBody3D] = []
var _deja := false                     # les premiers sont sortis
var _numero := 0
var _attente := 0.0                    # avant de chercher de nouveau une place


func _ready() -> void:
	name = "RochersDeRage"
	tirage.randomize()


func reglage(nom: String) -> float:
	return float(duel.reglages["rochers"][nom])


## Ceux contre qui elle peut encore se fracasser.
func debout() -> Array:
	return _rochers.filter(func(r: Variant) -> bool: return is_instance_valid(r) and Arbres.est_debout(r))


func rayon() -> float:
	return reglage("rayon_m")


func _physics_process(delta: float) -> void:
	if not duel.seule():
		if _deja or not _annonces.is_empty() or not _rochers.is_empty():
			tout_retirer()
		return
	for annonce in _annonces.duplicate():
		annonce["temps"] -= delta
		if annonce["temps"] <= 0.0:
			_annonces.erase(annonce)
			# Le joueur ou Cethiel est venu là : il ne sort pas.
			var sort := _libre_de_monde(annonce["place"], 1.0)
			_finir_l_annonce(annonce["bord"], sort)
			if sort:
				_sortir(annonce["place"], annonce["modele"])
	_attente -= delta
	if _attente <= 0.0 and _annonces.is_empty() and debout().is_empty() and not duel.est_ouverte():
		_attente = 1.0
		_annoncer(int(reglage("ensuite" if _deja else "nombre")))


func _annoncer(combien: int) -> void:
	var modeles: Array = duel.reglages["rochers"]["modeles"]
	var annonces := 0
	for i in combien:
		var place: Variant = _choisir_une_place()
		if place == null:
			continue
		var tour := PackedVector3Array()
		for k in 20:
			tour.append(place + Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 20.0) * rayon())
		_annonces.append({"place": place, "temps": reglage("annonce_s") + i * 0.25,
			"modele": modeles[_numero % modeles.size()],
			"bord": _dessiner_l_annonce(place, tour, reglage("annonce_s") + i * 0.25)})
		_numero += 1
		annonces += 1
	if annonces > 0:
		_deja = true
		duel.attaques._jouer_son("rugissement", duel.cethiel.global_position + Vector3.UP * 3.0)
		duel.noter("Cethiel fait sortir %d rochers" % annonces)


# La terre se fend et se soulève (effets_dragons) ; sans ces effets, un liseré de braise.
func _dessiner_l_annonce(place: Vector3, tour: PackedVector3Array, duree: float) -> Node3D:
	var effets: GDScript = duel.effets_dragons()
	if effets != null and effets.reglages()["attaques"].has("chute"):
		# La fente est large et les mottes hautes, et le bord de braise dit de s'écarter :
		# sans lui, on ne voyait qu'une tache de poussière.
		var fiche: Dictionary = effets.reglages()["attaques"]["chute"].duplicate(true)
		fiche["geste"] = "esquiver"
		fiche["bord"] = effets.reglages()["bords"][fiche["geste"]]
		fiche["levees"] = 0.9
		fiche["dalles"] = 0  # pas de couronne dressée : des mottes de la couleur du sol
		fiche["sol"].merge({"fend_m": 0.45, "leve_m": 0.75, "tremble": 1.0, "couve": 0.35}, true)
		var zone: Node3D = effets.annoncer(duel.cethiel, "chute", "cethiel", tour, place, duree, {"fiche": fiche})
		_faire_sauter_des_cailloux(zone, duree)
		return zone
	return Effets.lisere(duel.cethiel, tour, 0.4, BRAISE, duel.attaques.RECHERCHE_SOL)


# Des cailloux qui sautent sur place et un peu de poussière, tant que la terre se fend.
func _faire_sauter_des_cailloux(zone: Node3D, duree: float) -> void:
	if zone == null or not ResourceLoader.exists(NUEES):
		return
	var nuees: GDScript = load(NUEES)
	var pierres := PackedFloat32Array()
	var poussiere := PackedFloat32Array()
	for i in 46:
		var ou := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * rayon() * sqrt(randf())
		nuees.grain(pierres, ou, Vector3(randf_range(-0.8, 0.8), randf_range(2.0, 5.0), randf_range(-0.8, 0.8)), randf() * duree * 0.6,
			0.8, randf_range(0.08, 0.28), Vector3(11.0, 0.0, randf_range(-7.0, 7.0)), randf())
	for i in 14:
		var ou := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * rayon() * randf()
		nuees.grain(poussiere, ou, Vector3.UP * randf_range(0.6, 1.6), randf() * duree * 0.6, randf_range(0.9, 1.5),
			randf_range(1.0, 2.0), Vector3(0.0, 0.6, randf_range(-0.8, 0.8)), randf(), 0.8)
	var saute: Node3D = (load("res://scripts/duel_dragons/cailloux_qui_sautent.gd") as GDScript).new()
	zone.add_child(saute)
	var matiere: Dictionary = zone.matiere
	saute.nuages = [nuees.nuee(saute, nuees.PIERRES, nuees.caillou(3), pierres, {"teinte": Color(String(matiere["roche"])), "boucle_s": 0.9}),
		nuees.nuee(saute, nuees.FUMEE, nuees.carre(), poussiere, {"teinte": Color(String(matiere["poussiere"])), "boucle_s": 1.5, "opacite": 0.6})]
	saute.reste = duree + 0.3


# En relief, la terre éclate quand le rocher sort, puis se repose toute seule.
func _finir_l_annonce(bord: Variant, sort: bool) -> void:
	if not is_instance_valid(bord):
		return
	if not bord.has_method("frapper"):
		bord.queue_free()
	elif sort:
		bord.frapper()
	else:
		bord.lacher()


# --- Où -----------------------------------------------------------------------------

# Une place au hasard dans la couronne autour d'elle, ou null.
func _choisir_une_place() -> Variant:
	var entre: Array = duel.reglages["rochers"]["loin_m"]
	for essai in 40:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, tirage.randf() * TAU)
		var ou: Vector3 = duel.cethiel.global_position + sens * tirage.randf_range(entre[0], entre[1])
		var sol: Variant = place_possible(ou)
		if sol != null:
			return sol
	return null


## Le sol à cet endroit, si un rocher peut y sortir ; null sinon.
func place_possible(ou: Vector3) -> Variant:
	var milieu: Variant = _terrain(ou)
	if milieu == null or not _libre_de_monde(milieu, reglage("loin_du_joueur_m")):
		return null
	var sec := float(duel.cethiel.donnees["boss"]["niveau_eau"]) + 0.3
	if milieu.y < sec:
		return null
	for k in 8:
		var bord: Variant = _terrain(milieu + Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0) * (rayon() + DEGAGE))
		if bord == null or bord.y < sec or absf(bord.y - milieu.y) > reglage("pente_m"):
			return null
	if get_tree().get_nodes_in_group("batiments_ouverts").any(func(b: Node) -> bool: return b.porte(milieu)):
		return null
	if duel.attaques._sur_la_montee(milieu, rayon() + reglage("loin_du_chemin_m"), false):
		return null
	var autres: Array = debout().map(func(r: StaticBody3D) -> Vector3: return r.global_position)
	autres.append_array(_annonces.map(func(a: Dictionary) -> Vector3: return a["place"]))
	if autres.any(func(p: Vector3) -> bool: return Bulle.distance_a_plat(p, milieu) < reglage("ecart_m")):
		return null
	# Ni mur, ni arbre, ni personne : une colonne de vide au-dessus du sol.
	var colonne := CylinderShape3D.new()
	colonne.radius = rayon() + DEGAGE
	colonne.height = 4.0
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = colonne
	demande.transform.origin = milieu + Vector3.UP * (reglage("pente_m") + 2.2)
	demande.collision_mask = Calques.OBSTACLES | Calques.PERSONNAGES
	if not duel.joueur.get_world_3d().direct_space_state.intersect_shape(demande, 1).is_empty():
		return null
	return milieu


# Le terrain nu sous ce point : ni toit, ni île, ni rocher.
func _terrain(ou: Vector3) -> Variant:
	var haut := Vector3(ou.x, 60.0, ou.z)
	var touche: Dictionary = duel.joueur.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(haut, haut + Vector3.DOWN * 100.0, Calques.OBSTACLES, [duel.joueur.get_rid()]))
	var terrain: Node = duel.joueur.get_parent().get_node_or_null("Terrain")
	if touche.is_empty() or terrain == null or not (terrain == touche["collider"] or terrain.is_ancestor_of(touche["collider"])):
		return null
	return touche["position"]


func _libre_de_monde(place: Vector3, marge: float) -> bool:
	return Bulle.distance_a_plat(place, duel.joueur.global_position) > rayon() + marge \
			and duel.cethiel.distance_bord(place) > rayon() + 1.0


# --- Sortir, rentrer -----------------------------------------------------------------

func _sortir(place: Vector3, modele: String) -> void:
	var maillage := _maillage(modele)
	var grandeur := reglage("echelle")
	var rocher := StaticBody3D.new()
	# Un nom en « Rocher », un dessin « Mesh » et une forme « Collision » : arbres.gd le connaît.
	rocher.name = "Rocher_rage_%d" % _numero
	_numero += 1
	rocher.collision_layer = Calques.DECOR
	rocher.collision_mask = 0
	rocher.top_level = true
	rocher.set_meta(&"sorti_de_terre", true)  # la carte des chemins ne l'a jamais connu (mineur.gd)
	var nature := _nature()
	if nature != null:
		rocher.set_meta(Arbres.RESTES, nature.restes("rocher"))
	var forme := CollisionShape3D.new()
	forme.name = "Collision"
	forme.shape = maillage.create_convex_shape(true, true)
	forme.scale = Vector3.ONE * grandeur
	rocher.add_child(forme)
	var dessin := Node3D.new()
	dessin.name = "Mesh"
	var pierre := MeshInstance3D.new()
	pierre.mesh = maillage
	pierre.scale = Vector3.ONE * grandeur
	dessin.add_child(pierre)
	rocher.add_child(dessin)
	rocher.rotation.y = tirage.randf() * TAU
	add_child(rocher)
	rocher.global_position = place
	_rochers.append(rocher)
	# Il est solide tout de suite ; son dessin monte de terre.
	var haut: float = maillage.get_aabb().size.y * grandeur
	dessin.position.y = -haut
	dessin.create_tween().tween_property(dessin, "position:y", 0.0, reglage("sort_s")).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	Effets.poussiere_ronde(rocher, 0.6, rayon() * 1.4, 2.5)
	duel.attaques._jouer_son("dragon_impact", place)


# Les rochers réalistes de la lande, avec sa matière quand elle est là (nature.gd).
func _maillage(modele: String) -> Mesh:
	var nature := _nature()
	if nature != null:
		return nature.maillage(modele)
	var scene := (load(Remplacements.chemin(MODELES % modele)) as PackedScene).instantiate()
	var dessins := scene.find_children("*", "MeshInstance3D", true, false)
	var maillage: Mesh = (scene as MeshInstance3D).mesh if scene is MeshInstance3D else (dessins[0] as MeshInstance3D).mesh
	scene.free()
	return maillage


func _nature() -> Node:
	var nature: Node = duel.joueur.get_parent().find_child("Nature", true, false)
	return nature if nature != null and nature.has_method("maillage") and Catalogue.systeme_actif("nature_lande") else null


## Elle n'est plus seule contre lui : plus d'annonce, et ce qui reste s'enfonce.
func tout_retirer() -> void:
	for annonce in _annonces:
		_finir_l_annonce(annonce["bord"], false)
	_annonces.clear()
	var mineur := get_tree().get_first_node_in_group("mineur")
	for rocher in _rochers:
		if not is_instance_valid(rocher):
			continue
		if mineur != null:
			mineur.oublier(rocher)
		Arbres.activer_collision(rocher, false)
		var dessin: Node3D = rocher.get_node("Mesh")
		var fin := rocher.create_tween()
		fin.tween_property(dessin, "position:y", -10.0, reglage("rentre_s")).set_ease(Tween.EASE_IN)
		fin.tween_callback(rocher.queue_free)
	if _deja:
		duel.noter("les rochers rentrent sous terre")
	_rochers.clear()
	_deja = false
