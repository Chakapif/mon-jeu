extends Area3D
## =========================================================================
## tremplin.gd — Souffle d'air qui lance le vol plané (scenes/tremplin.tscn)
## =========================================================================
## À poser au niveau du sol (origine au sol). Quand le joueur y entre,
## vol_plane.gd le projette en l'air. Hauteur et vitesses : bdd/data/vol.json.


func _ready() -> void:
	body_entered.connect(_sur_entree)


func _sur_entree(corps: Node3D) -> void:
	var vol := corps.get_node_or_null("VolPlane")
	if vol != null:
		vol.decoller()
