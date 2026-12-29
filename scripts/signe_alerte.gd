extends RefCounted
## Le « ! » rouge au-dessus d'un ennemi qu'un voisin blessé vient d'appeler. Il
## s'efface seul.

const Signes := preload("res://scripts/signes/signes.gd")

const HAUTEUR := 2.6
const MONTEE := 0.5
const DUREE := 1.2  # secondes


## [param texte] : « ? » pour un ennemi qui a perdu le joueur de vue.
static func poser(sur: Node3D, texte := "!", couleur := Color(1.0, 0.25, 0.15)) -> void:
	var signe := Label3D.new()
	signe.name = "SigneAlerte"
	signe.text = texte
	signe.font_size = 128
	signe.outline_size = 24
	signe.modulate = couleur
	signe.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	signe.position = Vector3(0.0, HAUTEUR, 0.0)
	sur.add_child(signe)
	Signes.animer(Signes.habiller(signe, "perdu" if texte == "?" else "appel", couleur), DUREE)
	var fin := signe.create_tween()
	fin.tween_property(signe, "position:y", HAUTEUR + MONTEE, DUREE)
	fin.parallel().tween_property(signe, "transparency", 1.0, DUREE * 0.4).set_delay(DUREE * 0.6)
	fin.tween_callback(signe.queue_free)
