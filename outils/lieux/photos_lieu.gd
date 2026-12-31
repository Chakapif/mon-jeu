extends SceneTree
## =============================================================================
## photos_lieu.gd — Photos d'un lieu, dans la vraie carte d'essai : de jour, de nuit, à la torche
## =============================================================================
##   godot --path . -s res://outils/lieux/photos_lieu.gd -- tombe_du_geant
##   godot --path . -s res://outils/lieux/photos_lieu.gd -- porte_de_guerre
## Plusieurs sujets d'un coup : « -- tombe_du_geant village_abandonne ».
## Chaque sujet a un repère : un lieu vivant (« lieu ») ou le premier nœud d'un groupe
## (« groupe ») ; « plat » : les hauteurs se comptent depuis son origine, pas depuis le terrain. Les vues y sont écrites (x, hauteur au-dessus du sol, z) :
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
			["nuit-pieds", Vector3(2.0, 1.6, 13.0), Vector3(0.0, 9.0, 0.0), 70.0, "nuit"],
		],
	},
	"village_abandonne": {
		"lieu": "village_abandonne",
		"heros": Vector3(2.2, 0.0, 75.0),
		"vues": [
			["jour-chemin", Vector3(2.2, 1.7, 44.0), Vector3(-2.0, 3.0, 0.0), 60.0, "jour"],
			["jour-haut", Vector3(-30.0, 26.0, 52.0), Vector3(0.0, 1.0, -2.0), 55.0, "jour"],
			["nuit-lueur", Vector3(1.0, 1.7, 30.0), Vector3(-9.6, 1.2, 3.6), 55.0, "nuit"],
		],
	},
	# L'étal brûlé près de la porte ouest (etals_pilles.gd), de nuit, le brasero voisin allumé.
	# Repère : le nœud des étals, à l'origine du monde ; « bruler » : le plus proche de ce point.
	"etal_brule": {
		"groupe": "etals_pilles", "bruler": Vector3(67.4, 0.0, -7.0),
		"heros": Vector3(64.8, 0.0, -4.6),
		"vues": [
			["nuit-pres", Vector3(63.0, 1.7, -2.6), Vector3(67.4, 0.9, -7.0), 60.0, "nuit"],
			["nuit-jeu", Vector3(58.0, 9.0, 3.0), Vector3(66.0, 0.5, -6.0), 55.0, "nuit"],
			["jour-pres", Vector3(63.0, 1.7, -2.6), Vector3(67.4, 0.9, -7.0), 60.0, "jour"],
		],
	},
	# La porte du Nord : son origine est le milieu du seuil, la carte vers +z (porte_de_guerre.gd).
	# Devant elle, le chemin est plat : les hauteurs se comptent depuis le seuil.
	"porte_de_guerre": {
		"groupe": "portes_de_guerre", "plat": true,
		"heros": Vector3(0.0, 0.0, 110.0),
		"vues": [
			["jour-herse", Vector3(1.2, 1.7, 5.5), Vector3(0.0, 2.6, 0.0), 60.0, "jour"],
			["nuit-20m", Vector3(3.0, 1.7, 22.0), Vector3(0.0, 4.2, 0.0), 55.0, "nuit"],
			["torche-biais", Vector3(-6.0, 1.4, 4.0), Vector3(1.0, 3.0, 0.0), 55.0, "torche"],
		],
	},
}
const TORCHE := {"couleur": Color(1.0, 0.62, 0.32), "force": 2.2, "portee_m": 11.0, "a_cote": Vector3(0.45, -0.25, -0.3)}

var _cam: Camera3D
var _torche: OmniLight3D
var _repere := Transform3D.IDENTITY
var _heros: CharacterBody3D
var _plat := false


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var noms := Array(OS.get_cmdline_user_args()).filter(func(n: String) -> bool: return not n.begins_with("-"))
	if noms.is_empty():
		noms = ["tombe_du_geant"]
	for nom: String in noms:
		if not SUJETS.has(nom):
			print("[ECHEC] aucune vue pour « %s »" % nom)
			quit(1)
			return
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
	_heros.get_node("StatsVitales").invincible = true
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
	# Le jour de tous les sujets d'abord : la nuit, une fois tombée, reste.
	var a_faire := []
	for de_nuit in [false, true]:
		for nom: String in noms:
			for vue: Array in SUJETS[nom]["vues"]:
				if (vue[4] != "jour") == de_nuit:
					a_faire.append([nom, vue])
	var ici := ""
	var nuit := false
	var faites := 0
	for quoi: Array in a_faire:
		var nom: String = quoi[0]
		var vue: Array = quoi[1]
		if nom != ici:
			if not await _aller_a(nom):
				continue
			ici = nom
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
		faites += 1
	print("[%s] %d photos sur %d" % ["OK" if faites == a_faire.size() else "ECHEC", faites, a_faire.size()])
	quit(0 if faites == a_faire.size() else 1)


# Le repère du sujet, et le héros à sa place d'attente.
func _aller_a(nom: String) -> bool:
	var sujet: Dictionary = SUJETS[nom]
	if sujet.has("lieu"):
		var lieu: Node3D = Lieu.trouver(self, sujet["lieu"])
		if lieu == null:
			print("[ECHEC] le lieu « %s » n'est pas sur la carte d'essai" % sujet["lieu"])
			return false
		_repere = lieu.global_transform
	else:
		var noeud := get_first_node_in_group(sujet["groupe"]) as Node3D
		if noeud == null:
			print("[ECHEC] rien dans le groupe « %s »" % sujet["groupe"])
			return false
		_repere = noeud.global_transform
	_plat = sujet.get("plat", false)
	if sujet.has("bruler"):
		var etals := get_first_node_in_group(sujet["groupe"])
		print("BRULE ", etals.bruler_le_plus_proche(sujet["bruler"]))
		for i in 1200:  # le feu éteint, les braises encore là
			await physics_frame
	_heros.global_position = _au_sol(sujet["heros"]) + Vector3.UP * 0.2
	for i in 60:
		await physics_frame
	return true


# Un point du repère, sa hauteur comptée depuis le terrain (le mur, la porte et le héros ne
# comptent pas : comme scripts/test_obstacles.gd).
func _au_sol(point: Vector3) -> Vector3:
	var ici := _repere * Vector3(point.x, 0.0, point.z)
	if _plat:
		return _repere * point
	var terrain := current_scene.get_node_or_null("Terrain")
	var rayon := PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 200.0, ici + Vector3.DOWN * 50.0, Calques.DECOR)
	var exclus: Array[RID] = []
	for i in 40:
		rayon.exclude = exclus
		var touche := root.world_3d.direct_space_state.intersect_ray(rayon)
		if touche.is_empty():
			break
		if terrain == null or terrain.is_ancestor_of(touche["collider"]):
			return touche["position"] + Vector3.UP * point.y
		exclus.append(touche["rid"])
	return ici + Vector3.UP * point.y


# Comme outils/squelettes/photo_jeu.gd : le soleil et le ciel baissés, les feux restent.
func _la_nuit() -> void:
	for soleil: DirectionalLight3D in root.find_children("*", "DirectionalLight3D", true, false):
		soleil.light_energy *= 0.08
	for ciel: WorldEnvironment in root.find_children("*", "WorldEnvironment", true, false):
		ciel.environment = ciel.environment.duplicate()
		ciel.environment.background_energy_multiplier *= 0.06
		ciel.environment.ambient_light_energy *= 0.15
		ciel.environment.fog_light_energy *= 0.1
