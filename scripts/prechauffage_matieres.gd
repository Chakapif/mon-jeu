extends RefCounted
## =============================================================================
## prechauffage_matieres.gd — Chaque matière de la carte, dessinée une fois avec et sans lampe
## =============================================================================
## Avec gl_compatibility, Godot fabrique une matière à son premier dessin, puis la refabrique la première fois
## qu'une lampe l'éclaire : tout le jeu attend, autour d'une seconde. Mesuré sur une vraie partie : 84 arrêts en
## cinquante minutes. Ici, derrière l'écran « Chargement… », chacune passe devant une caméra à part, très haut, tournée
## vers le ciel vide, sur de petits carrés : sans lampe, sous une lampe ronde et, pour ce qu'un projecteur de la carte
## atteint, sous un projecteur. Ce que MultiMesh et particules dessinent a encore une autre version : ces matières-là
## passent sur un MultiMesh.
## Godot garde le résultat sur le disque : c'est long au premier lancement seulement (et après un changement de pilote).
## Pas vu ici : une matière qui n'existe pas encore (sort, lieu chargé plus tard), et les marques au sol (Decal).

const Mots := preload("res://scripts/mots_du_chargement.gd")
const PAR_FOIS := 2           # matières nouvelles à la fois quand Godot les fabrique : la barre avance
const AU_PLUS := 16           # et quand il les a déjà en réserve : une seconde en tout
const RAPIDE_MS := 120        # en dessous, pour deux images, il les avait
## Écrit quand tout a été préparé, pour cette carte graphique et cette version de Godot. Absent : c'est le premier
## lancement, et l'écran le dit.
const DEJA_FAIT := "user://matieres_preparees.cfg"
const HAUT_M := 600.0         # hors de portée de toutes les lampes de la carte
const DEVANT_M := 3.0
const LAMPE_M := 0.5          # leur portée : chacune n'éclaire que sa colonne
## Les colonnes de carrés, de gauche à droite : [x, lampe ronde, projecteur].
const COLONNES := [[-2.25, false, false], [-0.75, true, false], [0.75, true, true], [2.25, false, true]]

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
	var par_fois := PAR_FOIS
	var deja := _deja_fait(arbre)
	var mots := "matieres" if deja else "matieres_premiere_fois"
	@warning_ignore("integer_division")
	var limite := plafond_ms / 4 if deja else plafond_ms  # tout est en réserve : rien ne justifie une longue attente
	while faites < a_faire.size() and Time.get_ticks_msec() - debut < limite and is_instance_valid(coin):
		if dire.is_valid():
			dire.call(Mots.dire(mots, [faites, a_faire.size()]), float(faites) / a_faire.size())
		var carres: Array[Node3D] = []
		for i in range(faites, mini(faites + par_fois, a_faire.size())):
			_pretes[a_faire[i]["cle"]] = true
			for colonne: Array in COLONNES:
				if colonne[2] and not a_faire[i]["projecteur"]:
					continue
				var carre := _carre(a_faire[i]["matiere"], a_faire[i]["en_nombre"])
				coin.add_child(carre)
				@warning_ignore("integer_division")
				carre.position = Vector3(colonne[0] + 0.1 * ((i - faites) % 4), 0.1 * ((i - faites) / 4), -DEVANT_M)
				carres.append(carre)
		faites = mini(faites + par_fois, a_faire.size())
		var depart := Time.get_ticks_msec()
		await arbre.process_frame  # posés
		await arbre.process_frame  # dessinés
		par_fois = mini(par_fois * 2, AU_PLUS) if Time.get_ticks_msec() - depart < RAPIDE_MS else PAR_FOIS
		for carre in carres:
			if is_instance_valid(carre):
				carre.queue_free()
	if is_instance_valid(coin):
		coin.queue_free()
	if is_instance_valid(camera):
		camera.make_current()
	if faites >= a_faire.size():
		_retenir(arbre)
	arbre.root.get_node("Debug").noter("carte", "matières préparées d'avance : %d sur %d, en %d ms" % [faites, a_faire.size(), Time.get_ticks_msec() - debut])


# Un pilote ou un Godot changé refait tout.
static func _machine() -> String:
	return "%s, %s, Godot %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version(), Engine.get_version_info()["string"]]


static func _deja_fait(arbre: SceneTree) -> bool:
	var fichier := ConfigFile.new()
	return fichier.load(DEJA_FAIT) == OK and fichier.get_value(_machine(), arbre.current_scene.scene_file_path, false)


static func _retenir(arbre: SceneTree) -> void:
	if DisplayServer.get_name() == "headless":
		return  # rien n'a été dessiné
	var fichier := ConfigFile.new()
	fichier.load(DEJA_FAIT)  # absent : vide
	fichier.set_value(_machine(), arbre.current_scene.scene_file_path, true)
	fichier.save(DEJA_FAIT)


## Une matière par version à fabriquer, pour tout ce qui peut se dessiner sous [param racine], caché ou non :
## [{"cle", "matiere", "en_nombre", "loin", "projecteur"}], de la plus proche de [param ici] à la plus lointaine.
static func ramasser(racine: Node, ici: Vector3) -> Array:
	var trouvees := {}
	var cles := {}  # matière -> sa clé : la calculer prend du temps
	var projecteurs := racine.find_children("*", "SpotLight3D", true, false)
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
		var place := dessin.global_transform * dessin.get_aabb() if not projecteurs.is_empty() else AABB()
		var eclaire := projecteurs.any(func(l: SpotLight3D) -> bool: return place.grow(l.spot_range).has_point(l.global_position))
		for matiere in matieres:
			while matiere != null:
				if not cles.has(matiere):
					cles[matiere] = _cle(matiere)
				var cle: String = cles[matiere] + ("" if dessin is MeshInstance3D else " en nombre")
				if not _pretes.has(cle):
					if not trouvees.has(cle):
						trouvees[cle] = {"cle": cle, "matiere": matiere, "en_nombre": not dessin is MeshInstance3D, "loin": loin, "projecteur": false}
					trouvees[cle]["loin"] = minf(loin, trouvees[cle]["loin"])
					trouvees[cle]["projecteur"] = eclaire or trouvees[cle]["projecteur"]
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


# Une caméra et ses lampes, loin au-dessus de la carte, tournées vers le ciel : rien de la carte n'est dans le champ.
static func _coin(scene: Node, camera: Camera3D) -> Node3D:
	var coin := Node3D.new()
	coin.name = "PrechauffageMatieres"
	scene.add_child(coin)
	coin.global_position = camera.global_position + Vector3.UP * HAUT_M
	coin.rotation.x = PI / 2.0
	var vue := Camera3D.new()
	vue.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	vue.fov = 75.0
	vue.environment = camera.environment
	coin.add_child(vue)
	vue.make_current()
	for colonne: Array in COLONNES:
		if colonne[1]:
			var ronde := OmniLight3D.new()
			ronde.omni_range = LAMPE_M
			coin.add_child(ronde)
			ronde.position = Vector3(colonne[0], 0.0, -DEVANT_M + 0.2)
		if colonne[2]:
			var projecteur := SpotLight3D.new()
			projecteur.spot_range = LAMPE_M
			projecteur.spot_angle = 60.0
			coin.add_child(projecteur)
			projecteur.position = Vector3(colonne[0], 0.0, -DEVANT_M + 0.2)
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
	dessin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON  # l'ombre d'une matière ajourée a sa version
	return dessin
