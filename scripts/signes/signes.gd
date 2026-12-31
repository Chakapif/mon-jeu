extends RefCounted
## =============================================================================
## signes.gd — Les signes flottants de la carte d'essai, sans rien de dessin animé
## =============================================================================
## Système « signes_realistes », réservé à la carte d'essai. Il ne remplace que
## l'image : chaque signe reste le Label3D d'origine, à sa place, avec son texte, sa
## durée et sa visibilité, que le jeu et les tests lisent toujours. Seule la lettre
## devient invisible, et un quad la redessine (signe.gdshader).
## Système éteint, aucune de ces fonctions ne fait rien.
## Allures, tailles et couleurs : bdd/data/signes_realistes.json.

const SYSTEME := "signes_realistes"
const CHEMIN := "res://scripts/bdd/data/signes_realistes.json"
const DOSSIER := "res://assets/interface/signes/%s.png"
const SIGNE := preload("res://scripts/signes/signe.gdshader")
const SIGNE_DEVANT := preload("res://scripts/signes/signe_devant.gdshader")
const BARRE := preload("res://scripts/signes/barre_vie.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const POLICE_TEXTE := preload("res://assets/polices/alegreya/Alegreya[wght].ttf")
const POLICE_TITRE := preload("res://assets/polices/cinzel/Cinzel[wght].ttf")
const NOM := "Signe"
const STYLES: Array[String] = ["fer", "fumee"]  # l'ordre de « style » dans le shader

## Le style montré tant que le jeu est ouvert. Vide : celui des données.
static var style_choisi := ""

static var _reglages := {}
static var _quad: QuadMesh
static var _polices := {}


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func reglages() -> Dictionary:
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _reglages


static func style() -> String:
	return style_choisi if style_choisi in STYLES else String(reglages()["style"])


## Redessine la lettre de [param etiquette]. [param genre] : une ligne de « signes ».
## [param couleur] ne sert que si la ligne n'en a pas. Renvoie le quad, ou null.
static func habiller(etiquette: Label3D, genre: String, couleur := Color.WHITE) -> MeshInstance3D:
	if not actif():
		return null
	var ancien := etiquette.get_node_or_null(NOM)
	if ancien != null:
		etiquette.remove_child(ancien)
		ancien.queue_free()
	var signe := MeshInstance3D.new()
	signe.name = NOM
	signe.mesh = quad()
	signe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	signe.material_override = matiere(genre, couleur, etiquette.no_depth_test)
	# Il grandit dans son shader : Godot le croirait sinon hors de l'image.
	signe.extra_cull_margin = 4.0
	signe.set_meta("genre", genre)
	etiquette.layers = 0  # la lettre n'est plus dessinée ; ses enfants, si
	etiquette.add_child(signe)
	return signe


## Sa vie, pour un signe qui passe : il naît, tient, et s'efface à la fin de [param duree].
static func animer(signe: MeshInstance3D, duree: float, part_de_fin := 0.4) -> void:
	if signe == null:
		return
	# Un réglage de shader n'existe pour une animation qu'une fois posé.
	for reglage in ["age", "fin"]:
		signe.material_override.set_shader_parameter(reglage, 0.0)
	var vie := signe.create_tween()
	vie.tween_property(signe.material_override, "shader_parameter/age", duree, duree)
	vie.parallel().tween_property(signe.material_override, "shader_parameter/fin", 1.0,
		duree * part_de_fin).set_delay(duree * (1.0 - part_de_fin))


## Un butin à portée grossit. Sans son dessin (ôté le temps d'une coupe, mise_en_scene.gd),
## il garde sa taille.
static func grandir(etiquette: Label3D, proche: bool) -> void:
	var signe := etiquette.get_node_or_null(NOM) as MeshInstance3D
	if signe != null and signe.material_override is ShaderMaterial:
		var ligne := _ligne(signe.get_meta("genre"))
		signe.material_override.set_shader_parameter("taille", ligne["taille_proche" if proche else "taille"])


## Un petit texte dans le monde (« F : fouiller ») : même police et même encre qu'ailleurs.
static func ecrire(etiquette: Label3D, garder_la_couleur := false) -> void:
	if not actif():
		return
	var textes: Dictionary = reglages()["textes"]
	etiquette.font = police("texte", int(textes["graisse"]))
	etiquette.outline_modulate = Color(String(textes["contour"]))
	if not garder_la_couleur:
		etiquette.modulate = Color(Color(String(textes["couleur"])), etiquette.modulate.a)


static func matiere(genre: String, couleur: Color, devant: bool) -> ShaderMaterial:
	var ligne := _ligne(genre)
	var m := ShaderMaterial.new()
	m.shader = SIGNE_DEVANT if devant else SIGNE
	m.set_shader_parameter("planche", load(DOSSIER % ligne["planche"]))
	m.set_shader_parameter("bruit", BRUIT)
	m.set_shader_parameter("style", float(STYLES.find(style())))
	m.set_shader_parameter("couleur", couleur if ligne["couleur"] == "" else Color(String(ligne["couleur"])))
	m.set_shader_parameter("fixe", 1.0 if ligne.has("taille_proche") else 0.0)
	m.set_shader_parameter("graine", randf())
	for cle in ["taille", "chaleur", "eclat", "halo", "ombre", "etincelles"]:
		if ligne.has(cle):
			m.set_shader_parameter(cle, ligne[cle])
	return m


static func quad() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
	return _quad


## « texte » (Alegreya) ou « titre » (Cinzel), avec des chiffres tous de la même hauteur.
static func police(sorte: String, graisse: int) -> Font:
	var cle := "%s%d" % [sorte, graisse]
	if not _polices.has(cle):
		var police_voulue := FontVariation.new()
		police_voulue.base_font = POLICE_TITRE if sorte == "titre" else POLICE_TEXTE
		var serveur := TextServerManager.get_primary_interface()
		police_voulue.variation_opentype = {serveur.name_to_tag("wght"): graisse}
		police_voulue.opentype_features = {serveur.name_to_tag("lnum"): 1}
		_polices[cle] = police_voulue
	return _polices[cle]


static func _ligne(genre: String) -> Dictionary:
	return reglages()["signes"][genre][style()]


# --- Les autres effets de cette carte ----------------------------------------------

## Qui montre une météorite : [param ancienne], ou la vraie roche (meteorite_relief.gd).
static func vue_de_meteorite(arbre: SceneTree, ancienne: GDScript) -> GDScript:
	if not actif() or arbre.get_first_node_in_group("beaux_sorts") == null:
		return ancienne
	return load("res://scripts/signes/meteorite_relief.gd")


## [param arbre] : null quand le héros gagne un niveau hors de la carte, pendant qu'elle change.
static func scene_de_niveau(arbre: SceneTree, ancienne: PackedScene) -> PackedScene:
	if not actif() or arbre == null or arbre.get_first_node_in_group("beaux_sorts") == null:
		return ancienne
	return load("res://scenes/effets/montee_niveau_volutes.tscn")


## L'écran de la mort : l'image se referme par les bords, et les mots sont de braise.
## retour_au_spawn.gd garde le temps et l'opacité.
static func habiller_la_mort(voile: ColorRect, texte: Label) -> void:
	if not actif():
		return
	var r: Dictionary = reglages()["mort"]
	voile.material = ShaderMaterial.new()
	voile.material.shader = load("res://scripts/signes/voile.gdshader")
	voile.material.set_shader_parameter("bruit", BRUIT)
	texte.add_theme_font_override("font", police("titre", int(r["graisse"])))
	texte.add_theme_font_size_override("font_size", int(r["taille"]))
	texte.add_theme_color_override("font_color", Color.WHITE)  # la couleur vient de sa matière
	texte.material = ShaderMaterial.new()
	texte.material.shader = load("res://scripts/signes/mots_de_braise.gdshader")
	texte.material.set_shader_parameter("bruit", BRUIT)
	texte.material.set_shader_parameter("haut", Color(String(r["haut"])))
	texte.material.set_shader_parameter("bas", Color(String(r["bas"])))
	texte.material.set_shader_parameter("corps", float(r["taille"]))
	texte.resized.connect(func() -> void:
		texte.material.set_shader_parameter("milieu", texte.size.y / 2.0))
	texte.material.set_shader_parameter("milieu", texte.size.y / 2.0)


## L'eau qui coule d'un corps sorti du lac.
static func goutte() -> Mesh:
	var filet := QuadMesh.new()
	filet.size = Vector2(0.16, 1.0)
	filet.material = ShaderMaterial.new()
	filet.material.shader = load("res://scripts/signes/goutte.gdshader")
	return filet


## L'air qui file le long du planeur.
static func trait_de_vent() -> Mesh:
	var voile := QuadMesh.new()
	voile.size = Vector2(0.22, 2.4)
	voile.material = ShaderMaterial.new()
	voile.material.shader = load("res://scripts/signes/trait_de_vent.gdshader")
	voile.material.set_shader_parameter("bruit", BRUIT)
	return voile


## Un éclat arraché à la hache ou à la pioche : une esquille, sombre d'un côté.
static func eclat(couleur: Color) -> Mesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_smooth_group(-1)
	var milieu := [Vector3(-0.035, 0.012, 0.0), Vector3(0.03, 0.02, 0.012), Vector3(0.012, -0.018, -0.008)]
	var bouts := [Vector3(0.012, 0.004, 0.13), Vector3(-0.014, 0.0, -0.10)]
	for bout in 2:
		for i in 3:
			var suite: Array = [milieu[i], milieu[(i + 1) % 3]]
			if bout == 0:
				suite.reverse()
			outil.set_color(couleur.darkened(0.62 if i == 0 else 0.15 + 0.15 * i))
			for point: Vector3 in [bouts[bout]] + suite:
				outil.add_vertex(point)
	outil.generate_normals()
	var matiere := StandardMaterial3D.new()
	matiere.vertex_color_use_as_albedo = true
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	matiere.roughness = 1.0
	outil.set_material(matiere)
	return outil.commit()


## La poussière qui cache un arbre ou un rocher qui s'en va. Null : à l'appelant de la faire.
static func poussiere(monde: Node, ou: Vector3, vers: Vector3, taille: float, couleur: Color, duree: float) -> CPUParticles3D:
	var beaux := monde.get_tree().get_first_node_in_group("beaux_sorts")
	if not actif() or beaux == null:
		return null
	var demi := vers.abs() * taille * 0.4
	var nuage: CPUParticles3D = beaux.particules(monde, beaux.matiere("fumee", "", "joueur", 1.0, 1.0), {
		"amount": 14, "lifetime": duree, "lifetime_randomness": 0.3, "explosiveness": 0.95,
		"emission_shape": CPUParticles3D.EMISSION_SHAPE_BOX,
		"emission_box_extents": Vector3(maxf(demi.x, 0.5), 0.3, maxf(demi.z, 0.5)),
		"direction": Vector3.UP, "spread": 80.0, "initial_velocity_min": 0.3, "initial_velocity_max": 1.1,
		"damping_min": 0.3, "damping_max": 0.7, "gravity": Vector3.UP * 0.25,
		"scale_amount_min": taille * 0.22, "scale_amount_max": taille * 0.42, "angle_max": 360.0,
		"color": Color(couleur.lerp(Color(0.42, 0.38, 0.33), 0.6), 0.75)}, "fumee", true)
	nuage.global_position = ou
	nuage.finished.connect(nuage.queue_free)
	return nuage
