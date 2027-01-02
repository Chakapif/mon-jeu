extends Node
## =============================================================================
## lieu_vide.gd — Le vide sous le pont : il rend le héros, il garde les gobelins
## =============================================================================
## Tomber du pont ne coûte rien au héros : il est reposé au milieu du pont, avec toute sa vie
## et sa partie. Mort, c'est la scène de la mort qui le ramène. Un ennemi poussé dedans
## meurt, et son corps est reposé au bord pour que son butin soit à portée. Sans cela,
## vagues_chateau.gd le remettrait plus loin sur sa route, plus près du tombeau.
## Partout ailleurs, sortir de la carte est l'affaire de hors_carte.gd.

const Ennemi := preload("res://scripts/ennemi.gd")
const Galeries := preload("res://scripts/mines/lieu_galeries.gd")
const Calques := preload("res://scripts/calques.gd")
const HEROS_Y := -10.0
## Un ennemi, avant les -3 m où les vagues le jugent tombé (SOUS_LE_SOL, vagues_chateau.gd).
const ENNEMI_Y := -1.6
const AU_BORD_M := 4.0  # du milieu du pont, au plus
const MESSAGES := ["Le vide n'a pas voulu de toi. Il a ses goûts.", "Tu tombes. Le vide te renvoie, sans un mot d'excuse.",
	"Personne n'a jamais touché le fond. Toi non plus."]
const DUREE_MESSAGE := 4.0

var _chutes := 0


func _init() -> void:
	name = "Vide"


func _physics_process(_delta: float) -> void:
	for joueur: CharacterBody3D in get_tree().get_nodes_in_group("joueur"):
		if _tombe(joueur, HEROS_Y) and joueur.get_node("CombatJoueur").est_vivant():
			_rendre(joueur)
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		if ennemi is Ennemi and ennemi.est_vivant() and not ennemi.is_in_group("boss") and _tombe(ennemi, ENNEMI_Y):
			_garder(ennemi)


func _tombe(corps: Node3D, bas: float) -> bool:
	return corps.global_position.y < bas and Galeries.LIEU_VIDE.grow(2.0).has_point(Vector2(corps.global_position.x, corps.global_position.z))


func _rendre(joueur: CharacterBody3D) -> void:
	joueur.get_node("VolPlane").arreter()
	_poser(joueur, _sur_le_pont(joueur.global_position, AU_BORD_M))
	joueur.get_node("Ciblage").message(MESSAGES[_chutes % MESSAGES.size()], DUREE_MESSAGE)
	_chutes += 1
	get_node("/root/Debug").noter("chute", "le héros est tombé du pont, repris en %s" % joueur.global_position)


func _garder(ennemi: CharacterBody3D) -> void:
	_poser(ennemi, _sur_le_pont(ennemi.global_position, Galeries.CHEMIN_DU_PONT / 2.0 - 1.0))
	get_node("/root/Debug").annoncer_coup("chute")
	ennemi.subir_degats(ennemi.personnage.obtenir_pv())


# Le pont est bombé : sa hauteur se cherche par le haut.
func _sur_le_pont(ou: Vector3, loin: float) -> Vector3:
	var vide := Galeries.LIEU_VIDE
	var ici := Vector3(clampf(ou.x, -loin, loin), 0.0, clampf(ou.z, vide.position.y + 1.0, vide.end.y - 1.0))
	var touche := get_viewport().world_3d.direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 4.0, ici + Vector3.DOWN, Calques.DECOR))
	return (ici if touche.is_empty() else touche["position"]) + Vector3.UP * 0.1


func _poser(corps: CharacterBody3D, ou: Vector3) -> void:
	corps.global_position = ou
	corps.velocity = Vector3.ZERO
	corps.reset_physics_interpolation()
