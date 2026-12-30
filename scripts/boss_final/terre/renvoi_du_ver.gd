extends Node3D
## =============================================================================
## renvoi_du_ver.gd — Le temps est fini : le Ver nous a avalés, il nous recrache
## =============================================================================
## Où qu'on en soit (sous nos pieds, sur son dos, dans son ventre) : le noir de sa gueule,
## puis on le voit de l'extérieur sortir du sable, se ravaler et cracher le héros, qui
## tournoie. Une rafale de sable couvre la fin, et l'on se retrouve dans le Néant.
##     renvoi.commencer(plateforme, corps)   puis duree() secondes plus tard : finir()
## Rien ici ne blesse. Réglages : « renvoi » dans terre.json.

const Gerbe := preload("res://scripts/boss_final/terre/coup_gerbe.gd")
const Rafale := preload("res://scripts/boss_final/commun/rafale.gd")
const Corps := preload("res://scripts/boss_final/terre/corps_ver.gd")
const MILIEU_DU_HEROS := Vector3(0.0, 0.9, 0.0)
## Il se détend d'un coup.
const DETENTE_S := 0.12
const NOIR := Color("0d0503")
const EN_L_AIR := "vol/Jump_Idle"

enum Etape { NOIR, SORT, VOLE, FINI }

var etape := Etape.NOIR

var _fiche: Dictionary
var _plateforme: Node3D
var _corps: Node3D
var _camera: Camera3D
var _camera_d_avant: Camera3D
var _corps_d_avant := {}   # héros -> la pose de son corps
var _temps := 0.0
var _gueule := Vector3.ZERO
var _vers := Vector3.RIGHT
var _couvre := false


func duree() -> float:
	return float(_fiche["noir_s"]) + _sortie() + float(_fiche["vol_s"])


func _sortie() -> float:
	return Corps.SORTIE + float(_fiche["hoquet_s"]) + DETENTE_S


func commencer(plateforme: Node3D, corps: Node3D) -> void:
	_plateforme = plateforme
	_corps = corps
	_fiche = plateforme.reglages["renvoi"]
	_camera_d_avant = get_viewport().get_camera_3d()
	for joueur: CharacterBody3D in plateforme.joueurs:
		_corps_d_avant[joueur] = joueur.knight.transform
		joueur.get_node("CombatJoueur").interrompre()
		joueur.velocity = Vector3.ZERO
		joueur.set_physics_process(false)
		Rafale.poser(joueur, NOIR, float(_fiche["noir_s"]) * 0.8, 0.3, 0.1)
	plateforme.son("avale", plateforme.joueurs[0].global_position)


func _physics_process(delta: float) -> void:
	_temps += delta
	match etape:
		Etape.NOIR:
			if _temps >= float(_fiche["noir_s"]):
				_sortir_du_sable()
		Etape.SORT:
			if _temps >= _sortie():
				_cracher()
		Etape.VOLE:
			_voler()


func _passer(suivante: Etape) -> void:
	etape = suivante
	_temps = 0.0


func _sortir_du_sable() -> void:
	_passer(Etape.SORT)
	_plateforme.montrer_le_dehors()
	var ici := _plateforme.global_position
	var cote := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(float(_fiche["camera_deg"])))
	# Il crache en travers de la vue, un peu vers nous.
	_vers = cote.rotated(Vector3.UP, deg_to_rad(float(_fiche["crache_deg"])))
	_gueule = ici + Vector3.UP * float(_fiche["gueule_m"]) + _vers
	_poser_la_camera(ici + cote * float(_fiche["camera_m"]) + Vector3.UP * float(_fiche["camera_haut_m"]))
	for joueur: Node3D in _corps_d_avant:
		if is_instance_valid(joueur):
			joueur.visible = false
			joueur.global_position = _gueule
			joueur.reset_physics_interpolation()
	_corps.recracher(ici, _gueule, float(_fiche["hoquet_s"]), DETENTE_S)
	Gerbe.lancer(self, ici, float(_fiche["gerbe_m"]), 5.0)
	_plateforme.son("jaillit", ici)


# La même vue que celle du héros, posée dehors.
func _poser_la_camera(place: Vector3) -> void:
	_camera = Camera3D.new()
	if _camera_d_avant != null:
		_camera.environment = _camera_d_avant.environment
		_camera.attributes = _camera_d_avant.attributes
		_camera.fov = float(_fiche["camera_fov"])
		_camera.near = _camera_d_avant.near
		_camera.far = _camera_d_avant.far
		_camera.cull_mask = _camera_d_avant.cull_mask
	add_child(_camera)
	_camera.global_position = place
	_camera.look_at(_gueule.lerp(_plateforme.global_position, 0.35))
	_camera.reset_physics_interpolation()
	_camera.make_current()
	Rafale.poser(_camera, NOIR, 0.0, 0.05, 0.35)


func _cracher() -> void:
	_passer(Etape.VOLE)
	_plateforme.son("cri", _gueule)
	Gerbe.lancer(self, _gueule, 2.0, 2.5, "sable", false)
	for joueur in _corps_d_avant:
		if not is_instance_valid(joueur):
			continue
		joueur.visible = true
		if joueur.animation_player.has_animation(EN_L_AIR):
			joueur.animation_player.play(EN_L_AIR, 0.0)


func _voler() -> void:
	var part := minf(_temps / float(_fiche["vol_s"]), 1.0)
	var arrivee := _plateforme.global_position + _vers * float(_fiche["jete_m"]) + Vector3.UP
	var ici := _gueule.lerp(arrivee, part) + Vector3.UP * 4.0 * float(_fiche["jete_haut_m"]) * part * (1.0 - part)
	var tour := Basis(Vector3.RIGHT, -TAU * float(_fiche["tours"]) * part)
	for joueur in _corps_d_avant:
		if not is_instance_valid(joueur):
			continue
		joueur.global_position = ici
		var debout: Transform3D = _corps_d_avant[joueur]
		debout.basis = Basis(Vector3.UP, atan2(_vers.x, _vers.z)).scaled(debout.basis.get_scale())
		joueur.knight.transform = Transform3D(debout.basis * tour, debout.origin + MILIEU_DU_HEROS - debout.basis * tour * MILIEU_DU_HEROS)
	var regarde := _camera.global_transform.looking_at(ici.lerp(_gueule, 0.45))
	_camera.global_basis = _camera.global_basis.slerp(regarde.basis, 0.12).orthonormalized()
	if not _couvre and float(_fiche["vol_s"]) - _temps <= float(_fiche["sable_s"]):
		_couvre = true
		Rafale.poser(_camera, _plateforme.couleur_du_voile(), float(_fiche["sable_s"]) * 0.85, 1.0, 0.1)


## Le héros est rendu comme il était, sa caméra aussi, derrière une rafale qui se déchire.
func finir() -> void:
	if etape == Etape.FINI:
		return
	var au_bout := _couvre
	_passer(Etape.FINI)
	set_physics_process(false)
	if is_instance_valid(_camera_d_avant) and _camera_d_avant.is_inside_tree():
		_camera_d_avant.make_current()
	for joueur in _corps_d_avant:
		if not is_instance_valid(joueur):
			continue
		joueur.visible = true
		joueur.knight.transform = _corps_d_avant[joueur]
		joueur.knight.rotation.x = 0.0
		joueur.knight.rotation.z = 0.0  # sur son dos, il penchait avec lui
		joueur.velocity = Vector3.ZERO
		joueur.set_physics_process(true)
		joueur.reprendre_animation()
		joueur.reset_physics_interpolation()
		if au_bout:
			Rafale.poser(joueur, _plateforme.couleur_du_voile(), 0.0, 0.15, 0.8)
