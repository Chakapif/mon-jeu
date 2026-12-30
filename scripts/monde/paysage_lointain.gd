extends Node3D
## =============================================================================
## paysage_lointain.gd — Une montagne au-delà du terrain : le pic glacé, bientôt le volcan
## =============================================================================
## Posée par lieux.json (« sol » : « air »), hors du terrain : ni ombre ni collision, et sa
## propre brume (assets/mondes_modeles/montagne_lointaine.gdshader), car celle de la carte
## l'effacerait. Ce script n'écrit qu'une ligne au journal de partie : « [paysage] ».

## Le nom écrit au journal.
@export var nom := ""


func _ready() -> void:
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("paysage", "%s posé en (%.0f ; %.0f), sommet à %.0f m" % [
			nom, global_position.x, global_position.z, _sommet()])


func _sommet() -> float:
	var haut := global_position.y
	for dessin: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		haut = maxf(haut, (dessin.global_transform * dessin.get_aabb()).end.y)
	return haut
