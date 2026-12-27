extends RefCounted
## Le « ! » rouge au-dessus d'un ennemi qu'un voisin blessé vient d'appeler. Il
## s'efface seul.

const HAUTEUR := 2.6
const MONTEE := 0.5
const DUREE := 1.2  # secondes


static func poser(sur: Node3D) -> void:
	var signe := Label3D.new()
	signe.name = "SigneAlerte"
	signe.text = "!"
	signe.font_size = 128
	signe.outline_size = 24
	signe.modulate = Color(1.0, 0.25, 0.15)
	signe.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	signe.position = Vector3(0.0, HAUTEUR, 0.0)
	sur.add_child(signe)
	var fin := signe.create_tween()
	fin.tween_property(signe, "position:y", HAUTEUR + MONTEE, DUREE)
	fin.parallel().tween_property(signe, "transparency", 1.0, DUREE * 0.4).set_delay(DUREE * 0.6)
	fin.tween_callback(signe.queue_free)
