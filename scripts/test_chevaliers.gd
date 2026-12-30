extends SceneTree
## =============================================================================
## test_chevaliers.gd — Le chevalier maudit des vagues et la statue du cavalier
## =============================================================================
## Carte d'essai seulement : la carte de jeu et Jeanzantest ne changent pas, les règles
## du chevalier non plus (test_squelettes_realistes.gd compare tout le reste).
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_chevaliers.gd

const CHEVALIER := "squelette_chevalier"
const MODELE := "res://assets/creatures/chevaliers/chevalier-maudit.glb"
const STATUE := "res://scenes/statue_cavalier.tscn"
const TRIANGLES_MAX := 15000
const TRIANGLES_LOIN := 3400
const STATUE_LOIN := 4400
const DISTANCE := 15.0          # m : outils/squelettes/loin.py
const DISTANCE_STATUE := 25.0   # m : outils/chevaliers/assembler.py
const ENSEMBLE := 0.3
const TAILLE_DU_MODELE := 2.0
const OS_BAS_MAX := 0.45        # m, son os le plus bas : au-delà, il flotte
const SAUTS := ["1H_Melee_Attack_Jump_Chop", "Taunt_Longer"]  # chez KayKit aussi, ces deux gestes sautent (mesuré)
const COULOIR_M := 3.0   # libre autour de la statue

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== Tests des chevaliers ===")
	await _tester_ailleurs()
	Catalogue.choisir_reglages("essai")
	await _tester_modele()
	await _tester_chevalier()
	await _tester_statue()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tester_ailleurs() -> void:
	print("\n-- Carte de jeu et Jeanzantest : inchangées --")
	for reglages in ["", "essai+jeanzantest"]:
		Catalogue.choisir_reglages(reglages)
		_verifier(Catalogue.obtenir_pnj(CHEVALIER)["modele"] != MODELE, "« %s » : l'ancien chevalier" % reglages)
		_verifier(not Catalogue.systeme_actif("statue_cavalier"), "« %s » : système de la statue éteint" % reglages)
		var statue: Node3D = load(STATUE).instantiate()
		root.add_child(statue)
		await process_frame
		_verifier(statue.get_child_count() == 0, "« %s » : pas de statue" % reglages)
		statue.free()


func _tester_modele() -> void:
	print("\n-- Le corps --")
	var modele: Node3D = load(MODELE).instantiate()
	root.add_child(modele)
	var os: Array = modele.find_children("*", "Skeleton3D", true, false)
	_verifier(os.size() == 1 and os[0].find_bone("head") >= 0 and os[0].find_bone("handslot.r") >= 0, "un seul squelette, aux noms de KayKit")
	var matieres := {}
	var triangles := 0
	var haut := 0.0
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		matieres[maille.mesh.surface_get_material(0)] = true
		_verifier(maille.mesh.get_surface_count() == 1, "%s : une seule matière" % maille.name)
		if not String(maille.name) in ["Loin", "Ombre"]:
			triangles += _triangles(maille)
		if maille.name == "Head":
			haut = maille.get_aabb().end.y
	_verifier(matieres.size() == 1, "la même matière partout")
	_verifier(triangles <= TRIANGLES_MAX, "%d triangles de près" % triangles)
	_verifier(absf(haut - TAILLE_DU_MODELE) < 0.1, "le modèle est en mètres : %.2f m" % haut)
	_tester_loin(modele, DISTANCE)
	await _tester_gestes(modele, os[0])
	modele.free()


# Le corps en deçà de la limite, la version simple au-delà, une seule ombre, comme test_squelettes_realistes.gd.
func _tester_loin(modele: Node, distance: float) -> void:
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		var attendu := [0.0, distance, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF]
		match String(maille.name):
			"Loin":
				attendu = [distance - ENSEMBLE, 0.0, GeometryInstance3D.SHADOW_CASTING_SETTING_ON]
				_verifier(_triangles(maille) <= (TRIANGLES_LOIN if distance == DISTANCE else STATUE_LOIN), "%d triangles au loin" % _triangles(maille))
			"Ombre":
				attendu[2] = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			"Marche", "Socle":
				continue  # la pierre se voit de partout
		_verifier(is_equal_approx(maille.visibility_range_begin, attendu[0]) and is_equal_approx(maille.visibility_range_end, attendu[1])
			and maille.cast_shadow == attendu[2], "%s : bonnes distances, bonne ombre" % maille.name)


# Son marteau est dans son dos ; il le prend pour frapper et le range. Son corps reste près du sol dans tous ses gestes.
func _tester_gestes(modele: Node, os: Skeleton3D) -> void:
	var lecteur: AnimationPlayer = modele.find_children("*", "AnimationPlayer", true, false)[0]
	var arme: MeshInstance3D = modele.find_child("Arme", true, false)
	var marteau := os.find_bone("arme")
	_verifier(arme != null and marteau >= 0 and _tenue_par(arme, marteau, os), "son marteau suit son os à lui")
	var dos := _marteau(os, "chest")
	for geste in lecteur.get_animation_list():
		if "_Attack_" in geste:
			var duree := lecteur.get_animation(geste).length
			var prise := []
			for part in [0.0, 0.5, 0.55, 0.6, 1.0]:
				await _poser_a(lecteur, geste, duree * part)
				prise.append(_marteau(os, "handslot.r" if part > 0.0 and part < 1.0 else "chest"))
			_verifier(prise[0].distance_to(dos) < 0.02 and prise[4].distance_to(dos) < 0.02, "%s : le marteau part du dos et y revient" % geste)
			_verifier(prise[1].distance_to(prise[2]) < 0.03 and prise[2].distance_to(prise[3]) < 0.03, "%s : au moment du coup, il est tenu dans la main" % geste)
	# Un coup interrompu ne lui laisse pas le marteau en main.
	await _poser_a(lecteur, "1H_Melee_Attack_Chop", lecteur.get_animation("1H_Melee_Attack_Chop").length * 0.5)
	for geste in ["Idle", "Hit_B", "Running_C"]:
		await _poser_a(lecteur, geste, 0.1)
		_verifier(_marteau(os, "chest").distance_to(dos) < 0.02, "%s : le marteau est dans son dos" % geste)
	var envol := 0.0
	var pire := ""
	for geste in lecteur.get_animation_list():
		if geste in SAUTS:
			continue
		lecteur.play(geste)
		for i in 9:
			lecteur.seek(lecteur.get_animation(geste).length * i / 8.0, true)
			await process_frame
			var haut := INF  # l'os le plus bas : mort sur le dos, ses pieds se lèvent mais il touche le sol
			for o in os.get_bone_count():
				if os.get_bone_name(o) != "root":
					haut = minf(haut, os.get_bone_global_pose(o).origin.y)
			if haut > envol:
				envol = haut
				pire = geste
	_verifier(envol < OS_BAS_MAX, "son os le plus bas ne quitte pas le sol : %.2f m au plus (%s)" % [envol, pire])


func _poser_a(lecteur: AnimationPlayer, geste: String, instant: float) -> void:
	lecteur.play(geste)
	lecteur.seek(instant, true)
	await process_frame


# Où est le marteau, vu de cet os.
func _marteau(os: Skeleton3D, vu_de: String) -> Vector3:
	return os.get_bone_global_pose(os.find_bone(vu_de)).affine_inverse() * os.get_bone_global_pose(os.find_bone("arme")).origin


func _tenue_par(arme: MeshInstance3D, os_voulu: int, os: Skeleton3D) -> bool:
	var tableaux := arme.mesh.surface_get_arrays(0)
	var poids: PackedFloat32Array = tableaux[Mesh.ARRAY_WEIGHTS]
	for i in poids.size():
		if poids[i] > 0.01:
			var lien: int = tableaux[Mesh.ARRAY_BONES][i]
			var nom := arme.skin.get_bind_name(lien)
			if (os.find_bone(nom) if nom != "" else arme.skin.get_bind_bone(lien)) != os_voulu:
				return false
	return true


func _triangles(maille: MeshInstance3D) -> int:
	var total := 0
	for surface in maille.mesh.get_surface_count():
		total += maille.mesh.surface_get_array_index_len(surface) / 3
	return total


func _tester_chevalier() -> void:
	print("\n-- L'ennemi --")
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = CHEVALIER
	root.add_child(ennemi)
	ennemi.set_physics_process(false)
	await process_frame
	var fiche: Dictionary = ennemi.donnees
	_verifier(fiche["modele"] == MODELE and fiche["nom"] == "Chevalier maudit", "les vagues solides reçoivent « %s »" % fiche["nom"])
	var geste: Dictionary = fiche["geste_annonce"]
	_verifier(geste["annonce_s"] >= 0.9 and geste["parable"] and geste["degats_part"] <= 0.25,
		"son gros coup : annoncé %.1f s, parable, %d %% de la vie au plus" % [geste["annonce_s"], roundi(geste["degats_part"] * 100)])
	var tete: MeshInstance3D = ennemi.modele_racine.find_child("Head", true, false)
	var hauteur: float = (tete.global_transform * tete.get_aabb()).end.y
	_verifier(absf(hauteur - fiche["taille_m"]) < 0.15, "%.2f m de haut (attendu %.2f)" % [hauteur, fiche["taille_m"]])
	ennemi.free()


func _tester_statue() -> void:
	print("\n-- La statue, sur la carte d'essai --")
	var essai: Node = load("res://scenes/essai.tscn").instantiate()
	var place: Transform3D = essai.get_node("Essais/StatueCavalier").transform
	var voisins := {}
	for nom in ["MaitreDArmes/Roland", "MaitreDArmes/MannequinGauche", "MaitreDArmes/MannequinDroit"]:
		voisins[nom] = essai.get_node("Essais/" + nom).transform.origin
	voisins["coffre personnel"] = essai.get_node("Essais/CoffrePersonnel").transform.origin
	essai.free()
	for nom in voisins:
		_verifier(place.origin.distance_to(voisins[nom]) > COULOIR_M + 1.5, "loin de : %s" % nom)
	_verifier(place.origin.x > 62 and place.origin.x < 118 and absf(place.origin.z) < 28, "dans la cour du château")
	var statue: Node3D = load(STATUE).instantiate()
	root.add_child(statue)
	await physics_frame
	await physics_frame
	_tester_loin(statue, DISTANCE_STATUE)
	var boite := AABB()
	for maille: MeshInstance3D in statue.find_children("*", "MeshInstance3D", true, false):
		var ici: AABB = maille.global_transform * maille.get_aabb()
		boite = ici if boite.size == Vector3.ZERO else boite.merge(ici)
	_verifier(absf(boite.position.y) < 0.02 and boite.end.y > 4.0 and boite.end.y < 5.2, "posée au sol, %.2f m avec la lance" % boite.end.y)
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(0, 1.2, 5), Vector3(0, 1.2, -5))
	_verifier(not root.world_3d.direct_space_state.intersect_ray(rayon).is_empty(), "on ne la traverse pas")
	statue.free()
