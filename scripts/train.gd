extends Node3D
## =============================================================================
## train.gd — La locomotive à vapeur et ses wagons
## =============================================================================
## Posé sur une courbe (placer()), ou sur du plat dans le tunnel du voyage. Son milieu
## avance ; chaque voiture suit la voie pour elle-même, posée sur ses deux essieux. Ne
## décide de rien : gare.gd et voyage.gd le font rouler. Solide à l'arrêt seulement : en
## route le voyageur y est tenu, et la caméra ne doit pas buter dessus.
##
## Les modèles sont dans gare.json (« train »), de la tête à la queue : chaque carte peut
## avoir les siens. Leur taille et leur place se mesurent ici, sauf si la fiche les donne
## (corps_m, place_m : du milieu du train au point zéro du modèle).

const Decoupe := preload("res://scripts/decoupe_maillage.gd")
const Tunnel := preload("res://scripts/tunnel.gd")
const RouesEtBielles := preload("res://scripts/roues_et_bielles.gd")
const VueDeLoin := preload("res://scripts/vue_de_loin.gd")
## La part de la longueur entre le milieu d'une voiture et chacun de ses essieux.
const ESSIEUX := 0.3
## De la paroi d'une voiture à celui qu'on pose à côté (m).
const A_COTE := 1.1

## 1 : la locomotive est vers le bout de la voie ; -1 : vers son début.
var sens := 1.0
## Du milieu du train au bout de la locomotive, et à l'arrière du dernier wagon (m).
var devant_m := 0.0
var derriere_m := 0.0

var _voitures: Array[Dictionary] = []  # {noeud, place, essieu}
var _wagon: Node3D
var _plancher := 0.0
var _place_du_wagon := 0.0
var _roulements: Array[Dictionary] = []  # {pieces : RouesEtBielles, echelle}
var _parcouru := 0.0
var _formes: Array[CollisionShape3D] = []

static var _coupes := {}  # modèle -> Mesh


func _init(reglages: Dictionary) -> void:
	var bout := 0.0
	for fiche: Dictionary in reglages["voitures"]:
		var voiture := Node3D.new()
		add_child(voiture)
		var taille := _installer(voiture, fiche)
		var place: float = fiche.get("place_m", bout - taille.z / 2.0)
		_voitures.append({"noeud": voiture, "place": place, "essieu": taille.z * ESSIEUX})
		if fiche.has("plancher_m"):
			_wagon = voiture
			_plancher = float(fiche["plancher_m"])
			_place_du_wagon = place
		devant_m = maxf(devant_m, place + taille.z / 2.0)
		derriere_m = maxf(derriere_m, taille.z / 2.0 - place)
		bout -= taille.z + float(reglages["attelage_m"])
	if not reglages["voitures"][0].has("place_m"):  # comptées depuis l'avant : on ramène au milieu
		var demi := derriere_m / 2.0
		for voiture in _voitures:
			voiture["place"] += demi
		_place_du_wagon += demi
		devant_m = demi
		derriere_m = demi
	placer(null, 0.0)


# Sous un repère où l'avant est vers -Z, comme partout dans Godot, les roues à y = 0.
# Rend sa taille : large, haut, long.
func _installer(voiture: Node3D, fiche: Dictionary) -> Vector3:
	var modele: Node3D = load(fiche["modele"]).instantiate()
	var echelle := float(fiche["echelle"])
	modele.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(fiche["tourne_deg"])))
		.scaled(Vector3.ONE * echelle), Vector3.ZERO)
	voiture.add_child(modele)
	var place := boite_de(modele)
	if not fiche.has("place_m"):
		modele.position = -Vector3(place.get_center().x, place.position.y, place.get_center().z)
	VueDeLoin.alleger(modele, fiche)
	var taille := place.size
	if fiche.has("coupe"):
		_couper(modele, fiche)
		taille.y = float(fiche["coupe"]["haut"]) * echelle
	if fiche.has("corps_m"):
		taille = Vector3(fiche["corps_m"][0], fiche["corps_m"][1], fiche["corps_m"][2])
	if fiche.has("coupe"):
		_amenager(voiture, taille, float(fiche["plancher_m"]))
	var pieces := RouesEtBielles.new(modele, fiche.get("roues", "Roue*"))
	if not pieces.est_vide():
		_roulements.append({"pieces": pieces, "echelle": echelle})
	if fiche.has("cheminee"):
		var ou: Array = fiche["cheminee"]
		var fumee := _vapeur()
		fumee.position = Vector3(ou[0], ou[1], ou[2])
		voiture.add_child(fumee)
	_corps(voiture, taille)
	return taille


## La boîte de tout ce qui se voit dans [param modele], dans le repère de son parent.
static func boite_de(modele: Node3D) -> AABB:
	var tout := AABB()
	for piece: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		var ou := Transform3D.IDENTITY
		var noeud: Node = piece
		while noeud != modele.get_parent():
			if noeud is Node3D:
				ou = (noeud as Node3D).transform * ou
			noeud = noeud.get_parent()
		var ici := ou * piece.get_aabb()
		tout = ici if tout.size == Vector3.ZERO else tout.merge(ici)
	return tout


func _corps(voiture: Node3D, taille: Vector3) -> void:
	var boite := BoxShape3D.new()
	boite.size = taille
	var forme := CollisionShape3D.new()
	forme.shape = boite
	forme.position.y = taille.y / 2.0
	var corps := StaticBody3D.new()
	corps.add_child(forme)
	voiture.add_child(corps)
	_formes.append(forme)


## À l'arrêt, on bute dessus.
func solide(oui: bool) -> void:
	for forme in _formes:
		forme.set_deferred("disabled", not oui)


## Les personnages qui se tiennent là où les voitures vont redevenir pleines : {corps, a_cote},
## la place libre à leur droite.
func pris_dedans(calques: int) -> Array[Dictionary]:
	var pris: Array[Dictionary] = []
	for forme in _formes:
		var requete := PhysicsShapeQueryParameters3D.new()
		requete.shape = forme.shape
		requete.transform = forme.global_transform
		requete.collision_mask = calques
		for touche: Dictionary in get_world_3d().direct_space_state.intersect_shape(requete, 64):
			var corps := touche["collider"] as CharacterBody3D
			if corps == null or pris.any(func(deja: Dictionary) -> bool: return deja["corps"] == corps):
				continue
			var ici := forme.global_transform.affine_inverse() * corps.global_position
			ici.x = (forme.shape as BoxShape3D).size.x / 2.0 + A_COTE
			pris.append({"corps": corps, "a_cote": forme.global_transform * ici})
	return pris


# Un fourgon dont on enlève le haut, pour voir le voyageur.
func _couper(modele: Node3D, fiche: Dictionary) -> void:
	var caisse: MeshInstance3D = modele.find_children(fiche["coupe"]["piece"], "MeshInstance3D", true, false)[0]
	var chemin: String = fiche["modele"]
	if not _coupes.has(chemin):
		var coupe := Decoupe.retirer(caisse.mesh, [
			Decoupe.boite(AABB(Vector3(-10.0, float(fiche["coupe"]["haut"]), -10.0), Vector3(20.0, 20.0, 20.0)),
				caisse.transform.affine_inverse())])
		for i in coupe.get_surface_count():
			var m := coupe.surface_get_material(i).duplicate() as BaseMaterial3D
			m.cull_mode = BaseMaterial3D.CULL_DISABLED  # on voit l'intérieur
			coupe.surface_set_material(i, m)
		_coupes[chemin] = coupe
	caisse.mesh = _coupes[chemin]


# Un plancher et deux bancs, dans le fourgon coupé.
func _amenager(voiture: Node3D, taille: Vector3, plancher: float) -> void:
	Tunnel.boite(voiture, Vector3(taille.x - 0.3, 0.1, taille.z - 0.9), Vector3(0.0, plancher - 0.05, 0.0), Tunnel.bois())
	for cote: float in [-1.0, 1.0]:
		Tunnel.boite(voiture, Vector3(0.5, 0.45, taille.z - 3.9),
			Vector3(cote * (taille.x / 2.0 - 0.45), plancher + 0.22, 0.0), Tunnel.bois())


func _vapeur() -> CPUParticles3D:
	var vapeur := CPUParticles3D.new()
	vapeur.amount = 26
	vapeur.lifetime = 2.6
	vapeur.direction = Vector3.UP
	vapeur.spread = 9.0
	vapeur.gravity = Vector3(0.0, 0.7, 0.0)
	vapeur.initial_velocity_min = 2.0
	vapeur.initial_velocity_max = 3.2
	vapeur.scale_amount_min = 0.7
	vapeur.scale_amount_max = 1.5
	var courbe := Curve.new()
	courbe.add_point(Vector2(0.0, 0.35))
	courbe.add_point(Vector2(1.0, 1.0))
	vapeur.scale_amount_curve = courbe
	var teinte := Gradient.new()
	teinte.set_color(0, Color(0.75, 0.75, 0.77, 0.5))
	teinte.set_color(1, Color(0.8, 0.8, 0.82, 0.0))
	vapeur.color_ramp = teinte
	var bouffee := QuadMesh.new()
	bouffee.size = Vector2(1.6, 1.6)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var rond := GradientTexture2D.new()
	rond.fill = GradientTexture2D.FILL_RADIAL
	rond.fill_from = Vector2(0.5, 0.5)
	rond.fill_to = Vector2(0.5, 0.0)
	rond.gradient = Gradient.new()
	rond.gradient.set_color(0, Color.WHITE)
	rond.gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	m.albedo_texture = rond
	bouffee.material = m
	vapeur.mesh = bouffee
	return vapeur


## Place les voitures. [param voie] : la courbe, ou null sur du plat, à l'origine et vers
## +Z ; [param milieu] : la distance, le long d'elle, du milieu du train.
func placer(voie: Curve3D, milieu: float) -> void:
	for voiture in _voitures:
		var ici: float = milieu + voiture["place"] * sens
		var essieu: float = voiture["essieu"]
		var arriere := Vector3(0.0, 0.0, ici - essieu)
		var avant := Vector3(0.0, 0.0, ici + essieu)
		if voie != null:
			arriere = voie.sample_baked(ici - essieu)
			avant = voie.sample_baked(ici + essieu)
		voiture["noeud"].transform = Transform3D(Basis.looking_at((avant - arriere) * sens), (avant + arriere) / 2.0)


## Fait tourner les roues et les bielles : [param metres] parcourus vers le bout de la voie.
func rouler(metres: float) -> void:
	_parcouru += metres * sens
	for roulement in _roulements:
		roulement["pieces"].placer(_parcouru / float(roulement["echelle"]))


## Pour le journal de partie : ce qui bouge sous le train.
func mecanique() -> String:
	var comptes: Array = _roulements.map(func(roulement: Dictionary) -> String: return roulement["pieces"].resume())
	return "rien ne tourne" if comptes.is_empty() else " ; ".join(comptes)


## Du milieu du train à ses deux extrémités : vers le bout de la voie, vers son début.
func vers_le_bout() -> float:
	return devant_m if sens > 0.0 else derriere_m


func vers_le_debut() -> float:
	return derriere_m if sens > 0.0 else devant_m


## Le milieu du train quand le wagon du voyageur est à [param distance].
func milieu_pour_le_wagon(distance: float) -> float:
	return distance - _place_du_wagon * sens


## Où se tient le voyageur, debout au milieu de son wagon.
func place_du_voyageur() -> Vector3:
	return _wagon.to_global(Vector3(0.0, _plancher, 0.0))


## Vers où regarde ce wagon (angle autour de Y).
func cap() -> float:
	return _wagon.global_rotation.y


func a_droite() -> Vector3:
	return _wagon.global_basis.x
