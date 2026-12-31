extends SceneTree
## =============================================================================
## photo_armes.gd — Une arme ou un objet tenu par le héros, sous tous les angles
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_armes.gd -- planche.jpg baton arc+livre_magicien
## Une ligne par tenue (arme+main gauche) : de face, ses deux profils, de dos, en marchant,
## puis de près. « ancien:baton » : avec les anciens modèles. « nuit! », « sort! » devant : la nuit,
## en plein sort ; « fort! » : la pierre du bâton à sa force « plus_vive » (heros.json).
## « livre_magicien@x,y,z,a,b,c » : essaie une place du livre dans la main
## (mètres, degrés). N'écrit que l'image demandée.

const CARTE := "res://scenes/essai.tscn"
const PierreDuBaton := preload("res://scripts/pierre_du_baton.gd")
const CASE := Vector2i(300, 400)
## [d'où (degrés autour de lui, 0 : de face), distance, hauteur visée]. L'avant-dernière : de
## derrière, à la distance de la caméra du jeu (5 m, player.tscn) ; la dernière : de près.
const VUES := [[0.0, 3.1, 1.0], [90.0, 3.1, 1.0], [-90.0, 3.1, 1.0], [180.0, 3.1, 1.0], [50.0, 3.1, 1.0], [160.0, 5.0, 1.0], [65.0, 1.7, 0.95]]
const EN_MARCHE := [4, 5]  # en marchant : la 3/4 et celle de la caméra du jeu
const SORT := "Spellcast_Raise"

var _joueur: CharacterBody3D
var _donnees: Node
var _oeil := Camera3D.new()
var _lampe := OmniLight3D.new()  # de face, pour qu'aucune ombre ne cache la forme
var _sort := false
var _clartes := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	root.size = CASE * 2
	root.get_node("Sauvegarde").actif = false
	RenderingServer.render_loop_enabled = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	_joueur = current_scene.get_node("Player")
	_joueur.get_node("StatsVitales").invincible = true
	_donnees = root.get_node("Joueur")
	await _attendre(2.0)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.queue_free()
	for habitant in current_scene.find_children("*", "Node3D", true, false):
		if habitant.scene_file_path.ends_with("pnj_amical.tscn"):
			habitant.queue_free()
	for toile in root.find_children("*", "CanvasLayer", true, false):
		toile.visible = false
	_oeil.fov = 45.0
	current_scene.add_child(_oeil)
	_lampe.omni_range = 8.0
	_lampe.light_energy = 5.0
	_lampe.light_specular = 0.3
	_oeil.add_child(_lampe)
	var depart := _joueur.global_transform
	var tenues := mots.slice(1)
	var planche := Image.create(CASE.x * VUES.size(), CASE.y * tenues.size(), false, Image.FORMAT_RGB8)
	for rang in tenues.size():
		_joueur.global_transform = depart
		await _photographier(tenues[rang], planche, rang)
	planche.save_jpg(mots[0], 0.85)
	print("planche : ", mots[0], " ", planche.get_size())
	quit()


# Le jeu n'a pas de nuit : on baisse le soleil, le ciel et la lampe de l'appareil.
func _faire_nuit(oui: bool) -> void:
	_lampe.visible = not oui
	for soleil: DirectionalLight3D in root.find_children("*", "DirectionalLight3D", true, false):
		if not _clartes.has(soleil):
			_clartes[soleil] = soleil.light_energy
		soleil.light_energy = _clartes[soleil] * (0.06 if oui else 1.0)
	var air: Environment = _joueur.get_world_3d().environment
	if not _clartes.has(air):
		_clartes[air] = [air.ambient_light_energy, air.background_energy_multiplier]
	air.ambient_light_energy = _clartes[air][0] * (0.25 if oui else 1.0)
	air.background_energy_multiplier = _clartes[air][1] * (0.15 if oui else 1.0)


func _photographier(tenue: String, planche: Image, rang: int) -> void:
	_faire_nuit(tenue.contains("nuit!"))
	_sort = tenue.contains("sort!")
	PierreDuBaton.force_voulue = "plus_vive" if tenue.contains("fort!") else ""
	tenue = tenue.replace("nuit!", "").replace("sort!", "").replace("fort!", "")
	Catalogue.forcer_systeme("armes_realistes", not tenue.begins_with("ancien:"))
	var place := PackedStringArray()
	var noms := tenue.trim_prefix("ancien:")
	if noms.contains("@"):
		place = noms.get_slice("@", 1).split(",")
		noms = noms.get_slice("@", 0)
	if noms.contains("="):  # « baton=res://…/baton.glb » : un candidat à la place de l'arme
		Catalogue._objets[noms.get_slice("=", 0)]["modele"] = noms.get_slice("=", 1)
		noms = noms.get_slice("=", 0)
	var heros: Node = _joueur.find_child("HerosVisible", true, false)
	if place.size() == 6:
		heros._prises["livre_magicien"] = {"au_creux": {"place": [float(place[0]), float(place[1]), float(place[2])],
			"degres": [float(place[3]), float(place[4]), float(place[5])]}}
	for emplacement: String in ["arme", "bouclier"]:
		_donnees.desequiper(emplacement)
	for id in noms.split("+"):
		_donnees.inventaire.ajouter(id)
		_donnees.equiper(Catalogue.obtenir_objet(id)["emplacement"], id)
	await _attendre(1.5)
	for i in VUES.size():
		if i in EN_MARCHE:
			Input.action_press("avancer")
			await _attendre(0.75)
		if _sort:
			_joueur.get_node("CombatJoueur").geste_joue.emit(SORT, 1.2)
			await _attendre(0.45)
		await _declencher(VUES[i], planche, Vector2i(i, rang) * CASE)
		if i in EN_MARCHE:
			Input.action_release("avancer")
			await _attendre(1.5)
	print("fait : ", tenue)


func _declencher(vue: Array, planche: Image, coin: Vector2i) -> void:
	var corps: Node3D = _joueur.get_node("Knight")
	var devant := corps.global_basis.z.slide(Vector3.UP).normalized().rotated(Vector3.UP, deg_to_rad(vue[0]))
	var vise: Vector3 = _joueur.global_position + Vector3.UP * float(vue[2])
	var pierre := _joueur.find_child("PierreDuBaton", true, false) as Node3D
	if pierre != null and vue == VUES[-1]:  # sa pierre, de tout près
		vise = pierre.global_position
		vue = [vue[0], 0.7, 0.0]
	RenderingServer.render_loop_enabled = true
	_oeil.make_current()
	_oeil.look_at_from_position(vise + devant * float(vue[1]) + Vector3.UP * 0.25, vise)
	Engine.time_scale = 0.001  # il garde sa pose le temps de la photo
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	Engine.time_scale = 1.0
	RenderingServer.render_loop_enabled = false
	image.convert(Image.FORMAT_RGB8)
	image.resize(CASE.x, CASE.y, Image.INTERPOLATE_LANCZOS)
	planche.blit_rect(image, Rect2i(Vector2i.ZERO, CASE), coin)


func _attendre(secondes: float) -> void:
	for i in ceili(secondes * 60.0):
		await physics_frame
