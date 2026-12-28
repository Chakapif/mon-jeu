extends Node3D
## =============================================================================
## train.gd — La locomotive à vapeur et son wagon ouvert
## =============================================================================
## Posé sur une courbe (placer()), ou sur du plat dans le tunnel du voyage. Son milieu
## avance ; chaque voiture suit la voie pour elle-même. Ne décide de rien : gare.gd et
## voyage.gd le font rouler. Solide à l'arrêt seulement : en route le voyageur y est tenu,
## et la caméra ne doit pas buter dessus.
##
## Modèles de Quaternius (CC0), le long de X, la cheminée vers -X. Le wagon est un
## fourgon dont le haut est coupé (decoupe_maillage.gd), pour voir le voyageur.

const Decoupe := preload("res://scripts/decoupe_maillage.gd")
const Tunnel := preload("res://scripts/tunnel.gd")
const LOCOMOTIVE := preload("res://assets/quaternius/train/locomotive.glb")
const WAGON := preload("res://assets/quaternius/train/wagon.glb")
const ECHELLE := 1.6
const DEMI_LONGUEUR := 13.05
const A_LA_LOCOMOTIVE := 5.8  # du milieu du train au milieu de la locomotive
const AU_WAGON := -6.6
const COUPE := 1.45           # hauteur gardée du wagon, dans son modèle
const PLANCHER := 1.15        # m au-dessus du rail

## 1 : la locomotive est du côté des z qui montent ; -1 : de l'autre.
var sens := 1.0

var _locomotive := Node3D.new()
var _wagon := Node3D.new()
var _roues: Array[Dictionary] = []  # {noeud, repos, centre, rayon}
var _parcouru := 0.0
var _formes: Array[CollisionShape3D] = []
var _fumee: CPUParticles3D

static var _coupe: Mesh


func _init() -> void:
	add_child(_locomotive)
	add_child(_wagon)
	_installer(_locomotive, LOCOMOTIVE)
	_installer(_wagon, WAGON)
	_corps(_locomotive, Vector3(4.4, 5.6, 12.9))
	_corps(_wagon, Vector3(3.3, 2.3, 12.9))
	_amenager()
	_fumee = _vapeur()
	_locomotive.add_child(_fumee)
	placer(null, 0.0)


# Sous un repère où l'avant est vers -Z, comme partout dans Godot.
func _installer(voiture: Node3D, scene: PackedScene) -> void:
	var modele: Node3D = scene.instantiate()
	modele.scale = Vector3.ONE * ECHELLE
	modele.rotation.y = -PI / 2.0  # -X du modèle vers -Z
	voiture.add_child(modele)
	for piece: MeshInstance3D in modele.find_children("*Wheel*", "MeshInstance3D", true, false):
		var place := piece.transform * piece.get_aabb()  # son origine n'est pas son axe
		_roues.append({"noeud": piece, "repos": piece.transform, "centre": place.get_center(),
			"rayon": place.size.y / 2.0 * ECHELLE})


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


# Le haut du fourgon enlevé, un plancher et deux bancs.
func _amenager() -> void:
	var caisse: MeshInstance3D = _wagon.find_children("Locomotive_Wagon*", "MeshInstance3D", true, false)[0]
	if _coupe == null:
		_coupe = Decoupe.retirer(caisse.mesh, [
			Decoupe.boite(AABB(Vector3(-10.0, COUPE, -10.0), Vector3(20.0, 20.0, 20.0)),
				caisse.transform.affine_inverse())])
		for i in _coupe.get_surface_count():
			var m := _coupe.surface_get_material(i).duplicate() as BaseMaterial3D
			m.cull_mode = BaseMaterial3D.CULL_DISABLED  # on voit l'intérieur
			_coupe.surface_set_material(i, m)
	caisse.mesh = _coupe
	Tunnel.boite(_wagon, Vector3(3.0, 0.1, 12.0), Vector3(0.0, PLANCHER - 0.05, 0.0), Tunnel.bois())
	for cote: float in [-1.0, 1.0]:
		Tunnel.boite(_wagon, Vector3(0.5, 0.45, 9.0), Vector3(cote * 1.2, PLANCHER + 0.22, 0.0), Tunnel.bois())


func _vapeur() -> CPUParticles3D:
	var vapeur := CPUParticles3D.new()
	vapeur.position = Vector3(0.0, 5.9, -5.2)  # la cheminée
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


## Place les voitures. [param voie] : la courbe, ou null sur du plat, à l'origine ;
## [param milieu] : la distance, le long d'elle, du milieu du train.
func placer(voie: Curve3D, milieu: float) -> void:
	for paire: Array in [[_locomotive, A_LA_LOCOMOTIVE], [_wagon, AU_WAGON]]:
		var ici: float = milieu + paire[1] * sens
		var devant := Vector3.BACK
		var ou := Vector3(0.0, 0.0, ici)
		if voie != null:
			ou = voie.sample_baked(ici)
			devant = (voie.sample_baked(ici + 1.0) - voie.sample_baked(ici - 1.0)).normalized()
		paire[0].transform = Transform3D(Basis.looking_at(devant * sens), ou)


## Fait tourner les roues : [param metres] parcourus vers les z qui montent.
func rouler(metres: float) -> void:
	_parcouru += metres * sens
	for roue in _roues:
		var tour := Basis(Vector3.BACK, _parcouru / float(roue["rayon"]))
		var centre: Vector3 = roue["centre"]
		roue["noeud"].transform = Transform3D(tour, centre - tour * centre) * roue["repos"]


## Où se tient le voyageur, debout au milieu du wagon.
func place_du_voyageur() -> Vector3:
	return _wagon.to_global(Vector3(0.0, PLANCHER, 0.0))


## Où se tient le chauffeur, dans la cabine.
func cabine() -> Transform3D:
	return _locomotive.global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 1.9, 4.3))
