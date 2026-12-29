extends SceneTree
## Le bouclier du chevalier : la poignée dans le poing, et ni la main ni l'avant-bras ne
## ressortent devant lui. Mesuré sur les sommets : au repos du squelette, puis à l'arrêt et
## en pleine course, où le poignet se plie le plus.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_bouclier_au_bras.gd

const Cartes := preload("res://scripts/cartes.gd")
const BOUCLIERS := ["ecu", "bouclier_rond"]
const POSES := ["kaykit/Idle_A", "kaykit/Running_A"]
const LOIN := 5.0

var _nb := 0
var _echecs := 0
var _joueur: Node
var _corps: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_joueur = root.get_node("Joueur")
	await _ouvrir("jeanzantest")
	# Les bras changent avec la tenue : chevalier, rôdeur, magicien.
	for tenue in ["cuirasse", "cape_elfe", "robe_magicien"]:
		_joueur.inventaire.ajouter(tenue)
		_joueur.equiper("torse", tenue)
		await _images(5)
		for id: String in BOUCLIERS:
			await _tester(id, "Jeanzantest, " + tenue)
	await _tester_la_main_gauche()
	await _tester_le_reglage()
	await _ouvrir("jeu")
	for id: String in BOUCLIERS:
		await _tester(id, "carte de jeu")
	await _ouvrir("essai")
	await _tester_le_rodeur()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _ouvrir(carte: String) -> void:
	print("\n-- %s --" % Cartes.CARTES[carte]["nom"])
	var scene: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	_joueur.reinitialiser()
	await _images(10)
	_corps = current_scene.get_node("Player")


func _os() -> Skeleton3D:
	return _corps.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]


func _porter(id: String) -> Node3D:
	_joueur.inventaire.ajouter(id)
	_joueur.equiper("bouclier", id)
	await _images(2)
	return _os().get_node("Equipement_bouclier").get_child(0)


func _tester(id: String, ou: String) -> void:
	var bouclier := await _porter(id)
	var bras := _points_du_bras()
	if bras.is_empty():
		_verifier(false, "%s : aucun bras gauche à mesurer" % ou)
		return
	var faces := _faces(bouclier)
	var sort := _depasse(bras, faces, bouclier.position)
	_verifier(sort <= 0.0, "%s, %s : le bras reste derrière (%.3f m)" % [ou, id, sort])
	var sans := _depasse(bras, faces, Vector3.ZERO)
	_verifier(sans > 0.05, "%s, %s : sans l'écart, il ressortait de %.3f m" % [ou, id, sans])
	_tester_les_poses(id, ou, bouclier, faces)
	# La poignée est ce que le modèle a de plus reculé, au milieu.
	var poignee := INF
	for p in faces:
		if Vector2(p.x, p.y).length() < 0.1:
			poignee = minf(poignee, p.z + bouclier.position.z)
	var poing := -INF
	for p in bras:
		if absf(p.x) < 0.1:
			poing = maxf(poing, p.z)
	_verifier(poignee < poing, "%s, %s : la poignée est dans le poing (%.3f < %.3f)" % [ou, id, poignee, poing])


func _tester_les_poses(id: String, ou: String, bouclier: Node3D, faces: PackedVector3Array) -> void:
	var arbre: AnimationTree = _corps.get_node("ArbreAnimation")
	var lecteur: AnimationPlayer = _corps.get_node("AnimationPlayer")
	arbre.active = false
	for clip: String in POSES:
		if not lecteur.has_animation(clip):
			_verifier(false, "%s : la pose %s n'existe pas" % [ou, clip])
			continue
		var pire := -INF
		for quart in 4:
			lecteur.stop()
			lecteur.play(clip, 0.0)
			lecteur.seek(lecteur.get_animation(clip).length * quart / 4.0, true)
			pire = maxf(pire, _depasse(_points_du_bras(false), faces, bouclier.position))
		_verifier(pire <= 0.0, "%s, %s, %s : le bras reste derrière (%.3f m)" % [ou, id, clip.get_file(), pire])
	lecteur.stop()
	arbre.active = true


# Le livre et l'anneau vont dans la même main, mais ne se portent pas au bras.
func _tester_la_main_gauche() -> void:
	for id: String in ["livre_magicien", "anneau_elfique"]:
		_joueur.inventaire.ajouter(id)
		_joueur.equiper("bouclier", id)
		await _images(2)
		var attache := _os().get_node_or_null("Equipement_bouclier")
		_verifier(attache == null or (attache.get_child(0) as Node3D).position == Vector3.ZERO, "%s : ne bouge pas" % id)


# Une carte peut garder l'ancienne place.
func _tester_le_reglage() -> void:
	var avant := Catalogue.reglage("bouclier_au_bras_m")
	Catalogue._reglages["bouclier_au_bras_m"] = 0.0
	var bouclier := await _porter("ecu")
	_verifier(bouclier.position == Vector3.ZERO, "réglage à 0 : l'ancienne place")
	Catalogue._reglages["bouclier_au_bras_m"] = avant


# Son écart est dans heros.json : les deux ne s'ajoutent pas.
func _tester_le_rodeur() -> void:
	for id: String in BOUCLIERS:
		var bouclier := await _porter(id)
		_verifier(bouclier.position == Vector3.ZERO, "carte d'essai, %s : le rôdeur garde son propre écart" % id)


# Les sommets de la main et de l'avant-bras gauches, dans le repère de la prise : au repos
# du squelette, ou dans sa pose du moment.
func _points_du_bras(repos := true) -> PackedVector3Array:
	var os := _os()
	var place := func(rang: int) -> Transform3D:
		return os.get_bone_global_rest(rang) if repos else os.get_bone_global_pose(rang)
	var prise: Transform3D = place.call(os.find_bone("handslot.l")).affine_inverse()
	var points := PackedVector3Array()
	for bras: MeshInstance3D in _corps.get_node("Knight").find_children("*ArmLeft*", "MeshInstance3D", true, false):
		if not bras.is_visible_in_tree():
			continue  # le corps d'une autre tenue
		for s in bras.mesh.get_surface_count():
			var t := bras.mesh.surface_get_arrays(s)
			var sommets: PackedVector3Array = t[Mesh.ARRAY_VERTEX]
			var par: int = t[Mesh.ARRAY_BONES].size() / sommets.size()
			for i in sommets.size():
				var p := Vector3.ZERO
				var haut := 0.0
				for k in par:
					var poids: float = t[Mesh.ARRAY_WEIGHTS][i * par + k]
					if poids <= 0.0:
						continue
					var lien: int = t[Mesh.ARRAY_BONES][i * par + k]
					var nom := bras.skin.get_bind_name(lien)
					var rang := os.find_bone(nom) if nom != &"" else bras.skin.get_bind_bone(lien)
					if os.get_bone_name(rang).begins_with("upperarm"):
						haut += poids
					p += place.call(rang) * bras.skin.get_bind_pose(lien) * sommets[i] * poids
				if haut <= 0.5:
					points.append(prise * p)
	return points


# Les triangles du bouclier, sans l'écart.
func _faces(bouclier: Node3D) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var dessins := bouclier.find_children("*", "MeshInstance3D", true, false)
	if bouclier is MeshInstance3D:
		dessins.append(bouclier)
	for dessin: MeshInstance3D in dessins:
		var place := Transform3D.IDENTITY
		var noeud: Node3D = dessin
		while noeud != bouclier:
			place = noeud.transform * place
			noeud = noeud.get_parent()
		faces.append_array(Transform3D(bouclier.basis, Vector3.ZERO) * place * dessin.mesh.get_faces())
	return faces


# De combien le bras passe devant la face du bouclier (z : vers l'ennemi) ; négatif, il
# est caché derrière. Ce qui est à côté du bouclier ne compte pas.
func _depasse(bras: PackedVector3Array, faces: PackedVector3Array, ecart: Vector3) -> float:
	var pire := -INF
	for p in bras:
		var devant := -INF
		var depuis := Vector3(p.x - ecart.x, p.y - ecart.y, LOIN)
		for f in range(0, faces.size(), 3):
			var touche: Variant = Geometry3D.ray_intersects_triangle(depuis, Vector3.FORWARD, faces[f], faces[f + 1], faces[f + 2])
			if touche != null:
				devant = maxf(devant, touche.z)
		if devant > -INF:
			pire = maxf(pire, p.z - devant - ecart.z)
	return pire
