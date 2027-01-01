extends RefCounted
## =============================================================================
## prechauffage_matieres.gd — Chaque matière de la carte, dessinée une fois avec et sans lampe
## =============================================================================
## Avec gl_compatibility, Godot fabrique une matière à son premier dessin, puis la refabrique la première fois
## qu'une lampe l'éclaire : tout le jeu attend, autour d'une seconde. Mesuré sur une vraie partie : 84 arrêts en
## cinquante minutes. Ici, derrière l'écran « Chargement… », chacune passe devant une caméra à part, très haut dans
## le ciel, sur deux petits carrés : l'un éclairé par une lampe, l'autre non. Ce que MultiMesh et particules dessinent a
## encore une autre version : ces matières-là passent sur un MultiMesh.
## Godot garde le résultat sur le disque : c'est long au premier lancement seulement (et après un changement de pilote).
## Pas vu ici : une matière qui n'existe pas encore (sort, lieu chargé plus tard), et les marques au sol (Decal).

const Mots := preload("res://scripts/mots_du_chargement.gd")
const PAR_IMAGE := 2          # matières nouvelles à chaque image : la barre avance
const LONG_MS := 3000         # au-delà, rien n'était en réserve : c'est le premier lancement, et l'écran le dit
const HAUT_M := 600.0         # hors de portée de toutes les lampes de la carte
const DEVANT_M := 3.0
const ECART_M := 1.2          # des deux carrés au milieu : la lampe n'atteint que le sien
const LAMPE_M := 1.0
const CALQUE := 1 << 18       # d'affichage : la caméra à part ne voit que les carrés, ses images vont vite

## Au-delà, le reste se fabriquera en jouant, comme avant. Une mesure sur une machine sans carte graphique l'allonge.
static var plafond_ms := 60000

## Ce qui est déjà prêt dans cette partie : la carte rouverte après une mort ne le refait pas.
static var _pretes := {}


## [param dire] : ce que l'écran affiche (texte, part de 0 à 1) ; peut manquer. Les plus proches du héros d'abord :
## si le temps manque, c'est le bout de la carte qui attendra.
static func preparer(arbre: SceneTree, camera: Camera3D, dire := Callable()) -> void:
	var debut := Time.get_ticks_msec()
	var a_faire := ramasser(arbre.current_scene, camera.global_position)
	var coin := _coin(arbre.current_scene, camera)
	var faites := 0
	while faites < a_faire.size() and Time.get_ticks_msec() - debut < plafond_ms and is_instance_valid(coin):
		if dire.is_valid():
			var mots := "matieres_premiere_fois" if Time.get_ticks_msec() - debut > LONG_MS else "matieres"
			dire.call(Mots.dire(mots, [faites, a_faire.size()]), float(faites) / a_faire.size())
		var carres: Array[Node3D] = []
		for i in range(faites, mini(faites + PAR_IMAGE, a_faire.size())):
			_pretes[a_faire[i]["cle"]] = true
			for cote: float in [-ECART_M, ECART_M]:
				var carre := _carre(a_faire[i]["matiere"], a_faire[i]["en_nombre"])
				coin.add_child(carre)
				carre.position = Vector3(cote, 0.1 * (i - faites), -DEVANT_M)
				carres.append(carre)
		faites = mini(faites + PAR_IMAGE, a_faire.size())
		await arbre.process_frame  # posés
		await arbre.process_frame  # dessinés
		for carre in carres:
			if is_instance_valid(carre):
				carre.queue_free()
	if is_instance_valid(coin):
		coin.queue_free()
	if is_instance_valid(camera):
		camera.make_current()
	arbre.root.get_node("Debug").noter("carte", "matières préparées d'avance : %d sur %d, en %d ms" % [faites, a_faire.size(), Time.get_ticks_msec() - debut])


## Une matière par version à fabriquer, pour tout ce qui peut se dessiner sous [param racine], caché ou non :
## [{"cle", "matiere", "en_nombre", "loin"}], de la plus proche de [param ici] à la plus lointaine.
static func ramasser(racine: Node, ici: Vector3) -> Array:
	var trouvees := {}
	var cles := {}  # matière -> sa clé : la calculer prend du temps
	for dessin: GeometryInstance3D in racine.find_children("*", "GeometryInstance3D", true, false):
		var maille: Mesh = null
		if dessin is MeshInstance3D or dessin is CPUParticles3D:
			maille = dessin.mesh
		elif dessin is MultiMeshInstance3D:
			maille = dessin.multimesh.mesh if dessin.multimesh != null else null
		else:
			continue
		var matieres: Array[Material] = [dessin.material_overlay]
		if dessin.material_override != null:
			matieres.append(dessin.material_override)
		elif maille != null:
			for s in maille.get_surface_count():
				matieres.append(dessin.get_active_material(s) if dessin is MeshInstance3D else maille.surface_get_material(s))
		var loin := dessin.global_position.distance_to(ici)
		for matiere in matieres:
			while matiere != null:
				if not cles.has(matiere):
					cles[matiere] = _cle(matiere)
				var cle: String = cles[matiere] + ("" if dessin is MeshInstance3D else " en nombre")
				if not _pretes.has(cle) and (not trouvees.has(cle) or loin < trouvees[cle]["loin"]):
					trouvees[cle] = {"cle": cle, "matiere": matiere, "en_nombre": not dessin is MeshInstance3D, "loin": loin}
				matiere = matiere.next_pass
	var rangees := trouvees.values()
	rangees.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["loin"] < b["loin"])
	return rangees


# Deux matières de même clé partagent le même programme dans la carte graphique : une seule suffit. Pour une matière de
# Godot, ce sont ses interrupteurs et ses choix (vrai/faux, listes) qui le décident, jamais ses couleurs ni ses images.
static func _cle(matiere: Material) -> String:
	if matiere is ShaderMaterial:
		return "shader %d" % (matiere.shader.get_instance_id() if matiere.shader != null else 0)
	var choix := PackedStringArray([matiere.get_class()])
	for p: Dictionary in matiere.get_property_list():
		if p["type"] in [TYPE_BOOL, TYPE_INT] and p["name"] != "render_priority" and p["usage"] & PROPERTY_USAGE_STORAGE:
			choix.append(str(int(matiere.get(p["name"]))))
	return " ".join(choix)


# Une caméra et une lampe, loin au-dessus de la carte.
static func _coin(scene: Node, camera: Camera3D) -> Node3D:
	var coin := Node3D.new()
	coin.name = "PrechauffageMatieres"
	scene.add_child(coin)
	coin.global_position = Vector3(camera.global_position.x, camera.global_position.y + HAUT_M, camera.global_position.z)
	var vue := Camera3D.new()
	vue.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	vue.fov = 75.0
	vue.cull_mask = CALQUE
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
	dessin.layers = CALQUE
	return dessin
