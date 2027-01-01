extends RefCounted
## =============================================================================
## pilote.gd — Il joue le grand siège à la place du joueur, pour les tests
## =============================================================================
## Il va au danger le plus pressant, à la vitesse du héros, par les vrais chemins, et travaille
## par les vrais clics. Deux façons de se battre :
##   tient > 0 : chaque ennemi tombe après ce temps, et lui ne meurt pas. Cela vérifie le
##               déroulement, les trajets et les temps, pas la difficulté.
##   tient = 0 : il se bat pour de vrai, avec les sorts de sa barre, encaisse et peut mourir.
##               Ce qui sépare un habile d'un maladroit : reaction_s, esquive, pause_s, hesite_s,
##               prudence, tire.
## Quand le roi appelle son cheval, il va à celui qui l'attend, dirige vers les morts qui passent à
## portée et frappe de la selle ; encerclé ou à pied, il se bat autour du roi (derniere_charge.gd).

const Mission := preload("res://scripts/mission.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const VITESSE := 10.0
const CONTACT := 2.6         # m : à portée d'épée
const DANGER := 3.4          # m : le coup de celui-là peut porter
const LARGE := 8.0           # m : le plus grand coup annoncé va moins loin
const DE_LOIN := Vector2(6.0, 18.0)  # m : assez loin pour préparer un sort, assez près pour toucher
const DE_PRES := ["coup_puissant", "lancer_poignards"]
const A_PREPARER := ["foudre", "boule_de_feu"]
const POTION := "potion_vie"
const SOUFFLER_S := 5.0      # sans potion, il ne se cache pas plus longtemps : un poste tombe en 20 s
const REFUGES := [Vector3(0, 0.05, 30), Vector3(14, 7.05, 66), Vector3(-6, 7.05, 60), Vector3(30, 9.05, 0.8), Vector3(-30, 9.05, 0.8)]

var tient := 0.0
## Le numéro du seul poste qu'il garde ; -1 : il va partout.
var seulement := -1
## Combien de préparatifs il fait pendant l'attente.
var prepare := 3
## Secondes entre le geste d'un ennemi et sa réponse.
var reaction_s := 0.22
## Part des coups qu'il voit venir à temps.
var esquive := 0.9
## Secondes perdues entre deux attaques.
var pause_s := 0.12
## Secondes d'arrêt chaque fois qu'il change d'idée.
var hesite_s := 0.3
## Part de vie sous laquelle il boit une potion ou, s'il ne peut pas, décroche un instant.
var prudence := 0.35
## Il prépare un sort sur ceux qui arrivent.
var tire := true
## Il porte une arme à distance : il tire d'où il est, sans aller au contact.
var de_loin := false
## À la dernière charge : secondes en selle, et coups partis de la selle.
var en_selle_s := 0.0
var coups_en_selle := 0

var morts := 0
var coups_leves := 0
## Secondes passées à portée d'un ennemi : coups_leves par minute de contact dit si l'on est pressé.
var contact_s := 0.0
var potions_bues := 0
## Les coups reçus : combien, et leur total en parts de vie.
var blessures := 0
var part_perdue := 0.0
## Combien de fois chaque sort est vraiment parti : un pilote qui frappe dans le vide se voit.
var partis := {}

var _nuit: Node3D
var _heros: CharacterBody3D
var _combat: Node
var _hasard := RandomNumberGenerator.new()
var _chemin := PackedVector3Array()
var _chemin_vers := Vector3.INF
var _coups := {}            # ennemi -> secondes sous l'épée (tient > 0)
var _vus := {}              # ennemi -> {dans, pare} : le coup qu'il est en train de lever
var _attend := 0.0
var _pense := 0.0
var _idee := ""
var _souffle := 0.0           # > 0 : il décroche encore ce temps ; < 0 : il ne peut pas encore recommencer
var _mort := false


func _init(nuit: Node3D, heros: CharacterBody3D, graine := 1) -> void:
	_nuit = nuit
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_hasard.seed = graine
	(heros.get_node("StatsVitales") as StatsVitales).blesse.connect(func(pris: int) -> void:
		blessures += 1
		part_perdue += float(pris) / _personnage().obtenir_pv_max())


func poser(ou: Vector3) -> void:
	_heros.global_position = ou
	_heros.velocity = Vector3.ZERO
	_oublier_le_chemin()


## Une image de jeu.
func jouer(delta: float) -> void:
	if tient > 0.0:
		_personnage().restaurer_tout()
	elif _a_terre():
		_descendu()
		return
	if _avec_le_roi(delta):
		return
	var travaille: bool = _nuit.effort.occupe()
	if tient > 0.0 and travaille:
		return
	if travaille and _menaces(DANGER).is_empty():
		return  # menacé, il lâche tout et se bat
	if not _nuit.attente() and (_abattre(delta) if tient > 0.0 else _se_battre(delta)):
		return
	_pense -= delta
	var idee := _choisir()
	if idee[0] != _idee:
		_idee = idee[0]
		_pense = hesite_s if tient == 0.0 else 0.0
	if _pense <= 0.0 and idee[1].is_valid():
		idee[1].call(delta)


func _personnage() -> Personnage:
	return _heros.get_node("/root/Joueur").personnage


func _a_terre() -> bool:
	var vivant: bool = _personnage().est_vivant() and not _combat._en_mort()
	if not vivant and not _mort:
		morts += 1
		_nuit.noter("le héros meurt, %d ennemi(s) sur lui, en train de faire : %s" % [_menaces(DANGER).size(), _idee])
	if vivant and _mort:
		_oublier_le_chemin()
		_vus.clear()
	_mort = not vivant
	return _mort


# --- La dernière charge -----------------------------------------------------------------------

func _charge_du_roi() -> Node:
	return _nuit.get_node_or_null("DerniereCharge")


# Vrai s'il est en selle, ou en chemin vers son cheval ou vers le roi.
func _avec_le_roi(delta: float) -> bool:
	var d := _charge_du_roi()
	if d == null or d.cheval == null or d.phase >= d.Phase.ENCERCLES:
		_descendu()
		return false
	if d.cheval.en_selle:
		_heros.set_physics_process(true)  # c'est le cheval qui le porte
		en_selle_s += delta
		_attend = maxf(_attend - delta, 0.0)
		var proches := _menaces(16.0).filter(func(e: Node3D) -> bool: return e.global_position.y < 3.0)
		proches.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _distance(a) < _distance(b))
		if d.phase != d.Phase.TRAVERSE or proches.is_empty() or _distance(d._roi) > 18.0:
			Input.action_release("avancer")
			return true
		var vers: Vector3 = (proches[0].global_position - _heros.global_position) * Vector3(1, 0, 1)
		# Il passe à côté, à longueur de bras ; à l'arc, il reste derrière le roi et tire.
		if de_loin:
			Input.action_release("avancer")
		else:
			_heros.cap = atan2(vers.x, vers.z) + 0.25
			Input.action_press("avancer")
		_heros.get_node("Ciblage").choisir(proches[0])
		if _attend <= 0.0 and (de_loin or vers.length() < 4.0) and not _combat.en_action() and _lancer(DE_PRES):
			coups_en_selle += 1
		return true
	_descendu()
	if not _menaces(DANGER).is_empty():
		return false
	if d.cheval.libre:
		aller(d.cheval.global_position, delta, 1.0)
		return true
	return false


func _descendu() -> void:
	if Input.is_action_pressed("avancer"):
		Input.action_release("avancer")
	if _heros.is_physics_processing():
		_heros.set_physics_process(false)
		_oublier_le_chemin()


# Encerclé, il n'y a plus de cour haute où reculer : il reste près du roi.
func _autour_du_roi() -> Vector3:
	var d := _charge_du_roi()
	return d.centre() if d != null and d.phase in [d.Phase.ENCERCLES, d.Phase.COR] else Vector3.INF


# --- Où aller --------------------------------------------------------------------------

# Ce qui presse le plus : [son nom, ce qu'il faut faire].
func _choisir() -> Array:
	if _nuit.attente():
		if _nuit.preparatifs.faits.size() < prepare:
			for nom: String in ["pierres", "etayer", "signal"]:
				if not _nuit.preparatifs.fait(nom):
					return [nom, _cliquer_pour.bind(nom)]
		return ["attendre", _y_aller.bind(Vector3(4.0, 9.05, 0.8), 0.7)]
	var but := _le_plus_pres()
	if but != null:
		return ["au contact", _y_aller.bind(but.global_position, 2.0)]
	if _autour_du_roi() != Vector3.INF:
		return ["près du roi", _y_aller.bind(_autour_du_roi(), 4.0)]
	if _nuit.acte >= _nuit.Acte.MINE:
		return ["cour haute", _y_aller.bind(Vector3(-6.0, 7.05, 60.0), 0.7)]
	var a_terre := _homme_a_relever()
	if a_terre != null:
		return ["relever", _cliquer.bind(a_terre, 2.0)]
	if seulement >= 0:
		return ["son poste", _garder.bind(_nuit.postes[seulement])]
	if _nuit.belier.frappe() and _nuit.preparatifs.pierres() > 0:
		return ["les pierres", _cliquer.bind(_nuit.preparatifs, 1.2)]
	for poste: Node3D in _nuit.postes:
		if poste.echelle == poste.Echelle.POSEE:
			return [str("échelle ", poste.rang), _garder.bind(poste)]
	for poste: Node3D in _nuit.postes:
		if poste.est_pris:
			return [str("feu ", poste.rang), _cliquer.bind(poste.get_node("Brasero"), 1.2)]
	if _nuit.belier.frappe() and _nuit.porte.etais < 2:
		return ["étayer", _cliquer.bind(_nuit.porte, 1.2)]
	for poste: Node3D in _nuit.postes:
		if poste.echelle != poste.Echelle.ABSENTE:
			return [str("échelle ", poste.rang), _garder.bind(poste)]
	return ["rien", Callable()]


# Un ennemi dans la place : le plus près. Après le mur, seulement ceux de la cour haute.
func _le_plus_pres() -> Node3D:
	var but: Node3D = null
	for ennemi: Node3D in _nuit.vivants():
		if not ennemi.is_physics_processing() or ennemi == _nuit.belier.brute and _nuit.acte < _nuit.Acte.MINE:
			continue
		if _nuit.acte >= _nuit.Acte.MINE and ennemi.global_position.z < 47.0 and _autour_du_roi() == Vector3.INF:
			continue
		if seulement >= 0 and _nuit.acte < _nuit.Acte.MINE and ennemi.global_position.distance_to(_nuit.postes[seulement].global_position) > 8.0:
			continue
		if but == null or _distance(ennemi) < _distance(but):
			but = ennemi
	return but


# Un des nôtres, à terre, à un poste qu'il garde. Sans défenseurs (nuit.gd), personne.
func _homme_a_relever() -> Node3D:
	var choisi: Node3D = null
	for homme: Node3D in (_nuit.defenseurs if "defenseurs" in _nuit else []):
		if homme._peut_se_relever() and (seulement < 0 or homme.poste == _nuit.postes[seulement]):
			if choisi == null or _distance(homme) < _distance(choisi):
				choisi = homme
	return choisi


func _distance(autre: Node3D) -> float:
	return autre.global_position.distance_to(_heros.global_position)


func _oublier_le_chemin() -> void:
	_chemin.clear()
	_chemin_vers = Vector3.INF


## Un pas vers ce point, à la vitesse du héros. Vrai s'il y est.
func aller(ou: Vector3, delta: float, pres := 0.7) -> bool:
	if _heros.global_position.distance_to(ou) <= pres:
		return true
	if _chemin.is_empty() or _chemin_vers.distance_to(ou) > 0.8:
		_chemin = Navigation.pour(_nuit).chemin(_heros.global_position, ou)
		_chemin_vers = ou
	var reste := VITESSE * delta
	while reste > 0.0 and not _chemin.is_empty():
		var vers := _chemin[0] - _heros.global_position
		if vers.length() <= reste:
			reste -= vers.length()
			_heros.global_position = _chemin[0]
			_chemin.remove_at(0)
		else:
			_heros.global_position += vers.normalized() * reste
			reste = 0.0
	return _chemin.is_empty()


func _y_aller(delta: float, ou: Vector3, pres: float) -> void:
	aller(ou, delta, pres)


func _garder(delta: float, poste: Node3D) -> void:
	if aller(poste.global_position + Vector3(0, 0.05, 0.2), delta) and poste.renversable():
		_cliquer(delta, poste, 3.0)


func _cliquer(delta: float, objet: Node, pres: float) -> void:
	for zone in objet.find_children("ZoneACliquer", "", true, false):
		if zone.texte.call() != "":
			if aller(Navigation.pour(_nuit).au_plus_pres(zone.global_position), delta, pres):
				zone.clic_droit()
			return


func _cliquer_pour(delta: float, nom: String) -> void:
	var p: Array = _nuit.reglages["preparatifs"][nom]["ou"]
	var ou := Vector3(p[0], p[1], p[2])
	# La zone du préparatif (preparatifs.gd, « preparatif ») : celle des étais est sur la porte.
	for zone in _nuit.find_children("ZoneACliquer", "", true, false):
		if zone.get_meta("preparatif", "") == nom and zone.texte.call() != "":
			if aller(Navigation.pour(_nuit).au_plus_pres(ou), delta, 1.6):
				zone.clic_droit()
			return


# --- Se battre -------------------------------------------------------------------------

func _menaces(rayon: float) -> Array:
	return _nuit.vivants().filter(func(e: Node3D) -> bool: return e.is_physics_processing() and _distance(e) < rayon)


# Sans danger : celui qui est à portée tombe après tant de secondes.
func _abattre(delta: float) -> bool:
	var proches := _menaces(3.2)
	if proches.is_empty():
		return false
	var ennemi: Node3D = proches[0]
	var gros := 3.0 if ennemi == _nuit.belier.brute else (9.0 if ennemi == _nuit.suite.seigneur else 1.0)
	_coups[ennemi] = _coups.get(ennemi, 0.0) + delta
	if _coups[ennemi] >= tient * gros:
		Mission.blesser(ennemi, 100000000, "pilote", "essai sans danger")
	return true


# Pour de vrai : il pare ce qu'il voit venir, frappe entre deux, boit ou décroche s'il est trop blessé.
func _se_battre(delta: float) -> bool:
	_attend = maxf(_attend - delta, 0.0)
	if _souffle > 0.0 and _souffle <= delta:
		_souffle = -2.0 * SOUFFLER_S  # il y retourne, blessé ou pas
	_souffle = move_toward(_souffle, 0.0, delta)
	var part := float(_personnage().obtenir_pv()) / _personnage().obtenir_pv_max()
	if part < prudence and not _boire() and _souffle == 0.0:
		_souffle = SOUFFLER_S
	if _souffle > 0.0:
		_lacher()
		aller(_refuge(), delta)
		return true
	var proches := _menaces(DANGER)
	# Un grand coup annoncé porte plus loin : tant qu'il est levé, on n'est pas à l'abri à trois mètres.
	var leves := _menaces(LARGE).filter(func(e: Node3D) -> bool: return _portee_du_coup(e) > 0.0)
	for ennemi: Node3D in leves:
		if not ennemi in proches and _distance(ennemi) < _portee_du_coup(ennemi):
			proches.append(ennemi)
	if de_loin and proches.is_empty() and _tirer_d_ici():
		return true
	if proches.is_empty():
		# Sorti du cercle, il attend que le coup tombe au lieu d'y retourner.
		return _viser_de_loin() or leves.any(func(e: Node3D) -> bool: return _distance(e) < _portee_du_coup(e) + 1.5)
	contact_s += delta
	if _parer(proches, delta):
		return true
	proches.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _distance(a) < _distance(b))
	var cible: Node3D = proches[0]
	var vers := _regarder(cible)
	if vers.length() > CONTACT:
		_heros.global_position += vers.normalized() * minf(VITESSE * delta, vers.length() - 1.4)
	elif _attend <= 0.0 and not _combat.en_action():
		_lancer(DE_PRES)
	return true


# Jusqu'où va le grand coup que cet ennemi annonce, avec un pas de marge ; 0 : il n'en lève pas.
func _portee_du_coup(ennemi: Node3D) -> float:
	var geste := ennemi.get_node_or_null("CoupAnnonce")
	if geste == null or geste.annonce <= 0.0:
		return 0.0
	return float(geste.fiche["devant_m"]) + float(geste.fiche["rayon_m"]) + 0.4


# Une arme à distance : il tire sur le plus proche, sans bouger.
func _tirer_d_ici() -> bool:
	if _attend > 0.0 or _combat.en_action():
		return false
	var vus := _menaces(DE_LOIN.y)
	if vus.is_empty():
		return false
	vus.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _distance(a) < _distance(b))
	_regarder(vus[0])
	return _lancer(DE_PRES)


# Personne au contact : il prépare un sort sur le premier qui arrive, sans bouger.
func _viser_de_loin() -> bool:
	if _combat.incante():
		return true
	if not tire or _attend > 0.0 or _combat.en_action():
		return false
	var arrive := _menaces(DE_LOIN.y).filter(func(e: Node3D) -> bool: return _distance(e) > DE_LOIN.x)
	if arrive.is_empty():
		return false
	arrive.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _distance(a) < _distance(b))
	_regarder(arrive[0])
	return _lancer(A_PREPARER)


func _regarder(cible: Node3D) -> Vector3:
	_heros.get_node("Ciblage").choisir(cible)
	var vers := (cible.global_position - _heros.global_position) * Vector3(1, 0, 1)
	_combat.regarder(vers.normalized() if vers.length() > 0.05 else Vector3.FORWARD)
	return vers


func _lancer(sorts: Array) -> bool:
	for sort: String in sorts:
		if _combat.recharge_restante(sort) == 0.0 and _combat.lancer(sort):
			partis[sort] = partis.get(sort, 0) + 1
			_attend = pause_s
			return true
	return false


# Bouger coupe un sort qu'on prépare : pas de triche, il le perd.
func _lacher() -> void:
	if _combat.incante():
		_combat.interrompre()


# Les règles de butin_joueur.gd : une potion à la fois, et une attente entre deux.
func _boire() -> bool:
	var joueur: Node = _heros.get_node("/root/Joueur")
	var potion := Catalogue.obtenir_objet(POTION)
	if joueur.attente_de(potion).x > 0.0 or not joueur.inventaire.possede(POTION):
		return false
	joueur.commencer_l_attente(potion)
	joueur.inventaire.retirer(POTION)
	_personnage().modifier_pv(_personnage().effet_de_potion(potion).x)
	potions_bues += 1
	return true


# Un ennemi lève son arme : il le voit à temps, ou pas. S'il le voit, il fait un pas hors de
# portée ; pris entre deux, ou dos au mur, il lève son bouclier.
func _parer(proches: Array, delta: float) -> bool:
	var fuite := Vector3.ZERO
	var presses := 0
	for ennemi: Node3D in proches:
		var geste := ennemi.get_node_or_null("CoupAnnonce")
		if not (ennemi._impact_dans >= 0.0 or geste != null and geste.annonce > 0.0):
			_vus.erase(ennemi)
			continue
		if not _vus.has(ennemi):
			coups_leves += 1
			_vus[ennemi] = {"dans": reaction_s, "pare": _hasard.randf() < esquive}
		_vus[ennemi]["dans"] -= delta
		if _vus[ennemi]["pare"] and _vus[ennemi]["dans"] <= 0.0:
			presses += 1
			fuite += (_heros.global_position - ennemi.global_position) * Vector3(1, 0, 1)
	if presses == 0:
		return false
	_lacher()
	if _combat.bouclier_leve() or presses > 1 and _lancer(["blocage"]):
		return true
	var ou := _heros.global_position + fuite.normalized() * VITESSE * delta
	var libre: Vector3 = Navigation.pour(_nuit).au_plus_pres(ou)
	if fuite.length() > 0.01 and libre.distance_to(ou) < 0.6:
		_heros.global_position = Vector3(ou.x, libre.y, ou.z)
	else:
		_lancer(["blocage"])
	_oublier_le_chemin()
	return true


# Là où personne n'est, et pas trop loin.
func _refuge() -> Vector3:
	if _autour_du_roi() != Vector3.INF:
		return _autour_du_roi() + Vector3(1.5, 0.0, 1.5)
	var meilleur: Vector3 = REFUGES[1]
	var note := -INF
	for ou: Vector3 in REFUGES:
		if _nuit.suite.mur_tombe and (ou.y < 5.0 or ou.y > 8.0):
			continue
		var pres := 60.0
		for ennemi: Node3D in _nuit.vivants():
			pres = minf(pres, ennemi.global_position.distance_to(ou))
		pres -= _heros.global_position.distance_to(ou) * 0.3
		if pres > note:
			note = pres
			meilleur = ou
	return meilleur
