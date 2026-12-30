extends "res://scripts/lieux/lieu_vivant.gd"
## =============================================================================
## village_abandonne.gd — Des maisons vides, et pourtant une lueur dans l'une d'elles
## =============================================================================
## Rien à combattre, rien d'écrit. Quelqu'un vit encore ici, et ne veut pas être vu.
##   LUEUR   un feu brûle au seuil d'une maison ;
##   NOIR    le héros s'est approché : on a soufflé le feu. Plus tard, il reprend dans une
##           autre maison, la plus loin du héros.
## Places, tailles et temps : data/lieux_vivants/village_abandonne.json.

const DecorDeLieu := preload("res://scripts/lieux/decor/decor_de_lieu.gd")
const Flamme := preload("res://scripts/lieux/flamme.gd")
const LUEUR := "lueur"
const NOIR := "noir"

var decor: DecorDeLieu
var foyers: Array[Node3D] = []


func _preparer() -> void:
	decor = DecorDeLieu.new()
	add_child(decor)
	decor.poser(fiche)
	for ici: Dictionary in fiche["foyers"]:
		var foyer := Flamme.poser(decor, Vector3(ici["x"], decor.sol_ici(ici["x"], ici["z"]) + float(fiche["foyer_haut_m"]), ici["z"]),
				float(fiche["foyer_taille"]), float(fiche["foyer_portee_m"]))
		foyer.eteindre(0.0)
		foyers.append(foyer)


## Celui qui brûle, ou null.
func foyer() -> Node3D:
	for ici: Node3D in foyers:
		if ici.allumee:
			return ici
	return null


func _entrer_dans(nouvelle: String, _avant: String) -> void:
	if nouvelle == LUEUR:
		var choisi := _le_plus_loin()
		choisi.allumer(float(fiche["reprend_s"]))
		noter("le feu reprend à la maison %d, héros à %.0f m" % [foyers.find(choisi), distance_du_heros()])
		return
	for ici in foyers:
		if ici.allumee:
			ici.eteindre(float(fiche["souffle_s"]))
			noter("on souffle le feu de la maison %d, héros à %.0f m de lui" % [foyers.find(ici),
				heros.global_position.distance_to(ici.global_position) if heros != null else INF])


func _vivre(_delta: float) -> void:
	if etape == LUEUR and heros != null and heros.global_position.distance_to(foyer().global_position) < float(fiche["effraye_m"]):
		passer_a(NOIR)


# La première fois, sans héros ou héros au loin : la maison de l'entrée, celle qu'on voit du chemin.
func _le_plus_loin() -> Node3D:
	if distance_du_heros() > float(fiche["rayon_m"]) * 1.5:
		return foyers[0]
	var choisi := foyers[0]
	for ici in foyers:
		if ici.global_position.distance_to(heros.global_position) > choisi.global_position.distance_to(heros.global_position):
			choisi = ici
	return choisi
