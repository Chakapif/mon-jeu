extends Node3D
## =============================================================================
## jet_du_coeur.gd — Le cœur crache un torrent d'acide tout droit, à dasher
## =============================================================================
## La chair se fend en bande, du cœur vers un héros, et le suit ; elle se fixe et son bord
## s'avive, puis le torrent la remplit d'un coup jusqu'au mur. Elle est trop large pour en sortir
## en courant ; un dash sur le côté en sort de partout, car le jet part toujours du
## milieu de la salle : le côté n'est jamais un mur. Il ne laisse rien au sol.

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const Annonces := preload("res://scripts/boss_final/terre/annonces_ver.gd")
const Torrent := preload("res://scripts/boss_final/terre/coup_torrent.gd")
const Gerbe := preload("res://scripts/boss_final/terre/coup_gerbe.gd")
const FOND_S := 0.25  # il se vide
const AU_PIED := 14    # côtés du demi-rond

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
var _bande: Node3D
var _jet: Node3D
var _gerbe: Node3D  # contre le mur
var _au_mur := false


func commencer() -> void:
	proie = salle.exposes().pick_random()
	var long: float = salle.rayon
	_jet = Torrent.new()
	_jet.demi = float(reglages["demi_largeur"])
	_jet.longueur = long
	add_child(_jet)
	_jet.visible = false
	if proie != null:
		rotation.y = _angle_vers(proie)
	reset_physics_interpolation()
	_bande = Annonces.zone(self, global_transform, _forme(long), "esquiver", "ventre")
	salle.son("sable", salle.coeur.global_position)


func avancer(delta: float) -> bool:
	_temps += delta
	var vise := float(reglages["annonce_s"])
	var part := vise + float(reglages["fixe_s"])
	var acide := Formes.couleur("acide")
	if _temps < vise:
		if is_instance_valid(proie) and proie in salle.exposes():
			rotation.y = lerp_angle(rotation.y, _angle_vers(proie), minf(delta * 14.0, 1.0))
		_bande.global_transform = global_transform
		_bande.suivre(0.6 * _temps / vise)  # il vise : le sol travaille à peine
		salle.battre(0.25 * _temps / vise, salle.couleur_de_repos().lerp(acide, _temps / vise), 1.0 + _temps / vise)
		return false
	if _temps < part:
		if not fixe:
			fixe = true
			_dedans = salle.exposes().filter(func(j: Node3D) -> bool: return _dans_la_bande(j))
		_bande.suivre(lerpf(0.8, 1.0, (_temps - vise) / (part - vise)))  # il ne bougera plus
		# Il se ramasse avant de cracher.
		salle.battre(0.25 - 0.5 * (_temps - vise) / (part - vise), acide, 2.5)
		return false
	if not _jet.visible:
		_jet.visible = true
		salle.son("avale", salle.coeur.global_position)
	_front = minf(_front + float(reglages["allure"]) * delta, salle.rayon)
	var dure := _temps - part
	var fini := maxf(dure - float(reglages["dure_s"]), 0.0) / FOND_S
	if fini <= 0.0:
		_jet.montrer(_front)
		if _front >= salle.rayon and not _au_mur:
			_au_mur = true
			_gerbe = Gerbe.lancer(salle, to_global(Vector3.BACK * (salle.rayon - _jet.demi * 0.7)), _jet.demi * 0.7, 3.6, "acide")
	salle.battre(-0.15, acide.lerp(salle.couleur_de_repos(), minf(fini, 1.0)), 2.0)
	if fini <= 0.0:
		for joueur in salle.exposes():
			if joueur in _touches or not _dans_la_bande(joueur) or to_local(joueur.global_position).z > _front:
				continue
			if not salle.gestes().esquive(joueur):
				_touches.append(joueur)
				salle.juger(joueur, "jet", "")
	elif _bande != null:
		_bande.frapper()  # la chair se referme
		_bande = null
		_jet.lacher(salle)  # et le torrent se vide sur place
		if is_instance_valid(_gerbe):
			_gerbe.couper()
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
	return _bande != null and _dans_la_bande(joueur)


# Un peu devant celui qui court : ni courir tout droit ni s'arrêter ne suffit.
func _angle_vers(joueur: Node3D) -> float:
	var vers: Vector3 = salle.to_local(joueur.global_position)
	var allure: Vector3 = joueur.velocity * float(reglages["devance_s"])
	return atan2(vers.x + allure.x, vers.z + allure.z)


# Une bande, et un demi-rond au pied du cœur : tourner autour de lui ne suffit pas.
func _dans_la_bande(joueur: Node3D) -> bool:
	var ici := to_local(joueur.global_position)
	return Vector2(ici.x, minf(ici.z, 0.0)).length() < float(reglages["demi_largeur"])


# La bande et le demi-rond, en zones et en sol, comme les veut effet_zone.gd.
func _forme(long: float) -> Array:
	var demi := float(reglages["demi_largeur"])
	var bande: Array = Annonces.EffetZone.bande(Vector3.ZERO, Vector3.BACK, demi * 2.0, long)
	var pied: Array = Annonces.EffetZone.rond(demi, AU_PIED * 2)
	var moitie := PackedVector3Array()
	for i in AU_PIED + 1:
		moitie.append(Vector3(cos(i * PI / AU_PIED), 0.0, -sin(i * PI / AU_PIED)) * demi)
	return [bande[0] + pied[0], [bande[1][0], moitie]]
