extends "res://scripts/test_pouvoirs.gd"
## =============================================================================
## test_fluidite.gd — Alléger la foule et les pluies sans rien changer à l'image
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_fluidite.gd
## Le corps d'un squelette se dessine en une fois (corps_reuni.gd), ses gestes ne
## calculent que les os qui servent (corps_reuni.gd), et la zone d'une pluie suit
## le héros sans être redessinée à chaque image (ultimes.gd).

const EffetsOs := preload("res://scripts/effets_os.gd")
const CORPS := ["squelette_guerrier", "squelette_hache", "squelette_bretteur"]


func _lancer() -> void:
	await _ouvrir()
	for id: String in CORPS:
		await _le_corps(id)
		await _les_gestes(id)
	await _la_zone_des_meteores()
	await _la_zone_des_fleches()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


func _un_squelette(id: String) -> Node3D:
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = id
	ennemi.set_meta("poste_bulle", true)
	current_scene.add_child(ennemi)
	ennemi.global_position = _joueur.global_position + Vector3(0, 0, 40)
	ennemi.set_physics_process(false)
	return ennemi


# Le même modèle, tel que le fichier le donne.
func _d_origine(ennemi: Node3D) -> Node3D:
	return (load(ennemi.chemin_modele) as PackedScene).instantiate()


func _peaux(racine: Node) -> Array:
	return racine.find_children("*", "MeshInstance3D", true, false).filter(
		func(m: MeshInstance3D) -> bool: return m.skin != null)


# Matière -> tableaux des sommets dans l'ordre des triangles : place, normale, texture,
# et pour chaque os son poids.
func _dessin_de(pieces: Array) -> Dictionary:
	var tout := {}
	for piece: MeshInstance3D in pieces:
		for s in piece.mesh.get_surface_count():
			var t: Array = piece.mesh.surface_get_arrays(s)
			var matiere: Material = piece.mesh.surface_get_material(s)
			var liste: Array = tout.get_or_add(matiere, [])
			for i: int in t[Mesh.ARRAY_INDEX]:
				var poids := {}
				for k in 4:
					var os: int = t[Mesh.ARRAY_BONES][i * 4 + k]
					poids[os] = poids.get(os, 0.0) + t[Mesh.ARRAY_WEIGHTS][i * 4 + k]
				liste.append([t[Mesh.ARRAY_VERTEX][i], t[Mesh.ARRAY_NORMAL][i], t[Mesh.ARRAY_TEX_UV][i], poids])
	return tout


# Le plus grand écart entre deux dessins (mètres ou parts), INF s'ils ne se ressemblent pas.
func _ecart_des_dessins(avant: Dictionary, apres: Dictionary) -> float:
	var pire := 0.0
	for matiere: Material in avant:
		if not apres.has(matiere) or apres[matiere].size() != avant[matiere].size():
			return INF
		for i in avant[matiere].size():
			var a: Array = avant[matiere][i]
			var b: Array = apres[matiere][i]
			pire = maxf(pire, a[0].distance_to(b[0]))
			pire = maxf(pire, a[1].distance_to(b[1]) / 10.0)
			pire = maxf(pire, a[2].distance_to(b[2]))
			for os: int in a[3]:
				pire = maxf(pire, absf(a[3][os] - b[3].get(os, 0.0)))
	return pire if avant.size() == apres.size() else INF


func _le_corps(id: String) -> void:
	print("\n-- %s : un seul corps à dessiner --" % id)
	var ennemi := _un_squelette(id)
	await _temps(0.2)
	var origine := _d_origine(ennemi)
	var dessines := _peaux(ennemi.modele_racine).filter(func(m: MeshInstance3D) -> bool: return m.is_visible_in_tree())
	_verifier(dessines.size() == 1, "un seul morceau dessiné (%d), au lieu de %d" % [dessines.size(), _peaux(origine).size()])
	var avant := _dessin_de(_peaux(origine))
	var ecart := _ecart_des_dessins(avant, _dessin_de(dessines))
	_verifier(ecart < 0.002, "mêmes triangles, mêmes os, mêmes matières (%d matières, écart %.4f)" % [avant.size(), ecart])
	# Les morceaux qui volent à sa mort : tout sauf les yeux et la cape.
	var pieces := origine.find_children("*", "MeshInstance3D", true, false).filter(
		func(m: MeshInstance3D) -> bool: return not ("Eyes" in m.name or "Cloak" in m.name))
	var armes: int = ennemi.donnees["equipement"].size()
	var os := EffetsOs.pour(ennemi)
	var deja: int = os.morceaux_en_vol()
	os.exploser(ennemi, Vector3.FORWARD * 5.0)
	_verifier(os.morceaux_en_vol() - deja == pieces.size() + armes,
		"il éclate toujours en %d morceaux (%d)" % [pieces.size() + armes, os.morceaux_en_vol() - deja])
	origine.free()
	ennemi.queue_free()
	await _temps(2.5)


func _les_gestes(id: String) -> void:
	print("\n-- %s : les mêmes gestes, moins de calcul --" % id)
	var ennemi := _un_squelette(id)
	await _temps(0.2)
	var os: Skeleton3D = ennemi.modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	var source: AnimationPlayer = os.get_parent().get_parent().find_children("*", "AnimationPlayer", true, false)[0]
	var visibles := _os_visibles(ennemi, os)
	var clips: AnimationLibrary = ennemi.lecteur.get_animation_library(ennemi.bibliotheque_animations)
	var plus_long := 0
	var pire := 0.0
	for clip in clips.get_animation_list():
		plus_long = maxi(plus_long, clips.get_animation(clip).get_track_count())
		for k in 6:
			var instant: float = clips.get_animation(clip).length * k / 5.0
			os.reset_bone_poses()
			source.play(clip)
			source.seek(instant, true)
			source.stop(true)
			var voulus := visibles.map(func(b: int) -> Transform3D: return os.get_bone_global_pose(b))
			os.reset_bone_poses()
			ennemi.lecteur.play(ennemi.bibliotheque_animations + "/" + clip)
			ennemi.lecteur.seek(instant, true)
			ennemi.lecteur.stop(true)
			for i in visibles.size():
				var pose := os.get_bone_global_pose(visibles[i])
				pire = maxf(pire, pose.origin.distance_to(voulus[i].origin))
				pire = maxf(pire, (pose.basis.x - voulus[i].basis.x).length() + (pose.basis.y - voulus[i].basis.y).length())
	_verifier(plus_long <= 40, "au plus 40 pistes par geste (%d)" % plus_long)
	_verifier(pire < 0.01, "%d gestes, les mêmes poses au millimètre (écart %.4f)" % [clips.get_animation_list().size(), pire])
	ennemi.queue_free()
	await _temps(0.1)


# Les os qui portent un morceau du corps ou une arme.
func _os_visibles(ennemi: Node3D, os: Skeleton3D) -> Array:
	var visibles := {}
	for attache: BoneAttachment3D in os.find_children("*", "BoneAttachment3D", true, false):
		visibles[os.find_bone(attache.bone_name)] = true
	var origine := _d_origine(ennemi)
	for piece: MeshInstance3D in _peaux(origine):
		var t: Array = piece.mesh.surface_get_arrays(0)
		for k in t[Mesh.ARRAY_WEIGHTS].size():
			if t[Mesh.ARRAY_WEIGHTS][k] > 0.001:
				var lien: int = t[Mesh.ARRAY_BONES][k]
				var nom := piece.skin.get_bind_name(lien)
				visibles[os.find_bone(nom) if nom != "" else piece.skin.get_bind_bone(lien)] = true
	origine.free()
	return visibles.keys()


# --- La zone des pluies ----------------------------------------------------------------

func _la_zone_des_meteores() -> void:
	print("\n-- Pluie de météores : le cercle --")
	await _la_zone("pluie_meteores")


func _la_zone_des_fleches() -> void:
	print("\n-- Pluie de flèches : le cône --")
	await _la_zone("pluie_fleches")


func _la_zone(id: String) -> void:
	_joueur.global_position = Vector3(-110, 0.6, 60)
	_joueur.velocity = Vector3.ZERO
	await _temps(0.6)
	var ultimes: Node = _pouvoirs.ultimes
	ultimes.commencer(Catalogue.obtenir_capacite(id))
	await _temps(0.2)
	var dessins := await _compter_les_dessins(ultimes, 60, Vector3.ZERO, 0.0)
	_verifier(dessins <= 1, "héros immobile : la zone n'est pas redessinée (%d fois en 60 images)" % dessins)
	dessins = await _compter_les_dessins(ultimes, 60, Vector3(0.1, 0.0, 0.0), 0.02)
	_verifier(dessins >= 10 and dessins <= 25, "il avance en tournant : vingt fois par seconde environ (%d en 60 images)" % dessins)
	_verifier(_ecart_max < 0.35, "et elle reste toujours à sa place (%.2f m d'écart au plus)" % _ecart_max)
	ultimes.arreter()
	await process_frame
	_verifier(ultimes._zone.is_empty(), "finie, elle s'efface")


var _ecart_max := 0.0


# Combien de fois la zone est refaite, et de combien son bord s'écarte de sa vraie place.
func _compter_les_dessins(ultimes: Node, images: int, pas: Vector3, tour: float) -> int:
	var fois := 0
	_ecart_max = 0.0
	var avant: int = ultimes._zone[0].get_instance_id()
	for i in images:
		_joueur.global_position += pas
		_joueur.reset_physics_interpolation()
		if tour != 0.0:
			_joueur.cap += tour
			_joueur.get_node("CameraPivot").rotation.y += tour
		await process_frame
		var ici: int = ultimes._zone[0].get_instance_id()
		fois += int(ici != avant)
		avant = ici
		if tour != 0.0:
			_ecart_max = maxf(_ecart_max, _ecart_de_la_zone(ultimes))
	return fois


# Le milieu de la zone affichée, comparé à celui d'une zone dessinée à l'instant.
func _ecart_de_la_zone(ultimes: Node) -> float:
	var affichee: Array = ultimes._zone
	var ici := _milieu(affichee[1])
	var dessin: Variant = ultimes.get("_dessin")
	var depuis: Variant = ultimes.get("_depuis_dessin")
	ultimes._zone = []
	if ultimes.en_cours() == "pluie_fleches":
		ultimes._dessiner_le_cone()
	else:
		ultimes._dessiner_le_cercle()
	var voulu := _milieu(ultimes._zone[1])
	ultimes._effacer_la_zone()
	ultimes._zone = affichee
	ultimes.set("_dessin", dessin)
	ultimes.set("_depuis_dessin", depuis)
	return Vector2(ici.x, ici.z).distance_to(Vector2(voulu.x, voulu.z))


func _milieu(maillage: MeshInstance3D) -> Vector3:
	var somme := Vector3.ZERO
	var points := maillage.mesh.get_faces()
	for point in points:
		somme += maillage.global_transform * point
	return somme / points.size()
