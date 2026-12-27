extends "res://scripts/boss_final/foudre/phase.gd"
## =============================================================================
## phase_circuit.gd — 3 : tirer un fil de foudre à travers les quatre morceaux
## =============================================================================
## L'arène éclate. Le joueur part de la borne et tire un fil derrière lui, un
## geste connu par morceau :
##   0 NUAGES   sauter de nuage en nuage              (vent)
##   1 RAIL     conduire sur un rail de foudre        (eau)
##   2 BOUCLE   tracer une boucle autour d'un pylône  (feu)
##   3 SILENCE  se figer quand le tonnerre se tait    (terre)
## L'Élémentaire remonte le fil comme le feu sur une mèche. Rattrapé ou tombé : on
## refait le morceau en cours. Revenu à la borne, le circuit est fermé.

signal morceau_commence(rang: int)

enum { NUAGES, RAIL, BOUCLE, SILENCE }

const Fil := preload("res://scripts/boss_final/foudre/fil.gd")
const Rail := preload("res://scripts/boss_final/foudre/rail.gd")
const Boucle := preload("res://scripts/boss_final/foudre/boucle.gd")
const Silence := preload("res://scripts/boss_final/foudre/silence.gd")
const Calques := preload("res://scripts/calques.gd")
const DU_FIL := Vector3(0, 0.15, 0)  # le fil traîne au sol, derrière les pieds
const RETRAIT := 2.0

## Un pôle pour l'aimant : la borne attire tout le monde, au début et à la reprise.
class Attache extends Node3D:
	var couleur := ""
	func allume() -> bool:
		return false
	func place_d_accroche(_depuis: Vector3) -> Vector3:
		return global_position + Vector3.UP * 0.05

var rang := -1  # -1 : l'arène éclate
var fil: MeshInstance3D
var rail: Node3D
var boucle: Node3D
var silence: Node
## Là où le circuit se ferme, une fois l'arène éclatée.
var borne: Vector3
## Où en est l'Élémentaire sur le fil, en mètres (négatif : il n'est pas parti).
var feu := 0.0

var _r: Dictionary = Formes.reglages()["phase_circuit"]
var _debuts: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _ponts: Array[Node3D] = []
var _anneau: MeshInstance3D  # la borne, au sol
var _sur_le_morceau: Vector3  # sa place sur le premier morceau, qui bouge


func commencer(rappel: bool) -> void:
	p.elementaire.montrer(true)
	p.elementaire.se_relever()
	p.elementaire.jouer(p.elementaire.VOL)
	p.arene.tout_eteindre()
	var place: Array = _r["borne_m"]
	var ici := Vector3(place[0], 0.0, place[1])
	borne = p.arene.to_global(ici)
	_sur_le_morceau = ici + Vector3(1, 0, 1) * (p.arene.demi_cote() / 2.0 + float(Formes.reglages()["arene"]["ecart_m"]))
	fil = Fil.new()
	add_child(fil)
	_poser_la_borne()
	if rappel:
		_reprendre_a_la_fin()
		return
	for joueur: Node3D in p.joueurs_debout():
		_tirer(joueur, _borne_du_moment())
	p.arene.eclater().finished.connect(_partir)


# Pendant que l'arène éclate, la borne voyage avec son morceau.
func _borne_du_moment() -> Vector3:
	return p.arene.morceaux[0].to_global(_sur_le_morceau)


func suspendre() -> void:
	super()
	if silence != null:
		silence.queue_free()
		silence = null
	p.arene.eclairer(1.0)


func _exit_tree() -> void:
	p.arene.eclairer(1.0)


## Celui qui tire le fil : le premier encore debout.
func porteur() -> CharacterBody3D:
	var debout: Array = p.joueurs_debout()
	return debout[0] if not debout.is_empty() else null


func point_de_retour(_joueur: Node3D) -> Vector3:
	if rang < 0:
		return _borne_du_moment()
	# Un peu à l'intérieur du morceau, jamais au ras du vide.
	var debut: Vector3 = fil.point_a(_debuts[rang]) - DU_FIL
	var ou: int = p.arene.morceau_sous(debut)
	if ou < 0:
		return borne
	return debut.move_toward(p.arene.morceaux[ou].global_position, RETRAIT)


func apres_retour(joueur: Node3D) -> void:
	if rang < 0:
		return
	rail.descendre(joueur)
	if joueur != porteur():
		return
	boucle.oublier()
	fil.couper(_debuts[rang])
	_reculer_le_feu()


# --- Le déroulement ----------------------------------------------------------------

func _partir() -> void:
	_installer()
	fil.suivre(borne + DU_FIL)
	_commencer(NUAGES)


func _installer() -> void:
	rail = Rail.new()
	add_child(rail)
	rail.heurte.connect(func(joueur: Node3D) -> void: p.punir(joueur, "eau", "eclair"))
	rail.au_bout.connect(func(joueur: Node3D) -> void:
		if rang == RAIL and joueur == porteur():
			_commencer(BOUCLE))
	boucle = Boucle.new()
	add_child(boucle)
	boucle.global_position = p.pylones[2].global_position
	boucle.fermee.connect(func(_joueur: Node3D) -> void:
		if rang == BOUCLE:
			Formes.eclair(self, boucle.global_position + Vector3.UP * 20.0, boucle.global_position)
			_commencer(SILENCE))
	for nuage: Array in _r["nuages"]["places_m"]:
		_poser_un_nuage(p.arene.to_global(Vector3(nuage[0], nuage[2], nuage[1])))


# L'examen final est raté : il coupe le fil, on ne refait que le dernier morceau.
func _reprendre_a_la_fin() -> void:
	_installer()
	var depart: Vector3 = p.arene.to_global(Vector3(1, 0, 1) * (p.arene.demi_cote() / 2.0 + p.arene.ecart))
	for joueur: Node3D in p.joueurs_debout():
		_tirer(joueur, depart)
	fil.suivre(depart + DU_FIL)
	_commencer(SILENCE)


func _commencer(nouveau: int) -> void:
	rang = nouveau
	_debuts[rang] = fil.longueur()
	if rang == NUAGES or _debuts[rang] < 1.0:
		_reculer_le_feu()
	# Ce pylône brille le temps qu'on en fasse le tour.
	if rang == BOUCLE:
		p.pylones[2].rallumer()
	elif rang == SILENCE:
		p.pylones[2].eteindre()
		_poser_les_ponts()
		silence = Silence.new()
		silence.joueurs = p.joueurs
		silence.entendu.connect(func(joueur: Node3D) -> void: p.punir(joueur, "terre", "silence"))
		add_child(silence)
	Formes.son(self, "attire", fil.point_a(fil.longueur()))
	morceau_commence.emit(rang)


func _reculer_le_feu() -> void:
	feu = _debuts[rang] - float(_r["avance_s"]) * float(_r["poursuite_ms"])


func _physics_process(delta: float) -> void:
	if rang < 0:
		_anneau.global_position = _borne_du_moment() + Vector3.UP * 0.1
		return
	var joueur := porteur()
	if joueur == null:
		return
	if not p.en_eclair(joueur):
		_avancer_le_fil(joueur)
	match rang:
		NUAGES:
			if joueur.is_on_floor() and p.arene.morceau_sous(joueur.global_position) == 1:
				_commencer(RAIL)
		RAIL:
			if not rail.porte(joueur) and joueur.global_position.distance_to(rail.depart()) < float(_r["rail"]["prise_m"]):
				rail.monter(joueur)
		BOUCLE:
			boucle.suivre(joueur)
		SILENCE:
			p.arene.eclairer(silence.force)
			if joueur.is_on_floor() and fil.longueur() > 10.0 \
					and joueur.global_position.distance_to(borne) < float(_r["borne_rayon_m"]):
				_fermer_le_circuit()
				return
	_remonter_le_fil(joueur, delta)


func _avancer_le_fil(joueur: Node3D) -> void:
	# En chute dans le vide, le fil ne suit pas.
	if p.arene.to_local(joueur.global_position).y > -1.5:
		fil.suivre(joueur.global_position + DU_FIL)


# Il attend pendant une punition, et se tait avec le tonnerre.
func _remonter_le_fil(joueur: Node3D, delta: float) -> void:
	p.elementaire.regarder(joueur.global_position)
	if not p.a_l_abri(joueur) and not (silence != null and silence.silencieux()):
		feu = maxf(feu + float(_r["poursuite_ms"]) * delta, fil.longueur() - float(_r["laisse_m"]))
	p.elementaire.global_position = fil.point_a(maxf(feu, 0.0))
	if fil.longueur() - feu <= float(_r["rattrape_m"]):
		p.punir(joueur, "foudre", "fil")


func _fermer_le_circuit() -> void:
	fil.suivre(borne + DU_FIL)
	Formes.eclair(self, borne + Vector3.UP * 30.0, borne)
	Formes.son(self, "choc", borne)
	finie.emit()


# --- Le décor du circuit --------------------------------------------------------------

func _tirer(joueur: Node3D, vers: Vector3) -> void:
	var attache := Attache.new()
	attache.top_level = true
	add_child(attache)
	attache.global_position = vers
	if not p.aimants[joueur].tirer_vers(attache):
		Conduite.poser(joueur, vers + Vector3.UP * 0.05)


func _poser_la_borne() -> void:
	_anneau = Formes.anneau(float(_r["borne_rayon_m"]), 0.25, Formes.lumineuse(Formes.couleur("case")))
	_anneau.top_level = true
	add_child(_anneau)
	_anneau.global_position = borne + Vector3.UP * 0.1


func _poser_un_nuage(point: Vector3) -> void:
	var rayon := float(_r["nuages"]["rayon_m"])
	var forme := CylinderShape3D.new()
	forme.radius = rayon
	forme.height = 0.6
	var nuage := _corps(forme, point + Vector3.DOWN * 0.3)
	for bosse: Vector3 in [Vector3.ZERO, Vector3(0.9, -0.1, 0.3), Vector3(-0.8, -0.1, -0.5), Vector3(-0.2, -0.15, 0.9)]:
		var boule := SphereMesh.new()
		boule.radius = rayon * (1.0 if bosse == Vector3.ZERO else 0.7)
		boule.height = boule.radius * 0.7
		var brume := StandardMaterial3D.new()
		brume.albedo_color = Color(0.75, 0.8, 0.95)
		brume.emission_enabled = true
		brume.emission = Color(0.35, 0.45, 0.7)
		var maille := Formes.maille(boule, brume)
		maille.position = bosse * rayon * 0.6 + Vector3.DOWN * (boule.height / 2.0 - 0.3)
		nuage.add_child(maille)


# Deux ponts de foudre : du troisième morceau au quatrième, puis au premier.
func _poser_les_ponts() -> void:
	if not _ponts.is_empty():
		return
	var largeur := float(_r["silence"]["pont_demi_m"]) * 2.0
	var milieu: float = p.arene.demi_cote() / 2.0 + p.arene.ecart
	var long: float = p.arene.ecart * 2.0 + 0.2
	for pont: Array in [[Vector3(0, 0, milieu), Vector3(long, 0.4, largeur)], [Vector3(-milieu, 0, 0), Vector3(largeur, 0.4, long)]]:
		var forme := BoxShape3D.new()
		forme.size = pont[1]
		var corps := _corps(forme, p.arene.to_global(pont[0] + Vector3.DOWN * 0.2))
		var planche := BoxMesh.new()
		planche.size = pont[1]
		corps.add_child(Formes.maille(planche, Formes.lumineuse(Color(Formes.couleur("case"), 0.45))))
		_ponts.append(corps)


func _corps(forme: Shape3D, point: Vector3) -> StaticBody3D:
	var corps := StaticBody3D.new()
	corps.collision_layer = Calques.DECOR
	corps.collision_mask = 0
	corps.top_level = true
	var collision := CollisionShape3D.new()
	collision.shape = forme
	corps.add_child(collision)
	add_child(corps)
	corps.global_position = point
	return corps
