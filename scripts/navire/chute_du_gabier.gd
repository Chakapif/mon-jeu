extends Node3D
## =============================================================================
## chute_du_gabier.gd — Un mort tombe des cordages sur le héros
## =============================================================================
## Une corde pend, molle. Elle se tend d'un coup au-dessus du héros, le bois cède sous un
## bord de braise : il faut s'écarter. Puis le gabier s'abat, et se bat comme un autre.
## Enfant du navire : tout avance avec lui.

signal finie

const CoupDuBord := preload("res://scripts/navire/coup_du_bord.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const EffetsHeros := preload("res://scripts/effets_heros/effets_heros.gd")
const ANNONCE := preload("res://scenes/effets_zone/annonce.tscn")

var _equipage: Node3D
var _fiche: Dictionary
var _reglages: Dictionary
var _annonce: Node3D
var _corde: MeshInstance3D
var _mort: CharacterBody3D
var _temps := 0.0


func _init(equipage: Node3D, fiche: Dictionary) -> void:
	name = "ChuteDuGabier"
	_equipage = equipage
	_fiche = fiche
	_reglages = equipage.reglages["gestes"]["chute"]


func _ready() -> void:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var ici: Vector3 = _equipage.pont.to_local(heros.global_position)
	position = _equipage.pont.au_sol(_equipage.pont.place_libre(ici))
	_tendre_la_corde()
	_annonce = ANNONCE.instantiate()
	_annonce.boss = "pierre"
	_annonce.geste = "esquiver"
	add_child(_annonce)
	var zone: Array = _annonce.rond(_reglages["rayon_m"])
	_annonce.annoncer(global_transform, zone[0], zone[1], global_position + Vector3.UP * 5.0)
	_noter("annoncé")


func _physics_process(delta: float) -> void:
	_temps += delta
	var annonce: float = _reglages["annonce_s"]
	var chute: float = _reglages["chute_s"]
	if _mort != null:
		return
	_annonce.suivre(clampf(_temps / annonce, 0.0, 1.0))
	_corde.position.x = sin(_temps * 38.0) * 0.05 * (1.0 - _temps / annonce)
	if _temps >= annonce - chute and not has_node("Tombe"):
		_faire_tomber(chute)
	if _temps >= annonce:
		_s_abattre()


# Pendant la chute il n'est qu'une image ; l'ennemi se dresse à l'impact.
func _faire_tomber(duree: float) -> void:
	var ombre := MeshInstance3D.new()
	ombre.name = "Tombe"
	var corps := CapsuleMesh.new()
	corps.radius = 0.32
	corps.height = 1.7
	ombre.mesh = corps
	var noir := StandardMaterial3D.new()
	noir.albedo_color = Color(0.05, 0.06, 0.06)
	noir.roughness = 1.0
	ombre.material_override = noir
	ombre.position.y = _fiche["haut"]
	add_child(ombre)
	create_tween().tween_property(ombre, "position:y", 0.85, duree).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


func _s_abattre() -> void:
	$Tombe.queue_free()
	_annonce.frapper()
	EffetsHeros.jouer(_equipage.get_parent(), "choc_sol", global_position + Vector3.UP * 0.1, Vector3.UP, global_position.y)
	_mort = _equipage.poser(_fiche["id"], position)
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var suite := "esquivé"
	if heros != null and heros.get_node("CombatJoueur").est_vivant() and touche(heros.global_position):
		get_node("/root/Debug").annoncer_attaque(_mort, "chute")
		suite = CoupDuBord.porter(heros, _reglages["part"], false, _mort.rarete_de_reference(), _mort.personnage.obtenir_nom())
	CoupEvite.juger(get_tree(), touche, _mort, "chute")
	_noter(suite)
	finie.emit()
	var retombe := create_tween()
	retombe.tween_property(_corde, "scale:y", 0.02, 0.8)
	retombe.tween_interval(3.0)  # ce qui reste de l'annonce finit de s'effacer
	retombe.tween_callback(queue_free)


## Vrai si [param point] est sous lui.
func touche(point: Vector3) -> bool:
	return CoupDuBord.a_plat(point, global_position) <= float(_reglages["rayon_m"]) and absf(point.y - global_position.y) < 2.0


func _tendre_la_corde() -> void:
	var haut: float = _fiche["haut"]
	var brin := CylinderMesh.new()
	brin.top_radius = 0.035
	brin.bottom_radius = 0.035
	brin.height = haut
	brin.radial_segments = 6
	var chanvre := StandardMaterial3D.new()
	chanvre.albedo_color = Color(0.2, 0.18, 0.14)
	chanvre.roughness = 1.0
	_corde = MeshInstance3D.new()
	_corde.name = "Corde"
	_corde.mesh = brin
	_corde.material_override = chanvre
	_corde.position.y = haut / 2.0
	add_child(_corde)


func _noter(suite: String) -> void:
	get_node("/root/Debug").noter("combat", "chute du gabier : %s" % suite)
