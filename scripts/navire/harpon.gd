extends Node3D
## =============================================================================
## harpon.gd — Le geste du harponneur : un fer au bout d'un cordage
## =============================================================================
## Il vise, et la lumière sacrée monte sous le héros : il faut parer. Paré, le fer se plante
## dans le bois et son cordage le retient, il est à découvert. Reçu, il tire le héros vers le
## bord. Évité, il ramène son cordage, sans bouger.
## Un « geste » de l'ennemi, comme coup_annonce.gd : tenir() rend vrai quand il l'occupe.

enum Temps { ATTEND, VISE, VOLE, TENU, RAMENE }

const Annonce := preload("res://scripts/effets_zone/annonce.gd")
const Bousculade := preload("res://scripts/bousculade.gd")
const CoupDuBord := preload("res://scripts/navire/coup_du_bord.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const Calques := preload("res://scripts/calques.gd")
const MAIN := Vector3(0.0, 1.35, 0.0)
const POITRINE := Vector3(0.0, 1.0, 0.0)

var temps := Temps.ATTEND

var _ennemi: CharacterBody3D
var _pont: Node3D
var _fiche: Dictionary
var _reste := 0.0
var _heros: Node3D
var _lumiere: Node3D
var _fer: Node3D
var _filin: MeshInstance3D
var _but := Vector3.ZERO    # repère du navire : le pont avance pendant le vol
var _depart := Vector3.ZERO
var _vol := 0.0


func _init(ennemi: CharacterBody3D, pont: Node3D, fiche: Dictionary) -> void:
	name = "Harpon"
	_ennemi = ennemi
	_pont = pont
	_fiche = fiche
	_reste = float(fiche["recharge_s"]) * 0.4


func _ready() -> void:
	_ennemi.gestes.append(self)
	_ennemi.mort.connect(annuler)
	_forger()


## Appelé par ennemi.gd au début de chaque image.
func tenir(delta: float) -> bool:
	_reste -= delta
	match temps:
		Temps.ATTEND:
			if _reste > 0.0 or not _peut_viser():
				return false
			_viser()
		Temps.VISE:
			if not _heros.get_node("CombatJoueur").est_vivant():
				annuler()
				return false
			_ennemi._regarder(_heros.global_position - _ennemi.global_position)
			_lumiere.accompagner(_heros, 1.0 - _reste / float(_fiche["annonce_s"]))
			if _reste <= 0.0:
				_lancer()
		Temps.VOLE:
			_voler(delta)
		Temps.TENU, Temps.RAMENE:
			if temps == Temps.RAMENE:
				_montrer_le_fer(_but.lerp(_pont.to_local(_ennemi.global_position + MAIN), 1.0 - _reste / float(_fiche["ramene_s"])))
			if _reste <= 0.0:
				_reprendre()
	_ennemi.velocity = Vector3(0.0, 0.0 if _ennemi.is_on_floor() else _ennemi.velocity.y - _ennemi.gravite * delta, 0.0)
	_ennemi.move_and_slide()
	return true


func tient() -> bool:
	return temps != Temps.ATTEND


## Vrai s'il était occupé. Un contrôle subi l'arrête, sa mort aussi.
func annuler() -> bool:
	if temps == Temps.ATTEND:
		return false
	if temps == Temps.VISE and is_instance_valid(_lumiere):
		_lumiere.lacher(_pont, false)
	_reprendre()
	return true


func _peut_viser() -> bool:
	_heros = get_tree().get_first_node_in_group("joueur") as Node3D
	if is_instance_valid(_ennemi.attire_par):
		return false  # son harpon est pour le héros : un allié n'a que sa lame
	if _heros == null or not _ennemi.is_on_floor() or not _ennemi.est_vivant() \
			or not _heros.get_node("CombatJoueur").est_vivant() or not _pont.porte(_heros):
		return false
	var loin := CoupDuBord.a_plat(_heros.global_position, _ennemi.global_position)
	return loin >= float(_fiche["de_m"]) and loin <= float(_fiche["a_m"]) and _en_vue()


func _en_vue() -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		_ennemi.global_position + MAIN, _heros.global_position + POITRINE, Calques.DECOR)).is_empty()


func _viser() -> void:
	temps = Temps.VISE
	_reste = _fiche["annonce_s"]
	_ennemi._changer_etat(_ennemi.Etat.ATTAQUE)
	_ennemi._jouer(_ennemi.anim_attaque, true)
	_lumiere = Annonce.sous(_pont, "pierre", _heros, _ennemi.global_position)
	_noter("annoncé")


func _lancer() -> void:
	temps = Temps.VOLE
	_lumiere.lacher(_pont)
	_depart = _pont.to_local(_ennemi.global_position + MAIN)
	_but = _pont.to_local(_heros.global_position + POITRINE)
	_vol = 0.0
	_fer.visible = true
	_filin.visible = true


# Il va où était le héros au départ : qui s'est écarté l'évite.
func _voler(delta: float) -> void:
	_vol += delta * float(_fiche["vitesse"]) / maxf(_depart.distance_to(_but), 0.1)
	_montrer_le_fer(_depart.lerp(_but, minf(_vol, 1.0)))
	if _vol >= 1.0:
		_arriver()


func _arriver() -> void:
	var suite := "esquivé"
	if _heros.get_node("CombatJoueur").est_vivant() and touche(_heros.global_position):
		get_node("/root/Debug").annoncer_attaque(_ennemi, "harpon")
		suite = CoupDuBord.porter(_heros, _fiche["part"], true, _ennemi.rarete_de_reference(), _ennemi.personnage.obtenir_nom())
	CoupEvite.juger(get_tree(), touche, _ennemi, "harpon")
	_noter(suite)
	if suite == CoupDuBord.PARE:
		temps = Temps.TENU
		_reste = _fiche["tenu_s"]
		_ennemi.fragilite = _fiche["ouvert_x"]
		_but = _pont.au_sol(_but.lerp(_depart, 0.35)) + Vector3.UP * 0.1
		_montrer_le_fer(_but)
		return
	if suite == CoupDuBord.TOUCHE:
		Bousculade.bousculer(_heros, _pont.vers_le_bord(_heros), _fiche["tire_m"])
	temps = Temps.RAMENE
	_reste = _fiche["ramene_s"]


## Vrai si [param point] est là où le fer arrive.
func touche(point: Vector3) -> bool:
	var ici: Vector3 = _pont.to_global(_but)
	return CoupDuBord.a_plat(point, ici) <= float(_fiche["touche_m"]) and absf(point.y + POITRINE.y - ici.y) < 1.4


func _reprendre() -> void:
	temps = Temps.ATTEND
	_reste = _fiche["recharge_s"]
	_ennemi.fragilite = 1.0
	_fer.visible = false
	_filin.visible = false


# --- Le fer et son cordage ------------------------------------------------------------

func _forger() -> void:
	var rouille := StandardMaterial3D.new()
	rouille.albedo_color = Color(0.2, 0.17, 0.15)
	rouille.metallic = 0.7
	rouille.roughness = 0.75
	_fer = Node3D.new()
	_fer.name = "Fer"
	_fer.top_level = true
	_fer.visible = false
	add_child(_fer)
	var hampe := CylinderMesh.new()
	hampe.top_radius = 0.02
	hampe.bottom_radius = 0.028
	hampe.height = 1.3
	hampe.radial_segments = 8
	_piece(hampe, rouille, Vector3(0.0, 0.0, 0.65), Vector3(90.0, 0.0, 0.0))
	var pointe := CylinderMesh.new()
	pointe.top_radius = 0.0
	pointe.bottom_radius = 0.07
	pointe.height = 0.28
	pointe.radial_segments = 4
	_piece(pointe, rouille, Vector3(0.0, 0.0, -0.12), Vector3(-90.0, 0.0, 0.0))
	var barbe := BoxMesh.new()
	barbe.size = Vector3(0.018, 0.05, 0.22)
	for cote: float in [-1.0, 1.0]:
		_piece(barbe, rouille, Vector3(cote * 0.06, 0.0, 0.08), Vector3(0.0, cote * 28.0, 0.0))
	var lien := CylinderMesh.new()
	lien.top_radius = 0.022
	lien.bottom_radius = 0.022
	lien.height = 1.0
	lien.radial_segments = 5
	_filin = MeshInstance3D.new()
	_filin.name = "Filin"
	_filin.mesh = lien
	var chanvre := StandardMaterial3D.new()
	chanvre.albedo_color = Color(0.2, 0.18, 0.14)
	chanvre.roughness = 1.0
	_filin.material_override = chanvre
	_filin.top_level = true
	_filin.visible = false
	add_child(_filin)


func _piece(forme: Mesh, matiere: Material, place: Vector3, angles: Vector3) -> void:
	var piece := MeshInstance3D.new()
	piece.mesh = forme
	piece.material_override = matiere
	piece.position = place
	piece.rotation_degrees = angles
	_fer.add_child(piece)


# [param ici] : la pointe, dans le repère du navire. Le cordage va de la main au talon.
func _montrer_le_fer(ici: Vector3) -> void:
	var pointe: Vector3 = _pont.to_global(ici)
	var main := _ennemi.global_position + MAIN
	var sens := pointe - main
	if sens.length() < 0.2:
		return
	_fer.look_at_from_position(pointe, pointe + sens, Vector3.UP if absf(sens.normalized().y) < 0.98 else Vector3.RIGHT)
	var talon := pointe - sens.normalized() * minf(1.3, sens.length())
	var lien := talon - main
	if lien.length() > 0.05:
		var y := lien.normalized()
		var x := y.cross(Vector3.UP if absf(y.y) < 0.98 else Vector3.RIGHT).normalized()
		_filin.global_transform = Transform3D(Basis(x, y * lien.length(), x.cross(y)), (main + talon) / 2.0)


func _noter(suite: String) -> void:
	var debug := get_node("/root/Debug")
	debug.noter("combat", "harpon de %s : %s" % [debug.id_de(_ennemi), suite])
