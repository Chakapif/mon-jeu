extends SceneTree
## =============================================================================
## photos_lieu.gd — Photos d'un lieu, dans la vraie carte d'essai : de jour, de nuit, à la torche
## =============================================================================
##   godot --path . -s res://outils/lieux/photos_lieu.gd -- tombe_du_geant
##   godot --path . -s res://outils/lieux/photos_lieu.gd -- porte_de_guerre
## Chaque sujet a un repère : un lieu vivant (« lieu ») ou un point de la carte et son cap
## (« point », « cap_deg »). Les vues y sont écrites (x, hauteur au-dessus du sol, z) :
## l'appareil, ce qu'il regarde, le champ, puis « jour », « nuit » ou « torche ». Le héros
## attend à « heros », d'où rien ne réagit. Photos dans photos_lieux/<sujet>-<vue>.jpg.
## Aucun nom ni menu à l'écran.

const Calques := preload("res://scripts/calques.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const DOSSIER := "res://photos_lieux/"
const SUJETS := {
	"tombe_du_geant": {
		"lieu": "tombe_du_geant",
		"heros": Vector3(0.0, 0.0, 66.0),
		"vues": [
			["jour-allee", Vector3(0.0, 1.7, 56.0), Vector3(0.0, 7.0, 0.0), 60.0, "jour"],
			["jour-haut", Vector3(-26.0, 22.0, 62.0), Vector3(0.0, 4.0, 14.0), 55.0, "jour"],
			["jour-pieds", Vector3(2.0, 1.6, 13.0), Vector3(0.0, 9.0, 0.0), 70.0, "jour"],
			["nuit-allee", Vector3(0.0, 1.7, 56.0), Vector3(0.0, 7.0, 0.0), 60.0, "nuit"],
			["nuit-pieds", Vector3(2.0, 1.6, 13.0), Vector3(0.0, 9.0, 0.0), 70.0, "nuit"],
		],
	},
	# La porte du Nord (muraille.json) : le mur à z = -203, l'intérieur de la carte vers +z.
	"porte_de_guerre": {
		"point": Vector2(-75.0, -203.0), "cap_deg": 0.0,
		"heros": Vector3(0.0, 0.0, 110.0),
		"vues": [
			["jour-20m", Vector3(3.0, 1.7, 22.0), Vector3(0.0, 4.2, 0.0), 55.0, "jour"],
			["jour-herse", Vector3(1.2, 1.7, 5.5), Vector3(0.0, 2.6, 0.0), 60.0, "jour"],
			["jour-biais", Vector3(-6.0, 1.4, 4.0), Vector3(1.0, 3.0, 0.0), 55.0, "jour"],
			["jour-pointes", Vector3(0.6, 0.6, 3.2), Vector3(0.0, 1.0, 0.0), 60.0, "jour"],
			["nuit-20m", Vector3(3.0, 1.7, 22.0), Vector3(0.0, 4.2, 0.0), 55.0, "nuit"],
			["torche-herse", Vector3(1.2, 1.7, 5.5), Vector3(0.0, 2.6, 0.0), 60.0, "torche"],
			["torche-biais", Vector3(-6.0, 1.4, 4.0), Vector3(1.0, 3.0, 0.0), 55.0, "torche"],
		],
	},
}
const TORCHE := {"couleur": Color(1.0, 0.62, 0.32), "force": 2.2, "portee_m": 11.0, "a_cote": Vector3(0.45, -0.25, -0.3)}

var _cam: Camera3D
var _torche: OmniLight3D
var _repere := Transform3D.IDENTITY
var _heros: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var nom: String = (OS.get_cmdline_user_args() + PackedStringArray(["tombe_du_geant"]))[0]
	if not SUJETS.has(nom):
		print("[ECHEC] aucune vue pour « %s »" % nom)
		quit(1)
		return
	var sujet: Dictionary = SUJETS[nom]
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	for systeme in ["vagues", "horloge_du_monde", "terminal", "tout_perdu_a_la_mort"]:
		Catalogue.forcer_systeme(systeme, false)
	change_scene_to_file(load("res://scripts/cartes.gd").CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready():
			break
	for i in 120:
		await physics_frame
	_heros = get_first_node_in_group("joueur")
	if sujet.has("lieu"):
		var lieu: Node3D = Lieu.trouver(self, sujet["lieu"])
		if lieu == null:
			print("[ECHEC] le lieu « %s » n'est pas sur la carte d'essai" % sujet["lieu"])
			quit(1)
			return
		_repere = lieu.global_transform
	else:
		_repere = Transform3D(Basis(Vector3.UP, deg_to_rad(sujet["cap_deg"])), Vector3(sujet["point"].x, 0.0, sujet["point"].y))
	_heros.get_node("StatsVitales").invincible = true
	_heros.global_position = _au_sol(sujet["heros"]) + Vector3.UP * 0.2
	await process_frame
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	for calque: CanvasLayer in current_scene.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	for genre in ["Sprite3D", "Label3D"]:
		for repere: Node3D in current_scene.find_children("*", genre, true, false):
			repere.visible = false
	_cam = Camera3D.new()
	_cam.far = 900.0
	current_scene.add_child(_cam)
	_cam.make_current()
	_torche = OmniLight3D.new()
	_torche.light_color = TORCHE["couleur"]
	_torche.light_energy = TORCHE["force"]
	_torche.omni_range = TORCHE["portee_m"]
	_torche.shadow_enabled = true
	_torche.position = TORCHE["a_cote"]
	_torche.visible = false
	_cam.add_child(_torche)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	var nuit := false
	for vue: Array in sujet["vues"]:
		if vue[4] != "jour" and not nuit:
			_la_nuit()
			nuit = true
		_torche.visible = vue[4] == "torche"
		_cam.fov = vue[3]
		_cam.global_position = _au_sol(vue[1])
		_cam.look_at(_au_sol(vue[2]))
		for i in 40:
			await process_frame
		await RenderingServer.frame_post_draw
		var chemin := ProjectSettings.globalize_path(DOSSIER + "%s-%s.jpg" % [nom, vue[0]])
		root.get_texture().get_image().save_jpg(chemin, 0.9)
		print("PHOTO ", chemin)
	print("[OK] %d photos" % sujet["vues"].size())
	quit(0)


# Un point du repère, sa hauteur comptée depuis le sol qui porte (le héros exclu).
func _au_sol(point: Vector3) -> Vector3:
	var ici := _repere * Vector3(point.x, 0.0, point.z)
	var touche := {}
	for masque in [Calques.SOL, Calques.DECOR]:   # le terrain seul d'abord : la porte n'est pas le sol
		var rayon := PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 80.0, ici + Vector3.DOWN * 80.0, masque)
		if _heros != null:
			rayon.exclude = [_heros.get_rid()]
		touche = root.world_3d.direct_space_state.intersect_ray(rayon)
		if not touche.is_empty():
			break
	return (ici if touche.is_empty() else touche["position"]) + Vector3.UP * point.y


# Comme outils/squelettes/photo_jeu.gd : le soleil et le ciel baissés, les feux restent.
func _la_nuit() -> void:
	for soleil: DirectionalLight3D in root.find_children("*", "DirectionalLight3D", true, false):
		soleil.light_energy *= 0.08
	for ciel: WorldEnvironment in root.find_children("*", "WorldEnvironment", true, false):
		ciel.environment = ciel.environment.duplicate()
		ciel.environment.background_energy_multiplier *= 0.06
		ciel.environment.ambient_light_energy *= 0.15
		ciel.environment.fog_light_energy *= 0.1
