extends Area3D
## =========================================================================
## tremplin.gd — Souffle d'air qui lance le vol plané (scenes/tremplin.tscn)
## =========================================================================
## À poser au niveau du sol (origine au sol). Quand le joueur y entre,
## vol_plane.gd le projette en l'air. Hauteur et vitesses : bdd/data/vol.json.


## Vol de combat (10 s libres, attaques permises) avant le vol plané.
@export var vol_de_combat := false
## Valeurs de vol.json remplacées pour ce tremplin seulement, par exemple
## {"duree_combat": 15.0, "hauteur_saut": 20.0}.
@export var reglages_propres: Dictionary = {}


func _ready() -> void:
	add_to_group("tremplin")
	body_entered.connect(_sur_entree)


func _sur_entree(corps: Node3D) -> void:
	var vol := corps.get_node_or_null("VolPlane")
	if vol != null:
		vol.decoller(reglages_propres, vol_de_combat)
