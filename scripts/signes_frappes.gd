extends "res://scripts/signes_talents.gd"
## =============================================================================
## signes_frappes.gd — Ce qu'on voit des sorts de frappes_talents.gd
## =============================================================================
## Posé par lui. Mêmes matières et mêmes outils que signes_talents.gd : pierre, terre et
## poussière. Rien ici ne touche au jeu. La mèche de la flèche est dans fleche_explosive.gd.

## La poussière du tourbillon tourne juste en dedans de sa portée : on voit où il blesse.
const BORD := 0.4
const SUIE := Color(0.16, 0.14, 0.13, 0.85)
const FLAMME := Color(1.0, 0.58, 0.26, 0.9)

var _frappes: Node
var _ronde: Array[CPUParticles3D] = []
var _image_du_brutal := -1  # celle où le coup brutal s'abat


func _ready() -> void:
	name = "Signes"
	_frappes = get_parent()
	_sorts = _frappes.get_parent()
	_combat = _sorts.get_parent()
	_joueur = _combat.get_parent()
	_frappes.tourbillon_commence.connect(_sur_tourbillon)
	_frappes.tourbillon_fini.connect(_arreter_la_ronde)
	_frappes.fleche_sautee.connect(_sur_explosion)
	_combat.capacite_appliquee.connect(_sur_capacite)
	_combat.coup_porte.connect(_sur_coup)


# Celui de signes_talents.gd suit la bulle et le soin : rien à suivre ici.
func _process(_delta: float) -> void:
	pass


# --- Le tourbillon ------------------------------------------------------------------

func _sur_tourbillon(rayon: float) -> void:
	_arreter_la_ronde()
	for fumee: Texture2D in FUMEES:
		_ronde.append(_en_rond(_bouffees(fumee, Color(POUSSIERE, 0.5), 1.3, 26, 0.8), rayon - BORD))
	var terre := _en_rond(_eclats("terre", 34, 0.7), rayon - BORD)
	terre.scale_amount_max = 0.1
	_ronde.append(terre)
	for particules in _ronde:
		particules.position.y = 0.15
		_joueur.add_child(particules)
		particules.emitting = true


# Ce qui part du bord tourne autour de lui.
func _en_rond(particules: CPUParticles3D, rayon: float) -> CPUParticles3D:
	particules.one_shot = false
	particules.explosiveness = 0.0
	particules.local_coords = true
	particules.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	particules.emission_ring_axis = Vector3.UP
	particules.emission_ring_height = 0.3
	particules.emission_ring_radius = rayon
	particules.emission_ring_inner_radius = rayon * 0.75
	particules.initial_velocity_min = 0.1
	particules.initial_velocity_max = 0.5
	particules.tangential_accel_min = 14.0
	particules.tangential_accel_max = 22.0
	particules.radial_accel_min = -8.0
	particules.radial_accel_max = -4.0
	return particules


# Les dernières retombent, puis elles s'en vont.
func _arreter_la_ronde() -> void:
	for particules in _ronde:
		particules.emitting = false
		particules.create_tween().tween_callback(particules.queue_free).set_delay(particules.lifetime)
	_ronde.clear()


# --- Coup brutal et flèche explosive ----------------------------------------------------

func _sur_capacite(capacite: Dictionary) -> void:
	if capacite["id"] == _frappes.BRUTAL:
		_image_du_brutal = Engine.get_physics_frames()


func _sur_coup(cible: Node3D, _degats: int) -> void:
	if Engine.get_physics_frames() != _image_du_brutal:
		return
	var pied := cible.global_position
	_jaillir(pied + Vector3.UP * 0.3, POUSSIERE, 2.4, 16)
	var morceaux := _poser(_eclats("pierre", 26, 1.1), pied + Vector3.UP * 0.2)
	morceaux.initial_velocity_min = 4.0
	morceaux.initial_velocity_max = 9.0
	morceaux.scale_amount_max = 0.24


# Une flamme brève, la terre arrachée, puis une suie qui monte.
func _sur_explosion(point: Vector3) -> void:
	var flammes := _jaillir(point, FLAMME, 2.6, 14)
	for flamme in flammes:
		flamme.lifetime = 0.35
		flamme.initial_velocity_max = 5.0
	for suie in _jaillir(point + Vector3.UP * 0.4, SUIE, 3.4, 20):
		suie.lifetime = 1.8
		suie.gravity = Vector3(0.0, 1.2, 0.0)
		suie.initial_velocity_max = 3.0
	_jaillir(point, POUSSIERE, 3.0, 16)
	var terre := _poser(_eclats("terre", 34, 1.2), point)
	terre.initial_velocity_min = 4.0
	terre.initial_velocity_max = 10.0
	_poser(_eclats("pierre", 14, 1.2), point).initial_velocity_max = 8.0
	_eclairer(point + Vector3.UP * 0.5, Color(1.0, 0.62, 0.3), 5.0, 0.35)
