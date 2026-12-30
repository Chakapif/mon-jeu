extends Node
## =============================================================================
## infernal_feu.gd — La couleur du feu de l'infernal
## =============================================================================
## Enfant d'infernal.gd. Sa fiche (pnjs.json) peut porter une clé « feu » : sa couleur
## (une autre selon d'où il vient, « selon_l_origine »), et pour chacune l'image de ses fentes,
## sa force et la lueur qu'elle jette autour de lui. Sans cette clé, rien ne change : c'est le cas hors de la carte d'essai.
## Mort, son feu s'éteint. Les flammes sont dans infernal_flammes.gd. Affichage seulement.

const Flammes := preload("res://scripts/infernal_flammes.gd")
const LAVE := preload("res://scripts/infernal_lave.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const PART_FIXE := 0.7  # de la force de ses fentes ; le reste vient des coulées, qui bougent
const EXTINCTION_S := 2.5

var couleur := ""  ## celle qu'il porte, "" s'il garde l'image de son modèle
var flammes: Node3D  ## infernal_flammes.gd

var _matieres: Array[ShaderMaterial] = []

@onready var _infernal: Node3D = get_parent()


# Son modèle n'est posé qu'une fois son parent prêt.
func _ready() -> void:
	_infernal.ready.connect(allumer, CONNECT_ONE_SHOT)


## Met le feu de sa fiche ; rappelée, elle change sa couleur.
func allumer() -> void:
	if is_instance_valid(flammes):
		flammes.free()
	_matieres.clear()
	var feu: Dictionary = _infernal.donnees["feu"]
	if feu.is_empty():
		return
	var voulue := _couleur_voulue(feu)
	if not feu["couleurs"].has(voulue):
		push_warning("infernal : couleur de feu inconnue « %s »" % voulue)
		return
	couleur = voulue
	var choix: Dictionary = feu["couleurs"][couleur]
	var image: Texture2D = load(choix["image"])
	for maille: MeshInstance3D in _infernal.modele_racine.find_children("*", "MeshInstance3D", true, false):
		for i in maille.get_surface_override_material_count():
			var pierre := maille.mesh.surface_get_material(i) as StandardMaterial3D
			if pierre == null or not pierre.emission_enabled:
				continue
			var lave := ShaderMaterial.new()  # la sienne : chacun s'éteint à son tour
			lave.shader = LAVE
			lave.set_shader_parameter("pierre", pierre.albedo_texture)
			lave.set_shader_parameter("relief", pierre.normal_texture)
			lave.set_shader_parameter("rugosite", pierre.roughness_texture)
			lave.set_shader_parameter("fentes", image)
			lave.set_shader_parameter("bruit", BRUIT)
			lave.set_shader_parameter("milieu", _teinte(choix["flamme"][1]))
			lave.set_shader_parameter("coeur", _teinte(choix["flamme"][2]))
			lave.set_shader_parameter("force", choix["force"] * PART_FIXE)
			maille.set_surface_override_material(i, lave)
			_matieres.append(lave)
	_teindre_les_braises(Color(choix["lueur"][0], choix["lueur"][1], choix["lueur"][2]), feu)
	flammes = Flammes.new()
	flammes.name = "Flammes"
	add_child(flammes)
	flammes.preparer(_infernal, feu["flammes"], choix["flamme"])
	if not _infernal.mort.is_connected(_s_eteindre):
		_infernal.mort.connect(_s_eteindre)
	get_node("/root/Debug").noter("infernal", "feu %s" % couleur)


# D'où il vient (« origine » : « vague 6 », « /infernal »…) peut décider de sa couleur.
func _couleur_voulue(feu: Dictionary) -> String:
	var origine := str(_infernal.get_meta("origine", ""))
	for debut: String in feu["selon_l_origine"]:
		if origine.begins_with(debut):
			return feu["selon_l_origine"][debut]
	return feu["couleur"]


static func _teinte(c: Array) -> Vector3:
	return Vector3(c[0], c[1], c[2])


# Les braises et la lumière d'infernal_vue.gd, faites pour un feu orange.
func _teindre_les_braises(lueur: Color, feu: Dictionary) -> void:
	var braises := get_node_or_null("../Vue/Braises")
	if braises == null:
		return
	var lampe: OmniLight3D = braises.get_node("Lueur")
	lampe.light_color = lueur
	lampe.omni_range = feu["lueur_m"]
	lampe.distance_fade_enabled = true  # de loin, ses fentes suffisent
	lampe.distance_fade_begin = feu["lueur_loin_m"] * 0.8
	lampe.distance_fade_length = feu["lueur_loin_m"] * 0.2
	braises.get_node("Fumee").amount = int(feu["fumees"])
	var etincelles: CPUParticles3D = braises.get_node("Etincelles")
	var degrade: Gradient = etincelles.color_ramp.duplicate()
	for i in degrade.get_point_count():
		var clarte := degrade.get_color(i).get_luminance()
		var teinte := lueur.lerp(Color.WHITE, clarte * 0.5) * (0.3 + 0.7 * clarte)
		degrade.set_color(i, Color(teinte.r, teinte.g, teinte.b, degrade.get_color(i).a))
	etincelles.color_ramp = degrade
	etincelles.amount = int(feu["etincelles"])
	etincelles.emission_sphere_radius = 1.7
	etincelles.initial_velocity_max = 2.8


func _s_eteindre() -> void:
	var fin := create_tween().set_parallel()
	for lave in _matieres:
		fin.tween_method(func(vif: float) -> void: lave.set_shader_parameter("vif", vif), 1.0, 0.0, EXTINCTION_S)
	var braises := get_node_or_null("../Vue/Braises") as Node3D
	if braises != null:
		fin.chain().tween_callback(braises.hide)  # une lampe à zéro se calcule encore
