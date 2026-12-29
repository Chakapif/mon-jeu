extends SceneTree
## Photos dans le vrai jeu, carte d'essai : les sept ensemble avec le héros, puis de près.
## Il faut un écran (réel ou virtuel), pas « --headless » :
##   godot --path . --fixed-fps 30 --resolution 1920x1080 --audio-driver Dummy \
##         -s res://outils/squelettes/photo_jeu.gd -- <dossier existant>
## La brute et le chef ne sont pas encore des ennemis du jeu : ils sont ajoutés au
## catalogue ici seulement.

const PRE := Vector3(30, 0, -20)
const MODELES := "res://assets/creatures/squelettes/"
const Fumee := preload("res://scripts/fumee_du_casque.gd")
const Butin := preload("res://scripts/butin.gd")
const NIVEAU := 60
const EQUIPEMENT := ["epee", "ecu", "casque", "epaulieres", "cape", "cuirasse", "brassards", "gantelets", "ceinturon", "jambieres", "bottes"]

var _carte: Node3D
var _joueur: CharacterBody3D
var _cam: Camera3D
var _dossier := ""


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
	var tous := {}
	var x := -5.6
	for cas in [["squelette_bretteur", 0.0], ["squelette_hache", 1.5], ["squelette_guerrier", 1.5], ["squelette_arbaletrier", 1.5],
			["squelette_mage_feu", 1.7], ["photo_brute", 2.1], ["photo_chef", 2.2]]:
		x += cas[1]
		tous[cas[0]] = _poser(cas[0], PRE + Vector3(x, 0, -8))
	_joueur.global_position = _sol(PRE + Vector3(x + 1.9, 0, -8)) + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = 0.0
	_joueur.knight.rotation.y = 0.0
	for calque: CanvasLayer in _carte.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	_cam.make_current()
	await _attendre(75)
	var milieu := _sol(PRE + Vector3(0.6, 0, -8)) + Vector3.UP * 1.35
	await _photo("tous", milieu, Vector3(0, 0.7, 13.4))
	for cas in [["squelette_bretteur", "epee", 0.75, 0.0], ["squelette_arbaletrier", "archer", 2.6, -0.55], ["squelette_mage_feu", "mage", 3.4, -0.65],
			["squelette_mage_feu", "mage-tete", 1.15, 0.0], ["photo_brute", "brute", 1.6, 0.0], ["photo_chef", "chef", 1.5, 0.0]]:
		var tete := _tete(tous[cas[0]])
		await _photo(cas[1], tete + Vector3.UP * cas[3], Vector3(0.32, 0.04, 1.0).normalized() * cas[2] * 1.35)
	# La fumée du chef quand il frappe, puis quand il court.
	var chef: Node3D = tous["photo_chef"]
	_geste(chef, "2H_Melee_Attack_Chop")
	await _attendre(18)
	await _photo("chef-coup", _sol(chef.global_position) + Vector3.UP * 1.5, Vector3(2.2, 0.3, 4.6))
	_geste(chef, "Running_B")
	for i in 40:
		chef.global_position += Vector3(0, 0, 5.0 / 30.0)
		await process_frame
	await _photo("chef-course", _tete(chef) + Vector3(0, -0.35, -0.5), Vector3(3.6, 0.3, 1.6))
	print("PHOTOS FINIES")
	quit()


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
	_cam.global_position = but + recul
	_cam.look_at(but)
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
		"animations": {"attaque": "2H_Melee_Attack_Chop"}})


func _sol(lieu: Vector3) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(lieu.x, 60, lieu.z), Vector3(lieu.x, -60, lieu.z), 1)
	rayon.exclude = [_joueur.get_rid()]
	var touche := root.world_3d.direct_space_state.intersect_ray(rayon)
	return lieu if touche.is_empty() else touche.position


func _poser(id: String, ou: Vector3) -> CharacterBody3D:
	var e: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = id
	e.set_meta("poste_bulle", true)
	_carte.add_child(e)
	e.global_position = _sol(ou) + Vector3.UP * 0.03
	e.poste = e.global_position
	e.modele_racine.rotation.y = 0.0
	e.set_physics_process(false)
	e.get_node("BarreVie").visible = false
	print("POSE %s : %s, fumée %s" % [id, e.donnees["modele"].get_file(), e.modele_racine.find_child(Fumee.NOM, true, false) != null])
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
