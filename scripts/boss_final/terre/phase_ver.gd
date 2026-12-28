extends Node3D
## =============================================================================
## phase_ver.gd — Ce que les trois endroits du Ver ont en commun
## =============================================================================
## Un endroit = un nœud de plateforme.tscn (« Sol », « Dos », « Ventre ») dont le
## script hérite de celui-ci. plateforme_terre.gd appelle commencer(), attend
## « finie » (un tiers de sa vie est parti), puis appelle arreter().

signal finie

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const Gestes := preload("res://scripts/boss_final/terre/gestes.gd")
const Calques := preload("res://scripts/calques.gd")

## plateforme_terre.gd : punitions, transport des héros, sons.
var plateforme: Node3D
var reglages: Dictionary
## Ce qu'on frappe (cible_ver.gd), le même du début à la fin.
var ver: CharacterBody3D
var en_cours := false


func commencer() -> void:
	en_cours = true
	visible = true


func arreter() -> void:
	en_cours = false


## L'examen des dégâts de cette phase est fini.
func examen_fini(_reussi: bool) -> void:
	pass


func _physics_process(delta: float) -> void:
	if en_cours:
		_avancer(delta)


func _avancer(_delta: float) -> void:
	pass


## Les héros qui peuvent agir ici.
func joueurs() -> Array:
	return plateforme.joueurs.filter(func(j) -> bool: return Gestes.vivant(j))


## Ceux qu'une attaque peut toucher : debout, ni punis ni portés.
func exposes() -> Array:
	return joueurs().filter(func(j) -> bool: return not plateforme.occupe(j))


func gestes() -> Node:
	return plateforme.gestes


func punir(joueur: Node3D, esprit: String, erreur: String) -> bool:
	return plateforme.punir(joueur, esprit, erreur)


static func a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Une boîte solide et invisible.
static func boite(taille: Vector3, calque := 1) -> StaticBody3D:
	var forme := BoxShape3D.new()
	forme.size = taille
	var collision := CollisionShape3D.new()
	collision.shape = forme
	var corps := StaticBody3D.new()
	corps.collision_layer = calque
	corps.collision_mask = 0
	corps.add_child(collision)
	return corps
