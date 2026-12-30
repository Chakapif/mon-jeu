extends Node
## =============================================================================
## coup_de_garde.gd — Un garde a son coup à lui, annoncé par le sol, qui s'esquive
## =============================================================================
## Posé sur un ennemi ordinaire (« gestes » d'ennemi.gd). Le reste du temps, il se bat comme
## les autres. Ses réglages disent la forme et ce qu'elle fait :
##   "forme": "bande"   tout droit ; "avance_m" : il traverse la bande en courant
##   "forme": "cone"    devant lui ; "souffle": true, ce qui brûle dans la main s'éteint
##   "forme": "rond"    là où se tenait sa cible
##   "sol_plat": sous un toit, l'annonce ne suit pas le relief : vu d'en haut, c'est le toit
##   "lueur": dans le noir, ses réglages (lueur_d_annonce.gd)
##   "fleche": vrai, une flèche file au-dessus de la bande quand le coup part
##
##     var coup := CoupDeGarde.new()
##     coup.preparer(ennemi, regles, lieu)
##     coup.a_touche.connect(func(heros: Node3D) -> void: ...)

signal annonce(quoi: String)
## Le coup est tombé. [param touches] : les héros qui étaient dedans.
signal tombe(touches: Array)
signal a_touche(heros: Node3D)

const CHOC := preload("res://scenes/effets_zone/choc.tscn")
const LueurDAnnonce := preload("res://scripts/lieux/lueur_d_annonce.gd")
const Fleche := preload("res://scripts/lieux/fleche.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")

enum Temps { ATTEND, ANNONCE, AVANCE, SOUFFLE }

var regles: Dictionary
## Facultatif : faux, il attend son tour. Deux coups ne s'annoncent pas ensemble.
var peut: Callable
var temps := Temps.ATTEND

var _ennemi: CharacterBody3D
var _lieu: Node3D
var _effet: Node3D
var _lueur: Node3D
var _depart := Vector3.ZERO
var _sens := Vector3.BACK
var _reste := 0.0
var _recharge := 0.0


func preparer(ennemi: CharacterBody3D, les_regles: Dictionary, lieu: Node3D) -> void:
	_ennemi = ennemi
	regles = les_regles
	_lieu = lieu
	_recharge = float(regles["premier_apres_s"])
	name = "CoupDeGarde"
	ennemi.add_child(self)
	ennemi.gestes.append(self)
	ennemi.mort.connect(annuler)


## Ce que le coup annoncé touchera : le même calcul que les dégâts.
func touche(point: Vector3) -> bool:
	if temps != Temps.ANNONCE and temps != Temps.AVANCE:
		return false
	var ecart := point - _depart
	var haut := absf(ecart.y)
	ecart.y = 0.0
	# Le dessin suit la pente : plus on est loin, plus le sol a pu monter ou descendre.
	if haut > 3.0 + 0.8 * ecart.length():
		return false
	match regles["forme"]:
		"bande":
			var loin := ecart.dot(_sens)
			return loin >= 0.0 and loin <= float(regles["longueur_m"]) \
				and (ecart - _sens * loin).length() <= float(regles["largeur_m"]) / 2.0
		"cone":
			return ecart.length() <= float(regles["longueur_m"]) \
				and (ecart.length() < 0.2 or rad_to_deg(_sens.angle_to(ecart)) <= float(regles["angle_deg"]) / 2.0)
	return ecart.length() <= float(regles["rayon_m"])


## Secondes avant le coup, INF s'il n'annonce rien.
func tombe_dans() -> float:
	return _reste if temps == Temps.ANNONCE else INF


## Appelé par ennemi.gd à chaque image. Vrai : ce coup l'occupe tout entier.
func tenir(delta: float) -> bool:
	_recharge = maxf(_recharge - delta, 0.0)
	if temps == Temps.ATTEND:
		return _recharge <= 0.0 and _commencer()
	_reste -= delta
	_ennemi.velocity = Vector3(0.0, 0.0 if _ennemi.is_on_floor() else _ennemi.velocity.y - _ennemi.gravite * delta, 0.0)
	match temps:
		Temps.ANNONCE:
			_effet.suivre(1.0 - maxf(_reste, 0.0) / float(regles["annonce_s"]))
			if _lueur != null:
				_lueur.suivre(1.0 - _reste / float(regles["annonce_s"]))
			if _reste <= 0.0:
				_frapper()
		Temps.AVANCE:
			var allure := float(regles["avance_m"]) / float(regles["avance_s"])
			_ennemi.velocity += _sens * allure
			if _reste <= 0.0:
				_souffler()
		Temps.SOUFFLE:
			if _reste <= 0.0:
				_ennemi.lecteur.speed_scale = 1.0
				temps = Temps.ATTEND
				_recharge = regles["recharge_s"]
	_ennemi.move_and_slide()
	return true


# Pour controles_ennemi.gd.
func tient() -> bool:
	return temps != Temps.ATTEND


## Sonné ou mort : le coup ne part pas.
func annuler() -> bool:
	if temps == Temps.ATTEND:
		return false
	if is_instance_valid(_effet):
		_effet.annuler()
	_effet = null
	_eteindre()
	_ennemi.lecteur.speed_scale = 1.0
	temps = Temps.ATTEND
	_recharge = regles["recharge_s"]
	return true


# Retiré de la carte en plein geste : son annonce part avec lui.
func _exit_tree() -> void:
	if is_instance_valid(_effet):
		_effet.queue_free()
	if is_instance_valid(_lueur):
		_lueur.queue_free()


func _commencer() -> bool:
	if _ennemi.etat != _ennemi.Etat.POURSUITE and _ennemi.etat != _ennemi.Etat.ATTAQUE:
		return false
	var heros: Node3D = _lieu.heros
	if heros == null or not _ennemi.is_on_floor() or peut.is_valid() and not peut.call():
		return false
	var vers := heros.global_position - _ennemi.global_position
	var haut := absf(vers.y)
	vers.y = 0.0
	if vers.length() > float(regles["part_a_m"]) or vers.length() < float(regles.get("pas_avant_m", 0.0)) or haut > 3.0:
		return false
	_sens = vers.normalized()
	_depart = _ennemi.global_position if regles["forme"] != "rond" else heros.global_position
	_reste = regles["annonce_s"]
	temps = Temps.ANNONCE
	_ennemi._regarder(_sens)
	_effet = CHOC.instantiate()
	_effet.boss = regles["matiere"]
	_effet.geste = "esquiver"
	_effet.forme = regles["trace"]
	if not regles.get("sol_plat", false):
		_effet.relief = _effet.relief_du_monde(_lieu)
	_lieu.add_child(_effet)
	var zone: Array
	match regles["forme"]:
		"bande": zone = _effet.bande(Vector3.ZERO, _sens, regles["largeur_m"], regles["longueur_m"])
		"cone": zone = _effet.cone(Vector3.ZERO, _sens, regles["angle_deg"], regles["longueur_m"])
		_: zone = _effet.rond(regles["rayon_m"])
	_effet.annoncer(Transform3D(Basis.IDENTITY, _depart), zone[0], zone[1], _ennemi.global_position)
	if regles.has("lueur"):
		var portee := float(regles.get("longueur_m", 0.0)) / 2.0
		_lueur = LueurDAnnonce.poser(_lieu, [_depart + _sens * portee], maxf(portee, float(regles.get("rayon_m", 0.0))), regles["lueur"], false)
	_ennemi._jouer(_ennemi.anim_attaque, true)
	_ennemi.lecteur.speed_scale = float(regles["impact_s"]) / float(regles["annonce_s"])
	get_node("/root/Sons").jouer("coup_annonce", _ennemi.global_position)
	get_node("/root/Debug").noter_attaque(_ennemi, regles["nom"], _reste + 0.3)
	annonce.emit(regles["nom"])
	return true


func _eteindre() -> void:
	if is_instance_valid(_lueur):
		_lueur.finir()
	_lueur = null


func _frapper() -> void:
	_effet.frapper()
	_effet = null
	_eteindre()
	if regles.get("fleche", false):
		_faire_filer_la_fleche()
	_ennemi.coup_donne.emit()
	get_node("/root/Sons").jouer("coup_annonce_impact", _depart)
	var rarete: String = _ennemi.rarete_de_reference()
	var touches := []
	for heros: Node3D in get_tree().get_nodes_in_group("joueur"):
		var combat := heros.get_node_or_null("CombatJoueur")
		if combat == null or not combat.est_vivant() or not touche(heros.global_position):
			continue
		touches.append(heros)
		var maximum: int = get_node("/root/Joueur").personnage.pv_max_sans_equipement()
		get_node("/root/Debug").annoncer_attaque(_ennemi, regles["nom"])
		combat.recevoir_degats(roundi(maximum * _ennemi.force * RegleDegats.avant_armure(float(regles["degats_part"]), rarete)),
			true, _ennemi.personnage.obtenir_nom())
		a_touche.emit(heros)
	tombe.emit(touches)
	if float(regles.get("avance_m", 0.0)) > 0.0:
		temps = Temps.AVANCE
		_reste = regles["avance_s"]
		_ennemi.lecteur.speed_scale = 1.0
		_ennemi._jouer(_ennemi.anim_poursuite, true)
	else:
		_souffler()


# Le sol s'ouvre sous elle : une image seulement, le coup est déjà compté.
func _faire_filer_la_fleche() -> void:
	var fleche := Fleche.creer()
	_lieu.add_child(fleche)
	fleche.global_position = _depart + Vector3.UP * 1.4 + _sens * 0.6
	fleche.global_basis = Basis.looking_at(_sens)
	var vol := fleche.create_tween()
	vol.tween_property(fleche, "global_position", _depart + Vector3.UP * 0.4 + _sens * float(regles["longueur_m"]), 0.2)
	vol.tween_callback(fleche.queue_free)


func _souffler() -> void:
	temps = Temps.SOUFFLE
	_reste = regles["repos_s"]
	_ennemi._jouer(_ennemi.anim_repos)
