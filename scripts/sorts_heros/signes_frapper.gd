extends Node
## =============================================================================
## signes_frapper.gd — Tourbillon, coup brutal, flèche explosive et éventail, en réaliste
## =============================================================================
## À la place de signes_frappes.gd, seulement si beaux_sorts.gd est là. Suit les signaux de
## frappes_talents.gd et de fleche_explosive.gd ; les recettes sont dans
## effets_sorts_heros.gd. Rien ici ne touche au jeu.
## La trace de la lame, les éclats du coup et la traînée des tirs : effets_heros.gd.

const CoupDonne := preload("res://scripts/coup_donne.gd")
const Effets := preload("res://scripts/sorts_heros/effets_sorts_heros.gd")
const FlecheExplosive := preload("res://scripts/fleche_explosive.gd")
const TIRS := "projectiles_joueur"
const EVENTAIL := "tir_en_eventail"

var _frappes: Node
var _joueur: CharacterBody3D
var _effets: Node
var _ronde: Node3D
var _image_du_brutal := -1  # celle où le coup brutal s'abat


func _ready() -> void:
	name = "Signes"
	_frappes = get_parent()
	var combat := _frappes.get_parent().get_parent()
	_joueur = combat.get_parent()
	_effets = Effets.de(self)
	_frappes.tourbillon_commence.connect(_sur_tourbillon)
	_frappes.tourbillon_fini.connect(_arreter_la_ronde)
	_frappes.fleche_sautee.connect(func(point: Vector3) -> void: _effets.faire_sauter(_monde(), point,
		float(Catalogue.obtenir_capacite(_frappes.FLECHE)["rayon_explosion"])))
	combat.capacite_appliquee.connect(func(capacite: Dictionary) -> void:
		if capacite["id"] == _frappes.BRUTAL:
			_image_du_brutal = Engine.get_physics_frames()
		elif capacite["id"] == EVENTAIL:
			_effets.decocher(_monde(), _joueur.global_position, Vector3(sin(_joueur.cap), 0.0, cos(_joueur.cap)),
				int(capacite["nombre"]), deg_to_rad(float(capacite["ecart_degres"]))))
	combat.coup_porte.connect(_sur_coup)
	_monde().child_entered_tree.connect(_sur_arrivant)
	get_node("/root/Joueur").coup_donne.connect(_sur_blessure)


func _monde() -> Node3D:
	return _joueur.get_parent()


# La poussière sort du sol où il est, même quand il avance.
func _process(_delta: float) -> void:
	if is_instance_valid(_ronde):
		_effets.suivre_la_ronde(_ronde)


func _sur_tourbillon(rayon: float) -> void:
	_arreter_la_ronde()
	_ronde = _effets.tourner(_joueur, rayon, float(_frappes._fiche["duree"]), int(_frappes._fiche["nombre"]))


func _arreter_la_ronde() -> void:
	if is_instance_valid(_ronde):
		_effets.finir_la_ronde(_ronde)
	_ronde = null


func _sur_coup(cible: Node3D, _degats: int) -> void:
	if Engine.get_physics_frames() == _image_du_brutal:
		_effets.abattre(_monde(), cible.global_position)


# Une flèche entre dans la scène : elle n'a pas encore son modèle ni sa mèche.
func _sur_arrivant(noeud: Node) -> void:
	if not noeud.is_in_group(TIRS):
		return
	if noeud is FlecheExplosive:
		noeud.ready.connect(func() -> void: _effets.allumer_la_meche(noeud), CONNECT_ONE_SHOT)
		noeud.plantee.connect(func() -> void:
			if noeud._porteur == null:
				_effets.planter(_monde(), null, noeud.global_position, noeud.direction))
	elif "chemin_effet" in noeud and noeud.chemin_effet == "" and noeud.chemin_modele != "":  # pas un météore
		_effets.suivre_la_fleche(_monde(), noeud, noeud.sort == EVENTAIL)


# La flèche explosive n'est pas du feu dans capacites.json, mais sa flamme roussit.
func _sur_blessure(cible: Node3D, sort: String, _voulu: int, pris: int, evite: String, _critique: bool) -> void:
	if sort == _frappes.FLECHE and (pris > 0 or evite == CoupDonne.MANNEQUIN):
		_effets.roussir(cible)
