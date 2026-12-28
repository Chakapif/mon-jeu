extends Node3D
## =============================================================================
## jet_du_coeur.gd — Le cœur crache un torrent d'acide tout droit, à dasher
## =============================================================================
## Une bande rouge part du cœur vers un héros et le suit ; elle se fixe et devient vive,
## puis le torrent la remplit d'un coup jusqu'au mur. Elle est trop large pour en sortir
## en courant ; un dash sur le côté en sort de partout, car le jet part toujours du
## milieu de la salle : le côté n'est jamais un mur. Il ne laisse rien au sol.

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const FOND_S := 0.25  # il se vide
const BORD_M := 0.35

var salle: Node3D
var reglages: Dictionary
## La bande ne bouge plus.
var fixe := false
## Celui qu'il vise.
var proie: Node3D

var _temps := 0.0
var _front := 0.0
var _touches: Array = []
var _dedans: Array = []      # ceux qui étaient dans la bande quand elle s'est fixée
var _bande: MeshInstance3D
var _bord: MeshInstance3D
var _jet: Node3D


func commencer() -> void:
	proie = salle.exposes().pick_random()
	var long: float = salle.rayon
	_bande = _plat(0.0, float(reglages["demi_largeur"]), long)
	_bord = _plat(float(reglages["demi_largeur"]) - BORD_M, float(reglages["demi_largeur"]), long)
	_bande.position.y = 0.08
	_bord.position.y = 0.12
	# Il vise : un contour, à peine rempli.
	_teindre(0.2, 0.3)
	_jet = Formes.torrent(float(reglages["demi_largeur"]), long)
	add_child(_jet)
	_jet.visible = false
	if proie != null:
		rotation.y = _angle_vers(proie)
	reset_physics_interpolation()
	salle.son("sable", salle.coeur.global_position)


func avancer(delta: float) -> bool:
	_temps += delta
	var vise := float(reglages["annonce_s"])
	var part := vise + float(reglages["fixe_s"])
	var acide := Formes.couleur("acide")
	if _temps < vise:
		if is_instance_valid(proie) and proie in salle.exposes():
			rotation.y = lerp_angle(rotation.y, _angle_vers(proie), minf(delta * 14.0, 1.0))
		salle.battre(0.25 * _temps / vise, salle.couleur_de_repos().lerp(acide, _temps / vise), 1.0 + _temps / vise)
		return false
	if _temps < part:
		if not fixe:
			fixe = true
			_teindre(0.7, 1.1)  # il ne bougera plus : toute la bande s'allume
			_dedans = salle.exposes().filter(func(j: Node3D) -> bool: return _dans_la_bande(j))
		# Il se ramasse avant de cracher.
		salle.battre(0.25 - 0.5 * (_temps - vise) / (part - vise), acide, 2.5)
		return false
	if not _jet.visible:
		_jet.visible = true
		salle.son("avale", salle.coeur.global_position)
	_front = minf(_front + float(reglages["allure"]) * delta, salle.rayon)
	var dure := _temps - part
	var fini := maxf(dure - float(reglages["dure_s"]), 0.0) / FOND_S
	_jet.scale = Vector3(maxf(1.0 - fini, 0.01), maxf(1.0 - fini, 0.01), _front / salle.rayon)
	salle.battre(-0.15, acide.lerp(salle.couleur_de_repos(), minf(fini, 1.0)), 2.0)
	if fini <= 0.0:
		for joueur in salle.exposes():
			if joueur in _touches or not _dans_la_bande(joueur) or to_local(joueur.global_position).z > _front:
				continue
			if not salle.gestes().esquive(joueur):
				_touches.append(joueur)
				salle.juger(joueur, "jet", "")
	else:
		_bande.visible = false
		_bord.visible = false
	if fini < 1.0:
		return false
	for joueur in _dedans:
		if is_instance_valid(joueur) and not joueur in _touches:
			salle.juger(joueur, "jet", "évité")
	return true


func se_fixe_dans() -> float:
	return maxf(float(reglages["annonce_s"]) - _temps, 0.0)


func fixe_depuis() -> float:
	return maxf(_temps - float(reglages["annonce_s"]), 0.0)


## Ce héros est dans la bande, et le jet n'est pas encore passé.
func vise(joueur: Node3D) -> bool:
	return _bande.visible and _dans_la_bande(joueur)


# Un peu devant celui qui court : ni courir tout droit ni s'arrêter ne suffit.
func _angle_vers(joueur: Node3D) -> float:
	var vers: Vector3 = salle.to_local(joueur.global_position)
	var allure: Vector3 = joueur.velocity * float(reglages["devance_s"])
	return atan2(vers.x + allure.x, vers.z + allure.z)


# Une bande, et un demi-rond au pied du cœur : tourner autour de lui ne suffit pas.
func _dans_la_bande(joueur: Node3D) -> bool:
	var ici := to_local(joueur.global_position)
	return Vector2(ici.x, minf(ici.z, 0.0)).length() < float(reglages["demi_largeur"])


# Le tour de la bande : du mur au cœur, le demi-rond, puis de nouveau le mur. Rempli
# jusqu'à [param dedans] mètres de son milieu.
func _plat(dedans: float, dehors: float, long: float) -> MeshInstance3D:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	outil.set_normal(Vector3.UP)
	var tour: Array[Vector3] = [Vector3(1.0, 0.0, 0.0)]
	for i in 25:
		tour.append(Vector3(cos(i * PI / 24.0), 0.0, -sin(i * PI / 24.0)))
	tour.append(Vector3(-1.0, 0.0, 0.0))
	for i in tour.size():
		var au_mur := Vector3.BACK * long if i == 0 or i == tour.size() - 1 else Vector3.ZERO
		outil.add_vertex(tour[i] * dehors + au_mur)
		outil.add_vertex(tour[i] * dedans + au_mur)
	var plat := Formes.maille(outil.commit(), null)
	plat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plat)
	return plat


func _teindre(opacite: float, lueur: float) -> void:
	_bande.material_override = _rouge(opacite, lueur)
	_bord.material_override = _rouge(0.9, 1.4)


static func _rouge(opacite: float, lueur: float) -> StandardMaterial3D:
	var matiere: StandardMaterial3D = Formes.matiere(Formes.couleur("esquiver", opacite), lueur).duplicate()
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	return matiere
