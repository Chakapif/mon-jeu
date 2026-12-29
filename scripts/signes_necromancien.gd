extends Node3D
## =============================================================================
## signes_necromancien.gd — Ce qu'on voit des sorts du nécromancien
## =============================================================================
## Posé sur lui par necromanciens.gd ; ne décide de rien (necromancien.gd). Le sol
## prévient, dans la matière commune à tous (effets_zone.json, ligne « necromancien ») :
## os et cendre, lueur vert sourd. Ceux qu'il a relevés ont les yeux de cette couleur.

const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const Annonce := preload("res://scenes/effets_zone/annonce.tscn")
const EffetsDanger := preload("res://scripts/effets_danger.gd")
const CRANE := preload("res://assets/kaykit/halloween/Assets/gltf/skull.gltf")
const VERT := Color(0.42, 0.62, 0.33)
const RAYON_TOMBE := 0.9       # m
const TAILLE_CRANE := 1.1
const HAUTEUR_MAIN := 2.0      # m : d'où part le crâne
const SOMMET := 3.5            # m : le haut de sa course
const SOUS_TERRE := 1.7        # m
const ONDE_M := 9.0

var _lui: CharacterBody3D
var _zones: Array[Node3D] = []
var _crane: Node3D
var _depart := Vector3.ZERO
var _duree := 1.0
var _lampe: OmniLight3D


static func poser(lui: CharacterBody3D) -> void:
	var signes: Node3D = (load("res://scripts/signes_necromancien.gd") as GDScript).new()
	signes.name = "Signes"
	signes._lui = lui
	lui.sort_commence.connect(signes._sur_debut)
	lui.sort_fini.connect(signes._sur_fin)
	lui.add_child(signes)
	if float(lui.donnees.get("fumee", 0.0)) <= 0.0:  # le mage draugr a déjà sa fumée bleue
		yeux_verts(lui)


func _ready() -> void:
	_lampe = OmniLight3D.new()
	_lampe.light_color = VERT
	_lampe.light_energy = 0.0
	_lampe.omni_range = 6.0
	_lampe.position = Vector3(0.0, HAUTEUR_MAIN, 0.0)
	add_child(_lampe)


func _process(_delta: float) -> void:
	if _zones.is_empty():
		return
	var part := clampf(1.0 - _lui.reste / _duree, 0.0, 1.0)
	_lampe.light_energy = part * 2.5
	for zone in _zones:
		zone.suivre(part)
	if _crane == null:
		return
	# Il monte, plane, puis tombe droit sur le milieu : au sol quand le coup s'abat.
	var ou := _depart.lerp(_zones[0].global_position, smoothstep(0.0, 0.85, part))
	ou.y = lerpf(_depart.y, _zones[0].global_position.y, part * part) + SOMMET * 4.0 * part * (1.0 - part)
	_crane.global_position = ou
	_crane.look_at(ou + (_zones[0].global_position - _depart) * Vector3(1, 0, 1) + Vector3(0.01, 0, 0), Vector3.UP, true)
	_crane.rotate_object_local(Vector3.RIGHT, part * 1.1)


func _sur_debut(sort: int, duree: float, lieux: Array[Vector3]) -> void:
	_duree = duree
	var releve: bool = sort == _lui.Magie.RELEVER
	for lieu in lieux:
		var zone := Annonce.instantiate()
		zone.boss = "necromancien"
		zone.geste = "aucun" if releve else "esquiver"
		zone.relief = EffetZone.relief_du_monde(_lui)
		_lui.add_child(zone)
		var sol := EffetZone.rond(RAYON_TOMBE if releve else float(_lui._reglages["crane"]["rayon_m"]))
		zone.annoncer(Transform3D(Basis.IDENTITY, lieu), sol[0], sol[1], lieu if releve else _lui.global_position)
		_zones.append(zone)
	if releve:
		return
	_depart = _lui.global_position + Vector3.UP * HAUTEUR_MAIN
	_crane = CRANE.instantiate()
	_crane.scale = Vector3.ONE * TAILLE_CRANE
	_crane.top_level = true
	_enflammer(_crane)
	_lui.add_child(_crane)
	_crane.global_position = _depart


func _sur_fin(_sort: int, abouti: bool) -> void:
	for zone in _zones:
		if abouti:
			zone.frapper()
		else:
			zone.annuler()
	if _crane != null:
		_crane.queue_free()
		_crane = null
	if abouti and not _zones.is_empty():
		for zone in _zones:
			EffetsDanger.poussiere_ronde(zone, 0.2, zone.portee, 0.7)
	_zones.clear()
	create_tween().tween_property(_lampe, "light_energy", 0.0, 0.4)


func _enflammer(crane: Node3D) -> void:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.55, 0.52, 0.44)
	matiere.emission_enabled = true
	matiere.emission = VERT
	matiere.emission_energy_multiplier = 1.4
	for maille: MeshInstance3D in crane.find_children("*", "MeshInstance3D", true, false):
		maille.material_override = matiere
	var lampe := OmniLight3D.new()
	lampe.light_color = VERT
	lampe.light_energy = 2.0
	lampe.omni_range = 5.0
	crane.add_child(lampe)


## Il sort de terre en [param duree] secondes, les yeux verts.
static func lever(releve: CharacterBody3D, duree: float) -> void:
	yeux_verts(releve)
	var corps: Node3D = releve.modele_racine
	corps.position.y = -SOUS_TERRE
	releve.create_tween().tween_property(corps, "position:y", 0.0, duree).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Marche aussi si les morceaux du corps sont réunis et cachés : les yeux se remontrent,
## un rien devant ceux du corps.
static func yeux_verts(ennemi: CharacterBody3D) -> void:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = VERT
	matiere.emission_enabled = true
	matiere.emission = VERT
	matiere.emission_energy_multiplier = 2.5
	matiere.grow = true
	matiere.grow_amount = 0.004
	for yeux: MeshInstance3D in ennemi.modele_racine.find_children("*Eyes*", "MeshInstance3D", true, false):
		yeux.material_override = matiere
		yeux.visible = true


## Sa mort : une onde de cendre s'écarte de lui, et la lueur quitte les siens.
static func liberer(lui: CharacterBody3D, siens: Array) -> void:
	EffetsDanger.poussiere_ronde(lui, 0.5, ONDE_M, 0.9)
	var eclair := OmniLight3D.new()
	eclair.light_color = VERT
	eclair.light_energy = 5.0
	eclair.omni_range = ONDE_M + 3.0
	eclair.position = Vector3(0.0, 1.5, 0.0)
	lui.add_child(eclair)
	var fondu := eclair.create_tween()
	fondu.tween_property(eclair, "light_energy", 0.0, 0.9)
	fondu.tween_callback(eclair.queue_free)
	for releve: CharacterBody3D in siens:
		EffetsDanger.poussiere_ronde(releve, 0.2, 1.2, 0.6)
