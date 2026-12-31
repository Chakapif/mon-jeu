extends SceneTree
## =============================================================================
## test_gardiens_realistes.gd — Les nouveaux corps des gardiens des îles
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_gardiens_realistes.gd
## Seule la carte d'essai les a. Les pieds ne glissent pas, l'attaque se voit venir et
## finit quand elle touche, un coup reçu n'interrompt rien, et le combat n'a pas changé.

const Cartes := preload("res://scripts/cartes.gd")
const Realistes := preload("res://scripts/gardiens_realistes.gd")
const COMMUNS := "res://scripts/bdd/data/gardiens_iles.json"
const ANCIEN := "res://scripts/gardien.gd"
const NOUVEAU := "res://scripts/gardien_realiste.gd"
const COMBAT := ["attaque", "annonce_s", "repos_s", "rayon_m", "portee_m"]  # les dégâts : test_coups_des_gardiens.gd
## Pour chaque créature : l'os de sa tête, celui qui doit être tombé quand elle est morte et
## à quelle hauteur au plus, et ses points d'appui (par défaut, ses os « appui_… »).
## « dessous » : morte, la part du dessous de son corps (le quart le plus bas de ses points) à moins de
## PRES_DU_SOL du sol. Mesuré le 31/12 : Fléau 23 %, Cerf 8 %, Passeur 7 % ; le Cerf et le Passeur flottent
## encore, leur geste de mort est à reprendre. Ces seuils empêchent seulement que ça empire.
const BETES := {
	"gardien_tisseuse": {"tete": "Bone_024", "dos": "Bone_017", "mort_m": 0.9, "appuis": ["Bone_068", "Bone_067",
		"Bone_065", "Bone_066", "Bone_047_L_002", "Bone_047_L_004", "Bone_047_L_006", "Bone_047_R_002", "Bone_047_R_004", "Bone_047_R_006"]},
	"gardien_fleau": {"tete": "Head_153", "dos": "Chest_161", "mort_m": 1.0, "dessous": 0.2},
	"gardien_cerf": {"tete": "C_Head_J_023", "dos": "C_spine_03_J_020", "mort_m": 1.1, "dessous": 0.06},
	"gardien_brute": {"tete": "tete", "dos": "torse", "mort_m": 1.0},
	"gardien_passeur": {"tete": "tete", "dos": "torse", "mort_m": 1.0, "dessous": 0.05},
	"gardien_ossuaire": {"tete": "tete", "dos": "torse", "mort_m": 1.2},
}
const PRES_DU_SOL := 0.15  # m
const GLISSE := 0.03  # mètres, pour un pas entier

var _echecs := 0
var _iles: Node3D
var _gardiens: Node3D
var _joueur: CharacterBody3D
var _squelette: Skeleton3D
var _appuis: Array
var _ecart := 0.0  # radians, entre la tête secouée et la même sans le coup


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("\n-- Carte de jeu --")
	await _ouvrir("jeu")
	_comme_avant()

	print("\n-- Jeanzantest --")
	await _ouvrir("jeanzantest")
	_comme_avant()
	await _installer_les_iles()
	var ancien := await _faire_venir("gardien_yeti")
	_verifier(_porte(ancien, ANCIEN, Catalogue.obtenir_pnj("gardien_yeti")["modele"]), "le yéti y garde son corps")

	print("\n-- Carte d'essai --")
	await _ouvrir("essai")
	await _installer_les_iles()
	var communs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(COMMUNS))["monstres"]
	var regles: Dictionary = _gardiens.reglages["monstres"]
	var donnees: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Realistes.CHEMIN))
	_verifier(donnees["emplacements"].size() == 6 and regles.keys() == donnees["emplacements"].map(
		func(place: Dictionary) -> String: return place["gardien"]).filter(func(id: String) -> bool: return id != ""),
		"six emplacements : %s" % [regles.keys()])
	for id: String in regles:
		if not Realistes.entree(id).is_empty():
			await _une_bete(id, communs[Realistes.entree(id)["comme"]])

	print("\n-- Système éteint --")
	Catalogue.forcer_systeme("gardiens_realistes", false)
	_comme_avant()
	_gardiens.reglages["monstres"] = JSON.parse_string(FileAccess.get_file_as_string(COMMUNS))["monstres"]
	ancien = await _faire_venir("gardien_yeti")
	_verifier(_porte(ancien, ANCIEN, Catalogue.obtenir_pnj("gardien_yeti")["modele"]), "le yéti revient")
	Catalogue.revenir_aux_differences()

	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _comme_avant() -> void:
	var regles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(COMMUNS))["monstres"]
	_verifier(not Catalogue.systeme_actif("gardiens_realistes"), "système éteint")
	_verifier(Realistes.monstres(regles) == regles and regles.keys().all(
		func(id: String) -> bool: return Realistes.fiche(id) == Catalogue.obtenir_pnj(id)), "fiches et réglages d'avant")


func _une_bete(id: String, combat: Dictionary) -> void:
	var bete := await _faire_venir(id)
	var nom: String = bete.personnage.obtenir_nom()
	var savoir: Dictionary = BETES[id]
	print("\n-- %s --" % nom)
	_verifier(_porte(bete, NOUVEAU, Realistes.fiche(id)["modele"]) and nom == Realistes.fiche(id)["nom"], "son corps et son nom")
	var pareil: bool = bete.vitesse == Catalogue.obtenir_pnj(Realistes.entree(id)["comme"])["vitesse"]
	for cle: String in COMBAT:
		pareil = pareil and bete.reglage[cle] == combat[cle]
	_verifier(pareil, "même combat, même vitesse que l'ancien monstre")
	var absents: Array[String] = []
	for geste: String in [bete.anim_repos, bete.anim_poursuite, bete.anim_tourne,
			bete.anim_attaque, bete.anim_touche, bete.anim_mort]:
		if not bete.lecteur.has_animation("ennemi/" + geste):
			absents.append(geste)
	_verifier(absents.is_empty(), "tous ses gestes sont là %s" % [absents])
	_squelette = bete.modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	_appuis = savoir.get("appuis", range(_squelette.get_bone_count()).map(
		func(os: int) -> String: return _squelette.get_bone_name(os)).filter(
		func(os: String) -> bool: return os.begins_with("appui_p") or os.begins_with("appui_m")))
	_verifier(_appuis.size() >= 2 and _appuis.all(func(os: String) -> bool: return _squelette.find_bone(os) >= 0),
		"%d points d'appui" % _appuis.size())
	_verifier(absf(bete.modele_racine.scale.y - 1.0) < 0.02, "à sa taille (échelle %.3f)" % bete.modele_racine.scale.y)

	bete.set_physics_process(false)
	bete.global_position = bete.centre_ile
	bete.modele_racine.global_rotation.y = 0.0
	var pas: Vector3 = Vector3.BACK * float(bete.vitesse)
	var tour: float = bete.reglage["tourne_rad_s"]
	_verifier(await _glisse(bete, pas, 0.0) < GLISSE, "elle marche sans glisser")
	_verifier(await _glisse(bete, -pas, 0.0) < GLISSE, "elle recule sans glisser")
	_verifier(await _glisse(bete, Vector3.ZERO, tour) < GLISSE, "elle tourne sans glisser")
	_verifier(await _glisse(bete, Vector3.ZERO, -2.0 * tour) < GLISSE, "elle tourne vite, dans l'autre sens, sans glisser")
	bete.global_position = bete.centre_ile
	bete.set_physics_process(true)

	# Dans le combat : elle se tourne vers le joueur, puis s'approche ou garde sa distance.
	bete._attente = 99.0
	var vus := {}
	for angle: float in [0.0, 2.5]:
		_joueur.global_position = bete.centre_ile + Vector3(sin(angle), 0.0, cos(angle)) * 6.0
		for i in 60:
			await physics_frame
			vus[bete.lecteur.current_animation.get_file()] = true
		var vers := _joueur.global_position - bete.global_position
		_verifier(absf(angle_difference(bete.modele_racine.global_rotation.y, atan2(vers.x, vers.z))) < 0.08,
			"elle fait face au joueur en moins d'une seconde")
	bete.global_position = bete.centre_ile + Vector3(0, 0, -bete.rayon_ile + 1.5)
	_joueur.global_position = bete.centre_ile + Vector3(0, 0, bete.rayon_ile - 1.0)
	for i in 20:
		await physics_frame
		vus[bete.lecteur.current_animation.get_file()] = true
	_verifier(vus.has("tourne") and vus.has("marche") and vus.has("attente"), "en combat, on voit %s" % [vus.keys()])

	# Son attaque.
	_joueur.global_position = bete.global_position + Vector3(0, 0, 4.0)
	await _images(40)
	_verifier(bete.attaquer(), "elle annonce son attaque")
	_verifier(absf(bete._duree_du_geste(bete.anim_attaque) - float(bete.reglage["annonce_s"])) < 0.04, "le geste couvre toute l'annonce")
	await _images(50)

	# Un coup reçu pendant l'annonce.
	var tete := _squelette.find_bone(savoir["tete"])
	var sursaut: SkeletonModifier3D = bete._sursaut
	var attaque: Animation = bete.lecteur.get_animation("ennemi/" + bete.anim_attaque)
	var piste := _piste(attaque, savoir["tete"])
	_ecart = 0.0
	sursaut.modification_processed.connect(_mesurer_l_ecart.bind(bete.lecteur, attaque, piste, tete))
	var annonce: float = bete.annonce
	bete.subir_degats(1)
	await _images(10)
	_verifier(sursaut.active and _ecart > 0.1, "un coup la secoue (tête : %.0f degrés)" % rad_to_deg(_ecart))
	_verifier(bete.lecteur.current_animation.ends_with("/" + bete.anim_attaque) and not bete.zones.is_empty()
		and absf(annonce - bete.annonce - 10.0 / 60.0) < 0.03, "et n'interrompt rien")
	await _images(20)
	_verifier(not sursaut.active, "la secousse est finie")
	var fin := 0.0
	while not bete.zones.is_empty():
		if bete.lecteur.current_animation.ends_with("/" + bete.anim_attaque):
			fin = bete.lecteur.current_animation_position
		await physics_frame
	_verifier(fin > attaque.length - 0.1, "son geste finit quand ça touche")

	# La mort.
	await _images(30)
	bete.subir_degats(bete.pv_max * 2)
	_verifier(bete.lecteur.current_animation.ends_with("/mort"), "elle meurt")
	await _images(100)
	var dos: float = _bout(savoir["dos"]).y - bete.centre_ile.y if is_instance_valid(bete) else INF
	_verifier(dos < savoir["mort_m"], "son corps est tombé (dos à %.2f m)" % dos)
	var dessous := _part_au_sol(bete) if is_instance_valid(bete) else 0.0
	_verifier(dessous >= float(savoir.get("dessous", 0.0)), "le dessous de son corps : %.0f %% à moins de %d cm du sol (au moins %.0f %%)" % [
		dessous * 100.0, roundi(PRES_DU_SOL * 100.0), float(savoir.get("dessous", 0.0)) * 100.0])
	_verifier(not _gardiens.barrieres[3][0].fermee, "le pont s'ouvre")


# La part du quart le plus bas de ses points à moins de PRES_DU_SOL du sol juste en dessous.
func _part_au_sol(bete: Node3D) -> float:
	var exclus: Array[RID] = [_joueur.get_rid()]
	for corps: CollisionObject3D in bete.find_children("*", "CollisionObject3D", true, false):
		exclus.append(corps.get_rid())
	if bete is CollisionObject3D:
		exclus.append((bete as CollisionObject3D).get_rid())
	var espace := bete.get_world_3d().direct_space_state
	var hauteurs: Array[float] = []
	for maillage: MeshInstance3D in bete.modele_racine.find_children("*", "MeshInstance3D", true, false):
		if not maillage.is_visible_in_tree() or maillage.skin == null:
			continue
		# Sa pose, os par os : sans écran, le moteur ne sait pas la figer dans un maillage.
		var squelette: Skeleton3D = maillage.get_node(maillage.skeleton)
		var os: Array[Transform3D] = []
		for lien in maillage.skin.get_bind_count():
			var qui := maillage.skin.get_bind_bone(lien)
			if qui < 0:
				qui = squelette.find_bone(maillage.skin.get_bind_name(lien))
			os.append(squelette.global_transform * squelette.get_bone_global_pose(qui) * maillage.skin.get_bind_pose(lien))
		for surface in maillage.mesh.get_surface_count():
			var tableaux := maillage.mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
			var liens: PackedInt32Array = tableaux[Mesh.ARRAY_BONES]
			var poids: PackedFloat32Array = tableaux[Mesh.ARRAY_WEIGHTS]
			var par_point := liens.size() / maxi(points.size(), 1)
			for i in range(0, points.size(), 25):
				var g := Vector3.ZERO
				for k in par_point:
					g += os[liens[i * par_point + k]] * points[i] * poids[i * par_point + k]
				var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(g + Vector3.UP * 3.0, g + Vector3.DOWN * 20.0, 0xFFFFFFFF, exclus))
				hauteurs.append(g.y - touche["position"].y if not touche.is_empty() else INF)
	if hauteurs.is_empty():
		return 0.0
	hauteurs.sort()
	var plus_bas := hauteurs.slice(0, maxi(1, hauteurs.size() / 4))
	return plus_bas.filter(func(h: float) -> bool: return h < PRES_DU_SOL).size() / float(plus_bas.size())


func _mesurer_l_ecart(lecteur: AnimationPlayer, bond: Animation, piste: int, tete: int) -> void:
	var sans := bond.rotation_track_interpolate(piste, lecteur.current_animation_position)
	_ecart = maxf(_ecart, _squelette.get_bone_pose_rotation(tete).angle_to(sans))


# De combien, au plus, un appui posé bouge pendant un appui, en mètres.
func _glisse(bete: Node3D, allure: Vector3, rotation_s: float) -> float:
	var debut := {}
	var pire := 0.0
	var poses := 0
	for i in 90:
		await physics_frame
		bete.global_position += allure / 60.0
		bete.modele_racine.global_rotation.y += rotation_s / 60.0
		bete._accorder_les_pas(allure, rotation_s)
		await process_frame
		if i < 25:
			continue  # le temps du fondu
		for os: String in _appuis:
			var ici := _bout(os)
			if ici.y - bete.global_position.y > 0.015:
				debut.erase(os)
			elif not debut.has(os):
				debut[os] = ici
				poses += 1
			else:
				pire = maxf(pire, Vector2(ici.x - debut[os].x, ici.z - debut[os].z).length())
	print("  (%d appuis, %.1f cm au pire)" % [poses, pire * 100.0])
	bete.global_position = bete.centre_ile
	return pire if poses >= _appuis.size() else INF


func _bout(os: String) -> Vector3:
	return (_squelette.global_transform * _squelette.get_bone_global_pose(_squelette.find_bone(os))).origin


func _piste(clip: Animation, os: String) -> int:
	for piste in clip.get_track_count():
		if clip.track_get_type(piste) == Animation.TYPE_ROTATION_3D and str(clip.track_get_path(piste)).ends_with(":" + os):
			return piste
	return -1


func _porte(monstre: Node3D, script: String, modele: String) -> bool:
	return monstre.get_script().resource_path == script and monstre.chemin_modele == modele


func _faire_venir(id: String) -> Node3D:
	_gardiens.reinitialiser()
	await _images(5)
	var garde: Dictionary = _gardiens.reglages["monstres"]
	_gardiens.reglages["monstres"] = {id: garde[id]}
	_gardiens.dernier = ""
	_joueur.global_position = _iles.to_global(_iles.centre(3)) + Vector3(0.0, 0.2, float(_iles.positions[3].w) * 0.5)
	_joueur.velocity = Vector3.ZERO
	for i in 600:
		await physics_frame
		if _gardiens.gardien != null and _gardiens.gardien.actif:
			break
	_gardiens.reglages["monstres"] = garde
	return _gardiens.gardien


# Des îles à elles, sans le reste des combats.
func _installer_les_iles() -> void:
	for nom in ["EvenementManche", "Essais/EvenementManche", "Essais/IlesVolantes", "Essais/DragonVolant", "Essais/BossDragon", "Ennemis", "BulleEnnemis"]:
		var noeud := current_scene.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	_joueur = current_scene.get_node("Player")
	root.get_node("Joueur").personnage.invulnerable = true
	_iles = load("res://scenes/essais/iles_volantes.tscn").instantiate()
	_iles.au_chargement = true
	current_scene.add_child(_iles)
	while not _iles.presentes:
		await physics_frame
	await _images(10)
	_gardiens = _iles.get_node("Gardiens")


func _ouvrir(carte: String) -> void:
	var avant := current_scene
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant \
				and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	await _images(10)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
