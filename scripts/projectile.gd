extends Node3D
## =========================================================================
## projectile.gd — Projectile en ligne droite (poignard lancé...)
## =========================================================================
## Créé par combat_joueur.gd, qui remplit les variables ci-dessous avec les
## données de la capacité. Il s'arrête au premier obstacle, blesse celui-ci
## s'il sait encaisser (subir_degats), et disparaît au bout de sa portée.

## Décor (couche 1), ennemis (couche 2) et arbres (couche 3).
const MASQUE := 7

var direction := Vector3.FORWARD
var vitesse := 0.0
var portee := 0.0
var degats := 0
var chemin_modele := ""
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


func _physics_process(delta: float) -> void:
	var pas := minf(vitesse * delta, portee - parcouru)
	var arrivee := global_position + direction * pas
	var requete := PhysicsRayQueryParameters3D.create(
		global_position, arrivee, MASQUE, [tireur])
	var touche := get_world_3d().direct_space_state.intersect_ray(requete)
	if not touche.is_empty():
		if touche.collider.has_method("subir_degats"):
			touche.collider.subir_degats(degats)
		queue_free()
		return
	global_position = arrivee
	parcouru += pas
	if parcouru >= portee:
		queue_free()
