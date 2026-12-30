extends SceneTree
## =============================================================================
## photo_statue.gd — La statue du vainqueur, pour le juge : de loin, de près, la nuit
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_statue.gd -- dossier/
## Écrit dans le dossier : statue_loin.jpg (la cour, depuis la porte), statue_trois_quarts.jpg,
## statue_gravure.jpg (la plaque, de près), statue_nuit.jpg, statue_visite.jpg (un habitant
## devant). Rien n'est sauvegardé.

const Titres := preload("res://scripts/titres/titres.gd")
const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1280, 720)
const NOM := "Aldric"
const PORTES := {"arme": "epee:rare", "bouclier": "ecu", "casque": "casque", "torse": "cuirasse",
	"cape": "cape", "epaules": "epaulieres", "mains": "gantelets", "jambes": "jambieres", "pieds": "bottes"}

var _oeil := Camera3D.new()
var _clartes := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var dossier: String = (OS.get_cmdline_user_args() + ["/tmp/"])[0]
	root.size = TAILLE
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	await _attendre(2.0)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.queue_free()
	var joueur := current_scene.get_node("Player") as Node3D
	joueur.get_node("StatsVitales").invincible = true
	joueur.global_position = Vector3(40.0, 2.0, -10.0)  # hors de l'image
	var compte: Dictionary = root.get_node("Sauvegarde").compte
	Titres.gagner(compte, "oublie_de_la_mort")
	Titres.dresser(compte, NOM, PORTES, "oublie_de_la_mort", true)
	var exploits: Node = get_first_node_in_group("exploits")
	exploits._poser_la_statue()
	var statue: Node3D = exploits.statue
	statue.visites.set_physics_process(false)
	for toile in root.find_children("*", "CanvasLayer", true, false):
		toile.visible = false
	_oeil.fov = 50.0
	current_scene.add_child(_oeil)
	await _attendre(2.0)
	var pied := statue.global_position
	var devant: Vector3 = statue.devant()
	var cote: Vector3 = statue.global_basis.x
	await _photo(dossier + "statue_loin.jpg", Vector3(63.0, 4.0, -9.0), pied + Vector3.UP * 2.2)
	await _photo(dossier + "statue_trois_quarts.jpg", pied + devant * 7.0 + cote * 4.0 + Vector3.UP * 2.6, pied + Vector3.UP * 2.6)
	var plaque: Node3D = statue.plaque
	_oeil.fov = 40.0
	await _photo(dossier + "statue_gravure.jpg", plaque.global_position + devant * 1.5 + Vector3.UP * 0.35, plaque.global_position)
	_oeil.fov = 50.0
	_faire_nuit(true)
	await _photo(dossier + "statue_nuit.jpg", pied + devant * 9.0 - cote * 3.0 + Vector3.UP * 2.2, pied + Vector3.UP * 2.4)
	_faire_nuit(false)
	var habitant: CharacterBody3D = null
	for pnj in get_nodes_in_group("pnj_amicaux"):
		if pnj.id_pnj == "pnj_maitre_d_armes":
			habitant = pnj
	if habitant != null and statue.visites.faire_venir(habitant):
		statue.visites.set_physics_process(true)
		for i in 60 * 30:
			await physics_frame
			if statue.visites.etat == 2:  # REGARDE
				break
		await _attendre(1.5)
		statue.visites.set_physics_process(false)
		await _photo(dossier + "statue_visite.jpg", pied + devant * 10.0 + cote * 5.0 + Vector3.UP * 2.0, pied + devant * 2.5 + Vector3.UP * 1.6)
	else:
		print("aucun habitant n'est venu")
	quit()


func _attendre(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		await physics_frame


# Le jeu n'a pas de nuit : on baisse le soleil et le ciel (comme photo_armes.gd).
func _faire_nuit(oui: bool) -> void:
	for soleil: DirectionalLight3D in root.find_children("*", "DirectionalLight3D", true, false):
		if not _clartes.has(soleil):
			_clartes[soleil] = soleil.light_energy
		soleil.light_energy = _clartes[soleil] * (0.06 if oui else 1.0)
	var air: Environment = _oeil.get_world_3d().environment
	if air == null:
		return
	if not _clartes.has(air):
		_clartes[air] = [air.ambient_light_energy, air.background_energy_multiplier]
	air.ambient_light_energy = _clartes[air][0] * (0.25 if oui else 1.0)
	air.background_energy_multiplier = _clartes[air][1] * (0.15 if oui else 1.0)


func _photo(chemin: String, depuis: Vector3, vers: Vector3) -> void:
	_oeil.make_current()
	_oeil.look_at_from_position(depuis, vers)
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	image.save_jpg(chemin, 0.88)
	print("photo : ", chemin)
