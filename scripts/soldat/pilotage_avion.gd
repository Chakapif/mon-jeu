extends RefCounted
## =============================================================================
## pilotage_avion.gd — La route de l'avion : le nez suit le regard, en virages larges
## =============================================================================
## Les règles du planeur, aux chiffres d'un avion : vol_combat_vif.gd dit ce que font « avancer »
## et « reculer », et échange la hauteur contre la vitesse. Piquer en donne, monter en coûte ; sans
## élan, il ne monte presque plus. Il ne s'arrête jamais : « vitesse_combat » est son minimum.
##
## Ici, seulement la route : le nez se rapproche du regard sans jamais tourner plus vite que
## « virage_deg_s ». A et D le font rouler (« roulis_deg_s ») : il vire alors autant qu'il est
## couché, jusqu'à « serre_fois » plus vite, sur le dos il ne vire plus. W et S règlent les gaz,
## qui restent où on les a laissés. Trop loin du combat, il y revient de lui-même. Un sol, un
## mur, un arbre ou l'eau sur le chemin : avancer() dit où il s'écrase.

const Calques := preload("res://scripts/calques.gd")
const MONTEE_M := 15.0
const MONTEES_MAX := 8

var place: Vector3
var cap := 0.0        ## comme la caméra : 0 regarde vers -Z
var tangage := 0.0    ## positif : le nez en l'air
var roulis := 0.0     ## positif : couché à gauche
var centre: Vector3   ## là d'où on l'a appelé
var allure := 0.0     ## m/s
var gaz := 1.0        ## de « gaz_min » à « gaz_max », 1 : la vitesse du planeur

var _fiche: Dictionary
var _vif: Node
var _eau := -INF
var _exclus: Array[RID] = []


## [param sens] : vers où le soldat regarde ; l'avion arrive de derrière lui.
func _init(fiche: Dictionary, vif: Node, ici: Vector3, sens: Vector3, eau: float, exclus: Array[RID], espace: PhysicsDirectSpaceState3D) -> void:
	_fiche = fiche
	_vif = vif
	centre = ici
	_eau = eau
	_exclus = exclus
	var a_plat := Vector3(sens.x, 0.0, sens.z).normalized()
	place = ici - a_plat * float(fiche["arrivee_m"]) + Vector3.UP * float(fiche["hauteur_m"])
	for i in MONTEES_MAX:  # rien de solide entre lui et le ciel du combat
		if _touche(espace, place, ici + Vector3.UP * (place.y - ici.y)).is_empty():
			break
		place.y += MONTEE_M
	cap = atan2(-a_plat.x, -a_plat.z)
	allure = _vif.allure


## Où va le nez : le canon tire là.
func sens() -> Vector3:
	return -Basis.from_euler(Vector3(tangage, cap, 0.0)).z


func vitesse() -> Vector3:
	return sens() * allure


## Couché comme il l'est : pour le dessin de l'avion et sa vue de derrière.
func base() -> Basis:
	return Basis.from_euler(Vector3(tangage, cap, 0.0)) * Basis(Vector3.BACK, roulis)


## Une image de plus. [param regard] : x le tangage, y le cap, en radians. [param aide] : ce que
## le clavier ajoute, de -1 à 1, x le roulis (A et D), y le nez poussé à plat (Q et E). Renvoie
## ce qu'il heurte, comme un rayon de Godot ; {} s'il vole toujours.
func avancer(delta: float, regard: Vector2, aide: Vector2, espace: PhysicsDirectSpaceState3D) -> Dictionary:
	var voulu := regard.y
	var ecart := place - centre
	if Vector2(ecart.x, ecart.z).length() > float(_fiche["loin_max_m"]):
		voulu = atan2(ecart.x, ecart.z)
	var ancien := cap
	var virage := deg_to_rad(_fiche["virage_deg_s"])
	if aide.x != 0.0:
		# Aux touches, il roule, et vire autant qu'il est couché : sur le dos, plus du tout.
		roulis = wrapf(roulis + aide.x * deg_to_rad(_fiche["roulis_deg_s"]) * delta, -PI, PI)
		var couche := clampf(sin(roulis) / sin(deg_to_rad(_fiche["roulis_deg"])), -1.0, 1.0)
		cap += couche * virage * float(_fiche["serre_fois"]) * delta * absf(cos(tangage))
	else:
		cap = rotate_toward(cap, voulu, virage * delta)
		# Au pied, il glisse sans s'incliner ; seul, il se couche dans le virage.
		var a_plat := aide.y * deg_to_rad(_fiche["pied_deg_s"]) * delta
		var part := (angle_difference(ancien, cap) - a_plat) / maxf(delta * virage, 0.00001)
		roulis = lerp_angle(roulis, clampf(part, -1.35, 1.35) * deg_to_rad(_fiche["roulis_deg"]), minf(4.0 * delta, 1.0))
	var haut := deg_to_rad(lerpf(_fiche["montee_sans_elan_deg"], _fiche["montee_deg"], _vif.jauge()))
	if ecart.y > float(_fiche["plafond_m"]):
		haut = 0.0
	var touches := Input.get_axis("descendre", "sauter") * deg_to_rad(_fiche["touches_deg"])
	tangage = rotate_toward(tangage, clampf(regard.x + touches, -deg_to_rad(_fiche["pique_deg"]), haut), deg_to_rad(_fiche["tangage_deg_s"]) * delta)
	gaz = clampf(gaz + Input.get_axis("reculer", "avancer") * float(_fiche["gaz_par_s"]) * delta,
		float(_fiche["gaz_min"]), float(_fiche["gaz_max"]))
	allure = _vif.allure * gaz
	var pas := vitesse() * delta
	var heurt := _touche(espace, place, place + pas + sens() * float(_fiche["nez_m"]))
	if not heurt.is_empty():
		return heurt
	place += pas
	_vif.descendre(pas.y < 0.0)
	_vif.echanger(pas.y, delta)
	if place.y <= _eau:
		return {"position": Vector3(place.x, _eau, place.z), "normal": Vector3.UP}
	return {}


## La vue libre : il file droit devant lui, même cap, même inclinaison, mêmes gaz ; la pente
## échange toujours hauteur et vitesse. Renvoie ce qu'il heurte, comme avancer().
func filer(delta: float, espace: PhysicsDirectSpaceState3D) -> Dictionary:
	allure = _vif.allure * gaz
	var pas := vitesse() * delta
	var heurt := _touche(espace, place, place + pas + sens() * float(_fiche["nez_m"]))
	if not heurt.is_empty():
		return heurt
	place += pas
	_vif.descendre(pas.y < 0.0)
	_vif.echanger(pas.y, delta)
	if place.y <= _eau:
		return {"position": Vector3(place.x, _eau, place.z), "normal": Vector3.UP}
	return {}


## Où tomberait la bombe lâchée maintenant, et dans combien de secondes : [point, durée], ou []
## si elle ne rencontre rien. Elle garde la vitesse de l'avion : en piqué, elle va droit au but.
func chute_de_la_bombe(gravite: float, espace: PhysicsDirectSpaceState3D) -> Array:
	const PAS := 0.1
	var ici := place
	var v := vitesse()
	for i in range(1, 100):
		v.y -= gravite * PAS
		var apres := ici + v * PAS
		var coup := _touche(espace, ici, apres)
		if not coup.is_empty():
			return [coup["position"], (i - 1 + ici.distance_to(coup["position"]) / maxf(ici.distance_to(apres), 0.01)) * PAS]
		if apres.y <= _eau:
			return [Vector3(apres.x, _eau, apres.z), i * PAS]
		ici = apres
	return []


## Les mètres d'air sous lui, jusqu'au sol, à un toit ou à l'eau ; « loin » si rien dessous.
func hauteur_sur_le_sol(espace: PhysicsDirectSpaceState3D, loin := 1000.0) -> float:
	var sol := _touche(espace, place, place + Vector3.DOWN * loin)
	var bas: float = place.y - loin if sol.is_empty() else sol["position"].y
	return place.y - maxf(bas, _eau)


func _touche(espace: PhysicsDirectSpaceState3D, de: Vector3, a: Vector3) -> Dictionary:
	return espace.intersect_ray(PhysicsRayQueryParameters3D.create(de, a, Calques.OBSTACLES, _exclus))
