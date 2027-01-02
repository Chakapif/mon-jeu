extends Node
## =============================================================================
## lieu_sons.gd — Ce qu'on entend dans la mine sans que personne n'ait rien fait
## =============================================================================
## La caverne qui gronde, les gouttes, la foule qui grossit, un gobelin ou un troll qui
## crie, et la musique du démon tant qu'il est là. Les sons des coups, des tambours, de la
## porte et des feux partent de là où ils se font. Quel fichier pour quoi : sons_mines.json.

const Demon := preload("res://scripts/mines/demon.gd")
const ENTRE_REGARDS_S := 0.25
const FOULE_M := 45.0         # au-delà, on n'entend pas la foule
const FOULE_DES := 30.0       # à ce nombre, elle est à pleine force
const GOUTTE_S := Vector2(3.0, 9.0)   # le temps entre deux, au moins et au plus
const CRI_S := Vector2(1.5, 5.0)
const PART_DES_TROLLS := 0.3  # d'un cri sur tant, quand il y en a un
const SORTES_DE_TROLLS := ["troll", "grand_troll"]
const BOUCLES := ["caverne", "foule_des_mines", "musique_du_demon"]

var _avant_de_regarder := 0.0
var _avant_la_goutte := 4.0
var _avant_le_cri := 0.0

@onready var _sons: Node = get_node("/root/Sons")
@onready var _vagues: Node3D = get_node("../Vagues")
@onready var _heros: CharacterBody3D = get_node("../Player")


func _init() -> void:
	name = "SonsDuLieu"


# Les lecteurs vivent plus longtemps que la carte.
func _exit_tree() -> void:
	for boucle: String in BOUCLES:
		_sons.regler_boucle(boucle, 0.0)
	_sons.get_node("Jeu").musique_a_part = false


func _process(delta: float) -> void:
	_avant_la_goutte -= delta
	if _avant_la_goutte <= 0.0:
		_avant_la_goutte = randf_range(GOUTTE_S.x, GOUTTE_S.y)
		_sons.jouer("goutte", _heros.global_position + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(4.0, 14.0))
	_avant_de_regarder -= delta
	if _avant_de_regarder <= 0.0:
		_avant_de_regarder = ENTRE_REGARDS_S
		_regarder()


func _regarder() -> void:
	# Son étape, pas ses signaux : mort, ou la manche arrêtée, il repart sans le dire.
	var demon: bool = get_parent().demon.etape in [Demon.Etape.NOIR, Demon.Etape.COMBAT]
	_sons.get_node("Jeu").musique_a_part = demon
	_sons.regler_boucle("musique_du_demon", 1.0 if demon else 0.0)
	_sons.regler_boucle("caverne", 1.0)
	var proches: Array = _vagues.ennemis_vivants().filter(func(e: Node3D) -> bool:
		return e.global_position.distance_to(_heros.global_position) < FOULE_M)
	_sons.regler_boucle("foule_des_mines", proches.size() / FOULE_DES)
	_avant_le_cri -= ENTRE_REGARDS_S
	if _avant_le_cri <= 0.0 and not proches.is_empty():
		_avant_le_cri = randf_range(CRI_S.x, CRI_S.y)
		_crier(proches)


func _crier(proches: Array) -> void:
	var trolls := proches.filter(func(e: Node3D) -> bool: return e.get_meta("sorte", "") in SORTES_DE_TROLLS)
	var troll := not trolls.is_empty() and randf() < PART_DES_TROLLS
	var qui: Node3D = (trolls if troll else proches).pick_random()
	if troll or qui not in trolls:
		_sons.jouer("troll_gronde" if troll else "gobelin_crie", qui.global_position + Vector3.UP * 1.5)
