extends Node3D
## =============================================================================
## griffe_du_mur.gd — Une griffe sort du mur et balaie la salle, à sauter
## =============================================================================
## Elle sort de la paroi à l'opposé d'un héros, prend un peu d'élan en arrière, fait
## un tour complet au ras du sol, puis rentre. Elle va du mur jusqu'au pied du cœur :
## on ne passe ni devant ni derrière, seulement au-dessus. Elle tourne dans un sens ou
## dans l'autre, et ne touche qu'une fois par passage.

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const Annonces := preload("res://scripts/boss_final/terre/annonces_ver.gd")
const RENTRE_S := 0.4

var salle: Node3D
var reglages: Dictionary
## 1 ou -1.
var sens := 1.0
## De combien elle a tourné, en radians.
var tourne := 0.0
## L'autre bout, près du cœur : elle ne va pas plus loin.
var pointe := 0.0

var _temps := 0.0
var _part_de := 0.0
var _passes: Array = []
var _lame: Node3D
var _braise: ShaderMaterial
var _racle: Array[CPUParticles3D] = []  # la chair et l'acide qu'elle arrache


func commencer() -> void:
	sens = 1.0 if randf() < 0.5 else -1.0
	pointe = float(reglages["pointe_m"])
	var exposes: Array = salle.exposes()
	if not exposes.is_empty():
		_part_de = _angle_de(exposes.pick_random()) + PI
	_lame = Formes.griffe(salle.rayon + 1.0 - pointe, float(reglages["hauteur"]))
	_braise = Annonces.lisere(_lame, "esquiver")
	_racle = Formes.raclures(salle.rayon - pointe)
	for nuee in _racle:
		_lame.add_child(nuee)
	add_child(_lame)
	_placer(1.0)
	reset_physics_interpolation()
	salle.son("jaillit", to_global(Vector3(sin(_part_de), 0.0, cos(_part_de)) * salle.rayon))


func avancer(delta: float) -> bool:
	_temps += delta
	var annonce := float(reglages["annonce_s"])
	var tour := float(reglages["tour_s"])
	if _temps < annonce:
		# Sortie aux deux tiers de l'annonce, elle recule d'un cran avant de partir.
		var sortie := smoothstep(0.0, 0.65, _temps / annonce)
		tourne = -float(reglages["elan"]) * smoothstep(0.65, 1.0, _temps / annonce)
		_placer(1.0 - sortie)
		_braise.set_shader_parameter("force", _temps / annonce)
		return false
	if _temps < annonce + tour:
		if _temps - delta < annonce:
			salle.son("queue", global_position)
			_racler(true)
		var avant := tourne
		tourne = lerpf(-float(reglages["elan"]), TAU, (_temps - annonce) / tour)
		_placer(0.0)
		_balayer(avant)
		return false
	_racler(false)
	_placer((_temps - annonce - tour) / RENTRE_S)
	return _temps >= annonce + tour + RENTRE_S


func _racler(oui: bool) -> void:
	for nuee in _racle:
		nuee.emitting = oui


# [param cachee] : 0, toute sortie ; 1, dans la paroi.
func _placer(cachee: float) -> void:
	rotation.y = _part_de + sens * tourne
	_lame.position.z = pointe + (salle.rayon - pointe) * cachee


func _angle_de(joueur: Node3D) -> float:
	var ici: Vector3 = salle.to_local(joueur.global_position)
	return atan2(ici.x, ici.z)


# Entre l'image d'avant et celle-ci, est-elle passée sous ses pieds ?
func _balayer(avant: float) -> void:
	for joueur in salle.exposes():
		if joueur in _passes:
			continue
		var ici: Vector3 = salle.to_local(joueur.global_position)
		var r := maxf(Vector2(ici.x, ici.z).length(), 1.0)
		# Où il est, compté comme elle tourne depuis sa place d'avant.
		var la := fposmod(sens * (_angle_de(joueur) - _part_de) - avant + PI, TAU) - PI
		var demie := float(reglages["epaisseur"]) / 2.0 / r
		if la > tourne - avant + demie:
			continue
		if la < -demie:
			continue
		if ici.y < float(reglages["hauteur"]):
			_passes.append(joueur)
			salle.juger(joueur, "griffe", "")
		elif la < tourne - avant - demie:
			_passes.append(joueur)
			salle.juger(joueur, "griffe", "sautée")


## Secondes avant qu'elle soit sous ce héros s'il ne bouge pas ; INF si elle est passée.
func arrive_dans(joueur: Node3D) -> float:
	var tour := float(reglages["tour_s"])
	if joueur in _passes or _temps > float(reglages["annonce_s"]) + tour:
		return INF
	var reste := fposmod(sens * (_angle_de(joueur) - _part_de) - tourne, TAU)
	return maxf(float(reglages["annonce_s"]) - _temps, 0.0) + reste * tour / (TAU + float(reglages["elan"]))
