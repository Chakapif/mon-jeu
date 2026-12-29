extends RefCounted
## =============================================================================
## suivi_chemins.gd — Observe un ennemi qui court vers son but, image par image
## =============================================================================
## Sert au balayage de la carte (balayer_chemins.gd) et à test_chemins.gd. Compte
## les blocages et les demi-tours, avec la règle du fichier de partie : coincé
## s'il n'a pas quitté 1 m en 1 s, ou 3 m en 3 s ; dégagé à plus de 4 m de là. La
## hauteur compte : dans un escalier en colimaçon, il monte presque sur place.

const PAR_SECONDE := 60
const TOUS_LES := 15  # images entre deux regards
## [regards, mètres]
const COINCE := [[4, 1.0], [12, 3.0]]
const RAYON_DEGAGE := 4.0
## Demi-tour : sa direction tourne de plus de 120° en 0,2 s.
const DEMI_TOUR := 2.1

var ennemi: CharacterBody3D
var but: Node3D
var nom := ""
var temps := 0.0
var arrive := false
var demi_tours := 0
var blocages: Array[Dictionary] = []  # {ou, but, contre, debut, duree, fin}

var _images := 0
var _passages: Array[Vector3] = []  # le plus récent d'abord
var _contacts: Array[Dictionary] = []
var _coince := false
var _pas: Array[Vector3] = []       # ses 13 derniers déplacements
var _ici: Vector3
var _repos_demi_tour := 0


func _init(qui: CharacterBody3D, vers: Node3D, son_nom := "") -> void:
	ennemi = qui
	but = vers
	nom = son_nom
	_ici = qui.global_position


## À appeler une fois par image physique.
func image() -> void:
	_images += 1
	temps = float(_images) / PAR_SECONDE
	_compter_demi_tour()
	if ennemi.etat == ennemi.Etat.ATTAQUE:
		arrive = true
	if not _veut_avancer():
		_oublier()
	elif _images % TOUS_LES == 0:
		_regarder()


func duree_des_blocages() -> float:
	return blocages.reduce(func(total: float, b: Dictionary) -> float: return total + b["duree"], 0.0)


func _veut_avancer() -> bool:
	if ennemi.get("vitesse_voulue") is Vector3:
		return _a_plat(ennemi.vitesse_voulue).length() > 0.5
	return ennemi.etat in [ennemi.Etat.POURSUITE, ennemi.Etat.RETOUR]


func _regarder() -> void:
	var ici := ennemi.global_position
	if _coince:
		var blocage := blocages[-1]
		blocage["duree"] = temps - blocage["debut"]
		blocage["fin"] = ici
		if ici.distance_to(blocage["ou"]) > RAYON_DEGAGE:
			_oublier()
		return
	_passages.push_front(ici)
	_contacts.push_front(_touche())
	for regle: Array in COINCE:
		if _passages.size() <= regle[0]:
			return
		var derniers := _passages.slice(0, regle[0] + 1)
		if derniers.all(func(p: Vector3) -> bool: return p.distance_to(ici) <= regle[1]):
			var contre := {}
			for vu in _contacts.slice(0, regle[0] + 1):
				contre.merge(vu)
			_coince = true
			var attente: float = regle[0] * TOUS_LES / float(PAR_SECONDE)
			blocages.append({"ou": ici, "but": _prochain_point(), "contre": " + ".join(contre.keys())
				if not contre.is_empty() else "rien", "debut": temps - attente, "duree": attente, "fin": ici})
			return
	_passages.resize(COINCE[-1][0])
	_contacts.resize(COINCE[-1][0])


func _oublier() -> void:
	_coince = false
	_passages.clear()
	_contacts.clear()


func _prochain_point() -> Vector3:
	return ennemi._chemin[ennemi._point] if ennemi._point < ennemi._chemin.size() else but.global_position


func _compter_demi_tour() -> void:
	_pas.append(_a_plat(ennemi.global_position - _ici))
	_ici = ennemi.global_position
	_repos_demi_tour -= 1
	if _pas.size() < 13:
		return
	var avant: Vector3 = _pas.pop_front()
	if _repos_demi_tour <= 0 and avant.length() > 0.03 and _pas[-1].length() > 0.03 \
			and avant.angle_to(_pas[-1]) > DEMI_TOUR:
		demi_tours += 1
		_repos_demi_tour = 30


# Ce qu'il touche, sol excepté : {nom: true}.
func _touche() -> Dictionary:
	var noms := {}
	for i in ennemi.get_slide_collision_count():
		var choc := ennemi.get_slide_collision(i)
		for c in choc.get_collision_count():
			if absf(choc.get_normal(c).y) <= 0.7:
				var corps := choc.get_collider(c) as Node
				while corps != null and str(corps.name).begins_with("@"):
					corps = corps.get_parent()
				noms[str(corps.name) if corps != null else "?"] = true
	return noms


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
