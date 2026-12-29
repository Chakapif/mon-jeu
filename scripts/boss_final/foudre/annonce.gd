extends Node3D
## =============================================================================
## annonce.gd — Le dessin d'un danger au sol, et rien d'autre
## =============================================================================
## Un cercle de [param rayon] mètres. Celui qui l'appelle décide de la place, de la zone
## touchée et du délai, puis dit où il en est avec avancer(). Refaire ce dessin ne change
## donc aucune règle. Qui s'en sert : eclairs_du_ciel.gd (éclair, décharge des portes et du
## grand circuit) et passages/mur.gd (plongeon).

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const AU_DESSUS_DU_SOL := 0.08
## Toutes les annonces posées y sont : le courant du décor se tait autour (plateforme.gd).
const GROUPE := "annonces_de_la_foudre"

var _rayon := 3.0
var _disque: MeshInstance3D


func _init(rayon := 3.0) -> void:
	_rayon = rayon
	top_level = true
	add_to_group(GROUPE)


## Sa zone : place et rayon.
func zone() -> Vector4:
	return Vector4(global_position.x, global_position.y, global_position.z, _rayon)


func _ready() -> void:
	var tour := Formes.anneau(_rayon, 0.18, Formes.lumineuse(Formes.couleur("rouge")))
	_disque = Formes.cylindre(_rayon, _rayon, 0.03, Formes.lumineuse(Formes.couleur("rouge", 0.45)))
	for piece: MeshInstance3D in [tour, _disque]:
		piece.position.y = AU_DESSUS_DU_SOL
		add_child(piece)
	avancer(0.0)


## De 0 (il s'annonce) à 1 (il tombe). Le disque grandit jusqu'au cercle ; rien ne clignote.
func avancer(part: float) -> void:
	_disque.scale = Vector3(maxf(part, 0.05), 1.0, maxf(part, 0.05))
