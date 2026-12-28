extends "res://scripts/boss_final/foudre/phase.gd"
## =============================================================================
## phase_moities.gd — 2 : deux moitiés, une bleue et une violette
## =============================================================================
## La moitié de couleur contraire est attirée par le joueur : elle le suit. Celle
## de sa couleur s'éloigne et tire. Une parade échange donc leurs rôles. Entre les
## deux, une corde de foudre balaie l'arène, à sauter. Les contraires s'attirent :
## à moins de choc_m l'une de l'autre, il suffit de dasher pour qu'elles ne voient
## plus que l'autre et se percutent (fin de la phase).

enum Temps { SEPARATION, CORDE, CHASSE, CHOC }

const PLIS_S := 0.1
const Elementaire := preload("res://scripts/boss_final/foudre/elementaire.gd")

var temps := Temps.SEPARATION
var moities: Array = []
var point_du_choc := Vector3.ZERO

var _r: Dictionary = Formes.reglages()["phase_moities"]
var _reste := 0.0
var _corde: ImmediateMesh
var _matiere_corde: StandardMaterial3D
var _axe := Vector3.RIGHT     # la corde est tendue le long de cet axe
var _marche := Vector3.BACK   # et avance dans ce sens
var _avance := 0.0
var _passages := 0
var _departs: Array[Vector3] = []
var _plis: PackedVector3Array = []  # le zigzag de la corde
var _avant_plis := 0.0


func commencer(rappel: bool) -> void:
	_suite = _r["suite"]
	p.elementaire.montrer(false)
	p.perdre_de_vue()
	var centre: Vector3 = p.elementaire.global_position
	centre.y = p.arene.global_position.y
	for couleur: String in ["bleu", "violet"]:
		var moitie := Elementaire.new(couleur, 1)
		add_child(moitie)
		moitie.placer(centre)
		for joueur: Node3D in p.joueurs:
			moitie.add_collision_exception_with(joueur)
		moities.append(moitie)
	_corde = ImmediateMesh.new()
	_matiere_corde = Formes.lumineuse(Color(Formes.couleur("case"), 0.9))
	var trait_corde := Formes.maille(_corde, _matiere_corde)
	trait_corde.top_level = true
	add_child(trait_corde)
	for joueur: Node3D in p.joueurs:
		joueur.get_node("CombatJoueur").capacite_appliquee.connect(_sur_capacite)
	_reste = float(_r["separation_s"])
	_departs = [centre, centre]
	# Un examen raté : pas de corde, une collision suffit.
	_passages = 0 if rappel else int(_r["corde"]["passages"])


func ou_frapper(joueur: Node3D, secondes: float) -> Dictionary:
	return super(joueur, secondes) if temps in [Temps.CORDE, Temps.CHASSE] else {}


func ecart() -> float:
	return Formes.a_plat(moities[0].global_position, moities[1].global_position)


## Vrai quand un dash les ferait se percuter.
func pretes() -> bool:
	return temps == Temps.CHASSE and ecart() < float(_r["choc_m"])


func _physics_process(delta: float) -> void:
	_reste -= delta
	match temps:
		Temps.SEPARATION:
			_ecarter(1.0 - _reste / float(_r["separation_s"]), 6.0)
			if _reste <= 0.0:
				if _passages > 0:
					_tendre_la_corde()
				else:
					_chasser()
		Temps.CORDE:
			_balayer(delta)
		Temps.CHASSE:
			_suivre(delta)
			if _reste <= 0.0:
				p.expliquer("moities")
				_passages = int(_r["corde"]["passages"])
				_tendre_la_corde()
		Temps.CHOC:
			_percuter(1.0 - _reste / float(_r["choc_s"]))
	_dessiner_la_corde()


# --- La corde à sauter ------------------------------------------------------------

func _tendre_la_corde() -> void:
	temps = Temps.CORDE
	_reste = float(_r["corde"]["annonce_s"])
	_departs = [moities[0].global_position, moities[1].global_position]
	# Elle part du bord le plus loin du joueur : il a le temps de la voir venir.
	var proche: Node3D = p.le_plus_proche(p.arene.global_position)
	var ici: Vector3 = p.arene.to_local(proche.global_position) if proche != null else Vector3.ZERO
	if randf() < 0.5:
		_axe = Vector3.RIGHT
		_marche = Vector3.FORWARD if ici.z < 0.0 else Vector3.BACK
	else:
		_axe = Vector3.BACK
		_marche = Vector3.LEFT if ici.x < 0.0 else Vector3.RIGHT
	_avance = -_bout()


func _bout() -> float:
	return p.arene.demi_cote()


func _balayer(delta: float) -> void:
	var annonce := float(_r["corde"]["annonce_s"])
	if _reste > 0.0:
		for i in 2:
			moities[i].global_position = _departs[i].lerp(_place_de_corde(i), smoothstep(0.0, 1.0, 1.0 - _reste / annonce))
		return
	_avance += float(_r["corde"]["vitesse_ms"]) * delta
	for i in 2:
		moities[i].global_position = _place_de_corde(i)
	for joueur: Node3D in p.joueurs_debout():
		if _prend(joueur.global_position):
			p.punir(joueur, "eau", "corde")
	if _avance < _bout():
		return
	_passages -= 1
	if _passages > 0:
		_marche = -_marche  # elle revient
		_avance = -_bout()
	else:
		_chasser()


func _place_de_corde(i: int) -> Vector3:
	return p.arene.global_position + _axe * _bout() * (1.0 if i == 0 else -1.0) + _marche * _avance


# Les pieds sous la corde, et assez près : pris.
func _prend(pieds: Vector3) -> bool:
	var ici: Vector3 = pieds - p.arene.global_position
	return absf(ici.dot(_marche) - _avance) < float(_r["corde"]["rayon_m"]) + 0.35 \
		and ici.y < float(_r["corde"]["hauteur_m"])


func _dessiner_la_corde() -> void:
	_corde.clear_surfaces()
	_avant_plis -= get_physics_process_delta_time()
	if _avant_plis <= 0.0:
		_avant_plis = PLIS_S
		_plis.resize(25)
		for i in range(1, 24):
			_plis[i] = Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1))
	var pres := pretes()
	if temps != Temps.CORDE and temps != Temps.CHOC and not pres:
		return
	# Tendue pour de bon, elle est épaisse ; annoncée, c'est un fil pâle.
	var vraie := temps == Temps.CORDE and _reste <= 0.0
	_matiere_corde.albedo_color.a = 0.95 if vraie or pres or temps == Temps.CHOC else 0.35
	var haut := Vector3.UP * (float(_r["corde"]["hauteur_m"]) if temps == Temps.CORDE else 1.8)
	var points := PackedVector3Array()
	var tremble := 0.9 if pres else 0.12
	for i in _plis.size():
		points.append(moities[0].global_position.lerp(moities[1].global_position, i / float(_plis.size() - 1))
			+ haut + _plis[i] * tremble)
	Formes.ruban(_corde, points, 0.22 if vraie or pres else 0.08)


# --- La chasse --------------------------------------------------------------------

func _chasser() -> void:
	temps = Temps.CHASSE
	_reste = float(_r["chasse_s"])
	_attente = 0.5


func _suivre(delta: float) -> void:
	for i in 2:
		var moitie: Node3D = moities[i]
		var proie := _proie_de(moitie)
		if proie != null:
			_poursuivre(moitie, proie, delta)
		else:
			_fuir(moitie, delta)
			_derouler(delta, moitie)


# Le joueur le plus proche de couleur contraire ; null s'il n'y en a pas.
func _proie_de(moitie: Node3D) -> Node3D:
	return p.le_plus_proche(moitie.global_position, func(j: Node3D) -> bool:
		return p.aimants[j].couleur != moitie.couleur)


func _poursuivre(moitie: Node3D, proie: Node3D, delta: float) -> void:
	moitie.regarder(proie.global_position)
	var vers := proie.global_position - moitie.global_position
	vers.y = 0.0
	# Pendant une punition, elle attend à distance : jamais deux coups de suite.
	var arret := float(_r["contact_m"]) * (2.5 if p.a_l_abri(proie) else 0.8)
	if vers.length() > arret:
		moitie.global_position += vers.normalized() * minf(float(_r["chasse_ms"]) * delta, vers.length() - arret)
	if vers.length() <= float(_r["contact_m"]) and absf(proie.global_position.y - moitie.global_position.y) < 2.5:
		p.punir(proie, "eau", "moitie")


func _fuir(moitie: Node3D, delta: float) -> void:
	var proche: Node3D = p.le_plus_proche(moitie.global_position)
	if proche == null:
		return
	moitie.regarder(proche.global_position)
	var loin := moitie.global_position - proche.global_position
	loin.y = 0.0
	if loin.length() < float(_r["distance_voulue_m"]) and loin.length() > 0.1:
		moitie.global_position = p.arene.ramener(
			moitie.global_position + loin.normalized() * float(_r["fuite_ms"]) * delta, float(_r["bord_m"]))


# --- Le court-circuit --------------------------------------------------------------

func _sur_capacite(capacite: Dictionary) -> void:
	if capacite.get("effet", "") != "dash" or not pretes():
		return
	temps = Temps.CHOC
	_reste = float(_r["choc_s"])
	_departs = [moities[0].global_position, moities[1].global_position]
	point_du_choc = (_departs[0] + _departs[1]) / 2.0
	p.attaques.effacer()
	p.arene.tout_eteindre()


func _percuter(part: float) -> void:
	for i in 2:
		moities[i].global_position = _departs[i].lerp(point_du_choc, clampf(part, 0.0, 1.0))
	if part < 1.0:
		return
	Formes.EffetsSorts.explosion(p, point_du_choc + Vector3.UP, 3.0)
	Formes.son(self, "choc", point_du_choc)
	set_physics_process(false)
	finie.emit()


func _ecarter(part: float, distance: float) -> void:
	for i in 2:
		moities[i].global_position = p.arene.ramener(
			_departs[i] + Vector3.RIGHT * distance * (1.0 if i == 0 else -1.0) * clampf(part, 0.0, 1.0), float(_r["bord_m"]))
