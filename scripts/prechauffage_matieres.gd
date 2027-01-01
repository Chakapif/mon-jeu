extends RefCounted
## =============================================================================
## prechauffage_matieres.gd — Chaque matière de la carte, dessinée une fois avec et sans lampe
## =============================================================================
## Avec gl_compatibility, Godot fabrique une matière à son premier dessin, puis la refabrique la première fois
## qu'une lampe l'éclaire : tout le jeu attend, autour d'une seconde. Mesuré sur une vraie partie : 84 arrêts en
## cinquante minutes. Ici, derrière l'écran « Chargement… », chacune passe devant une caméra à part, très haut dans
## le ciel, sur deux petits carrés : l'un éclairé par une lampe, l'autre non. Ce que MultiMesh et particules dessinent a
## encore une autre version : ces matières-là passent sur un MultiMesh.
## Godot garde le résultat sur le disque : c'est long la première fois seulement (et après un changement de pilote).
## Pas vu ici : une matière qui n'existe pas encore (sort, lieu chargé plus tard), et les marques au sol (Decal).

const Mots := preload("res://scripts/mots_du_chargement.gd")
const PAR_IMAGE := 6          # matières nouvelles à chaque image : la barre avance
const PLAFOND_MS := 90000     # au-delà, le reste se fabriquera en jouant, comme avant
const HAUT_M := 600.0         # hors de portée de toutes les lampes de la carte
const DEVANT_M := 3.0
const ECART_M := 1.2          # des deux carrés au milieu : la lampe n'atteint que le sien
const LAMPE_M := 1.0


## [param dire] : ce que l'écran affiche (texte, part de 0 à 1) ; peut manquer.
static func preparer(arbre: SceneTree, camera: Camera3D, dire := Callable()) -> void:
	var debut := Time.get_ticks_msec()
	var simples := {}   # matière -> true ; le même dictionnaire garde l'ordre et évite les doubles
	var en_nombre := {}
	ramasser(arbre.current_scene, simples, en_nombre)
	var a_faire := []
	for matiere: Material in simples:
		a_faire.append([matiere, false])
	for matiere: Material in en_nombre:
		a_faire.append([matiere, true])
	var coin := _coin(arbre.current_scene, camera)
	var faites := 0
	while faites < a_faire.size() and Time.get_ticks_msec() - debut < PLAFOND_MS and is_instance_valid(coin):
		if dire.is_valid():
			dire.call(Mots.dire("matieres", [faites, a_faire.size()]), 0.95 + 0.05 * float(faites) / a_faire.size())
		var carres: Array[Node3D] = []
		for i in range(faites, mini(faites + PAR_IMAGE, a_faire.size())):
			for cote: float in [-ECART_M, ECART_M]:
				var carre := _carre(a_faire[i][0], a_faire[i][1])
				coin.add_child(carre)
				carre.position = Vector3(cote, 0.1 * (i - faites) - 0.25, -DEVANT_M)
				carres.append(carre)
		faites += PAR_IMAGE
		await arbre.process_frame  # posés
		await arbre.process_frame  # dessinés
		for carre in carres:
			if is_instance_valid(carre):
				carre.queue_free()
	if is_instance_valid(coin):
		coin.queue_free()
	if is_instance_valid(camera):
		camera.make_current()
	arbre.root.get_node("Debug").noter("carte", "matières préparées d'avance : %d sur %d (%d en nombre), en %d ms" % [
		mini(faites, a_faire.size()), a_faire.size(), en_nombre.size(), Time.get_ticks_msec() - debut])



## Les matières de tout ce qui peut se dessiner sous [param racine], caché ou non.
static func ramasser(racine: Node, simples: Dictionary, en_nombre: Dictionary) -> void:
	for dessin: GeometryInstance3D in racine.find_children("*", "GeometryInstance3D", true, false):
		var range_dans := en_nombre
		var maille: Mesh = null
		if dessin is MeshInstance3D:
			range_dans = simples
			maille = dessin.mesh
		elif dessin is MultiMeshInstance3D:
			maille = dessin.multimesh.mesh if dessin.multimesh != null else null
		elif dessin is CPUParticles3D:
			maille = dessin.mesh
		else:
			continue
		_garder(dessin.material_overlay, range_dans)
		if dessin.material_override != null:
			_garder(dessin.material_override, range_dans)
			continue
		if maille == null:
			continue
		for s in maille.get_surface_count():
			_garder(dessin.get_active_material(s) if dessin is MeshInstance3D else maille.surface_get_material(s), range_dans)


static func _garder(matiere: Material, dans: Dictionary) -> void:
	while matiere != null and not dans.has(matiere):
		dans[matiere] = true
		matiere = matiere.next_pass


# Une caméra et une lampe, loin au-dessus de la carte.
static func _coin(scene: Node, camera: Camera3D) -> Node3D:
	var coin := Node3D.new()
	coin.name = "PrechauffageMatieres"
	scene.add_child(coin)
	coin.global_position = Vector3(camera.global_position.x, camera.global_position.y + HAUT_M, camera.global_position.z)
	var vue := Camera3D.new()
	vue.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	vue.fov = 75.0
	vue.environment = camera.environment
	coin.add_child(vue)
	vue.make_current()
	var lampe := OmniLight3D.new()
	lampe.omni_range = LAMPE_M
	lampe.position = Vector3(ECART_M, 0.0, -DEVANT_M + 0.3)
	coin.add_child(lampe)
	return coin


static func _carre(matiere: Material, en_nombre: bool) -> GeometryInstance3D:
	var forme := QuadMesh.new()
	forme.size = Vector2.ONE * 0.08
	var dessin: GeometryInstance3D
	if en_nombre:
		var nombre := MultiMesh.new()
		nombre.transform_format = MultiMesh.TRANSFORM_3D
		nombre.mesh = forme
		nombre.instance_count = 1
		nombre.set_instance_transform(0, Transform3D.IDENTITY)
		dessin = MultiMeshInstance3D.new()
		dessin.multimesh = nombre
	else:
		dessin = MeshInstance3D.new()
		dessin.mesh = forme
	dessin.material_override = matiere
	dessin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return dessin
