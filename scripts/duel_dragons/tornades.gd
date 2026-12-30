extends Node3D
## =============================================================================
## tornades.gd — Les tornades du duel en vol contre Vorndrak
## =============================================================================
## Système « tornades_vorndrak », carte d'essai. Posé par duel_dragons.gd ; seul, il se
## prépare aussi sans le duel (preparer(), pour les tests).
## Cethiel vaincue, le héros prend son envol contre Vorndrak : plus de vol de combat sans
## fin. Il plane, perd de la hauteur, attaque en planant ; pour remonter, il rejoint une
## tornade (tornade.gd). Elles sont « nombre », chacune dans son secteur du disque autour du
## lac ; elles dérivent lentement, s'éteignent l'une après l'autre (jamais deux à la fois) et
## renaissent ailleurs dans leur secteur, le vent levé au sol d'abord. Vorndrak éteint celle
## qu'il traverse, sauf s'il en manque déjà une : d'où qu'on soit, à « garantie_m » au-dessus
## du sol et plus haut, une tornade reste à portée de vol plané (a_portee()).
## Au sol, ce n'est pas la mort : on en rejoint une à pied, exposé.
## Au journal (« [duel] ») : tornade annoncée, née, éteinte, entrée, sortie, hauteur gagnée,
## temps passé au sol. Réglages : bdd/data/tornades.json.

const Tornade := preload("res://scripts/duel_dragons/tornade.gd")
const CHEMIN := "res://scripts/bdd/data/tornades.json"
const SYSTEME := "tornades_vorndrak"

var reglages: Dictionary
var duel: Node                 # duel_dragons.gd, ou null (tests)
var tornades: Array[Node3D] = []
var hasard := RandomNumberGenerator.new()
## (Vector3) -> float : la hauteur du sol sous un point.
var sol: Callable
var joueurs: Array = []
## Vrai : elles sont là, le duel en vol a commencé.
var engage := false

var _repos := {}        # tornade -> secondes avant d'annoncer la suivante, dans son secteur
var _au_sol := {}       # joueur -> secondes au sol depuis son dernier vol
var _noter_ici: Callable


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


func _init() -> void:
	name = "Tornades"
	reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))


func _ready() -> void:
	top_level = true


## Sans duel : [param sol_sous] (Vector3) -> float, [param qui] : ceux qu'elles prennent.
func preparer(sol_sous: Callable, qui: Array, noter := Callable()) -> void:
	sol = sol_sous
	joueurs = qui
	_noter_ici = noter


## Le duel en vol commence : elles naissent toutes, chacune dans son secteur.
func commencer() -> void:
	if engage:
		return
	engage = true
	for i in int(reglages["nombre"]):
		var tornade := Tornade.new()
		tornade.name = "Tornade%d" % i
		tornade.reglages = reglages
		tornade.sol = sol
		tornade.joueurs = joueurs
		tornade.set_meta("secteur", i)
		add_child(tornade)
		tornade.nee.connect(func() -> void: _noter("tornade %d née en %s" % [i, _lieu(tornade.pied())]))
		tornade.eteinte.connect(func(pourquoi: String) -> void:
			_noter("tornade %d éteinte : %s" % [i, pourquoi])
			_repos[tornade] = float(reglages["repos_s"]))
		tornade.entree.connect(func(joueur: Node3D) -> void: _entrer(i, joueur))
		tornade.sortie.connect(func(_joueur: Node3D, montee: float) -> void:
			_noter("sortie de la tornade %d : %.0f m gagnés" % [i, montee]))
		tornades.append(tornade)
		_naitre(tornade, true)
	_noter("%d tornades autour du lac : le vol de combat n'a plus de fin, on plane et on remonte avec elles" % tornades.size())


## Vorndrak mort, ou l'essai fini : tout s'éteint, et qui était dedans repart en planant.
func arreter() -> void:
	if not engage:
		return
	engage = false
	for tornade in tornades:
		tornade.tout_lacher()
		tornade.queue_free()
	tornades.clear()
	_repos.clear()
	_noter("les tornades se défont")


func vives() -> Array:
	return tornades.filter(func(t: Node3D) -> bool: return t.vive())


## Celle qui porte [param joueur], ou null.
func qui_porte(joueur: Node3D) -> Node3D:
	for tornade in tornades:
		if tornade.porte(joueur):
			return tornade
	return null


## Ce qu'on parcourt à plat pour chaque mètre perdu, en planant pendant ce combat.
func finesse() -> float:
	var planeur: Dictionary = reglages["planeur"]
	return float(planeur["vitesse_descente"]) / maxf(float(planeur["chute_descente"]), 0.01)


## Vrai si, de [param point], une tornade vive s'atteint en planant.
func a_portee(point: Vector3) -> bool:
	var hauteur: float = point.y - _sol(point)
	for tornade in vives():
		var ecart: Vector3 = tornade.pied() - point
		if Vector2(ecart.x, ecart.z).length() - float(reglages["rayon_m"]) <= maxf(hauteur, 0.0) * finesse():
			return true
	return false


func _physics_process(delta: float) -> void:
	if duel != null:
		_suivre_le_duel()
	if not engage:
		return
	for tornade in tornades:
		if _repos.has(tornade):
			_repos[tornade] -= delta
			if _repos[tornade] <= 0.0:
				_repos.erase(tornade)
				_naitre(tornade, false)
			continue
		if tornade.vive():
			_deriver(tornade)
			# Elle a fait son temps : seulement si toutes les autres sont là.
			if tornade.temps >= tornade.vie_s:
				if vives().size() == tornades.size():
					tornade.eteindre("son temps est fini")
				else:
					tornade.vie_s += 2.0
	_vorndrak_traverse()
	_compter_le_sol(delta)


# Dans son secteur, à l'écart des autres ; [param tout_de_suite] : sans annonce au sol.
func _naitre(tornade: Node3D, tout_de_suite: bool) -> void:
	var secteur: int = tornade.get_meta("secteur")
	var ou := _place(secteur)
	tornade.vie_s = hasard.randf_range(float(reglages["vie_s"][0]), float(reglages["vie_s"][1]))
	# Les premières ne s'éteignent pas toutes ensemble.
	if tout_de_suite:
		tornade.vie_s *= 0.5 + 0.5 * float(secteur + 1) / float(reglages["nombre"])
	tornade.annoncer(ou)
	var cap := hasard.randf() * TAU
	tornade.vers = Vector3(sin(cap), 0.0, cos(cap)) * float(reglages["derive_m_s"])
	if tout_de_suite:
		tornade.temps = float(reglages["annonce_s"])
	else:
		_noter("le vent se lève au sol en %s : une tornade va naître" % _lieu(ou))


# Un point de son secteur, à « ecart_min_m » des autres quand c'est possible.
func _place(secteur: int) -> Vector3:
	var centre := _centre()
	var rayon := float(reglages["rayon_zone_m"])
	var part := TAU / float(reglages["nombre"])
	var meilleur := Vector3.ZERO
	var plus_loin := -1.0
	for essai in 12:
		var angle := (secteur + hasard.randf_range(0.2, 0.8)) * part
		var loin := rayon * sqrt(hasard.randf_range(0.15, 0.6))
		var point := centre + Vector3(sin(angle), 0.0, cos(angle)) * loin
		var proche := INF
		for autre in tornades:
			if autre.etat != Tornade.Etat.ETEINTE and autre.get_meta("secteur") != secteur:
				proche = minf(proche, Vector2(autre.pied().x - point.x, autre.pied().z - point.z).length())
		if proche >= float(reglages["ecart_min_m"]):
			meilleur = point
			break
		if proche > plus_loin:
			plus_loin = proche
			meilleur = point
	return Vector3(meilleur.x, _sol(meilleur), meilleur.z)


# Elle dérive ; au bord de son secteur ou du disque, elle repart vers son milieu.
func _deriver(tornade: Node3D) -> void:
	var centre := _centre()
	var rayon := float(reglages["rayon_zone_m"])
	var part := TAU / float(reglages["nombre"])
	var secteur: int = tornade.get_meta("secteur")
	var ecart: Vector3 = (tornade.pied() - centre) * Vector3(1, 0, 1)
	var angle := fposmod(atan2(ecart.x, ecart.z), TAU)
	var dedans := ecart.length() < rayon * 0.8 and ecart.length() > rayon * 0.3 \
		and angle > secteur * part and angle < (secteur + 1) * part
	if not dedans:
		var milieu := (secteur + 0.5) * part
		var but := centre + Vector3(sin(milieu), 0.0, cos(milieu)) * rayon * 0.55
		tornade.vers = ((but - tornade.pied()) * Vector3(1, 0, 1)).normalized() * float(reglages["derive_m_s"])


func _vorndrak_traverse() -> void:
	var corps: Node3D = duel.attaques._dragon.corps() if duel != null and is_instance_valid(duel.attaques) else null
	if corps != null:
		vorndrak_passe(corps.global_position)


## Vorndrak est en [param point] : s'il traverse une tornade vide, elle s'éteint, à moins
## qu'il n'en manque déjà une. Vrai s'il en a éteint une.
func vorndrak_passe(point: Vector3) -> bool:
	if not bool(reglages["vorndrak_eteint"]) or vives().size() < tornades.size():
		return false
	for tornade in vives():
		if tornade.dedans(point) and tornade.portes().is_empty():
			tornade.eteindre("Vorndrak la traverse")
			return true
	return false


func _entrer(i: int, joueur: Node3D) -> void:
	var au_sol: float = _au_sol.get(joueur, 0.0)
	_noter("entrée dans la tornade %d en %s, à %.0f m du sol%s" % [i, _lieu(joueur.global_position),
		joueur.global_position.y - _sol(joueur.global_position),
		", après %.0f s au sol" % au_sol if au_sol > 0.5 else ""])
	_au_sol[joueur] = 0.0


# Au sol, ni en vol ni emporté : le temps compte.
func _compter_le_sol(delta: float) -> void:
	for joueur: Node3D in joueurs:
		if not is_instance_valid(joueur):
			continue
		var vol := joueur.get_node_or_null("VolPlane")
		if (vol == null or not vol.actif()) and qui_porte(joueur) == null and joueur.is_on_floor():
			if _au_sol.get(joueur, 0.0) == 0.0:
				_noter("au sol : il faut rejoindre une tornade à pied")
			_au_sol[joueur] = _au_sol.get(joueur, 0.0) + delta


# --- Avec le duel ----------------------------------------------------------------------

# Cethiel vaincue et le héros envolé contre Vorndrak : elles naissent. Vorndrak mort, ou le
# combat fini : elles se défont.
func _suivre_le_duel() -> void:
	var vorndrak: Variant = duel.combat.cible
	var vif: bool = is_instance_valid(vorndrak) and vorndrak.est_vivant() \
		and duel.combat.situation == duel.combat.Situation.VIVANT
	if not engage:
		var vol: Node = duel.joueur.get_node_or_null("VolPlane")
		if vif and duel._cethiel_vaincue() and vol != null and vol.en_vol_de_combat():
			var attaques: Node = duel.attaques
			# Le sol sous les îles, jamais leur dessus (dragon_attaques.gd).
			preparer(func(p: Vector3) -> float: return attaques._hauteur_du_sol(p.x, p.z), [duel.joueur], duel.noter)
			commencer()
	elif not vif or not duel._cethiel_vaincue():
		arreter()


## Le héros est en l'air, en vol ou emporté : ses coups valent « en_vol_fois ».
func en_l_air(joueur: Node3D) -> bool:
	var vol := joueur.get_node_or_null("VolPlane")
	return qui_porte(joueur) != null or vol != null and vol.actif()


# --- Outils ----------------------------------------------------------------------------

func _centre() -> Vector3:
	var c: Array = reglages["centre"]
	return Vector3(float(c[0]), float(c[1]), float(c[2]))


func _sol(point: Vector3) -> float:
	return sol.call(point) if sol.is_valid() else 0.0


func _lieu(point: Vector3) -> String:
	var debug := get_node_or_null("/root/Debug")
	return debug.lieu(point) if debug != null else "%.0f, %.0f" % [point.x, point.z]


func _noter(message: String) -> void:
	if _noter_ici.is_valid():
		_noter_ici.call(message)
	else:
		var debug := get_node_or_null("/root/Debug")
		if debug != null:
			debug.noter("duel", message)
