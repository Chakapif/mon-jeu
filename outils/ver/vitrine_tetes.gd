extends Control
## =============================================================================
## vitrine_tetes.gd — Les têtes du Ver à choisir, toutes sur un seul écran
## =============================================================================
## Une ligne par tête (l'actuelle, puis les propositions de outils/ver/propositions/), une
## colonne par vue : de face, de trois quarts, de profil, d'en bas. Dans les matières du jeu,
## à leur taille, sur trois anneaux, avec une silhouette de 1,80 m. Pour « essai image ».

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const Chairs := preload("res://scripts/boss_final/terre/chairs_ver.gd")
const TETES := [["actuelle", "res://assets/boss_final/ver/tete.glb"],
	["lamproie", "res://outils/ver/propositions/tete_lamproie.glb"],
	["gouffre", "res://outils/ver/propositions/tete_gouffre.glb"],
	["trois", "res://outils/ver/propositions/tete_trois.glb"]]
## [nom, azimut depuis l'avant, élévation, distance en rayons]
const VUES := [["de face", 0.0, 8.0, 4.6], ["trois quarts", 38.0, 14.0, 5.2], ["profil", 90.0, 4.0, 6.0], ["d'en bas", 24.0, -24.0, 4.8]]


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var fond := ColorRect.new()
	fond.color = Color(0.1, 0.1, 0.12)
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fond)
	var grille := GridContainer.new()
	grille.columns = VUES.size()
	grille.set_anchors_preset(Control.PRESET_FULL_RECT)
	grille.add_theme_constant_override("h_separation", 2)
	grille.add_theme_constant_override("v_separation", 2)
	add_child(grille)
	var taille := Vector2i(get_viewport_rect().size / Vector2(VUES.size(), TETES.size())) - Vector2i(2, 2)
	var rayon := float(Formes.reglages()["ver"]["rayon"])
	for tete: Array in TETES:
		for vue: Array in VUES:
			var case := Control.new()
			case.custom_minimum_size = taille
			grille.add_child(case)
			var cadre := SubViewportContainer.new()
			cadre.stretch = true
			cadre.set_anchors_preset(Control.PRESET_FULL_RECT)
			case.add_child(cadre)
			var ecran := SubViewport.new()
			ecran.own_world_3d = true
			ecran.size = taille
			ecran.msaa_3d = Viewport.MSAA_4X
			cadre.add_child(ecran)
			_eclairer(ecran)
			ecran.add_child(_ver(str(tete[1]), rayon))
			var oeil := Camera3D.new()
			oeil.fov = 34.0
			ecran.add_child(oeil)
			var cap := deg_to_rad(float(vue[1]))
			var haut := deg_to_rad(float(vue[2]))
			var vise := Vector3(0.0, 0.0, rayon * 0.1)
			oeil.look_at_from_position(vise + Vector3(sin(cap) * cos(haut), sin(haut), cos(cap) * cos(haut)) * rayon * float(vue[3]), vise)
			oeil.make_current()
			var nom := Label.new()
			nom.text = "%s — %s" % [tete[0], vue[0]]
			nom.add_theme_font_size_override("font_size", 18)
			nom.add_theme_color_override("font_outline_color", Color.BLACK)
			nom.add_theme_constant_override("outline_size", 6)
			nom.position = Vector2(8, 4)
			case.add_child(nom)


# La tête, posée sur trois anneaux qui rapetissent, l'avant vers +Z, comme dans le jeu.
func _ver(chemin: String, rayon: float) -> Node3D:
	var ver := Node3D.new()
	var etat := GLTFState.new()
	var doc := GLTFDocument.new()
	if doc.append_from_file(ProjectSettings.globalize_path(chemin), etat) != OK:
		push_error("illisible : " + chemin)
		return ver
	var modele: Node3D = doc.generate_scene(etat)
	modele.scale = Vector3.ONE * rayon
	Chairs.habiller(modele)
	ver.add_child(modele)
	for i in 3:
		var anneau := Formes.anneau(rayon * (0.98 - 0.03 * i), rayon * 0.9)
		anneau.position = Vector3(0.0, 0.0, -rayon * (1.0 + 0.45 + 0.9 * i))
		ver.add_child(anneau)
	var temoin := MeshInstance3D.new()
	var corps := CapsuleMesh.new()
	corps.radius = 0.25
	corps.height = 1.8
	temoin.mesh = corps
	temoin.material_override = Formes.matiere(Color(0.45, 0.47, 0.5))
	temoin.position = Vector3(rayon * 1.9, 0.9 - rayon * 1.1, rayon * 0.4)
	ver.add_child(temoin)
	return ver


# Le jour du désert : un soleil bas et chaud, un ciel clair, un contour froid de dos.
func _eclairer(ecran: SubViewport) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.52, 0.58, 0.64)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.62, 0.66)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var ciel := WorldEnvironment.new()
	ciel.environment = env
	ecran.add_child(ciel)
	var soleil := DirectionalLight3D.new()
	soleil.light_color = Color(1.0, 0.9, 0.76)
	soleil.light_energy = 1.6
	soleil.shadow_enabled = true
	soleil.rotation_degrees = Vector3(-38.0, 35.0, 0.0)
	ecran.add_child(soleil)
	var dos := DirectionalLight3D.new()
	dos.light_color = Color(0.7, 0.8, 1.0)
	dos.light_energy = 0.6
	dos.rotation_degrees = Vector3(-20.0, 200.0, 0.0)
	ecran.add_child(dos)
