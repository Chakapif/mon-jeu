extends Node
## =========================================================================
## combat_joueur.gd — Attaque au clic gauche et dégâts reçus par le joueur
## =========================================================================
## Composant posé sous le nœud Player (scenes/player.tscn), pour ne rien
## toucher à player.gd.
##
## - Clic gauche (action "attaquer") : frappe l'ennemi vivant le plus proche
##   à portée, et tourne le chevalier vers lui.
## - Les points de vie sont ceux du composant StatsVitales du joueur, que
##   l'interface (barre de vie) écoute.

@export var degats: int = 25             # 3 coups pour un ennemi à 75 PV
@export var cadence_attaque: float = 0.7 # secondes entre deux coups
@export var delai_impact: float = 0.2    # entre le clic et le coup
@export var portee_attaque: float = 2.4  # mètres, de centre à centre
## Aucune vraie animation de coup n'existe dans le dépôt : Hit_A en tient lieu.
@export var anim_attaque: String = "Hit_A"
## Ajoute l'interface (hud.tscn) si la scène n'en contient pas déjà une.
@export var ajouter_interface_si_absente: bool = true

var stats: StatsVitales

var _joueur: CharacterBody3D
var _recharge := 0.0
var _impact_dans := -1.0
var _cible: Node3D
var _lecteur: AnimationPlayer
var _anim_avant_coup := ""


func _ready() -> void:
	_joueur = get_parent() as CharacterBody3D
	_joueur.add_to_group("joueur")

	# On réutilise le StatsVitales du joueur s'il existe, sinon on en crée un.
	for enfant in _joueur.get_children():
		if enfant is StatsVitales:
			stats = enfant
	if stats == null:
		stats = StatsVitales.new()
		stats.name = "StatsVitales"
		_joueur.add_child.call_deferred(stats)

	# Différé : le reste de la scène (Knight, interface) doit être prêt.
	_preparer_animation.call_deferred()
	_brancher_interface.call_deferred()


func _preparer_animation() -> void:
	_lecteur = _joueur.get_node_or_null("AnimationPlayer")
	var chevalier := _joueur.get_node_or_null("Knight")
	if _lecteur == null or chevalier == null:
		return
	AnimationsKayKit.charger(_lecteur, chevalier, "combat", [anim_attaque], [])
	_lecteur.animation_finished.connect(_sur_animation_finie)


func _brancher_interface() -> void:
	for noeud in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if noeud.has_method("definir_stats_vitales"):
			noeud.definir_stats_vitales(stats)
			return
	if ajouter_interface_si_absente:
		var interface: Node = (load("res://scenes/hud.tscn") as PackedScene).instantiate()
		add_child(interface)
		interface.definir_stats_vitales(stats)


# "_unhandled_input" : un clic sur un bouton de l'interface n'attaque pas.
func _unhandled_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("attaquer"):
		attaquer()


func attaquer() -> void:
	if _recharge > 0.0 or not est_vivant():
		return
	_recharge = cadence_attaque
	_impact_dans = delai_impact
	_cible = _ennemi_le_plus_proche()

	var chevalier := _joueur.get_node_or_null("Knight") as Node3D
	if _cible != null and chevalier != null:
		var vers := _cible.global_position - _joueur.global_position
		chevalier.rotation.y = atan2(vers.x, vers.z)
	_jouer_coup()


func _physics_process(delta: float) -> void:
	_recharge = maxf(_recharge - delta, 0.0)
	if _impact_dans < 0.0:
		return
	_impact_dans -= delta
	if _impact_dans < 0.0 and est_vivant() and _cible != null and _a_portee(_cible):
		_cible.subir_degats(degats)


func recevoir_degats(montant: int) -> void:
	stats.blesser(montant)


func est_vivant() -> bool:
	return stats != null and not stats.est_mort()


func _distance(ennemi: Node3D) -> float:
	var vers := ennemi.global_position - _joueur.global_position
	return Vector2(vers.x, vers.z).length()


func _a_portee(ennemi: Node3D) -> bool:
	return _distance(ennemi) <= portee_attaque \
		and absf(ennemi.global_position.y - _joueur.global_position.y) < 2.0


func _ennemi_le_plus_proche() -> Node3D:
	var meilleur: Node3D = null
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		if ennemi.est_vivant() and _a_portee(ennemi):
			if meilleur == null or _distance(ennemi) < _distance(meilleur):
				meilleur = ennemi
	return meilleur


func _jouer_coup() -> void:
	if _lecteur == null or not _lecteur.has_animation("combat/" + anim_attaque):
		return
	if not String(_lecteur.assigned_animation).begins_with("combat/"):
		_anim_avant_coup = _lecteur.assigned_animation
	_lecteur.stop()
	_lecteur.play("combat/" + anim_attaque)


# player.gd ne relance une animation que quand son état change : après le
# coup, on remet donc nous-mêmes celle qui tournait avant.
func _sur_animation_finie(nom: StringName) -> void:
	if String(nom).begins_with("combat/") and _lecteur.has_animation(_anim_avant_coup):
		_lecteur.play(_anim_avant_coup)
