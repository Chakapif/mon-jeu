extends Node3D
## =============================================================================
## monde_eau.gd — Ce qu'il y a dans la boule d'eau, autour du Kraken
## =============================================================================
## Rien que pour l'œil : aucune collision, aucune règle. Un temple noyé, posé dans le bas
## de la boule (fond_marin.glb), les rais de jour qui tombent de la surface et ce qui
## flotte dans l'eau. Tout s'éteint dans l'encre (montrer).
## Nombres : data/boss_final/monde_eau.json.

const FOND := preload("res://assets/boss_final/monde/fond_marin.glb")
const ROCHE := preload("res://scripts/boss_final/monde/roche.gdshader")
const RAYON := preload("res://scripts/boss_final/eau/rayon.gdshader")
const Bruit := preload("res://scripts/boss_final/monde/bruit_de_monde.gd")
const Poussiere := preload("res://scripts/boss_final/monde/poussiere.gd")
const Voile := preload("res://scripts/boss_final/monde/voile.gd")
const Ambiance := preload("res://scripts/ambiance.gd")
const IMAGES := "res://assets/boss_final/monde/"

var _r: Dictionary = ReglagesBossFinal.lire("monde_eau")
var _s_eteignent: Array[ShaderMaterial] = []


func _ready() -> void:
	name = "Monde"
	_poser_le_fond()
	_percer_les_rayons()
	var neige := Poussiere.new(_r["neige"])
	add_child(neige)
	_s_eteignent.append(neige.matiere)


func arriver() -> void:
	get_node("/root/Debug").noter("decor", "monde de l'eau : le décor s'ouvre")
	Voile.passer(self, _r["voile"])


func partir() -> void:
	if is_inside_tree():
		get_node("/root/Debug").noter("decor", "monde de l'eau : le décor se referme")
		Voile.passer(self, _r["voile"])


## [param part] : 1 en eau claire, 0 dans l'encre.
func montrer(part: float) -> void:
	for matiere in _s_eteignent:
		matiere.set_shader_parameter("presence", part)


func _poser_le_fond() -> void:
	var r: Dictionary = _r["roche"]
	var matiere := ShaderMaterial.new()
	matiere.shader = ROCHE
	matiere.set_shader_parameter("roche", load(IMAGES + "roche_noyee.webp"))
	matiere.set_shader_parameter("roche_relief", load(IMAGES + "roche_noyee_relief.webp"))
	matiere.set_shader_parameter("dessus", load(IMAGES + "vase.webp"))
	matiere.set_shader_parameter("bruit", Bruit.creer())
	for nom: String in r:
		var valeur: Variant = r[nom]
		matiere.set_shader_parameter(nom, Vector3(valeur[0], valeur[1], valeur[2]) if valeur is Array else valeur)
	var fond := FOND.instantiate()
	add_child(fond)
	for morceau: MeshInstance3D in fond.find_children("*", "MeshInstance3D", true, false):
		morceau.material_override = matiere
		morceau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _percer_les_rayons() -> void:
	var r: Dictionary = _r["rayons"]
	var matiere := ShaderMaterial.new()
	matiere.shader = RAYON
	matiere.set_shader_parameter("bruit", Bruit.creer())
	matiere.set_shader_parameter("couleur", Ambiance.couleur(r["couleur"]))
	matiere.set_shader_parameter("force", r["force"])
	_s_eteignent.append(matiere)
	var cone := CylinderMesh.new()
	cone.top_radius = float(r["rayon_haut_m"])
	cone.bottom_radius = float(r["rayon_bas_m"])
	cone.height = float(r["longueur_m"])
	cone.cap_top = false
	cone.cap_bottom = false
	cone.radial_segments = 20
	cone.rings = 0
	cone.material = matiere
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 12
	for n in int(r["nombre"]):
		var angle := n * 2.4
		var loin := lerpf(r["a_m"][0], r["a_m"][1], sqrt(hasard.randf()))
		var rayon := MeshInstance3D.new()
		rayon.mesh = cone
		# Tous penchés du même côté : le soleil est un.
		rayon.rotation = Vector3(0.0, 0.0, deg_to_rad(float(r["penche_deg"])) + hasard.randf_range(-0.04, 0.04))
		rayon.scale = Vector3(1.0, 1.0, 1.0) * hasard.randf_range(0.7, 1.15)
		rayon.position = Vector3(cos(angle) * loin, 70.0 - loin * 0.35 - cone.height * 0.5, sin(angle) * loin)
		rayon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rayon)
