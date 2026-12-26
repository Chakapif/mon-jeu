extends Node3D
## =========================================================================
## projectile.gd — Projectile en ligne droite (poignard lancé...)
## =========================================================================
## Créé par combat_joueur.gd (joueur) ou ennemi.gd (tireur), qui remplit les
## variables ci-dessous avec les données de l'attaque. Il s'arrête au premier
## obstacle, blesse celui-ci s'il sait encaisser (ennemi ou joueur), et
## disparaît au bout de sa portée. Il file droit : on l'esquive en bougeant.

const Calques := preload("res://scripts/calques.gd")

## Tir du joueur : décor, arbres et personnages.
const MASQUE_JOUEUR := Calques.OBSTACLES | Calques.PERSONNAGES
## Tir d'un ennemi : décor (le joueur y est) et arbres. Il traverse les ennemis.
const MASQUE_ENNEMI := Calques.OBSTACLES

var direction := Vector3.FORWARD
var vitesse := 0.0
var portee := 0.0
var degats := 0
var chemin_modele := ""
var chemin_effet := ""  # scène d'effet qui suit le projectile (feu, foudre...)
var masque := MASQUE_JOUEUR
var tireur := RID()  # ne se touche pas lui-même

var parcouru := 0.0


func _ready() -> void:
	look_at(global_position + direction,
		Vector3.UP if absf(direction.y) < 0.99 else Vector3.RIGHT)
	if chemin_modele != "":
		var modele := (load(chemin_modele) as PackedScene).instantiate() as Node3D
		modele.rotation.x = -PI / 2.0  # lame du modèle vers +Y -> vers l'avant
		add_child(modele)
	# Orienté après son entrée dans la scène : ne pas glisser depuis avant.
	reset_physics_interpolation()
	if chemin_effet != "":
		add_child((load(chemin_effet) as PackedScene).instantiate())


func _physics_process(delta: float) -> void:
	var pas := minf(vitesse * delta, portee - parcouru)
	var arrivee := global_position + direction * pas
	var requete := PhysicsRayQueryParameters3D.create(
		global_position, arrivee, masque, [tireur])
	var touche := get_world_3d().direct_space_state.intersect_ray(requete)
	if not touche.is_empty():
		_blesser(touche.collider)
		queue_free()
		return
	global_position = arrivee
	parcouru += pas
	if parcouru >= portee:
		queue_free()


func _blesser(cible: Node) -> void:
	if cible.has_method("subir_degats"):
		cible.subir_degats(degats)
	elif cible.is_in_group("joueur"):
		var combat := cible.get_node_or_null("CombatJoueur")
		if combat != null:
			combat.recevoir_degats(degats)
