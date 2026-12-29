extends SceneTree
## =============================================================================
## test_gardiens_realistes.gd — Les nouveaux corps des gardiens des îles
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_gardiens_realistes.gd
## Seule la carte d'essai les a. Les pieds ne glissent pas, le bond se voit venir et
## finit quand il touche, un coup reçu n'interrompt rien, et le combat n'a pas changé.

const Cartes := preload("res://scripts/cartes.gd")
const Realistes := preload("res://scripts/gardiens_realistes.gd")
const ANCIEN := "res://scripts/gardien.gd"
const NOUVEAU := "res://scripts/gardien_realiste.gd"
const COMBAT := ["attaque", "annonce_s", "repos_s", "rayon_m", "portee_m", "degats_part"]
## Le bout des dix pattes de la Tisseuse, les deux de devant en premier.
const GRIFFES := ["Bone_068", "Bone_067", "Bone_065", "Bone_066", "Bone_047_L_002", "Bone_047_L_004",
	"Bone_047_L_006", "Bone_047_R_002", "Bone_047_R_004", "Bone_047_R_006"]
const GLISSE := 0.03  # mètres, pour un pas entier

var _echecs := 0
var _iles: Node3D
var _gardiens: Node3D
var _joueur: CharacterBody3D
var _squelette: Skeleton3D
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
	var regles: Dictionary = _gardiens.reglages["monstres"]
	for id: String in regles:
		var neuf := not Realistes.entree(id).is_empty()
		var monstre := await _faire_venir(id)
		_verifier(_porte(monstre, NOUVEAU if neuf else ANCIEN, Realistes.fiche(id)["modele"]),
			"%s : %s" % [id, monstre.personnage.obtenir_nom()])
		var pareil: bool = monstre.vitesse == Catalogue.obtenir_pnj(id)["vitesse"]
		for cle: String in COMBAT:
			pareil = pareil and monstre.reglage[cle] == regles[id][cle]
		_verifier(pareil, "%s : même combat, même vitesse" % id)
		if neuf:
			var absents: Array[String] = []
			for nom: String in [monstre.anim_repos, monstre.anim_poursuite, monstre.anim_tourne,
					monstre.anim_attaque, monstre.anim_touche, monstre.anim_mort]:
				if not monstre.lecteur.has_animation("ennemi/" + nom):
					absents.append(nom)
			_verifier(absents.is_empty(), "%s : tous ses gestes sont là %s" % [id, absents])
	await _la_tisseuse()

	print("\n-- Système éteint --")
	Catalogue.forcer_systeme("gardiens_realistes", false)
	_comme_avant()
	ancien = await _faire_venir("gardien_yeti")
	_verifier(_porte(ancien, ANCIEN, Catalogue.obtenir_pnj("gardien_yeti")["modele"]), "le yéti revient")
	Catalogue.revenir_aux_differences()

	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _comme_avant() -> void:
	var regles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/gardiens_iles.json"))["monstres"]
	_verifier(not Catalogue.systeme_actif("gardiens_realistes"), "système éteint")
	var pareils := true
	for id: String in regles:
		pareils = pareils and Realistes.fiche(id) == Catalogue.obtenir_pnj(id) \
				and Realistes.reglage(id, regles[id]) == regles[id]
	_verifier(pareils, "fiches et réglages d'avant")


func _la_tisseuse() -> void:
	print("\n-- La Tisseuse --")
	var bete := await _faire_venir("gardien_yeti")
	_squelette = bete.modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	_verifier(GRIFFES.all(func(os: String) -> bool: return _squelette.find_bone(os) >= 0), "ses dix pattes ont leur bout")
	_verifier(absf(bete.modele_racine.scale.y - 1.0) < 0.02, "à sa taille (échelle %.3f)" % bete.modele_racine.scale.y)

	bete.set_physics_process(false)
	bete.global_position = bete.centre_ile
	bete.modele_racine.global_rotation.y = 0.0
	var pas: Vector3 = Vector3.BACK * float(bete.vitesse)
	_verifier(await _glisse(bete, pas, 0.0) < GLISSE, "elle marche sans glisser")
	_verifier(await _glisse(bete, -pas, 0.0) < GLISSE, "elle recule sans glisser")
	_verifier(await _glisse(bete, Vector3.ZERO, 2.5) < GLISSE, "elle tourne sans glisser")
	_verifier(await _glisse(bete, Vector3.ZERO, -5.0) < GLISSE, "elle tourne vite, dans l'autre sens, sans glisser")
	bete.global_position = bete.centre_ile
	bete.set_physics_process(true)

	# Dans le combat : elle se tourne vers le joueur, puis s'approche.
	bete._attente = 99.0
	var vus := {}
	for angle: float in [0.0, 2.5]:
		_joueur.global_position = bete.centre_ile + Vector3(sin(angle), 0.0, cos(angle)) * 6.0
		for i in 60:
			await physics_frame
			vus[bete.lecteur.current_animation.get_file()] = true
		var vers := _joueur.global_position - bete.global_position
		_verifier(absf(angle_difference(bete.modele_racine.global_rotation.y, atan2(vers.x, vers.z))) < 0.05,
			"elle fait face au joueur en moins d'une seconde")
	bete.global_position = bete.centre_ile + Vector3(0, 0, -bete.rayon_ile + 1.5)
	_joueur.global_position = bete.centre_ile + Vector3(0, 0, bete.rayon_ile - 1.0)
	for i in 20:
		await physics_frame
		vus[bete.lecteur.current_animation.get_file()] = true
	_verifier(vus.has("tourne") and vus.has("marche") and vus.has("attente"), "en combat, on voit %s" % [vus.keys()])

	# Le bond.
	_joueur.global_position = bete.global_position + Vector3(0, 0, 6.0)
	await _images(40)
	var au_repos := _plus_haut()
	_verifier(bete.attaquer(), "elle annonce son bond")
	_verifier(absf(bete._duree_du_geste("bond") - float(bete.reglage["annonce_s"])) < 0.02, "le geste couvre toute l'annonce")
	await _images(50)
	_verifier(_plus_haut() > au_repos + 1.0, "dressée, ses pattes montent de %.1f m" % (_plus_haut() - au_repos))

	# Un coup reçu pendant l'annonce.
	var tete := _squelette.find_bone("Bone_024")
	var sursaut: SkeletonModifier3D = bete._sursaut
	var bond: Animation = bete.lecteur.get_animation("ennemi/bond")
	var piste := _piste(bond, "Bone_024")
	_ecart = 0.0
	sursaut.modification_processed.connect(_mesurer_l_ecart.bind(bete.lecteur, bond, piste, tete))
	var annonce: float = bete.annonce
	bete.subir_degats(1)
	await _images(10)
	_verifier(sursaut.active and _ecart > 0.1, "un coup la secoue (tête : %.0f degrés)" % rad_to_deg(_ecart))
	_verifier(bete.lecteur.current_animation.ends_with("/bond") and not bete.zones.is_empty()
		and absf(annonce - bete.annonce - 10.0 / 60.0) < 0.03, "et n'interrompt rien")
	await _images(20)
	_verifier(not sursaut.active, "la secousse est finie")
	while not bete.zones.is_empty():
		await physics_frame
	_verifier(bete.lecteur.current_animation_position > 1.5 or not bete.lecteur.is_playing(), "elle retombe quand ça touche")

	# La mort.
	await _images(30)
	bete.subir_degats(bete.pv_max * 2)
	_verifier(bete.lecteur.current_animation.ends_with("/mort"), "elle meurt")
	await _images(100)
	var dos := (_squelette.global_transform * _squelette.get_bone_global_pose(_squelette.find_bone("Bone_017"))).origin.y
	_verifier(is_instance_valid(bete) and dos - bete.centre_ile.y < 0.9, "son corps est tombé (cou à %.2f m)" % (dos - bete.centre_ile.y))
	_verifier(not _gardiens.barrieres[3][0].fermee, "le pont s'ouvre")


func _mesurer_l_ecart(lecteur: AnimationPlayer, bond: Animation, piste: int, tete: int) -> void:
	var sans := bond.rotation_track_interpolate(piste, lecteur.current_animation_position)
	_ecart = maxf(_ecart, _squelette.get_bone_pose_rotation(tete).angle_to(sans))


# De combien, au plus, une griffe posée bouge pendant un appui, en mètres.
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
		for os: String in GRIFFES:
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
	return pire if poses >= GRIFFES.size() else INF


func _bout(os: String) -> Vector3:
	return (_squelette.global_transform * _squelette.get_bone_global_pose(_squelette.find_bone(os))).origin


func _plus_haut() -> float:
	return GRIFFES.map(func(os: String) -> float: return _bout(os).y).max()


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
