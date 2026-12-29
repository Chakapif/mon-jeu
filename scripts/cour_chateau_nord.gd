extends Node3D
## =============================================================================
## cour_chateau_nord.gd — Les petites portes de la Forteresse du Nord s'ouvrent
## =============================================================================
## Posé sur la cour (scenes/chateau_nord/cour.tscn). Un pan garde une collision d'un seul
## bloc : c'est ce que mur_cassable.gd attend, et chateau_cassable.gd y perce lui-même la
## porte, avec ses battants. Quand ce système est éteint, personne ne le fait : l'arche se
## voit, mais on se cogne dans le vide. On l'ouvre donc ici, sans battants.
##
## Les cotes viennent de la métadonnée « porte » du pan (outils/chateau_nord/forteresse.py).

const PORTE := "porte"


# Avant le _ready de la carte : les chemins des ennemis se lisent après.
func _enter_tree() -> void:
	if Catalogue.systeme_actif("chateau_cassable"):
		return
	for pan: Node in get_parent().get_node("Chateau").get_children():
		var cotes: Dictionary = pan.get_meta(PORTE, {})
		if cotes.has("arche_m"):
			_percer(pan, cotes["arche_m"], Vector2(cotes["ouverture_m"][0], cotes["ouverture_m"][1]))


# Le bloc devient trois : à gauche de l'arche, à droite, et au-dessus. [param x] : le milieu
# de l'arche, le long du pan.
func _percer(pan: Node, x: float, ouverture: Vector2) -> void:
	var bloc: CollisionShape3D = pan.get_node("Collision")
	var taille := (bloc.shape as BoxShape3D).size
	var bas := bloc.position - taille / 2.0
	var gauche := x - ouverture.x / 2.0
	var droite := x + ouverture.x / 2.0
	for boite: AABB in [
		AABB(bas, Vector3(gauche - bas.x, taille.y, taille.z)),
		AABB(Vector3(droite, bas.y, bas.z), Vector3(bas.x + taille.x - droite, taille.y, taille.z)),
		AABB(Vector3(gauche, bas.y + ouverture.y, bas.z), Vector3(ouverture.x, taille.y - ouverture.y, taille.z)),
	]:
		var forme := CollisionShape3D.new()
		forme.shape = BoxShape3D.new()
		forme.shape.size = boite.size
		forme.position = boite.get_center()
		pan.add_child(forme)
	bloc.disabled = true
