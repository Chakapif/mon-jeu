extends RefCounted
## =============================================================================
## pilote_tumulus.gd — Un voleur appliqué, pour les tests et les images du tumulus
## =============================================================================
## Il joue avec les vraies touches et les vraies capacités, et ne sait que ce qu'un joueur
## voit : la zone annoncée, la couronne, l'arme plantée du roi. Son idée : poser la couronne
## sur un tombeau, laisser le roi l'écraser, et frapper pendant que son arme est prise. Sa
## garde levée, il tient les gardes à distance en attendant. Plus de tombeau : il jette la
## couronne derrière le roi, qui lui tourne le dos.
##   var pilote := Pilote.new(heros, tumulus)
##   pilote.maladresse = 0.5     part des coups annoncés qu'il voit trop tard
##   pilote.jouer()              à chaque image physique
##   pilote.lacher_tout()        à la fin

const Porteur := preload("res://scripts/lieux/porteur.gd")
const Roi := preload("res://scripts/lieux/tumulus/roi.gd")
const MARGE_M := 0.7
const AU_CONTACT_M := 1.9
const PARE_A_S := 0.45      # avant l'impact
const EN_RETARD_S := 0.18   # un maladroit réagit quand il ne reste plus que cela
const ATTAQUES := ["foudre", "coup_puissant", "lancer_poignards"]

var maladresse := 0.0
var tirage := RandomNumberGenerator.new()

var _heros: CharacterBody3D
var _combat: Node
var _lieu: Node3D
var _porteur: Node
var _touches := {}
var _vu := {}            # danger -> [lequel, vu trop tard]
var _jetee := false      # il vient de lancer la couronne derrière le roi


func _init(heros: CharacterBody3D, lieu: Node3D) -> void:
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_lieu = lieu
	_porteur = Porteur.de(heros)
	tirage.seed = 1


func jouer() -> void:
	if not _combat.est_vivant() or _lieu.etape == "ouvert":
		lacher_tout()
		return
	var roi: Node = _lieu.cerveau
	if not _lieu.engage:
		_prendre_la_couronne()
		return
	var ouvert: bool = roi.a_decouvert() or roi.temps == Roi.Temps.COINCE and roi.acte == 1
	var cible: Node3D = _lieu.roi if ouvert else _la_cible(roi)
	_heros.get_node("Ciblage").choisir(cible)
	if _esquiver(roi):
		return
	if ouvert:
		_frapper(cible)
	elif _porteur.porte() != null:
		_appater()
	elif not roi.coiffe and _lieu.couronne.libre() and _lieu.couronne.prenable \
			and _lieu.tombeau_sous(_lieu.couronne) == null and not _il_y_va(roi):
		_prendre_la_couronne()
	else:
		_frapper(cible)  # il a sa couronne, ou il va vers elle et nous tourne le dos


# Protégé par sa garde, le roi ne sent rien : un garde à portée passe avant lui.
func _la_cible(roi: Node) -> Node3D:
	if roi.acte != 2:
		return _lieu.roi
	var pres: Node3D = _lieu.roi
	var loin := 7.0
	for garde: Node3D in _heros.get_tree().get_nodes_in_group(Roi.GARDES):
		var ici := garde.global_position.distance_to(_heros.global_position)
		if garde.est_vivant() and ici < loin:
			loin = ici
			pres = garde
	return pres


# Le roi court après la couronne jetée : son dos vaut mieux qu'elle.
func _il_y_va(roi: Node) -> bool:
	return roi.acte == 3 and _jetee and roi.temps in [Roi.Temps.CHERCHE, Roi.Temps.RAMASSE]


func _prendre_la_couronne() -> void:
	_jetee = false
	if aller_vers(_lieu.couronne.global_position, 2.0):
		_lieu.couronne.zone.clic_droit()


# --- Éviter --------------------------------------------------------------------------------

# Tout ce qui s'annonce : le roi, la voûte, les gardes.
func _dangers(roi: Node) -> Array:
	var tous := [roi, roi.voute]
	for garde: Node3D in _heros.get_tree().get_nodes_in_group(Roi.GARDES):
		if garde.est_vivant():
			tous.append(garde.get_node("CoupDeGarde"))
	return tous


# Vrai s'il ne pense qu'à cela.
func _esquiver(roi: Node) -> bool:
	var vus := []
	var reste := INF
	for danger: Node in _dangers(roi):
		var dans: float = danger.tombe_dans()
		if dans == INF:
			_vu.erase(danger)
			continue
		var lequel: int = danger.tombees if danger == roi.voute else 0
		if not _vu.has(danger) or _vu[danger][0] != lequel:
			_vu[danger] = [lequel, tirage.randf() < maladresse]
		if not _vu[danger][1] or dans <= EN_RETARD_S:
			vus.append(danger)
			reste = minf(reste, dans)
	if vus.is_empty():
		return false
	if roi in vus and roi.se_pare():
		if roi.tombe_dans() <= PARE_A_S and not _combat.bouclier_leve() and _porteur.porte() == null \
				and _combat.recharge_restante("blocage") <= 0.0:
			tenir("avancer", false)
			_combat.lancer("blocage")
		if _combat.bouclier_leve():
			tenir("avancer", false)
			return true
	if not _dessous(vus, _heros.global_position):
		return false
	aller_vers(_heros.global_position + _sortie(vus) * 4.0)
	if reste < 0.35:
		_combat.lancer("dash")
	return true


func _dessous(vus: Array, point: Vector3) -> bool:
	for sens: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		if vus.any(func(d: Node) -> bool: return d.touche(point + sens * MARGE_M)):
			return true
	return false


# La direction où il est le plus vite dehors, sans finir dans le mur ni sur un tombeau.
func _sortie(vus: Array) -> Vector3:
	var choix: Vector3 = _heros.devant()
	var mieux := INF
	# Déjà contre le trône ou un tombeau : ses premiers pas l'en sortent.
	var libre_des := 1 if _praticable(_heros.global_position) else 4
	for i in 16:
		var sens := Vector3.BACK.rotated(Vector3.UP, i * TAU / 16.0)
		for pas in range(1, 14):
			var la: Vector3 = _heros.global_position + sens * (pas * 0.5)
			if not _praticable(la):
				if pas >= libre_des:
					break
				continue
			if not _dessous(vus, la):
				if pas < mieux:
					mieux = pas
					choix = sens
				break
	return choix


func _praticable(point: Vector3) -> bool:
	var ici: Vector3 = _lieu.to_local(point)
	if Vector2(ici.x, ici.z).length() > float(_lieu.fiche["butte"]["salle_m"]) - 1.2 or ici.z < -5.6 and absf(ici.x) < 1.6:
		return false
	return _lieu.tombeaux.all(func(t: Node3D) -> bool:
		return Vector2(t.global_position.x - point.x, t.global_position.z - point.z).length() > 1.7)


# --- Attaquer ------------------------------------------------------------------------------

# La couronne en main : jusqu'au tombeau entier le plus proche.
func _appater() -> void:
	var entiers: Array = _lieu.tombeaux.filter(func(t: Node3D) -> bool: return t.tient())
	if entiers.is_empty():
		_jeter_derriere_lui()
		return
	# Le roi épargne la tombe d'un garde debout : le coucher d'abord.
	entiers = entiers.filter(func(t: Node3D) -> bool: return not t.garde_debout())
	if entiers.is_empty():
		_frapper(_la_cible(_lieu.cerveau))
		return
	entiers.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_to(_heros.global_position) < b.global_position.distance_to(_heros.global_position))
	if aller_vers(entiers[0].global_position, 2.3):
		var support: Node = _porteur.support_a_portee()
		if support != null:
			support.recevoir(_porteur.porte())


# Plus de tombeau : il la lance par-dessus le roi, qui se retourne pour aller la chercher.
func _jeter_derriere_lui() -> void:
	var vers: Vector3 = _lieu.roi.global_position - _heros.global_position
	vers.y = 0.0
	if vers.length() > 4.0:
		aller_vers(_lieu.roi.global_position, 3.6)
		return
	tenir("avancer", false)
	_regarder(_lieu.roi.global_position)
	if _combat.lancer("blocage"):
		_jetee = true


func _frapper(cible: Node3D) -> void:
	if aller_vers(cible.global_position, AU_CONTACT_M):
		_regarder(cible.global_position)
	for id: String in ATTAQUES:
		if _combat.recharge_restante(id) <= 0.0 and not _combat.en_action():
			# La foudre s'incante à l'arrêt : seulement si l'arme du roi est prise.
			if id == "foudre" and (_lieu.cerveau.temps != Roi.Temps.COINCE or _touches.get("avancer", false)):
				continue
			if _combat.lancer(id):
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


## Court vers [param point] ; vrai quand il y est. Un tombeau en travers : il le contourne.
func aller_vers(point: Vector3, pres := 0.6) -> bool:
	var vers := point - _heros.global_position
	vers.y = 0.0
	if vers.length() <= pres:
		tenir("avancer", false)
		return true
	var sens := vers.normalized()
	if vers.length() > 2.6 and _dans_la_salle():
		for angle: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
			var essai := sens.rotated(Vector3.UP, angle)
			if _praticable(_heros.global_position + essai * 1.4):
				sens = essai
				break
	_heros.cap = atan2(sens.x, sens.z)
	tenir("avancer", true)
	return false


func _dans_la_salle() -> bool:
	var ici: Vector3 = _lieu.to_local(_heros.global_position)
	return Vector2(ici.x, ici.z).length() < float(_lieu.fiche["butte"]["salle_m"]) - 1.3


func _regarder(point: Vector3) -> void:
	var vers := point - _heros.global_position
	_heros.cap = atan2(vers.x, vers.z)
