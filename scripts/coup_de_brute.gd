extends Node
## =============================================================================
## coup_de_brute.gd — La hache levée de la Brute
## =============================================================================
## Posé sur un ennemi par vagues_chateau.gd (assauts.json, « speciaux », « coup »). Il reste
## planté « leve_s » secondes, la hache levée, au bord d'une zone rouge exactement de la
## taille de ce qui touche. Le héros encore dedans à la fin perd « part_de_vie » de sa vie
## maximale, quels que soient son niveau et son armure. Les coups reçus ne l'arrêtent pas.
## Elle crie en levant sa hache : on l'entend quand la foule cache la zone.

const Effets := preload("res://scripts/effets_danger.gd")
const ROUGE := Color(1.0, 0.04, 0.02, 0.5)  # comme les gardiens
const GROUPE := "coups_de_brute"
const TETE := Vector3.UP * 3.0  # m : d'où part le cri

var _ennemi: CharacterBody3D
var _fiche: Dictionary
var _reste := -1.0  # secondes avant le coup, négatif : hache baissée
var _devant := Vector3.BACK
var _zone: Node3D
var _voix: AudioStreamPlayer3D  # null si le son manque
var _cri := 0.0  # secondes de cri qui restent, en temps de jeu


func _init(ennemi: CharacterBody3D, fiche: Dictionary) -> void:
	name = "CoupDeBrute"
	_ennemi = ennemi
	_fiche = fiche


func _ready() -> void:
	add_to_group(GROUPE)
	_voix = get_node("/root/Sons").donner_une_voix("cri_de_brute", self)


func leve() -> bool:
	return _reste >= 0.0


func retombe_dans() -> float:
	return _reste


func crie() -> bool:
	return _cri > 0.0


func voix() -> AudioStreamPlayer3D:
	return _voix


## Les coups reçus ne l'arrêtent pas.
func tient_bon() -> bool:
	return leve()


func lever(vers_joueur: Vector3) -> void:
	_reste = float(_fiche["leve_s"])
	_ennemi._recharge += _reste  # le repos compte après le coup
	_devant = Vector3(vers_joueur.x, 0.0, vers_joueur.z).normalized()
	_zone = Node3D.new()
	_zone.name = "ZoneBrute"
	_zone.top_level = true
	_ennemi.add_child(_zone)
	_zone.global_position = _ennemi.global_position
	Effets.cone(_zone, _devant, float(_fiche["rayon_m"]), float(_fiche["demi_angle"]), ROUGE)
	# Le geste ralentit : la hache retombe quand la zone disparaît.
	_ennemi._jouer(_ennemi.anim_attaque, true)
	_ennemi.lecteur.speed_scale = _ennemi.delai_impact / _reste
	_crier()


# Devant la herse, deux Brutes lèvent parfois leur hache ensemble. Un seul cri à la fois :
# celui de la plus proche du héros, c'est elle qui le menace.
func _crier() -> void:
	if _voix == null:
		return
	for autre in get_tree().get_nodes_in_group(GROUPE):
		if autre == self or not autre.crie():
			continue
		if autre.loin_du_heros() < loin_du_heros():
			return
		autre.se_taire()
	_voix.global_position = _ennemi.global_position + TETE
	_voix.play()
	_cri = _voix.stream.get_length() / _voix.pitch_scale


func se_taire() -> void:
	_cri = 0.0
	if _voix != null:
		_voix.stop()


func loin_du_heros() -> float:
	var heros: Node3D = _ennemi._joueur
	return _ennemi.global_position.distance_to(heros.global_position) if heros != null else INF


## À chaque image, tant que la hache est levée.
func avancer(delta: float) -> void:
	if _ennemi._joueur == null or not _ennemi._joueur_vivant():
		baisser()
		return
	_reste -= delta
	_cri -= delta
	if _reste >= 0.0:
		return
	var atteint: bool = touche(_ennemi._joueur.global_position) and _ennemi._voit_joueur()
	baisser()
	_ennemi.coup_donne.emit()
	if atteint:
		_ennemi._joueur.get_node("CombatJoueur").recevoir_part_de_vie(float(_fiche["part_de_vie"]), _ennemi.personnage.obtenir_nom())


## Le coup est donné, ou il ne partira pas.
func baisser() -> void:
	_reste = -1.0
	se_taire()
	if is_instance_valid(_zone):
		_zone.queue_free()
		_zone = null
		_ennemi.lecteur.speed_scale = 1.0


## Vrai si [param point] est dans la zone rouge. Un double saut passe au-dessus.
func touche(point: Vector3) -> bool:
	var ecart := point - _zone.global_position
	var a_plat := Vector2(ecart.x, ecart.z)
	return a_plat.length() <= float(_fiche["rayon_m"]) and absf(ecart.y) < float(Styles.reglages()["hauteur_des_zones_m"]) \
		and (a_plat.length() < 0.01 or absf(Vector2(_devant.x, _devant.z).angle_to(a_plat)) <= deg_to_rad(float(_fiche["demi_angle"])))
