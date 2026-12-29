extends Node
## =============================================================================
## signes_coups.gd — Les coups d'arme et la brûlure du feu, en réaliste
## =============================================================================
## Posé par sorts_talents.gd quand « beaux_sorts » est allumé. La lame laisse son passage
## dans l'air, un corps entamé perd des éclats de sa matière, le feu le roussit. Les
## recettes sont dans effets_sorts_heros.gd. Rien ici ne touche au jeu.

const Effets := preload("res://scripts/sorts_heros/effets_sorts_heros.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")

var _joueur: CharacterBody3D
var _effets: Node:  # créé au premier besoin : beaux_sorts.gd naît après le héros
	get:
		if not is_instance_valid(_effets):
			_effets = Effets.de(self)
		return _effets
var _sillage: Node3D
var _entailles := 0.0  # combien viennent de partir : une mêlée ne remplit pas l'écran


func _ready() -> void:
	name = "Coups"
	var combat: Node = get_parent().get_parent()
	_joueur = combat.get_parent()
	combat.geste_joue.connect(_sur_geste)
	get_node("/root/Joueur").coup_donne.connect(_sur_blessure)


func _process(delta: float) -> void:
	_entailles = maxf(_entailles - delta * 12.0, 0.0)


# Un geste de mêlée, frappe automatique comprise : la lame laisse son passage dans l'air.
func _sur_geste(clip: String, duree: float) -> void:
	if not "Melee" in clip:
		return
	if is_instance_valid(_sillage):
		_sillage.finir()
	_sillage = _effets.fendre_l_air(_joueur, duree)


# Tout coup d'arme qui entame un corps en détache un peu ; le feu le roussit.
func _sur_blessure(cible: Node3D, sort: String, _voulu: int, pris: int, evite: String, critique: bool) -> void:
	if pris <= 0 and evite != CoupDonne.MANNEQUIN:
		return
	var fiche := Catalogue.obtenir_capacite(sort)
	if fiche.get("element", "") == "feu":
		_effets.roussir(cible)
		return
	if sort != "auto_attaque" and fiche.get("type", "") != "physique":
		return
	if _entailles >= float(_effets.sorts["coups"]["au_plus"]):
		return
	_entailles += 1.0
	var fort := 1.0 if sort == "auto_attaque" else 1.4
	_effets.entailler(_joueur.get_parent(), cible, _joueur.global_position, fort + (0.6 if critique else 0.0))
