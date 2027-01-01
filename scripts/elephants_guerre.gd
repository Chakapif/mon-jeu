extends Node3D
## =============================================================================
## elephants_guerre.gd — Pose les éléphants de guerre de la carte
## =============================================================================
## Système « elephants_guerre » (data/systemes.json), éteint par défaut. Les postes
## sont dans data/elephants_guerre.json : une carte met les siens dans son dossier
## (data/essai/...). Dans une vague, un éléphant est un ennemi comme un autre et
## n'a besoin d'aucun poste (apparition.gd).

const Apparition := preload("res://scripts/apparition.gd")
const Etalement := preload("res://scripts/etalement.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const HorlogeDuMonde := preload("res://scripts/horloge_du_monde.gd")
const ID := "elephant_guerre"
const HAUT := 60.0  # m : plus haut que tout relief, pour chercher le sol


func _ready() -> void:
	name = "ElephantsGuerre"
	add_to_group("elephants_guerre")
	# Les collisions du terrain n'existent qu'après une image de physique. Puis son tour (etalement.gd).
	await Etalement.son_tour(self, "éléphants de guerre")
	if not is_inside_tree() or HorlogeDuMonde.ennemi_retenu(self, ID):
		return
	for poste: Dictionary in Catalogue.reglages_elephants()["postes"]:
		poser(Vector3(poste["x"], 0.0, poste["z"]), poste.get("cap_degres", 0.0))


## Un éléphant de plus, au sol sous [param lieu], tourné de [param cap_degres].
## null s'il n'y a pas de sol.
func poser(lieu: Vector3, cap_degres := 0.0) -> CharacterBody3D:
	var sol: Variant = PlaceDeCombat.terrain(self, Vector3(lieu.x, HAUT, lieu.z))
	if sol == null:
		push_warning("elephants_guerre.gd : aucun sol en %s" % lieu)
		return null
	var elephant := Apparition.creer(ID)
	elephant.position = Vector3(lieu.x, sol, lieu.z)
	elephant.rotation_degrees.y = cap_degres
	add_child(elephant, true)
	return elephant
