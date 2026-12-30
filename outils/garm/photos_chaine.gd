extends SceneTree
## =============================================================================
## photos_chaine.gd — Garm géant, son collier et sa chaîne forgés : trois photos pour la galerie
## =============================================================================
##   godot --path . -s res://outils/garm/photos_chaine.gd
## Une maquette seulement, hors du jeu : une dalle enneigée, une colonne, Garm à 17,5 m au garrot,
## au repos. Son collier d'origine est caché ; le nouveau (assets/creatures/garm/garm_fer.glb, fait
## par outils/ferronnerie/forger.py garm) est posé au même endroit, et la chaîne descend de
## l'anneau sous sa gorge jusqu'à la colonne. Photos dans photos_garm/, aucun texte à l'écran.

const CorpsGarm := preload("res://scripts/mondes/garm/corps_garm.gd")
const FORGE := preload("res://assets/creatures/garm/garm_fer.glb")
## Le fer de Garm : celui de fer_forge.tres, plus sombre et plus rouillé (au soleil sur la neige, l'autre blanchit).
const FER := preload("res://assets/matieres/fer_forge_garm.tres")
const CUIR := preload("res://assets/matieres/cuir_use.tres")
const DOSSIER := "res://photos_garm/"
const GARROT_M := 17.5
## L'anneau sous sa gorge, en unités du modèle (ce que forger.py écrit : « FORGE anneau »).
const ANNEAU := Vector3(-0.0341, 0.2658, 0.5402)
## Le maillon : 2,7 m de long, son fil de 0,44 m ; d'un maillon au suivant, ce qui reste dedans (2,7 - 2 × 0,44).
const PAS_M := 1.82
const COLONNE := Vector3(-13.0, 0.0, 36.0)
## [nom, appareil, ce qu'il regarde, champ, lumière]
const VUES := [
	["jour-face", Vector3(16.0, 7.0, 40.0), Vector3(-2.0, 8.0, 12.0), 50.0, "jour"],
	["jour-collier", Vector3(8.0, 13.5, 21.0), Vector3(-0.7, 11.5, 9.5), 45.0, "jour"],
	["torche-chaine", Vector3(1.5, 1.8, 30.0), Vector3(-4.0, 1.2, 19.0), 60.0, "torche"],
]

var _scene: Node3D
var _cam: Camera3D
var _torche: OmniLight3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_scene = Node3D.new()
	root.add_child(_scene)
	var soleil := _le_decor()
	var garm := CorpsGarm.new()
	_scene.add_child(garm)
	garm.grandir(GARROT_M)
	var corps: Node3D = garm.get_child(0)
	# Au repos, pour que le collier forgé, qui n'a pas d'os, tombe juste sur le cou.
	for lecteur: AnimationPlayer in corps.find_children("*", "AnimationPlayer", true, false):
		lecteur.stop()
	for os: Skeleton3D in corps.find_children("*", "Skeleton3D", true, false):
		os.reset_bone_poses()
	_cacher_l_ancien_collier(corps)
	var forge: Node3D = FORGE.instantiate()
	corps.add_child(forge)
	var maillons: Array[Mesh] = []
	for maille: MeshInstance3D in forge.find_children("*", "MeshInstance3D", true, false):
		var nom := String(maille.name)
		if nom.begins_with("maillon"):
			maillons.append(maille.mesh)
			maille.visible = false
		else:
			maille.material_override = CUIR if nom.contains("cuir") else FER
	print("[%s] collier et %d maillons forgés" % ["OK" if maillons.size() == 3 else "ECHEC", maillons.size()])
	_la_chaine(corps.global_transform * ANNEAU, maillons)
	_cam = Camera3D.new()
	_cam.far = 600.0
	_scene.add_child(_cam)
	_cam.make_current()
	_torche = OmniLight3D.new()
	_torche.light_color = Color(1.0, 0.62, 0.32)
	_torche.light_energy = 3.0
	_torche.omni_range = 16.0
	_torche.shadow_enabled = true
	_torche.position = Vector3(0.5, -0.3, -0.4)
	_cam.add_child(_torche)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	for vue: Array in VUES:
		_torche.visible = vue[4] == "torche"
		if vue[4] != "jour":
			_la_nuit(soleil)
		_cam.fov = vue[3]
		_cam.global_position = vue[1]
		_cam.look_at(vue[2])
		for i in 30:
			await process_frame
		await RenderingServer.frame_post_draw
		var chemin := ProjectSettings.globalize_path(DOSSIER + "garm-%s.jpg" % vue[0])
		root.get_texture().get_image().save_jpg(chemin, 0.9)
		print("PHOTO ", chemin)
	print("[OK] %d photos" % VUES.size())
	quit(0)


func _cacher_l_ancien_collier(corps: Node3D) -> void:
	var rien := StandardMaterial3D.new()
	rien.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rien.albedo_color = Color(0, 0, 0, 0)
	for maille: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		for i in maille.mesh.get_surface_count():
			var matiere := maille.mesh.surface_get_material(i)
			if matiere != null and matiere.resource_name == "fer":
				maille.set_surface_override_material(i, rien)


# Elle pend sous sa gorge, touche la neige, puis court jusqu'à la colonne. Un maillon sur deux
# est couché, l'autre debout dans le précédent.
func _la_chaine(anneau: Vector3, maillons: Array[Mesh]) -> void:
	if maillons.is_empty():
		return
	var au_sol := Vector3(anneau.x - 2.5, 0.3, anneau.z + 6.5)
	var courbe := Curve3D.new()
	courbe.add_point(anneau, Vector3.ZERO, Vector3(0, -3.0, 1.0))
	courbe.add_point(au_sol, Vector3(-0.6, -1.0, -2.5), Vector3(-1.2, 0.0, 3.0))
	courbe.add_point(COLONNE + Vector3(1.6, 0.3, -1.2))
	courbe.add_point(COLONNE + Vector3(1.75, 1.6, 0.4))
	courbe.bake_interval = 0.2
	var long := courbe.get_baked_length()
	var i := 0
	var d := 0.0
	while d + PAS_M <= long:
		var a := courbe.sample_baked(d)
		var b := courbe.sample_baked(d + PAS_M)
		var x := (b - a).normalized()
		var haut := (Vector3.UP - x * x.dot(Vector3.UP)).normalized()
		if haut.length() < 0.5:
			haut = Vector3.FORWARD
		var y := haut if i % 2 == 0 else x.cross(haut).normalized()
		var maillon := MeshInstance3D.new()
		maillon.mesh = maillons[i % maillons.size()]
		maillon.material_override = FER
		maillon.transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) / 2.0)
		_scene.add_child(maillon)
		d += PAS_M
		i += 1
	print("[OK] chaîne de %d maillons, %.0f m" % [i, long])


func _le_decor() -> DirectionalLight3D:
	var monde := WorldEnvironment.new()
	var ciel := ProceduralSkyMaterial.new()
	ciel.sky_top_color = Color(0.42, 0.5, 0.6)
	ciel.sky_horizon_color = Color(0.72, 0.74, 0.76)
	ciel.ground_horizon_color = Color(0.7, 0.72, 0.74)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ciel
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7   # comme scenes/main.tscn
	env.fog_enabled = true
	env.fog_density = 0.002
	monde.environment = env
	_scene.add_child(monde)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-38.0, 35.0, 0.0)
	soleil.light_energy = 1.2
	soleil.light_color = Color(1.0, 0.96, 0.9)
	soleil.shadow_enabled = true
	soleil.directional_shadow_max_distance = 160.0
	_scene.add_child(soleil)
	var neige := StandardMaterial3D.new()
	neige.albedo_color = Color(0.82, 0.84, 0.87)
	neige.roughness = 0.9
	var dalle := MeshInstance3D.new()
	dalle.mesh = BoxMesh.new()
	dalle.mesh.size = Vector3(92.0, 1.0, 76.0)
	dalle.mesh.material = neige
	dalle.position = Vector3(0.0, -0.5, 14.0)
	_scene.add_child(dalle)
	var pierre := StandardMaterial3D.new()
	pierre.albedo_color = Color(0.46, 0.44, 0.41)
	pierre.roughness = 0.95
	var colonne := MeshInstance3D.new()
	colonne.mesh = CylinderMesh.new()
	colonne.mesh.top_radius = 1.6
	colonne.mesh.bottom_radius = 1.75
	colonne.mesh.height = 14.0
	colonne.mesh.material = pierre
	colonne.position = COLONNE + Vector3.UP * 7.0
	_scene.add_child(colonne)
	return soleil


func _la_nuit(soleil: DirectionalLight3D) -> void:
	if soleil.light_energy < 0.5:
		return
	soleil.light_energy *= 0.06
	soleil.light_color = Color(0.6, 0.7, 1.0)
	var env: Environment = _scene.get_child(0).environment
	env.background_energy_multiplier = 0.05
	env.ambient_light_energy = 0.12
	(env.sky.sky_material as ProceduralSkyMaterial).energy_multiplier = 0.05
