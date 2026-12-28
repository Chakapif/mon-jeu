extends "res://scripts/boss_final/foudre/phase.gd"
## =============================================================================
## phase_pylones.gd — 1 : éteindre les quatre pylônes, puis parer son plongeon
## =============================================================================
## Tant qu'un pylône brille, il s'y recharge et rien ne le touche. Les quatre
## éteints, il n'a plus d'appui : il plonge sur un joueur, en jaune. Paré, il se
## vide dans le sol (fin de la phase). Sinon il remonte et recommence.

signal pare(joueur: Node3D)

var plonge := false

var _r: Dictionary = Formes.reglages()["phase_pylones"]
var _plongeon: Dictionary = _r["plongeon"]
var _bond := 0.0
var _perchoir: Node3D
var _avant_plongeon := 0.0
var _chute := -1.0  # secondes avant l'impact, -1 : pas en train de plonger
var _proie: Node3D
var _ombre: Node3D


func commencer(rappel: bool) -> void:
	_suite = _r["suite"]
	_attente = 0.5
	var couleurs := []
	for pylone in p.pylones:
		pylone.fige = false
		# Après un examen raté, un seul de chaque couleur se rallume.
		if not rappel or not pylone.couleur in couleurs:
			pylone.rallumer()
			couleurs.append(pylone.couleur)
		pylone.fige = not pylone.allume()
		pylone.eteint.connect(_sur_eteint.bind(pylone))
		pylone.rallume.connect(_sur_rallume)
	p.elementaire.montrer(true)
	p.elementaire.se_relever()
	_se_percher()


func _exit_tree() -> void:
	for pylone in p.pylones:
		if is_instance_valid(pylone):
			pylone.fige = true


func allumes() -> Array:
	return p.pylones.filter(func(pylone: Node3D) -> bool: return pylone.allume())


func _sur_rallume() -> void:
	p.expliquer("pylones")


func _sur_eteint(pylone: Node3D) -> void:
	if allumes().is_empty():
		_commencer_a_plonger()
	elif pylone == _perchoir:
		_se_percher()


# Il plonge : le joueur l'attend pour le parer, un éclair au même endroit serait injuste.
func ou_frapper(joueur: Node3D, secondes: float) -> Dictionary:
	return {} if plonge else super(joueur, secondes)


# Sur un pylône allumé, de préférence sans personne dessus et pas le même.
func _se_percher() -> void:
	_bond = float(_r["bond_s"])
	var libres := allumes().filter(func(pylone: Node3D) -> bool:
		return pylone != _perchoir and not p.joueurs_debout().any(func(j: Node3D) -> bool: return pylone.porte(j)))
	if libres.is_empty():
		return
	_perchoir = libres.pick_random()
	p.elementaire.bondir(_perchoir.global_position + Vector3.UP * 4.0)


func _commencer_a_plonger() -> void:
	plonge = true
	_perchoir = null
	for pylone in p.pylones:
		pylone.fige = true
	p.attaques.effacer_les_boules()
	_avant_plongeon = 0.0
	p.elementaire.bondir(p.arene.global_position + Vector3.UP * float(_plongeon["hauteur_m"]))


func _physics_process(delta: float) -> void:
	var proche: Node3D = p.le_plus_proche(p.elementaire.global_position)
	if proche == null:
		return
	p.elementaire.regarder(proche.global_position)
	if _chute >= 0.0:
		_plonger(delta)
		return
	if not plonge:
		_bond -= delta
		if _bond <= 0.0:
			_se_percher()
		_derouler(delta, p.elementaire)
		return
	# Le bouclier doit avoir eu le temps de revenir depuis la dernière boule.
	_avant_plongeon -= delta
	var annonce := float(_plongeon["annonce_s"])
	if _avant_plongeon <= 0.0 and p.attaques.depuis_jaune + annonce >= float(_plongeon["bouclier_s"]):
		_proie = proche
		_chute = annonce
		Formes.son(self, "plongeon", _proie.global_position)
		_ombre = Node3D.new()
		_ombre.top_level = true
		add_child(_ombre)
		_ombre.add_child(Formes.anneau(float(_plongeon["rayon_m"]), 0.35, Formes.lumineuse(Formes.couleur("jaune"))))
		var disque := CylinderMesh.new()
		disque.top_radius = float(_plongeon["rayon_m"])
		disque.bottom_radius = disque.top_radius
		disque.height = 0.04
		_ombre.add_child(Formes.maille(disque, Formes.lumineuse(Formes.couleur("jaune", 0.3))))
	else:
		_derouler(delta, p.elementaire, ["boule", "grand_eclair"])


# Il suit sa proie, puis ne bouge plus à la fin : on voit où il tombe.
func _plonger(delta: float) -> void:
	if not is_instance_valid(_proie) or not Conduite.vivant(_proie):
		_remonter()
		return
	_chute -= delta
	var fixe := float(_plongeon["fixe_s"])
	if _chute > fixe:
		_ombre.global_position = _proie.global_position + Vector3.UP * 0.12
	var haut := float(_plongeon["hauteur_m"]) * clampf(_chute / fixe, 0.0, 1.0)
	p.elementaire.global_position = _ombre.global_position + Vector3.UP * haut
	if _chute > 0.0:
		return
	var point := _ombre.global_position
	Formes.eclair(self, point + Vector3.UP * 20.0, point)
	Formes.son(self, "choc", point)
	p.attaques.depuis_jaune = 0.0
	var reussi := false
	for joueur: Node3D in p.joueurs_debout():
		if joueur.global_position.distance_to(point) > float(_plongeon["rayon_m"]):
			continue
		if joueur.get_node("CombatJoueur").bloque_le_coup():
			reussi = true
			pare.emit(joueur)
		else:
			p.punir(joueur, "eau", "plongeon")
	if reussi:
		_chute = -1.0
		_ombre.queue_free()
		set_physics_process(false)
		finie.emit()
	else:
		_remonter()


func _remonter() -> void:
	_chute = -1.0
	_ombre.queue_free()
	_avant_plongeon = float(_plongeon["encore_s"])
	p.elementaire.bondir(p.arene.global_position + Vector3.UP * float(_plongeon["hauteur_m"]))
