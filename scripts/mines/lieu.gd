extends Node3D
## =============================================================================
## lieu.gd — Le tombeau, sa porte, la salle des colonnes et leurs torches
## =============================================================================
## PROVISOIRE : des blocs simples, aux bonnes dimensions. La roche, le sol et les galeries
## viennent du relief (outils/mines/relief.py). Les places viennent de lieux.json.
##
## Pas de plafond solide, jamais : les vagues cherchent le sol par le haut, et tout ce qui
## bloque au-dessus d'une route serait pris pour lui. Le haut se perd dans le noir.

const Monde := preload("res://scripts/monde/monde.gd")
const FLAMME := preload("res://scenes/effets/flamme_torche.tscn")
const SARCOPHAGE := preload("res://assets/kaykit/halloween/Assets/gltf/coffin_decorated.gltf")
const ROCHE := preload("res://assets/matieres/roche.webp")
const NOM := "mines"
const HAUTEUR := 14.0            # celle du mur, sous le haut de la roche
const PORTE := Vector2(4.0, 5.0)  # largeur et hauteur : les mêmes que « ouverture » (herse.json)
const COLONNES_X := [-36.0, -16.0, 16.0, 36.0]
const COLONNES_Z := [-14.0, -34.0, -54.0]

## Celles de la salle, de la plus loin de la porte à la plus proche.
var torches: Array[OmniLight3D] = []

var _pierre := StandardMaterial3D.new()
var _changement: Tween


## La place d'un lieu de lieux.json, au sol.
static func place(id: String) -> Vector3:
	var fiche := Monde.lieu(NOM, id)
	return Vector3(fiche["x"], Monde.hauteur(NOM, fiche["x"], fiche["z"]), fiche["z"])


## Vers où il regarde, en radians. 0 : le sud.
static func cap(id: String) -> float:
	return deg_to_rad(Monde.lieu(NOM, id).get("cap_deg", 0.0))


func _ready() -> void:
	_pierre.albedo_texture = ROCHE
	_pierre.albedo_color = Color(0.6, 0.6, 0.68)
	_pierre.uv1_triplanar = true
	_pierre.uv1_world_triplanar = true
	_pierre.uv1_scale = Vector3.ONE * 0.15
	_batir_le_mur()
	_batir_les_colonnes()
	_poser_le_sarcophage()
	for x: float in [-24.0, 24.0]:
		for z: float in [10.0, 30.0, 50.0]:
			_torche(Vector3(x, 3.5, z))
	for x: float in [-4.0, 4.0]:
		_torche(Vector3(x, 3.5, 2.2))


## Les torches de la salle s'éteignent une par une, en [param duree_s] secondes.
func eteindre_les_torches(duree_s: float) -> void:
	_changer_les_torches(false, duree_s)


func rallumer_les_torches(duree_s: float) -> void:
	_changer_les_torches(true, duree_s)


func _changer_les_torches(allumees: bool, duree_s: float) -> void:
	if _changement != null:
		_changement.kill()
	_changement = create_tween()
	for torche in torches:
		_changement.tween_callback(func() -> void: torche.visible = allumees)
		_changement.tween_interval(duree_s / torches.size())


func _batir_le_mur() -> void:
	var bord := PORTE.x / 2.0
	for sens: float in [-1.0, 1.0]:
		_bloc(Vector3(sens * (bord + 32.0) / 2.0, HAUTEUR / 2.0, 0.0), Vector3(32.0 - bord, HAUTEUR, 3.0))
	_bloc(Vector3(0.0, (HAUTEUR + PORTE.y) / 2.0, 0.0), Vector3(PORTE.x, HAUTEUR - PORTE.y, 3.0), false)


func _batir_les_colonnes() -> void:
	for z: float in COLONNES_Z:
		for x: float in COLONNES_X:
			_bloc(Vector3(x, HAUTEUR / 2.0, z), Vector3(3.0, HAUTEUR, 3.0))
			torches.append(_torche(Vector3(x - signf(x) * 1.9, 4.0, z)))
	torches.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.position.length() > b.position.length())


func _poser_le_sarcophage() -> void:
	var modele: Node3D = SARCOPHAGE.instantiate()
	modele.scale = Vector3.ONE * 1.6
	modele.position = place("tombeau")
	add_child(modele)
	_bloc(place("tombeau") + Vector3.UP * 0.7, Vector3(3.2, 1.4, 4.8), true, false)


# [param solide] : jamais pour ce qui passe au-dessus d'une route.
func _bloc(centre: Vector3, taille: Vector3, solide := true, visible_ := true) -> void:
	var corps: Node3D = StaticBody3D.new() if solide else Node3D.new()
	corps.position = centre
	if solide:
		var forme := CollisionShape3D.new()
		forme.shape = BoxShape3D.new()
		forme.shape.size = taille
		corps.add_child(forme)
	if visible_:
		var dessin := MeshInstance3D.new()
		dessin.mesh = BoxMesh.new()
		dessin.mesh.size = taille
		dessin.material_override = _pierre
		corps.add_child(dessin)
	add_child(corps)


func _torche(ou: Vector3) -> OmniLight3D:
	var torche: OmniLight3D = FLAMME.instantiate()
	torche.position = ou
	torche.omni_range = 18.0
	torche.light_energy = 4.0
	add_child(torche)
	return torche
