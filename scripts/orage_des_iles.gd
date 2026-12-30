extends Node3D
## =============================================================================
## orage_des_iles.gd — L'orage qui dit, du ciel, que les îles sont fermées
## =============================================================================
## Enfant d'iles_volantes.gd (système « orage_des_iles »). Tant que la foudre ferme les
## îles, des nuages épais pèsent sur chacune et des éclairs y tombent. Pour qui vole vers
## elles et en mourrait (VolPlane.foudre_l_attend()), l'orage redouble sur la plus proche :
## il comprend avant de se poser. Les îles rouvertes, il se dissipe.
##
## Il montre, il ne blesse pas : la foudre qui tue est dans vol_plane.gd.
## Réglages : bdd/data/orage_des_iles.json, et la fiche « orage » de beaux_sorts.json.

const CHEMIN := "res://scripts/bdd/data/orage_des_iles.json"
const EffetsSorts := preload("res://scripts/effets_sorts.gd")

## Quelqu'un vole vers les îles fermées, en danger.
var averti := false
## Éclairs tombés depuis le début, et la place du dernier.
var tombes := 0
var dernier := Vector3.INF
## Où est chaque bouffée, île après île (repère des îles).
var bouffees := PackedVector3Array()

var _r: Dictionary
var _iles: Node3D
var _matiere := ShaderMaterial.new()
var _densite := 0.0
var _attente := 1.0
var _etait_ferme := false


func _ready() -> void:
	name = "Orage"
	_iles = get_parent()
	_r = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	_former_les_nuages()
	visible = false


func _former_les_nuages() -> void:
	var n: Dictionary = _r["nuages"]
	var alea := RandomNumberGenerator.new()
	alea.seed = 17
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE
	var foule := MultiMesh.new()
	foule.transform_format = MultiMesh.TRANSFORM_3D
	foule.use_custom_data = true
	foule.mesh = carre
	foule.instance_count = int(n["par_ile"]) * _iles.positions.size()
	var k := 0
	for i: int in _iles.positions.size():
		for j in int(n["par_ile"]):
			var a := TAU * (j + alea.randf()) / int(n["par_ile"]) * 2.0
			var loin: float = _iles.positions[i].w * float(n["debord"]) * sqrt(alea.randf())
			var taille := alea.randf_range(n["taille"][0], n["taille"][1])
			var ici: Vector3 = _iles.centre(i) + Vector3(cos(a) * loin, alea.randf_range(n["hauteur"][0], n["hauteur"][1]), sin(a) * loin)
			foule.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3(taille, taille * alea.randf_range(0.5, 0.72), taille)), ici))
			foule.set_instance_custom_data(k, Color(alea.randf(), alea.randf(), alea.randf(), alea.randf()))
			bouffees.append(ici)
			k += 1
	_matiere.shader = preload("res://scripts/orage_des_iles.gdshader")
	_matiere.set_shader_parameter("bruit", _creer_bruit())
	for nom: String in _r["couleurs"]:
		var c: Array = _r["couleurs"][nom]
		_matiere.set_shader_parameter(nom, Vector3(c[0], c[1], c[2]))
	var nappe := MultiMeshInstance3D.new()
	nappe.name = "Nuages"
	nappe.multimesh = foule
	nappe.material_override = _matiere
	nappe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nappe.extra_cull_margin = 12.0
	add_child(nappe)


func _process(delta: float) -> void:
	var ferme := _fermees() and _iles.is_visible_in_tree()
	if ferme != _etait_ferme:
		_etait_ferme = ferme
		_noter("l'orage se lève : îles fermées" if ferme else "l'orage se dissipe : îles ouvertes")
	_densite = move_toward(_densite, 1.0 if ferme else 0.0, delta / float(_r["nuages"]["apparait_s"]))
	visible = _densite > 0.0
	if not visible:
		averti = false
		return
	var proche := _menacee() if ferme else -1
	if (proche >= 0) != averti:
		averti = proche >= 0
		if averti:
			_attente = 0.0
			var heros: Node3D = get_tree().get_first_node_in_group("joueur")
			_noter("il vole vers les îles fermées : l'orage redouble sur l'île %d, héros en %s" % [proche + 1,
				get_node("/root/Debug").lieu(heros.global_position) if heros != null else "?"])
	_matiere.set_shader_parameter("densite", _densite)
	_matiere.set_shader_parameter("alerte", 1.0 if averti else 0.0)
	if not ferme:
		return
	_attente -= delta
	if _attente <= 0.0:
		var p: Array = _r["alerte" if averti else "calme"]["periode_s"]
		_attente = randf_range(p[0], p[1])
		_frapper(proche)


func _fermees() -> bool:
	return get_tree().get_nodes_in_group("barriere_des_iles").any(
		func(barriere: Node) -> bool: return barriere.fermee)


# L'île dont s'approche quelqu'un que la foudre attend, ou -1.
func _menacee() -> int:
	var choix := -1
	var pres := float(_r["alerte"]["distance_m"])
	for vol: Node in get_tree().get_nodes_in_group("vol_plane"):
		if not (vol.foudre_l_attend() and vol.pas_encore_pose()):
			continue
		for i: int in _iles.positions.size():
			var ecart: float = vol.global_position.distance_to(_iles.to_global(_iles.centre(i))) - _iles.positions[i].w
			if ecart < pres:
				pres = ecart
				choix = i
	return choix


func _frapper(proche: int) -> void:
	var i := proche
	if proche < 0 or randf() > float(_r["alerte"]["part_sur_la_plus_proche"]):
		i = randi() % _iles.positions.size()
	var heros: Node3D = get_tree().get_first_node_in_group("joueur")
	for essai in 6:
		var a := randf() * TAU
		var ici: Vector3 = _iles.to_global(_iles.centre(i) + Vector3(cos(a), 0, sin(a)) * float(_iles.positions[i].w) * 0.85 * sqrt(randf()))
		if heros != null and heros.global_position.distance_to(ici) < float(_r["ecart_m"]):
			continue
		var haut: Array = _r["nuages"]["hauteur"]
		var depart := ici + Vector3(randf_range(-3.0, 3.0), lerpf(haut[0], haut[1], 0.4), randf_range(-3.0, 3.0))
		var beaux := EffetsSorts.beaux_sorts(self)
		if beaux != null:
			beaux.frapper(get_tree().current_scene, depart, ici, "joueur", null, "orage")
		else:
			EffetsSorts.eclair(get_tree().current_scene, depart, ici)
		tombes += 1
		dernier = ici
		_matiere.set_shader_parameter("eclat_en", depart)
		_matiere.set_shader_parameter("eclat", 1.0)
		create_tween().tween_property(_matiere, "shader_parameter/eclat", 0.0, 0.45)
		if averti or tombes % int(_r["calme"]["tonnerre"]) == 0:
			var sons := get_node_or_null("/root/Sons")
			if sons != null:
				sons.jouer("foudre_echo", ici)
		return


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("iles", message)


# Le grain des nuages : un bruit de Godot qui se raccorde sur ses bords.
static func _creer_bruit() -> NoiseTexture2D:
	var relief := FastNoiseLite.new()
	relief.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	relief.seed = 5
	relief.frequency = 0.012
	relief.fractal_octaves = 5
	var bruit := NoiseTexture2D.new()
	bruit.width = 512
	bruit.height = 512
	bruit.seamless = true
	bruit.generate_mipmaps = true
	bruit.noise = relief
	return bruit
