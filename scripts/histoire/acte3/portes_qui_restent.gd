extends Node
## =============================================================================
## portes_qui_restent.gd — Les portes de Morvan, encore là quand la partie se rouvre
## =============================================================================
## Décor de 12_le_visiteur.json, dès que Morvan est parti. Ses portes sont posées par sa scène
## (visiteur.gd) et s'en allaient avec la carte : ici, elles reviennent autour de « cour », du côté
## « dos », s'il n'y en a pas déjà. Le héros loin de la cour (« cour_m »), elles se posent quand même,
## dès que la carte des chemins est prête : le repère de l'histoire va tout de suite à la vraie porte.
## Lesquelles sont allumées : portails_de_morvan.gd. Sur la carte d'essai seulement : le grand siège
## n'a pas cette cour.

const PortailsDeMorvan := preload("res://scripts/histoire/acte3/portails_de_morvan.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")

var _deroulement
var _cour := Vector3.ZERO
var _cour_m := 30.0
var _dos := Vector3.BACK  # le côté dégagé de la cour : elles s'y ouvrent toutes, jamais hors des murs
var _attente := 1.0


func poser(deroulement, decor: Dictionary) -> void:
	_deroulement = deroulement
	_cour = Vector3(decor["cour"][0], 0.0, decor["cour"][1])
	_cour_m = float(decor.get("cour_m", 30.0))
	if decor.has("dos"):
		_dos = Vector3(decor["dos"][0], 0.0, decor["dos"][1]).normalized()


func _process(delta: float) -> void:
	_attente -= delta
	if _attente > 0.0 or _deroulement == null:
		return
	_attente = 1.0
	var carte := get_parent()  # celle où la scène de Morvan pose les siennes (histoire.gd)
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if str(get_node("/root/Sauvegarde").carte) not in ["", "essai"]:
		return
	if heros == null or carte.has_node(PortailsDeMorvan.NOM) or PassageMonde.de(heros).ailleurs():
		return
	var vers := _cour - heros.global_position
	vers.y = 0.0
	var depuis := Vector3.INF
	if vers.length() > _cour_m:
		var chemins: Node = Navigation.pour(heros)
		if not is_instance_valid(chemins) or not chemins.est_prete():
			return
		depuis = chemins.point_praticable(_cour)
	PortailsDeMorvan.poser(carte, _deroulement, _cour, _dos, depuis)
	get_node("/root/Debug").noter("histoire", "les portes de Morvan sont toujours dans la cour : %d" % carte.get_node(PortailsDeMorvan.NOM).portails.size())
