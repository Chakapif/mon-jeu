extends RefCounted
## =============================================================================
## pilote_eglise.gd — Un joueur appliqué, pour les tests et les images de l'église
## =============================================================================
## Il joue avec les vraies touches et la vraie caméra, et ne sait que ce qu'un joueur voit :
## l'ombre annoncée au sol, et le bras planté. Son idée : tourner le dos à la lampe, sortir
## de l'ombre, se retourner à la fin du geste, et courir frapper celui qui s'est fendu.
##   var pilote := Pilote.new(heros, eglise)
##   pilote.maladresse = 0.5     part des ombres qu'il voit trop tard
##   pilote.jouer()              à chaque image physique
##   pilote.lacher_tout()        à la fin

const Veille := preload("res://scripts/lieux/eglise/veille.gd")
const AU_CONTACT_M := 1.9
const EN_RETARD_S := 0.12
const MARGE_M := 0.6
const ATTAQUES := ["coup_puissant", "lancer_poignards"]

var maladresse := 0.0
var tirage := RandomNumberGenerator.new()

var _heros: CharacterBody3D
var _combat: Node
var _lieu: Node3D
var _touches := {}
var _tard := {}          # Veillé qui frappe -> vu trop tard


func _init(heros: CharacterBody3D, lieu: Node3D) -> void:
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_lieu = lieu
	tirage.seed = 1


func jouer() -> void:
	if not _combat.est_vivant() or _lieu.etape == "ouverte":
		lacher_tout()
		return
	if not _lieu.engage:
		_entrer()
		return
	var debout: Array = _lieu.veilles.filter(func(v: Node) -> bool: return is_instance_valid(v) and v._corps.est_vivant())
	var leve: Array = debout.filter(func(v: Node) -> bool: return v.frappe())
	var ouverts: Array = debout.filter(func(v: Node) -> bool: return v.temps == Veille.Temps.FENDU)
	for v: Node in debout:
		if not v.frappe():
			_tard.erase(v)
	if not leve.is_empty() and _s_ecarter(leve[0]):
		return
	if not ouverts.is_empty():
		_frapper(ouverts[0]._corps)
		return
	var plantes: Array = debout.filter(func(v: Node) -> bool: return v.temps == Veille.Temps.PLANTE)
	if not plantes.is_empty():
		_regarder(plantes[0]._corps.global_position)
	elif not leve.is_empty() and not _tard.get(leve[0], false) \
			and 1.0 - leve[0].tombe_dans() / float(leve[0].regles["annonce_s"]) > float(leve[0].regles["fend_des_part"]) + 0.08:
		# Celui qui a vu l'ombre trop tard ne pense pas non plus à se retourner.
		_regarder(leve[0]._corps.global_position)
	else:
		_attendre_l_ombre()


func _entrer() -> void:
	var porte: Dictionary = _lieu.fiche["nef"]["porte"]
	var devant: float = _lieu.fiche["nef"]["largeur_m"] / 2.0
	var ici: Vector3 = _lieu.to_local(_heros.global_position)
	if ici.z > devant + float(porte["porche_m"]) + 0.5 and absf(ici.x - float(porte["x"])) > 0.5:
		aller_vers(_lieu.to_global(Vector3(porte["x"], 0.0, devant + float(porte["porche_m"]) + 1.5)), 0.4)
	elif ici.z > devant - 1.0:
		aller_vers(_lieu.to_global(Vector3(porte["x"], 0.0, devant - 1.6)), 0.4)
	else:
		aller_vers(_lieu.to_global(Vector3(2.0, 0.0, 0.0)), 0.4)


# Au milieu de la salle, dos à la lampe : les ombres se lisent sur le mur d'en face.
func _attendre_l_ombre() -> void:
	var milieu: Vector3 = _lieu.to_global(Vector3(-1.0, 0.0, 0.0))
	if not aller_vers(milieu, 1.5):
		return
	_regarder(_heros.global_position * 2.0 - _lieu.lampe.global_position)


# Vrai s'il est encore dessous.
func _s_ecarter(v: Node) -> bool:
	if not _tard.has(v):
		_tard[v] = tirage.randf() < maladresse
	if _tard[v] and v.tombe_dans() > EN_RETARD_S:
		tenir("avancer", false)  # il n'a rien vu : il reste où il est
		return true
	var travers: Vector3 = v._sens.cross(Vector3.UP).normalized()
	if not [0.0, MARGE_M, -MARGE_M].any(func(m: float) -> bool: return v.touche(_heros.global_position + travers * m)):
		tenir("avancer", false)
		return false
	var ecart: Vector3 = _heros.global_position - v._depart
	var cote := 1.0 if ecart.dot(travers) >= 0.0 else -1.0
	# Pas vers un mur : la salle est étroite.
	var la: Vector3 = _lieu.to_local(_heros.global_position + travers * cote * 2.5)
	if absf(la.z) > float(_lieu.fiche["nef"]["largeur_m"]) / 2.0 - 1.2:
		cote = -cote
	aller_vers(_heros.global_position + travers * cote * 3.0)
	if v.tombe_dans() < 0.35:
		_combat.lancer("dash")
	return true


func _frapper(cible: Node3D) -> void:
	_heros.get_node("Ciblage").choisir(cible)
	if aller_vers(cible.global_position, AU_CONTACT_M):
		_regarder(cible.global_position)
	for id: String in ATTAQUES:
		if _combat.recharge_restante(id) <= 0.0 and not _combat.en_action() and _combat.lancer(id):
			return


# --- Les touches ---------------------------------------------------------------------------

func tenir(action: String, tenue: bool) -> void:
	if _touches.get(action, false) == tenue:
		return
	_touches[action] = tenue
	if tenue:
		Input.action_press(action)
	else:
		Input.action_release(action)


func lacher_tout() -> void:
	for action: String in _touches:
		tenir(action, false)


## Court vers [param point] ; vrai quand il y est. Un poteau ou un banc : il le contourne.
func aller_vers(point: Vector3, pres := 0.6) -> bool:
	var vers := point - _heros.global_position
	vers.y = 0.0
	if vers.length() <= pres:
		tenir("avancer", false)
		return true
	var sens := vers.normalized()
	for angle: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
		var essai := sens.rotated(Vector3.UP, angle)
		if _libre(_heros.global_position + essai * minf(1.3, vers.length())):
			sens = essai
			break
	_tourner(atan2(sens.x, sens.z))
	tenir("avancer", true)
	return false


func _libre(point: Vector3) -> bool:
	var ici: Vector3 = _lieu.to_local(point)
	return _lieu.fiche["nef"]["poteaux"].all(func(p: Array) -> bool:
		return Vector2(ici.x - p[0], ici.z - p[1]).length() > 0.9)


func _regarder(point: Vector3) -> void:
	var vers := point - _heros.global_position
	tenir("avancer", false)
	_tourner(atan2(vers.x, vers.z))


# Comme à la souris : le héros et la vue ensemble.
func _tourner(cap: float) -> void:
	_heros.cap = cap
	_heros.camera_rig.rotation.y = cap + PI
