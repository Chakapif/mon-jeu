extends Node
## =============================================================================
## tir_de_vague.gd — Un arbalétrier ou un mage de vague vise, puis tire
## =============================================================================
## Posé sur un tireur par vagues_chateau.gd (assauts.json, « tirs »), à la place d'un coup
## levé (ennemi.gd, « coup_leve »). Il reste planté « vise_s » secondes au bout d'une ligne
## jaune : c'est exactement le chemin de son tir, elle ne suit plus le héros. Un squelette
## qui passe devant arrête le tir. Frappé pendant qu'il vise, il ne tire pas.

const Calques := preload("res://scripts/calques.gd")
const Effets := preload("res://scripts/effets_danger.gd")
const Cibles := preload("res://scripts/cibles_des_ennemis.gd")
const JAUNE := Color(1.0, 0.82, 0.15)  # comme un gros coup que le bouclier arrête
const GROUPE := "lignes_de_tir"
const BOUGE_M := 0.5  # emporté plus loin que cela, à plat, il ne vise plus rien

var _tireur: CharacterBody3D
var _fiche: Dictionary
var _reste := -1.0  # secondes avant le tir, négatif : il ne vise pas
var _depart := Vector3.ZERO
var _direction := Vector3.FORWARD
var _ligne: Node3D


func _init(tireur: CharacterBody3D, fiche: Dictionary) -> void:
	name = "TirDeVague"
	_tireur = tireur
	_fiche = fiche


func leve() -> bool:
	return _reste >= 0.0


## Un coup reçu l'arrête : sauter dans la foule protège des tirs.
func tient_bon() -> bool:
	return false


func depart() -> Vector3:
	return _depart


func direction() -> Vector3:
	return _direction


## Secondes avant que son tir arrive sur le héros, s'il visait maintenant.
func touche_dans() -> float:
	return float(_fiche["vise_s"]) + _tireur.global_position.distance_to(_tireur._joueur.global_position) \
		/ float(_tireur.attaque["vitesse_projectile"])


## Vrai si aucun mur ni aucun autre squelette n'est entre lui et le héros.
func degage() -> bool:
	var touche := _premier_obstacle(_oeil(), Cibles.point_vise(_tireur._joueur),
		Calques.OBSTACLES | Calques.PERSONNAGES)
	return touche.is_empty() or touche["collider"] == _tireur._joueur \
		or is_instance_valid(_tireur.attire_par) and touche["collider"] is Node and touche["collider"].is_in_group("joueur")


func lever(_vers_joueur: Vector3) -> void:
	_reste = float(_fiche["vise_s"])
	_depart = _oeil()
	_direction = (Cibles.point_vise(_tireur._joueur) - _depart).normalized()
	_dessiner()
	# Le geste ralentit : le tir part au moment où la ligne disparaît.
	_tireur._jouer(_tireur.anim_attaque, true)
	_tireur.lecteur.speed_scale = _tireur.delai_impact / _reste


## À chaque image, tant qu'il vise.
func avancer(delta: float) -> void:
	var ecart := _oeil() - _depart
	if _tireur._joueur == null or not _tireur._joueur_vivant() or Vector2(ecart.x, ecart.z).length() > BOUGE_M:
		baisser()
		return
	_reste -= delta
	if _reste >= 0.0:
		return
	baisser()
	_tireur.coup_donne.emit()
	_tireur._tirer(_direction, true)


## Le tir est parti, ou il ne partira pas.
func baisser() -> void:
	_reste = -1.0
	if is_instance_valid(_ligne):
		_ligne.queue_free()
		_ligne = null
		_tireur.lecteur.speed_scale = 1.0


func _oeil() -> Vector3:
	return _tireur.global_position + _tireur.HAUTEUR_TIR


func _premier_obstacle(de: Vector3, a: Vector3, masque: int) -> Dictionary:
	return _tireur.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(de, a, masque, [_tireur.get_rid()]))


func _dessiner() -> void:
	_ligne = Node3D.new()
	_ligne.name = "LigneDeTir"
	_ligne.top_level = true
	_ligne.add_to_group(GROUPE)
	_ligne.set_meta("tir", self)
	_tireur.add_child(_ligne)
	_ligne.global_position = _tireur.global_position
	var portee := float(_tireur.attaque["portee"])
	var exclus: Array[RID] = [_tireur.get_rid()]
	exclus.append_array(Cibles.corps_a_ignorer(_tireur))
	var mur := _tireur.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(_depart, _depart + _direction * portee, Calques.OBSTACLES, exclus))
	if not mur.is_empty():
		portee = _depart.distance_to(mur["position"])
	var a_plat := (_direction * Vector3(1, 0, 1)).normalized()
	var zone := Effets.couloir(_ligne, a_plat, maxf(portee, 1.0), float(_fiche["demi_largeur_m"]), Color(JAUNE, 0.25))
	# Il y en a presque toujours une : l'écran doit continuer à trembler sous les coups du héros.
	zone.remove_from_group("annonce_sol")
	zone.create_tween().tween_property(zone.material_override, "albedo_color:a", 0.8, _reste)
