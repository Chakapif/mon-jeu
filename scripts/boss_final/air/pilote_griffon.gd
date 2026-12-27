extends RefCounted
## =============================================================================
## pilote_griffon.gd — Un joueur appliqué, pour les tests du Griffon
## =============================================================================
## Il joue avec les vraies touches et les vraies capacités, un temps de réaction
## humain, et ne lit que ce qu'un joueur voit : la posture et les couleurs.
##   var pilote := Pilote.new(heros, arene, "arc")
##   pilote.jouer(delta)    à chaque image physique
## Styles : « epee » (contact et poignards), « arc », « sorts ».

const REACTION := 0.35
const LECTURE := 0.6      # le temps de lire une posture avant de partir
const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite"]
const RAYON_DES_MURS := 7.8  # aux Ruines, du centre aux murs

var _heros: CharacterBody3D
var _combat: Node
var _arene: Node3D
var _griffon: Node3D
var _style := "epee"
var _temps := 0.0
var _vues := {}      # ombre colorée -> instant où il l'a vue
var _pas := 0.0
var _sens := 1.0


func _init(heros: CharacterBody3D, arene: Node3D, style := "epee") -> void:
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_arene = arene
	_griffon = arene.griffon
	_style = style


static func tout_relacher() -> void:
	for touche: String in TOUCHES:
		Input.action_release(touche)


func jouer(delta: float) -> void:
	_temps += delta
	tout_relacher()
	if _arene.esprit.porte(_heros):
		return
	_parer()
	if _arene.en_courant(_heros):
		return
	if _griffon.etat == _griffon.Etat.VAINCU:
		_finir()
		return
	if _esquiver():
		return
	if _heros.get_node("Ciblage").cible_actuelle() != _griffon.cible:
		_heros.get_node("Ciblage").attaquer(_griffon.cible)
	var but := _ilot_voulu()
	if but != "" and not _sur(but):
		# Le dernier sort finit, s'il reste le temps de faire le trajet.
		if _combat.incante() and _griffon._temps < 1.8:
			return
		aller_sur(but)
		return
	_se_battre(delta)


## Marche vers le courant qui mène à [param usage] (à appeler à chaque image).
func aller_sur(usage: String) -> void:
	tout_relacher()
	if _arene.en_courant(_heros) or _sur(usage):
		return
	var ici: Node3D = _arene.ilot_le_plus_proche(_heros.global_position)
	for courant: Node3D in _arene.courants:
		if courant.de == ici and courant.vers == _arene.ilots[usage]:
			_marcher_vers(_contourner(ici, courant.entree()))
			return


## Marche droit sur [param cible], jusqu'à portée d'épée.
func approcher(cible: Node3D) -> void:
	tout_relacher()
	if cible.distance_bord(_heros.global_position) > 1.4:
		_marcher_vers(cible.global_position)
	else:
		_faire_face(cible.global_position)


# --- Ce qu'il décide --------------------------------------------------------------

func _sur(usage: String) -> bool:
	return _arene.ilots[usage].contient(_heros.global_position) and not _arene.en_courant(_heros)


# La posture dit l'îlot ; il lui faut un instant pour la lire.
func _ilot_voulu() -> String:
	var etats: Dictionary = _griffon.Etat
	match _griffon.etat:
		etats.FLECHE:
			return "roc" if _griffon._temps > LECTURE else ""
		etats.AILES, etats.RAFALE:
			return "ruines" if _griffon._temps > LECTURE else ""
		_:
			return ""


func _parer() -> void:
	for ombre: Node3D in _ombres():
		if ombre.jaune and ombre.cible == _heros and _vue_depuis(ombre) > REACTION and ombre.restant < 1.0:
			_combat.lancer("blocage")


# Rouge sous les pieds : il dashe, vers l'intérieur de l'îlot, et finit en courant.
func _esquiver() -> bool:
	for ombre: Node3D in _ombres():
		if ombre.jaune or not ombre.contient(_heros.global_position) or _vue_depuis(ombre) < REACTION:
			continue
		var centre: Vector3 = _arene.ilot_le_plus_proche(_heros.global_position).global_position
		var fuite := _a_plat(_heros.global_position - ombre.global_position)
		var dedans := _a_plat(centre - _heros.global_position)
		if fuite.length() < 0.5:
			fuite = dedans if dedans.length() > 0.5 else Vector3.RIGHT
		# Au bord, il longe plutôt que de sauter dans le vide.
		if dedans.length() > 3.0 and fuite.normalized().dot(dedans.normalized()) < 0.2:
			fuite = fuite.normalized() + dedans.normalized() * 1.5
		var cap := atan2(fuite.x, fuite.z)
		_heros.cap = cap
		if _combat.recharge_restante("dash") == 0.0:
			_combat.lancer("dash")
		Input.action_press("avancer")
		return true
	return false


func _se_battre(delta: float) -> void:
	var plante: bool = _griffon.etat == _griffon.Etat.PLANTE
	if _style == "epee" and plante:
		approcher(_griffon.cible)
		_combat.lancer("coup_puissant")
		return
	if _combat.incante():
		return
	_faire_face(_griffon.global_position)
	if _style == "sorts":
		# Un pas de côté entre deux sorts : rester sur place attire les serres.
		if _pas > 0.0:
			_pas -= delta
			_se_decaler()
			return
		for sort: String in ["foudre", "boule_de_feu"]:
			if _combat.recharge_restante(sort) == 0.0 and _assez_de_temps(sort) and _combat.lancer(sort):
				_pas = 0.3
				_sens = -_sens
				return
	for attaque: String in (["lancer_poignards"] if _style == "epee" else ["coup_puissant", "lancer_poignards"]):
		if _style == "sorts" and attaque == "coup_puissant":
			continue
		_combat.lancer(attaque)
	_pas -= delta
	if _pas < -0.35:
		_pas = 0.0
		_sens = -_sens
	_se_decaler()


# Pas de sort de 2 s quand le rouge ou la rafale arrive dans la seconde.
func _assez_de_temps(sort: String) -> bool:
	var duree := float(Catalogue.obtenir_capacite(sort)["incantation_s"])
	for ombre: Node3D in _ombres(false):
		if ombre.cible == _heros and ombre.restant < duree + 0.2:
			return false
	return true


func _finir() -> void:
	if not _sur("nid"):
		aller_sur("nid")
	elif _arene.autel.allume:
		_marcher_vers(_arene.autel.global_position)


# --- Se déplacer -------------------------------------------------------------------

func _ombres(colorees := true) -> Array:
	var liste := []
	for ombre: Node3D in _heros.get_tree().get_nodes_in_group("frappes_air"):
		if ombre.est_coloree and not _vues.has(ombre.get_instance_id()):
			_vues[ombre.get_instance_id()] = _temps
		if ombre.est_coloree or not colorees:
			liste.append(ombre)
	return liste


func _vue_depuis(ombre: Node3D) -> float:
	return _temps - _vues.get(ombre.get_instance_id(), _temps)


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _faire_face(point: Vector3) -> void:
	var vers := _a_plat(point - _heros.global_position)
	if vers.length() > 0.1:
		_heros.cap = atan2(vers.x, vers.z)


func _marcher_vers(point: Vector3) -> void:
	_faire_face(point)
	Input.action_press("avancer")


# De côté, face au Griffon, sans jamais s'approcher du vide.
func _se_decaler() -> void:
	var ilot: Node3D = _arene.ilot_le_plus_proche(_heros.global_position)
	var cote: Vector3 = _heros.devant().cross(Vector3.UP) * _sens
	var dedans := _a_plat(ilot.global_position - _heros.global_position)
	if dedans.length() > ilot.rayon * 0.45 and cote.dot(dedans) < 0.0:
		_sens = -_sens
	if dedans.length() > ilot.rayon * 0.6:
		_marcher_vers(ilot.global_position)
		return
	Input.action_press("pas_droite" if _sens > 0.0 else "pas_gauche")


# Aux Ruines, les murs forment un cercle percé d'un passage devant chaque courant.
func _contourner(ilot: Node3D, but: Vector3) -> Vector3:
	if ilot.usage != "ruines":
		return but
	var ici: Vector3 = _a_plat(ilot.to_local(_heros.global_position))
	var la: Vector3 = _a_plat(ilot.to_local(but))
	var ecart := angle_difference(atan2(ici.z, ici.x), atan2(la.z, la.x))
	var rayon := 0.0
	var angle := atan2(la.z, la.x)
	if ici.length() > RAYON_DES_MURS and absf(ecart) > 0.25:
		# Dehors : il longe les murs.
		rayon = RAYON_DES_MURS + 1.7
		angle = atan2(ici.z, ici.x) + clampf(ecart, -0.45, 0.45)
	elif ici.length() < RAYON_DES_MURS and absf(ecart) > 0.12:
		rayon = 5.8  # dedans : il se place face au passage
	else:
		return but
	return ilot.to_global(Vector3(cos(angle), 0.0, sin(angle)) * rayon)
