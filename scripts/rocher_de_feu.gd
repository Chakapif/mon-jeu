extends "res://scripts/meteore_du_heros.gd"
## =============================================================================
## rocher_de_feu.gd — Le Rocher de feu du magicien : il tombe, il écrase tout
## =============================================================================
## Posé là où il tombera par pouvoirs.gd, qui remplit « fiche ». Comme un météore de la pluie
## (annonce au sol, chute, cratère), mais seul, bien plus gros, et tout proche : sa vue est
## rocher_de_feu_vue.gd. Pendant la préparation, c'est rocher_suspendu.gd qu'on voit.

const LaVue := preload("res://scripts/rocher_de_feu_vue.gd")
const Tourbillon := preload("res://scripts/tourbillon.gd")
const PIERRES := "rocher_de_feu_pierres"
const ASPIRE := "tourbillon"
const TEINTE_ASPIRE := Color(1.0, 0.55, 0.2)
const SECOUE := Vector2(0.45, 0.15)  # la caméra : tout près, et à LOIN_M
const LOIN_M := 25.0
const CRATERE_EN_L_AIR_S := 1.5      # rien au sol : juste le temps de finir les flammes

## D'où il tombe, Vector3.INF : du haut du ciel.
var depart := Vector3.INF
## Vrai : il éclate sur quelqu'un qui vole.
var en_l_air := false


func _init() -> void:
	super()
	name = "RocherDeFeu"
	son = "rocher_de_feu_choc"
	teinte = Color(1.0, 0.5, 0.15, 0.45)


func _ready() -> void:
	var aspiration: Dictionary = {} if en_l_air else fiche.get("aspiration", {})
	# Il attend que la foule soit serrée, et tombe à la fin.
	fiche = fiche.merged({"annonce_s": maxf(float(fiche["chute_s"]), float(aspiration.get("duree", 0.0)))})
	if en_l_air:
		fiche["cratere_s"] = CRATERE_EN_L_AIR_S
	super()
	if not aspiration.is_empty():
		_aspirer(aspiration)


func _aspirer(aspiration: Dictionary) -> void:
	var tourbillon := Tourbillon.new()
	tourbillon.capacite = aspiration
	tourbillon.couleur = TEINTE_ASPIRE
	add_child(tourbillon)
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(ASPIRE, global_position)


func _vue() -> GDScript:
	return LaVue


func _frapper() -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(PIERRES, global_position)
	super()
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros != null and heros.has_node("Impact"):
		heros.get_node("Impact").secouer(lerpf(SECOUE.x, SECOUE.y, clampf(heros.global_position.distance_to(global_position) / LOIN_M, 0.0, 1.0)))
