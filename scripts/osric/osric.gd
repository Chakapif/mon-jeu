extends Node3D
## =============================================================================
## osric.gd — Osric, le vieux roi, sur son trône au fond de la grande salle
## =============================================================================
## Posé dans scenes/chateau_nord/grande_salle.tscn (la Forteresse du Nord, carte d'essai).
## Réglages : data/essai/osric.json (modèle, place, taille, geste). Il ne bouge pas ;
## on lui parle au clic droit (parler_au_roi.gd, son enfant « Parler »).
## Journal : « [osric] posé : … » une fois, ou « [osric] modèle absent : … ».

const CHEMIN := "res://scripts/bdd/data/essai/osric.json"

const VU_M := 28.0  # au-delà, on est dehors : 38 000 triangles de moins

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
var modele: Node3D
var lecteur: AnimationPlayer


func _ready() -> void:
	name = "Osric"
	add_to_group(&"osric")
	var place: Array = reglages["place"]
	position = Vector3(place[0], place[1], place[2])
	rotation_degrees.y = float(reglages.get("cap_deg", 0.0))
	var chemin := str(reglages["modele"])
	if not ResourceLoader.exists(chemin):
		get_node("/root/Debug").noter("osric", "modèle absent : %s" % chemin)
		return
	modele = (load(chemin) as PackedScene).instantiate()
	modele.scale = Vector3.ONE * float(reglages.get("taille", 1.0))
	add_child(modele)
	for dessin: GeometryInstance3D in modele.find_children("*", "GeometryInstance3D", true, false):
		dessin.visibility_range_end = VU_M
	lecteur = modele.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var geste := str(reglages.get("geste", "assis"))
	if lecteur != null and lecteur.has_animation(geste):
		# Vitesse nulle, sur sa dernière image : il tient la pose, et le geste reste celui qui est joué
		# (fini, le lecteur s'arrêterait et oublierait son nom).
		lecteur.play(geste, -1.0, 0.0)
		lecteur.seek(maxf(lecteur.current_animation_length - 0.001, 0.0), true)
	get_node("/root/Debug").noter("osric", "posé : %s, geste « %s », taille %s, à %s dans la grande salle" % [
		chemin.get_file(), geste if lecteur != null and lecteur.has_animation(geste) else "aucun", modele.scale.x, position])
