extends Node3D
## =============================================================================
## hache_volante.gd — La hache lancée : elle part, traverse la foule et revient
## =============================================================================
## Créée par pouvoirs.gd. Chaque ennemi prend un coup à l'aller et un au retour.
## Un mur ou un arbre lui fait faire demi-tour. Le retour suit le héros, sans
## jamais buter : on ne perd pas son arme.

const CoupDonne := preload("res://scripts/coup_donne.gd")
const Explosion := preload("res://scripts/explosion.gd")
const HAUTEUR := Vector3(0.0, 1.1, 0.0)
const TOURS_PAR_S := 3.5
const RETOUR_MAX_S := 3.0

var direction := Vector3.FORWARD
var distance := 14.0
var vitesse := 22.0
var rayon := 1.5
var degats := 0
var recul := 1.0
var chemin_modele := ""
## La capacité qui la lance, pour le fichier de partie.
var sort := ""
var heros: Node3D
## Qui peut être touché : donné par pouvoirs.gd, qui connaît les règles.
var ennemis: Callable

var _parcouru := 0.0
var _revient := false
var _retour_depuis := 0.0
var _deja := {}  # identifiant d'ennemi -> true, vidé au demi-tour
var _lame: Node3D


func _ready() -> void:
	add_to_group("projectiles_joueur")
	_lame = Node3D.new()
	add_child(_lame)
	if chemin_modele != "":
		var modele := (load(chemin_modele) as PackedScene).instantiate() as Node3D
		modele.scale = Vector3.ONE * 1.6
		modele.rotation.z = PI / 2.0  # à plat : elle tourne comme une hélice
		_lame.add_child(modele)
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(heros):
		queue_free()
		return
	_lame.rotate_y(TAU * TOURS_PAR_S * delta)
	var pas := vitesse * delta
	if _revient:
		_retour_depuis += delta
		var vers := heros.global_position + HAUTEUR - global_position
		if vers.length() <= pas + 0.5 or _retour_depuis > RETOUR_MAX_S:
			queue_free()
			return
		global_position += vers.normalized() * pas
	else:
		var arrivee := global_position + direction * pas
		var mur := Explosion.obstacle(get_parent(), global_position, arrivee + direction * 0.3)
		_parcouru += pas
		if not mur.is_empty() or _parcouru >= distance:
			_revient = true
			_deja.clear()
		else:
			global_position = arrivee
	for ennemi: Node3D in ennemis.call():
		if _deja.has(ennemi.get_instance_id()) or Explosion.distance_au_corps(global_position, ennemi) > rayon:
			continue
		_deja[ennemi.get_instance_id()] = true
		get_node("/root/Debug").annoncer_coup(sort)
		CoupDonne.porter(ennemi, roundi(degats * Styles.facteur_contre(get_node("/root/Joueur"), ennemi)))
		if is_instance_valid(ennemi) and ennemi.has_method("repousser"):
			ennemi.repousser(direction if not _revient else -direction, recul)
