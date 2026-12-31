extends SceneTree
## =============================================================================
## pieces_en_place.gd — Une pièce de décor photographiée là où sa carte la pose, de jour
## =============================================================================
##   godot --path . --resolution 1920x1080 -s res://outils/photos/pieces_en_place.gd -- essai <dossier>
##   ... -- grand_siege <dossier>
## Le fichier seul sort blanc : sa matière est posée par la carte. Ici la pièce est trouvée
## dans sa carte (le même maillage que son .glb), vue de trois quarts, d'un peu haut, et
## l'appareil recule juste assez pour qu'elle remplisse l'image. Ce qui la cache (autres
## pièces, arbres) est masqué le temps de la photo ; le terrain reste. Plein jour : le ciel
## bleu de la carte de jeu, le soleil derrière l'appareil, un peu de côté.
## Une image de TAILLE par pièce, nommée par son chemin (« / » devenus « __ »), jamais agrandie.
## Rien n'est dessiné entre deux photos. « @@PHOTO VUE <fichier> : <pièce> » par photo.

const Cartes := preload("res://scripts/cartes.gd")
const Apparition := preload("res://scripts/apparition.gd")
const TAILLE := Vector2i(1920, 1080)
const DESSINEES := 8
const CHAMP := 50.0
const REMPLIT := 0.92       # part de l'image que prend la pièce, sur son plus grand côté
const TROIS_QUARTS := 28.0  # degrés depuis sa face
const DE_HAUT := 14.0       # degrés au-dessus
## Ce qui rend le ciel violet ou orageux, et ce qui bougerait pendant les photos.
const ETEINTS := ["ciel_spatial", "lumiere_spatiale", "orage_electrique", "orage_des_iles", "lieu_orages",
	"meteorites", "vagues", "horloge_du_monde", "tout_perdu_a_la_mort"]
## Par carte : les pièces, et d'où on les regarde (« dehors » : depuis le centre de l'ensemble
## vers la pièce ; « dedans » : l'inverse ; « -z » / « +z » : le long de l'ensemble).
const PIECES := {
	"essai": [
		["res://assets/chateau_nord/pan.glb", "dehors"],
		["res://assets/chateau_nord/coin.glb", "dehors"],
		["res://assets/chateau_nord/tour_de_guet.glb", "dehors"],
		["res://assets/chateau_nord/grande_tour.glb", "dehors"],
		["res://assets/chateau_nord/tour_du_dome.glb", "dedans"],
		["res://assets/chateau_nord/porte_ouest.glb", "dehors"],
		["res://assets/chateau_nord/vantail_grande_porte.glb", "dehors"],
	],
	"grand_siege": [
		["res://assets/grand_siege/mur_a.glb", "-z"],
		["res://assets/grand_siege/mur_b.glb", "-z"],
		["res://assets/grand_siege/mur_poste.glb", "-z"],
		["res://assets/grand_siege/mur_poterne.glb", "-z"],
		["res://assets/grand_siege/poterne_battant.glb", "-z"],
		["res://assets/grand_siege/second_mur_herse.glb", "-z"],
		["res://assets/grand_siege/herse.glb", "-z"],
		["res://assets/grand_siege/tour_du_bout.glb", "-z"],
	],
}

var _dossier := ""
var _camera: Camera3D
var _heros: CharacterBody3D
var _soleil: DirectionalLight3D
var _rates := 0


func _initialize() -> void:
	create_timer(3300.0).timeout.connect(quit.bind(3))
	_lancer.call_deferred()


func _lancer() -> void:
	var a := OS.get_cmdline_user_args()
	var carte: String = a[0]
	_dossier = a[1]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	RenderingServer.render_loop_enabled = false
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	for systeme: String in ETEINTS:
		Catalogue.forcer_systeme(systeme, false)
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	for i in 1800:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin:
			break
	await _secondes(2.0)
	root.get_node("Sauvegarde").actif = false
	_heros = get_first_node_in_group("joueur") as CharacterBody3D
	root.get_node("Joueur").personnage.invulnerable = true
	_camera = Camera3D.new()
	_camera.far = 2500.0
	_camera.fov = CHAMP
	_camera.environment = _jour()
	root.add_child(_camera)
	_soleil = DirectionalLight3D.new()
	_soleil.light_energy = 1.25
	_soleil.shadow_enabled = true
	_soleil.directional_shadow_max_distance = 250.0
	_soleil.visible = false
	root.add_child(_soleil)
	for dome: Node in get_nodes_in_group("dome_magique"):
		for pan in ["Nord", "Est", "Sud", "Ouest"]:
			dome.eteindre_pan(pan)  # la barrière violette : une lumière, rien d'autre
	print("PIECES : carte %s ouverte en %.0f s" % [carte, Time.get_ticks_msec() / 1000.0])
	for piece: Array in PIECES[carte]:
		await _photographier(piece[0], piece[1])
	if carte == "essai":
		await _infernal()
	print("PIECES FINI %s : %d ratée(s)" % [carte, _rates])
	quit(1 if _rates > 0 else 0)


## Le ciel de la carte de jeu (scenes/main.tscn), sans rien d'autre.
func _jour() -> Environment:
	var ciel := ProceduralSkyMaterial.new()
	ciel.sky_top_color = Color(0.23, 0.47, 0.85)
	ciel.sky_horizon_color = Color(0.67, 0.83, 0.96)
	ciel.ground_bottom_color = Color(0.24, 0.42, 0.65)
	ciel.ground_horizon_color = Color(0.67, 0.83, 0.96)
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = ciel
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.7
	return e


# --- Trouver la pièce -------------------------------------------------------------------

## Les maillages du .glb : ceux que la carte partage avec lui.
func _maillages(glb: String) -> Array[Mesh]:
	var faits: Array[Mesh] = []
	var scene := load(glb) as PackedScene
	if scene == null:
		return faits
	var modele := scene.instantiate()
	for m: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		if m.mesh != null:
			faits.append(m.mesh)
	modele.free()
	return faits


## Les morceaux visibles d'une pose de la pièce dans la carte (la première trouvée).
func _trouver(glb: String) -> Array[GeometryInstance3D]:
	var trouves: Array[GeometryInstance3D] = []
	var maillages := _maillages(glb)
	var premier: Node3D = null
	for n: Node in current_scene.find_children("*", "Node3D", true, false):
		if n.scene_file_path == glb:
			premier = n
			break
		if n is MeshInstance3D and (n as MeshInstance3D).mesh in maillages and (n as MeshInstance3D).is_visible_in_tree():
			premier = n
			# Une pose du .glb entière : le nœud qui l'a instanciée, s'il y en a un.
			var haut: Node = n
			while haut != current_scene and haut != null:
				if haut.scene_file_path == glb:
					premier = haut
					break
				haut = haut.get_parent()
			break
	if premier == null:
		return trouves
	if premier is GeometryInstance3D:
		trouves.append(premier)
	for g: GeometryInstance3D in premier.find_children("*", "GeometryInstance3D", true, false):
		if g is MeshInstance3D:
			trouves.append(g)
	return trouves


func _boite(morceaux: Array) -> AABB:
	var boite := AABB()
	var vide := true
	for g: GeometryInstance3D in morceaux:
		var b: AABB = g.global_transform * g.get_aabb()
		boite = b if vide else boite.merge(b)
		vide = false
	return boite


# --- La photo ----------------------------------------------------------------------------

func _photographier(glb: String, cote: String) -> void:
	var morceaux := _trouver(glb)
	if morceaux.is_empty():
		return _rate("%s : pas trouvée dans la carte" % glb)
	var boite := _boite(morceaux)
	var milieu := boite.get_center()
	var ensemble := _ensemble(morceaux[0])
	var face := Vector3.BACK
	match cote:
		"dehors", "dedans":
			face = (milieu - _centre(ensemble)) * Vector3(1, 0, 1)
			if face.length() < 3.0:
				face = ensemble.global_basis.z
			face = face.normalized() * (1.0 if cote == "dehors" else -1.0)
		"-z":
			face = -ensemble.global_basis.z.normalized()
		"+z":
			face = ensemble.global_basis.z.normalized()
	print("%s : %d morceau(x), %s, sous %s" % [glb, morceaux.size(), boite.size.snappedf(0.1), ensemble.name])
	await _vue(_nom(glb), morceaux, boite, face, glb)


## Le milieu de ce qu'on voit d'un ensemble (son origine peut être ailleurs).
func _centre(ensemble: Node3D) -> Vector3:
	var morceaux: Array[GeometryInstance3D] = []
	for g: GeometryInstance3D in ensemble.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = g.global_transform * g.get_aabb()
		if b.size.length() < 200.0:
			morceaux.append(g)
	return _boite(morceaux).get_center() if not morceaux.is_empty() else ensemble.global_position


## L'ensemble où la pièce est posée : le château, la forteresse… (le plus haut sous la carte).
func _ensemble(n: Node) -> Node3D:
	var haut: Node = n
	while haut != null and haut != current_scene:
		if haut.name == "Forteresse":
			return haut as Node3D
		haut = haut.get_parent()
	haut = n
	while haut.get_parent() != current_scene and haut.get_parent() != null:
		haut = haut.get_parent()
	return haut as Node3D if haut is Node3D else current_scene as Node3D


func _nom(glb: String) -> String:
	return glb.trim_prefix("res://").replace("/", "__")


func _vue(nom: String, morceaux: Array, boite: AABB, face: Vector3, legende: String) -> void:
	var milieu := boite.get_center()
	var a := deg_to_rad(TROIS_QUARTS)
	var h := deg_to_rad(DE_HAUT)
	var plat := face.rotated(Vector3.UP, a).normalized()
	var sens := (plat * cos(h) + Vector3.UP * sin(h)).normalized()
	# Reculer juste assez : la pièce projetée prend REMPLIT de l'image.
	var recul := boite.size.length() / 2.0 / tan(deg_to_rad(CHAMP) / 2.0)
	for k in 4:
		_camera.look_at_from_position(milieu + sens * recul, milieu, Vector3.UP)
		recul *= _etendue(boite) / REMPLIT
	_camera.look_at_from_position(milieu + sens * recul, milieu, Vector3.UP)
	_camera.make_current()
	# Le héros derrière l'appareil, au sol : ce qui dépend de lui (ombres, lieux) est là.
	var derriere := _camera.global_position + plat * 4.0
	_heros.global_position = Vector3(derriere.x, _sol(derriere) + 0.2, derriere.z)
	_heros.velocity = Vector3.ZERO
	for e: Node in get_nodes_in_group("ennemis"):
		e.queue_free()
	await _secondes(0.6)
	# Le soleil derrière l'appareil, un peu de côté, haut dans le ciel.
	var vers_soleil := (plat.rotated(Vector3.UP, deg_to_rad(35.0)) * cos(deg_to_rad(50.0)) + Vector3.UP * sin(deg_to_rad(50.0))).normalized()
	_soleil.look_at_from_position(Vector3.ZERO, -vers_soleil, Vector3.UP)
	var caches := _cacher_ce_qui_gene(morceaux, boite)
	var eteints: Array[DirectionalLight3D] = []
	for l: DirectionalLight3D in root.find_children("*", "DirectionalLight3D", true, false):
		if l != _soleil and l.visible:
			l.visible = false
			eteints.append(l)
	_soleil.visible = true
	_sans_interface()
	var t := Time.get_ticks_msec()
	RenderingServer.render_loop_enabled = true
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	RenderingServer.render_loop_enabled = false
	_soleil.visible = false
	for l in eteints:
		l.visible = true
	for g: GeometryInstance3D in caches:
		g.visible = true
	var chemin := _dossier.path_join(nom + ".jpg")
	if image == null or image.save_jpg(chemin, 0.92) != OK:
		return _rate("photo %s pas enregistrée" % nom)
	print("@@PHOTO VUE %s %s en %.1f s, à %.0f m, %d choses masquées : %s" % [chemin, image.get_size(),
		(Time.get_ticks_msec() - t) / 1000.0, recul, caches.size(), legende])


## La plus grande part de l'image prise par la boîte, vue de l'appareil (1 : bord à bord).
func _etendue(boite: AABB) -> float:
	var plus := 0.0
	var demi := Vector2(TAILLE) / 2.0
	for i in 8:
		var coin := boite.get_endpoint(i)
		if _camera.is_position_behind(coin):
			return 2.0
		var p := (_camera.unproject_position(coin) - demi) / demi
		plus = maxf(plus, maxf(absf(p.x), absf(p.y)))
	return maxf(plus, 0.05)


## Masque ce qui est entre l'appareil et la pièce (pas le terrain). Rend la liste, pour tout remettre.
func _cacher_ce_qui_gene(morceaux: Array, boite: AABB) -> Array[GeometryInstance3D]:
	var caches: Array[GeometryInstance3D] = []
	var oeil := _camera.global_position
	var points: Array[Vector3] = [boite.get_center()]
	for i in 8:
		points.append(boite.get_center().lerp(boite.get_endpoint(i), 0.85))
	var terrain := current_scene.get_node_or_null("Terrain")
	for g: GeometryInstance3D in current_scene.find_children("*", "GeometryInstance3D", true, false):
		if g in morceaux or not g.is_visible_in_tree():
			continue
		if terrain != null and terrain.is_ancestor_of(g):
			continue
		var b: AABB = g.global_transform * g.get_aabb()
		if b.size.length() > 400.0:
			continue  # l'eau, le ciel, les grands plans : jamais devant
		for p in points:
			if b.intersects_segment(oeil, p):
				g.visible = false
				caches.append(g)
				break
	return caches


func _sol(point: Vector3) -> float:
	var rayon := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 300.0, point + Vector3.DOWN * 300.0)
	var touche := root.world_3d.direct_space_state.intersect_ray(rayon)
	return touche["position"].y if not touche.is_empty() else point.y


# --- L'infernal et sa lave ----------------------------------------------------------------

func _infernal() -> void:
	var glb := "res://assets/creatures/infernal_lave/infernal_lave.glb"
	var lui := Apparition.creer("infernal")
	var ici := _heros.global_position + Vector3(12.0, 0.0, 0.0)
	lui.position = Vector3(ici.x, _sol(ici) + 0.1, ici.z)
	current_scene.add_child(lui)
	lui.set("distance_detection", 0.0)
	await _secondes(2.5)  # son feu et sa lave sont posés
	lui.process_mode = Node.PROCESS_MODE_DISABLED
	var morceaux: Array[GeometryInstance3D] = []
	for g: GeometryInstance3D in lui.find_children("*", "MeshInstance3D", true, false):
		if g.is_visible_in_tree():
			morceaux.append(g)
	if morceaux.is_empty():
		return _rate("infernal : aucun maillage")
	var boite := _boite(morceaux)
	print("infernal : %d morceau(x), %s" % [morceaux.size(), boite.size.snappedf(0.1)])
	await _vue(_nom(glb), morceaux, boite, lui.global_basis.z.normalized(), "l'infernal, de face")
	await _vue(_nom(glb).trim_suffix(".glb") + ".glb-dos", morceaux, boite, -lui.global_basis.z.normalized(), "l'infernal, l'autre face")


# --- Outils ------------------------------------------------------------------------------

func _secondes(s: float) -> void:
	for i in maxi(int(s * 60.0), 1):
		await physics_frame


func _rate(texte: String) -> void:
	_rates += 1
	print("PIECES ECHEC : ", texte)


func _sans_interface() -> void:
	for n: Node in root.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	for n: Node in root.find_children("*", "Label3D", true, false):
		n.visible = false
		n.modulate.a = 0.0
		n.outline_modulate.a = 0.0
	for n: Node in root.find_children("*", "Sprite3D", true, false):
		if n.get_script() != null and "barre" in n.get_script().resource_path:
			n.visible = false
	for n: Node in root.get_children():
		if n is Control:
			n.visible = false
