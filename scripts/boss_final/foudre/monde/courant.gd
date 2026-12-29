extends RefCounted
## =============================================================================
## courant.gd — Le courant du décor, dans la pierre, et les endroits où il se tait
## =============================================================================
## Il court dans les fissures des pics et entre les dalles (pierre_orage.gdshader). Il ne
## veut jamais rien dire : jamais sur les dalles à lire (mémoire, échiquier, labyrinthe,
## entrées), et taire() l'éteint sous une attaque et autour d'elle.
## Réglages : « courant » dans bdd/data/boss_final/monde_foudre.json.

const FISSURES := preload("res://assets/boss_final/foudre/fissures.webp")
## Éteint : ni éclairs, ni arcs, ni courant ; le reste du décor ne change pas.
const SYSTEME := "orage_electrique"
const PLACES := 8  # comme dans le shader

static var _image: Image
static var _zones: ImageTexture


## Met du courant dans une pierre de Formes.pierre(). [param ou] : une fiche de « courant ».
static func mettre(matiere: ShaderMaterial, ou: String) -> void:
	matiere.set_shader_parameter("coulures", float(ReglagesBossFinal.lire("monde_foudre")["courant"][ou]["coulures"]))
	matiere.set_shader_parameter("bosses", float(ReglagesBossFinal.lire("monde_foudre")["courant"][ou]["bosses"]))
	if not Catalogue.systeme_actif(SYSTEME):
		return  # la même pierre, sans courant
	var r: Dictionary = ReglagesBossFinal.lire("monde_foudre")["courant"]
	var fiche: Dictionary = r[ou]
	matiere.set_shader_parameter("fissures", FISSURES)
	matiere.set_shader_parameter("zones", _liste())
	matiere.set_shader_parameter("couleur_courant", Color(str(r["couleur"])))
	matiere.set_shader_parameter("couleur_au_sol", Color(str(r["couleur_au_sol"])))
	for nom: String in ["courant", "courant_au_sol", "fentes", "vitre", "fissures_m"]:
		matiere.set_shader_parameter(nom, float(fiche[nom]))


## Plus de courant dans ces zones. [param zones] : des Vector4 (place, rayon), huit au plus.
static func taire(zones: Array[Vector4]) -> void:
	_liste()
	for i in PLACES:
		var zone := zones[i] if i < zones.size() else Vector4.ZERO
		_image.set_pixel(i, 0, Color(zone.x, zone.y, zone.z, zone.w))
	_zones.update(_image)


static func _liste() -> ImageTexture:
	if _zones == null:
		_image = Image.create_empty(PLACES, 1, false, Image.FORMAT_RGBAF)
		_zones = ImageTexture.create_from_image(_image)
	return _zones
