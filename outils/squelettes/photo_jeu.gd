extends SceneTree
## Photos dans le vrai jeu, carte d'essai : les sept ensemble avec le héros, puis de près.
## Il faut un écran (réel ou virtuel), pas « --headless » :
##   godot --path . --fixed-fps 30 --resolution 1920x1080 --audio-driver Dummy \
##         -s res://outils/squelettes/photo_jeu.gd -- <dossier existant> [ouest] [sud]
## La brute et le chef ne sont pas encore des ennemis du jeu : ils sont ajoutés au
## catalogue ici seulement.

## Le milieu du groupe et le côté où se tient l'appareil : devant les murs du château.
const LIEUX := {
	"ouest": [Vector3(55.0, 0, 10.0), Vector3(-1, 0, 0)],
	"sud": [Vector3(90.0, 0, 35.5), Vector3(0, 0, 1)],
}
const MODELES := "res://assets/creatures/squelettes/"
const Fumee := preload("res://scripts/fumee_du_casque.gd")
const Butin := preload("res://scripts/butin.gd")
const NIVEAU := 60
const EQUIPEMENT := ["casque", "epaulieres", "cape", "cuirasse", "brassards", "gantelets", "ceinturon", "jambieres", "bottes"]

var _carte: Node3D
var _joueur: CharacterBody3D
var _cam: Camera3D
var _dossier := ""
var _tous := {}    # identifiant -> ennemi
var _places := {}  # identifiant -> mètres vers la droite
var _origine: Vector3
var _avant: Vector3
var _droite: Vector3


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(5)
	_dossier = OS.get_cmdline_user_args()[0]
	RenderingServer.render_loop_enabled = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	change_scene_to_file(load("res://scripts/cartes.gd").CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready():
			break
	_carte = current_scene
	_joueur = _carte.get_node("Player")
	_equiper_le_heros()
	await _attendre(60)
	for e in get_nodes_in_group("ennemis"):
		e.free()
	for poste in get_nodes_in_group("postes_ennemis"):
		poste.set_physics_process(false)
	print("[%s] squelettes réalistes allumés" % ("OK" if Catalogue.systeme_actif("squelettes_realistes") else "ECHEC"))
	_ajouter("photo_brute", "brute-draugr", 0.6)
	_ajouter("photo_chef", "chef-draugr", 1.0)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_carte.add_child(_cam)
	var x := -5.4
	for cas in [["squelette_bretteur", 0.0], ["squelette_hache", 1.35], ["squelette_guerrier", 1.35], ["squelette_arbaletrier", 1.35],
			["squelette_mage_feu", 1.6], ["photo_brute", 1.9], ["photo_chef", 1.9]]:
		x += cas[1]
		_places[cas[0]] = x
		_tous[cas[0]] = _creer(cas[0])
	for calque: CanvasLayer in _carte.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	_cam.make_current()
	# D'abord le groupe à chaque endroit ; le dernier garde les vues de près.
	var voulus: Array = OS.get_cmdline_user_args().slice(1)
	for nom: String in (LIEUX.keys() if voulus.is_empty() else voulus):
		await _installer(nom)
		await _photo("tous-" + nom, _place(0.4, 0.0) + Vector3.UP * 1.45, Vector3(0, 0.35, 9.8))
	for cas in [["squelette_bretteur", "epee", 1.0, -0.15], ["squelette_arbaletrier", "archer", 2.4, -0.5], ["squelette_mage_feu", "mage", 2.7, -0.45],
			["photo_brute", "brute", 1.7, -0.1], ["photo_chef", "chef", 1.6, -0.1]]:
		await _photo(cas[1], _tete(_tous[cas[0]]) + Vector3.UP * cas[3], Vector3(0.32, 0.04, 1.0).normalized() * cas[2] * 1.35)
	# La brute en plein coup, à trois moments ; puis la fumée du chef quand il court.
	var brute: Node3D = _tous["photo_brute"]
	_geste(brute, "2H_Melee_Attack_Chop")
	for n in 3:
		await _attendre(17 if n == 0 else 4)
		await _photo("brute-coup-%d" % (n + 1), _sol(brute.global_position) + Vector3.UP * 1.7, Vector3(2.4, 0.1, 5.0))
	var chef: Node3D = _tous["photo_chef"]
	_geste(chef, "Running_B")
	for i in 30:
		chef.global_position += _avant * 5.0 / 30.0
		await process_frame
	await _photo("chef-course", _tete(chef) - _avant * 0.6 + Vector3.DOWN * 0.35, Vector3(3.6, 0.3, 1.6))
	print("PHOTOS FINIES")
	quit()


# Tout le monde devant le mur, tourné vers l'appareil.
func _installer(nom: String) -> void:
	_origine = LIEUX[nom][0]
	_avant = LIEUX[nom][1]
	_droite = Vector3.UP.cross(_avant)
	var cap := atan2(_avant.x, _avant.z)
	for id: String in _tous:
		var e: CharacterBody3D = _tous[id]
		e.global_position = _place(_places[id], 0.0) + Vector3.UP * 0.03
		e.poste = e.global_position
		e.modele_racine.global_rotation.y = cap
	_joueur.global_position = _place(_places["photo_chef"] + 1.5, 0.0) + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = cap
	_joueur.knight.global_rotation.y = cap
	await _attendre(75)


func _place(cote: float, devant: float) -> Vector3:
	return _sol(_origine + _droite * cote + _avant * devant)


func _equiper_le_heros() -> void:
	var heros: Node = root.get_node("Joueur")
	heros.personnage.gagner_niveaux(NIVEAU - heros.personnage.obtenir_niveau())
	for id: String in EQUIPEMENT:
		var objet: String = Butin.cle(id, "rare", NIVEAU)
		heros.inventaire.ajouter(objet, 1)
		heros.equiper(Catalogue.obtenir_objet(id).get("emplacement", ""), objet)


func _attendre(images: int) -> void:
	for i in images:
		await process_frame


func _photo(nom: String, but: Vector3, recul: Vector3) -> void:
	_cam.global_position = but + _droite * recul.x + Vector3.UP * recul.y + _avant * recul.z
	_cam.look_at(but)
	var vue := PhysicsRayQueryParameters3D.create(_cam.global_position, but + _avant * 0.8, 1)
	var devant := root.world_3d.direct_space_state.intersect_ray(vue)
	if not devant.is_empty():
		print("[GENE] %s : %s est devant" % [nom, devant.collider.get_path()])
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/jeu-%s.png" % [_dossier, nom])
	RenderingServer.render_loop_enabled = false
	print("PHOTO ", nom)


func _ajouter(id: String, modele: String, fumee: float) -> void:
	Catalogue.obtenir_pnj("squelette_hache")
	Catalogue._pnjs[id] = Catalogue.completer_pnj({"id": id, "nom": id, "famille": "squelette", "attitude": "hostile",
		"modele": MODELES + modele + ".glb", "fumee": fumee, "armes_dans_le_modele": true, "points_de_vie": 1000,
		"animations": {"repos": "2H_Melee_Idle", "attaque": "2H_Melee_Attack_Chop"}})


func _sol(lieu: Vector3) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(lieu.x, 60, lieu.z), Vector3(lieu.x, -60, lieu.z), 1)
	rayon.exclude = [_joueur.get_rid()]
	var touche := root.world_3d.direct_space_state.intersect_ray(rayon)
	return lieu if touche.is_empty() else touche.position


func _creer(id: String) -> CharacterBody3D:
	var e: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = id
	e.set_meta("poste_bulle", true)
	_carte.add_child(e)
	e.set_physics_process(false)
	e.get_node("BarreVie").visible = false
	print("POSE %s : %s, fumée %s, repos %s" % [id, e.donnees["modele"].get_file(), e.modele_racine.find_child(Fumee.NOM, true, false) != null, e.anim_repos])
	return e


func _geste(e: Node, clip: String) -> void:
	var nom := "ennemi/" + clip
	if not e.lecteur.has_animation(nom):
		var autre: AnimationPlayer = e.modele_racine.find_children("*", "AnimationPlayer", true, false)[0]
		if not autre.has_animation(clip):
			print("[ECHEC] pas de geste ", clip)
			return
		var copie := autre.get_animation(clip).duplicate() as Animation
		copie.loop_mode = Animation.LOOP_LINEAR if clip.begins_with("Running") else Animation.LOOP_NONE
		e.lecteur.get_animation_library("ennemi").add_animation(clip, copie)
	e.lecteur.play(nom, 0.15)


func _tete(e: Node3D) -> Vector3:
	var os: Skeleton3D = e.modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	return os.global_transform * os.get_bone_global_pose(os.find_bone("head")).origin + Vector3.UP * 0.12
