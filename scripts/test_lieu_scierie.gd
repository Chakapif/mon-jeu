extends SceneTree
## =============================================================================
## test_lieu_scierie.gd — La scierie de Trenta : posée au sol, qui bloque, au journal
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lieu_scierie.gd
## Sur la vraie carte d'essai. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const Arbres := preload("res://scripts/arbres.gd")
const SYSTEME := "bois"
const MODELE := "res://assets/lieux/scierie/scierie.glb"

var _echecs := 0
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _journal.append(t))
	Catalogue.choisir_reglages("")
	_verifier(not Catalogue.systeme_actif(SYSTEME), "carte de jeu : pas de scierie (système « bois » éteint)")
	Catalogue.choisir_reglages("essai")
	for nom: String in ["vagues", "horloge_du_monde"]:
		Catalogue.forcer_systeme(nom, false)
	var carte: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	for i in 90:
		await physics_frame
	var lieu: Node3D = Lieu.trouver(self, "scierie")
	_verifier(lieu != null, "la scierie est sur la carte d'essai")
	if lieu != null:
		_le_modele(lieu)
		_la_place(lieu)
		await _le_sol_et_les_murs(lieu)
		await _l_arrivee(lieu)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _le_modele(lieu: Node3D) -> void:
	var pieces: Array = lieu.decor.pieces
	_verifier(pieces.size() == 2, "deux pièces posées, de près et de loin : %d" % pieces.size())
	if pieces.is_empty():
		return
	var mailles: Array = pieces[0].find_children("*", "MeshInstance3D", true, false)
	var triangles := 0
	var image := 0
	for maille: MeshInstance3D in mailles:
		triangles += maille.mesh.get_faces().size() / 3
		for s in maille.mesh.get_surface_count():
			var matiere := maille.get_active_material(s) as BaseMaterial3D
			if matiere != null and matiere.albedo_texture != null:
				image = maxi(image, matiere.albedo_texture.get_width())
			_verifier(matiere != null and matiere.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED, "sa matière prend la lumière")
	_verifier(not mailles.is_empty() and pieces[0].get_child(0).scene_file_path == MODELE, "le modèle est celui de fotogram : %s" % MODELE)
	_verifier(triangles > 20000 and triangles < 60000, "allégée : %d triangles" % triangles)
	_verifier(image > 0 and image <= 2048, "image de %d au plus 2048" % image)
	var ligne := _journal.filter(func(t: String) -> bool: return "scierie : posée : scierie.glb (fotogram, CC-BY 4.0" in t)
	_verifier(ligne.size() == 1, "une ligne au journal quand elle est posée : %s" % [ligne])
	if pieces.size() == 2:
		_de_loin(lieu, pieces[0], pieces[1])


# La version de loin : quelques milliers de triangles au-delà de « detail_m » ; seule elle fait l'ombre.
func _de_loin(lieu: Node3D, pres: Node3D, loin: Node3D) -> void:
	var detail := float(lieu.fiche["detail_m"])
	var de_pres: Array = pres.find_children("*", "MeshInstance3D", true, false)
	var de_loin: Array = loin.find_children("*", "MeshInstance3D", true, false)
	var dessin: Array = de_loin.filter(func(m: MeshInstance3D) -> bool: return not String(m.name).ends_with("_ombre"))
	var ombre: Array = de_loin.filter(func(m: MeshInstance3D) -> bool: return String(m.name).ends_with("_ombre"))
	_verifier(de_pres.all(func(m: MeshInstance3D) -> bool:
		return m.visibility_range_end > detail and m.visibility_range_end < detail + 2.0 and m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
		"de près : dessinée jusqu'à %.0f m, sans ombre" % detail)
	var triangles := 0
	for m: MeshInstance3D in dessin:
		triangles += m.mesh.get_faces().size() / 3
	_verifier(dessin.size() == 1 and triangles >= 3000 and triangles <= 6000, "de loin : %d triangles" % triangles)
	_verifier(dessin.all(func(m: MeshInstance3D) -> bool:
		return is_equal_approx(m.visibility_range_begin, detail) and m.visibility_range_end == 0.0 and m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
		"de loin : dessinée au-delà de %.0f m, sans ombre" % detail)
	_verifier(ombre.size() == 1 and ombre[0].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY \
		and ombre[0].visibility_range_begin == 0.0 and ombre[0].visibility_range_end == 0.0, "l'ombre, toujours, par la version de loin")
	var collisions: Array = loin.find_children("*", "CollisionShape3D", true, false)
	_verifier(collisions.is_empty(), "la version de loin ne bloque rien : la forme reste celle de près")


func _la_place(lieu: Node3D) -> void:
	var ailleurs: Array = get_nodes_in_group("lieux_vivants").filter(func(l: Node3D) -> bool:
		return l != lieu and l.fiche["rayon_m"] < 200.0 and l.global_position.distance_to(lieu.global_position) < l.fiche["rayon_m"] + lieu.fiche["rayon_m"])
	_verifier(ailleurs.is_empty(), "aucun autre lieu dessus")
	var arene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/galerie.json"))["arene"]
	_verifier(Vector2(arene["x"] - lieu.global_position.x, arene["z"] - lieu.global_position.z).length() > arene["rayon_m"] + lieu.fiche["rayon_m"], "loin de l'arène du montreur")
	_verifier(absf(lieu.global_position.x) < 180.0 and absf(lieu.global_position.z) < 180.0, "sur la carte")
	# Aucun tronc de la carte au travers des murs.
	var dedans := 0
	for corps: StaticBody3D in current_scene.find_children("*", "StaticBody3D", true, false):
		if Arbres.est_un_arbre(corps) and corps.collision_layer != 0 and corps.is_visible_in_tree() \
				and Vector2(corps.global_position.x - lieu.global_position.x, corps.global_position.z - lieu.global_position.z).length() < 11.0:
			dedans += 1
	_verifier(dedans == 0, "aucun arbre dans la scierie : %d" % dedans)


# Le plancher au niveau du sol, et la pente d'un bout à l'autre pas trop forte ; les murs bloquent.
func _le_sol_et_les_murs(lieu: Node3D) -> void:
	await physics_frame
	var piece: StaticBody3D = lieu.decor.pieces[0]
	# Le sol seul : la scierie ne doit pas passer pour lui.
	var couche := piece.collision_layer
	piece.collision_layer = 0
	await physics_frame
	var sols: Array[float] = []
	for ici: Vector3 in [Vector3(0, 0, -10), Vector3(0, 0, 8), Vector3(-5, 0, 0), Vector3(5, 0, 0)]:
		var y: Variant = lieu.sol(lieu.to_global(ici))
		if y != null:
			sols.append(y)
	_verifier(sols.size() == 4, "le terrain est sous la scierie")
	if sols.size() == 4:
		var pente: float = sols.max() - sols.min()
		_verifier(pente < 1.5, "le sol sous elle ne descend que de %.1f m (le bas du scan va 2,5 m sous le plancher) : %s" % [pente, sols])
		_verifier(absf(piece.global_position.y + 0.15 - lieu.sol(piece.global_position)) < 0.3, "plancher au ras du sol")
	piece.collision_layer = couche
	await physics_frame
	var formes := piece.find_children("*", "CollisionShape3D", true, false)
	var faces := 0
	for forme: CollisionShape3D in formes:
		if forme.shape is ConcavePolygonShape3D:
			faces += forme.shape.get_faces().size() / 3
	_verifier(formes.size() == 1 and faces > 20000, "sa forme suit le modèle : %d forme(s), %d faces, couche %d" % [formes.size(), faces, piece.collision_layer])
	var espace := lieu.get_world_3d().direct_space_state
	var rayon := PhysicsRayQueryParameters3D.create(lieu.to_global(Vector3(0, 30, -2)), lieu.to_global(Vector3(0, -5, -2)))
	var touche := espace.intersect_ray(rayon)
	_verifier(not touche.is_empty() and touche["collider"] == piece and touche["position"].y - lieu.global_position.y > 3.0,
		"le toit arrête ce qui tombe, à %.1f m, sur %s" % [touche["position"].y - lieu.global_position.y if not touche.is_empty() else -1.0,
		touche["collider"].name if not touche.is_empty() else "rien"])
	var mur := PhysicsRayQueryParameters3D.create(lieu.to_global(Vector3(15, 1.5, 0)), lieu.to_global(Vector3(0, 1.5, 0)))
	touche = espace.intersect_ray(mur)
	_verifier(not touche.is_empty() and touche["collider"] == piece, "le mur arrête le héros : %s" % (touche["collider"].name if not touche.is_empty() else "rien"))


func _l_arrivee(lieu: Node3D) -> void:
	var heros: CharacterBody3D = get_first_node_in_group("joueur")
	heros.get_node("CombatJoueur").intouchable = true
	lieu.amener_le_heros()
	for i in 30:
		await physics_frame
	var ecart := Vector2(heros.global_position.x - lieu.global_position.x, heros.global_position.z - lieu.global_position.z).length()
	_verifier(ecart > 6.0 and ecart < lieu.fiche["rayon_m"] + 4.0, "/lieu scierie : le héros arrive devant, à %.1f m" % ecart)
	_verifier(_journal.any(func(t: String) -> bool: return "scierie : entré" in t), "au journal : entré")
