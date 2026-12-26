extends Node
## =============================================================================
## fondu_arbres.gd — Un arbre ne bouche jamais la vue
## =============================================================================
## La caméra traverse les arbres (issue #3). Ce qui, d'un arbre, est plus près
## d'elle que le joueur s'efface : on voit à travers un arbre qui contient la
## caméra ou qui passe devant le chevalier. C'est le « fondu selon la distance »
## des matériaux de Godot (en trame de points) ; ce script ne fait que régler sa
## distance sur la longueur du bras de la caméra. Aucun arbre n'est déplacé.
##
## Arbres reconnus : les maillages sous un corps du calque « arbres », et les
## paquets MultiMesh « Arbres_* ». Leurs matériaux sont propres aux arbres :
## buissons et rochers ne s'effacent pas.

const CALQUE_ARBRES := 4   # valeur binaire du calque 3
## L'effacement s'arrête à cette distance devant le joueur (m)...
const MARGE := 0.3
## ...et se fait progressivement sur cette longueur (m).
const LARGEUR := 1.0

var materiaux: Array[BaseMaterial3D] = []

var _longueur := -1.0

@onready var _bras: SpringArm3D = $"../CameraPivot/PitchPivot/SpringArm3D"


func _ready() -> void:
	# Différé : le joueur est prêt avant que le reste de la scène le soit.
	_chercher.call_deferred()


func _process(_delta: float) -> void:
	var longueur := _bras.get_hit_length()
	if absf(longueur - _longueur) > 0.05:
		_longueur = longueur
		_regler()


func _chercher() -> void:
	var scene := get_parent().get_parent()
	for maillage: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if _est_un_arbre(maillage):
			_retenir(maillage.mesh)
	for paquet: MultiMeshInstance3D in scene.find_children("Arbres_*", "MultiMeshInstance3D", true, false):
		_retenir(paquet.multimesh.mesh)
	_regler()


func _est_un_arbre(noeud: Node) -> bool:
	while noeud != null:
		var corps := noeud as CollisionObject3D
		if corps != null:
			return corps.collision_layer & CALQUE_ARBRES != 0
		noeud = noeud.get_parent()
	return false


func _retenir(maillage: Mesh) -> void:
	for surface in maillage.get_surface_count():
		var materiau := maillage.surface_get_material(surface) as BaseMaterial3D
		if materiau != null and not materiau in materiaux:
			materiaux.append(materiau)


func _regler() -> void:
	# Distance maximale au-dessus de la minimale : c'est le PROCHE qui s'efface.
	var fin := maxf(_longueur - MARGE, 0.2)
	for materiau in materiaux:
		materiau.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		materiau.distance_fade_min_distance = maxf(fin - LARGEUR, 0.1)
		materiau.distance_fade_max_distance = fin
