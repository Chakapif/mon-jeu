extends Node3D
## =============================================================================
## chevalier_en_armure.gd — Un chevalier en armure, prêt à poser dans une scène
## =============================================================================
## Carte d'essai, choix provisoire. Le corps vient de outils/chevaliers/chaine.py : os de nos
## humains (noms KayKit), 29 gestes de nos ennemis dans le modèle (Idle, Running_A,
## 1H_Melee_Attack_Chop, Death_A…), version simple au-delà de 15 m. Il n'a ni vie ni coups :
## celui qui le pose les lui donne. Chaque pose et chaque geste a sa ligne au journal.

const CATEGORIE := "chevaliers"

## Le corps (un .glb de assets/creatures/chevaliers-armure/).
@export_file("*.glb") var modele := "res://assets/creatures/chevaliers-armure/aeldric.glb"
## Son nom au journal.
@export var nom := "AELDRIC"
## Le geste du départ, joué en boucle.
@export var geste := "Idle"

var corps: Node3D
var lecteur: AnimationPlayer


func _ready() -> void:
	var scene := load(modele) as PackedScene
	if scene == null:
		_noter("%s : modèle introuvable (%s)" % [nom, modele])
		return
	corps = scene.instantiate()
	add_child(corps)
	var lecteurs := corps.find_children("*", "AnimationPlayer", true, false)
	lecteur = lecteurs[0] if not lecteurs.is_empty() else null
	_noter("%s posé : %s, à (%.1f, %.1f, %.1f)" % [nom, modele.get_file(), global_position.x, global_position.y, global_position.z])
	jouer(geste, true)


## Joue [param nom_du_geste] (en boucle si [param boucle]). Faux s'il ne l'a pas.
func jouer(nom_du_geste: String, boucle := false) -> bool:
	if lecteur == null or not lecteur.has_animation(nom_du_geste):
		_noter("%s : geste « %s » absent" % [nom, nom_du_geste])
		return false
	lecteur.get_animation(nom_du_geste).loop_mode = Animation.LOOP_LINEAR if boucle else Animation.LOOP_NONE
	lecteur.play(nom_du_geste, 0.2)
	_noter("%s : geste %s%s" % [nom, nom_du_geste, " en boucle" if boucle else ""])
	return true


func _noter(texte: String) -> void:
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter(CATEGORIE, texte)
	else:
		print("[%s] %s" % [CATEGORIE, texte])
