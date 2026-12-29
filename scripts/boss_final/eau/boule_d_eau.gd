extends MeshInstance3D
## =============================================================================
## boule_d_eau.gd — La grande boule d'eau dans le ciel, et l'ambiance dedans
## =============================================================================
## Se dessine toute seule ; « ambiance » se pose sur la caméra de celui qui est
## dedans (elle remplace alors celle du monde) et se retire quand il en sort.
## Couleurs : data/boss_final/monde_eau.json.

const DEHORS := preload("res://scripts/boss_final/eau/boule.gdshader")
const DEDANS := preload("res://scripts/boss_final/eau/boule_dedans.gdshader")
const Bruit := preload("res://scripts/boss_final/monde/bruit_de_monde.gd")
const Ambiance := preload("res://scripts/ambiance.gd")

var ambiance: Environment


func _init(rayon := 75.0) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = rayon
	sphere.height = rayon * 2.0
	sphere.radial_segments = 48
	sphere.rings = 24
	var couleurs: Dictionary = ReglagesBossFinal.lire("monde_eau")
	var dedans := _peau(DEDANS, couleurs["peau"], -20)  # avant les courants, sinon elle les éteint
	dedans.next_pass = _peau(DEHORS, couleurs["peau"], 1)
	sphere.material = dedans
	mesh = sphere
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ambiance = Environment.new()
	ambiance.background_mode = Environment.BG_COLOR
	ambiance.background_color = Ambiance.couleur(couleurs["fond"])
	ambiance.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambiance.ambient_light_color = Ambiance.couleur(couleurs["ambiante"]["couleur"])
	ambiance.ambient_light_energy = couleurs["ambiante"]["energie"]
	ambiance.fog_enabled = true
	ambiance.fog_light_color = Ambiance.couleur(couleurs["brouillard"])
	ambiance.fog_density = 0.011


# [param rang] : l'ordre du dessin parmi ce qui est transparent.
func _peau(nuanceur: Shader, couleurs: Dictionary, rang: int) -> ShaderMaterial:
	var peau := ShaderMaterial.new()
	peau.shader = nuanceur
	peau.render_priority = rang
	peau.set_shader_parameter("bruit", Bruit.creer())
	for nom: String in couleurs:
		peau.set_shader_parameter(nom, Ambiance.couleur(couleurs[nom]))
	return peau
