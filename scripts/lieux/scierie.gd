extends "res://scripts/lieux/lieu_vivant.gd"
## =============================================================================
## scierie.gd — La scierie : un décor, là où l'on coupe le bois
## =============================================================================
## Rien n'y arrive encore : elle est posée au sol, bloque le héros et efface les
## arbres trop près. Place, modèle et clairière : data/lieux_vivants/scierie.json.
## Deux versions : de près, puis, au-delà de « detail_m », celle de loin (quelques milliers de
## triangles), qui porte seule l'ombre, toujours.
## Au journal : « lieu : scierie : posée … » avec le modèle, son auteur et sa licence.

const DecorDeLieu := preload("res://scripts/lieux/decor/decor_de_lieu.gd")

var decor: DecorDeLieu


func _preparer() -> void:
	decor = DecorDeLieu.new()
	decor.name = "Decor"
	add_child(decor)
	decor.poser(fiche)
	# Le scan a des faces dans les deux sens : sa forme arrête des deux côtés, toit compris.
	for forme: CollisionShape3D in decor.find_children("*", "CollisionShape3D", true, false):
		if forme.shape is ConcavePolygonShape3D:
			forme.shape.backface_collision = true
	_de_loin()
	for piece: Dictionary in fiche["pieces"]:
		var genre: Dictionary = fiche["modeles"][piece["modele"]]
		noter("posée : %s (%s, %s, %d triangles) à (%.1f, %.1f, %.1f), cap %.0f°" % [
			genre["fichier"].get_file(), genre["auteur"], genre["licence"], genre["triangles"],
			global_position.x, global_position.y, global_position.z, fiche["cap_deg"]])


# Le modèle de près jusqu'à « detail_m », celui de loin au-delà ; l'ombre vient toujours du second.
func _de_loin() -> void:
	var detail := float(fiche["detail_m"])
	for piece: Node3D in decor.pieces:
		for maille: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
			maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if String(maille.name).ends_with("_loin"):
				var ombre := maille.duplicate() as MeshInstance3D
				ombre.name = String(maille.name) + "_ombre"
				ombre.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				maille.add_sibling(ombre)
				maille.visibility_range_begin = detail
			else:
				maille.visibility_range_end = detail + 0.5
