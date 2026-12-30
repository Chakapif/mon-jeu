extends SceneTree
## =============================================================================
## test_gestes_realistes.gd — De vrais mouvements, sans rien dérégler
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_gestes_realistes.gd
## Mêmes noms, mêmes durées, mêmes instants de coup que KayKit ; les pieds ne glissent
## pas à 10 m/s ; aucun geste ne part plus tard qu'avant. Chaque mesure du héros est faite
## deux fois, système éteint puis allumé. Les deux autres cartes ne changent pas.

const Cartes := preload("res://scripts/cartes.gd")
const GestesRealistes := preload("res://scripts/gestes_realistes.gd")
const SYSTEME := "gestes_realistes"
const DALLE := Vector3(0, 300, 0)  # dans le ciel : rien ne gêne la course
const SQUELETTE_KAYKIT := "res://assets/kaykit/skeletons/Characters/gltf/Skeleton_Warrior.glb"
const TENUE := {"arme": "epee", "bouclier": "bouclier_rond"}
const PIED_POSE := 0.03            # m au-dessus de son point le plus bas
const SUIVIS := ["chest", "upperarm.l", "lowerarm.l", "upperarm.r", "lowerarm.r", "upperleg.l", "upperleg.r"]
## Ce que le héros fait sur la carte d'essai ; « frappe_auto » : l'arme qui frappe seule.
const ORDRES := ["dash", "blocage", "coup_rapide", "coup_puissant", "frappe_auto"]
## Un geste a commencé quand un os a tourné d'autant (degrés).
const PARTI := 6.0
const NET := 30.0  # et se voit franchement à partir de là
## Images de plus permises. Un coup de 0,6 s arme doucement ; ni l'esquive ni la garde n'y ont droit.
const PATIENCE := {"coup_rapide": 1}
const TOUT_PRES := 0.15  # m : à l'image du coup, la lame est aussi près de l'ennemi qu'elle le sera jamais
const ELAN := 6  # images : elle se cherche à partir de là avant le coup ; plus tôt, c'est la fin du coup d'avant

var _nb := 0
var _echecs := 0
var _joueur: CharacterBody3D
var _combat: Node
var _pilote: Skeleton3D  # le chevalier caché ; il sait où est l'épée que l'on voit
var _corps: Skeleton3D
var _ciblage: Node
var _automatique: Node
var _ennemi: Node3D        # figé, juste devant le héros
var _notes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _notes.append(ligne))
	_tester_la_bibliotheque()
	var mesures := {}
	for allume: bool in [false, true]:
		Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
		Catalogue.forcer_systeme(SYSTEME, allume)
		await _ouvrir("essai")
		print("\n-- Le héros, système %s --" % ("allumé" if allume else "éteint"))
		mesures[allume] = await _mesurer_le_heros()
	_comparer(mesures[false], mesures[true])
	await _tester_les_coups()
	_tester_les_autres_corps()
	for carte in ["jeu", "jeanzantest"]:
		await _tester_une_autre_carte(carte)
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# Rend la main image finie : la pose lue est celle qui se dessine. Entre la physique et l'arbre
# d'animation, le corps montre un instant celle du lecteur que l'arbre recouvre.
func _images(n: int) -> void:
	for i in n:
		await process_frame
		await physics_frame


func _ouvrir(carte: String) -> void:
	_notes.clear()
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _images(60)
	_joueur = current_scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_joueur.get_node("StatsVitales").invincible = true
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
		if ennemi.donnees.get("famille", "") == "squelette" and ennemi.repoussable():
			_ennemi = ennemi  # pas un gardien : l'arrêt sur image ne les fige pas
	_ennemi.personnage.definir_pv_max(1000000)  # il doit survivre à toutes les mesures
	_ennemi.personnage.definir_pv(1000000)
	var donnees := root.get_node("Joueur")
	for emplacement: String in TENUE:
		donnees.inventaire.ajouter(TENUE[emplacement])
		donnees.equiper(emplacement, TENUE[emplacement])
	_ciblage = _joueur.get_node("Ciblage")
	_automatique = _combat.get_node_or_null("CoupAutomatique")
	_pilote = _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]
	_corps = _pilote.get_node_or_null("CopieDesPoses/Corps")


# --- La bibliothèque -------------------------------------------------------------

func _tester_la_bibliotheque() -> void:
	print("-- La bibliothèque --")
	var gestes: AnimationLibrary = load(AnimationsKayKit.GESTES_REALISTES)
	var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AnimationChevalier.CHEMIN_REGLAGES))
	var recettes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://outils/gestes/recettes.json"))
	var ajoutes: Array = [reglages["gestes_realistes"]["gardes"].values(), reglages["gestes_realistes"]["enchainements"].values()]
	var kaykit := {}
	for fichier: String in AnimationsKayKit.FICHIERS_ANIMATIONS + [SQUELETTE_KAYKIT]:
		var scene := (load(fichier) as PackedScene).instantiate()
		var lecteur: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
		for nom in lecteur.get_animation_list():
			if not kaykit.has(nom):
				kaykit[nom] = lecteur.get_animation(nom).length
		scene.free()
	var inconnus := []
	var durees := []
	var os_manquants := []
	var decales := []
	for nom in gestes.get_animation_list():
		var recette: Dictionary = recettes["gestes"][String(nom)]
		var ancien := String(nom).trim_prefix("Mort_")
		if not kaykit.has(ancien):
			if not str(ajoutes).contains(nom):
				inconnus.append(nom)
		elif not recette.get("boucle", false) and absf(gestes.get_animation(nom).length - kaykit[ancien]) > 0.02:
			durees.append("%s %.2f au lieu de %.2f s" % [nom, gestes.get_animation(nom).length, kaykit[ancien]])
		if not recette.get("boucle", false):
			var bassin := gestes.get_animation(nom).find_track(NodePath("Skeleton3D:hips"), Animation.TYPE_POSITION_3D)
			var place := gestes.get_animation(nom).position_track_interpolate(bassin,
				gestes.get_animation(nom).length if recette.get("finit_en_place", false) else 0.0)
			if Vector2(place.x, place.z).length() > 0.03:
				decales.append("%s %.2f m" % [nom, Vector2(place.x, place.z).length()])
		if gestes.get_animation(nom).get_track_count() < 46:
			os_manquants.append(nom)
	_verifier(gestes.get_animation_list().size() == recettes["gestes"].size(),
		"%d gestes, un par recette" % gestes.get_animation_list().size())
	_verifier(inconnus.is_empty(), "chacun remplace un geste KayKit ou figure dans animations.json %s" % [inconnus])
	_verifier(durees.is_empty(), "un geste joué une fois garde sa durée %s" % [durees])
	_verifier(decales.is_empty(), "aucun ne fait sauter le corps en commençant %s" % [decales])
	_verifier(os_manquants.is_empty(), "chacun pose les 23 os : rien ne reste du geste d'avant %s" % [os_manquants])


# --- Le héros --------------------------------------------------------------------

func _construire_la_dalle() -> void:
	var corps := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(400, 1, 400)
	collision.shape = boite
	corps.add_child(collision)
	corps.position = DALLE + Vector3.DOWN * 0.5
	current_scene.add_child(corps)


func _poser() -> void:
	for touche in ["avancer", "reculer"]:
		Input.action_release(touche)
	_joueur.global_position = DALLE + Vector3.UP * 0.02
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	await _images(50)


func _mesurer_le_heros() -> Dictionary:
	_construire_la_dalle()
	var mesures := {}
	for touche in ["avancer", "reculer"]:
		await _poser()
		Input.action_press(touche)
		await _images(30)
		mesures[touche] = await _glissement()
	for id in ORDRES:
		await _poser()
		await _images(60)
		mesures[id] = await _retard(id)
	await _poser()
	mesures["esquive"] = await _esquive()
	for touche in ["", "avancer"]:
		await _poser()
		mesures["lame " + touche] = await _trois_coups(touche)
	await _poser()
	mesures["puissant"] = await _coup_puissant()
	return mesures


func _mettre_l_ennemi_devant() -> void:
	_ennemi.global_position = _joueur.global_position + _joueur.devant() * 1.8


# L'arme frappe seule, trois fois : la lame est-elle sur l'ennemi à l'image où le coup porte ?
func _trois_coups(touche: String) -> Array:
	if touche != "":
		Input.action_press(touche)
		await _images(30)
	_combat.rendre_les_sorts()
	_mettre_l_ennemi_devant()
	_ciblage.attaquer(_ennemi)
	var lames := []
	for coup in 3:
		for i in 150:
			if _automatique._impact >= 0.0:
				break
			await _images(1)
			_mettre_l_ennemi_devant()
		var parti: bool = _automatique._impact >= 0.0
		lames.append((await _passage(func() -> bool: return _automatique._impact < 0.0)).merged({"parti": parti}))
		_dire_la_lame("coup %d%s" % [coup + 1, " en courant" if touche != "" else ""], lames[-1])
	_ciblage.perdre()
	return lames


# Le coup puissant se donne à deux mains.
func _coup_puissant() -> Dictionary:
	_combat.rendre_les_sorts()
	_mettre_l_ennemi_devant()
	_ciblage.choisir(_ennemi)
	var parti: bool = _combat.lancer("coup_puissant")
	var delai := roundi(float(Catalogue.obtenir_capacite("coup_puissant")["delai_impact"]) * 60.0)
	var debut := Engine.get_physics_frames()
	var lame := (await _passage(func() -> bool: return Engine.get_physics_frames() - debut >= delai)).merged({"parti": parti})
	_dire_la_lame("coup puissant", lame)
	_ciblage.perdre()
	return lame


func _dire_la_lame(coup: String, lame: Dictionary) -> void:
	print("  %s : la lame passe %+d images après le coup, à %.2f m de l'ennemi ; au coup, %.2f m, pointe à %.2f m devant" % [
		coup, lame["ecart"], lame["au_plus_pres"], lame["au_coup"], lame["avance"]])


# Suit la lame jusqu'à un cinquième de seconde après le coup ([param porte] : vrai dès qu'il porte).
func _passage(porte: Callable) -> Dictionary:
	var distances := []
	var au_coup := -1
	var avance := 0.0
	var fige := 0
	while distances.size() < 90 and (au_coup < 0 or distances.size() < au_coup + 13):
		await _images(1)
		_mettre_l_ennemi_devant()
		var main := _pilote.global_transform * HerosVisible.pose(_pilote, "handslot.r")
		var pointe := main * Vector3(0, 0.7, 0)
		var buste := _ennemi.global_position + Vector3.UP
		distances.append(Geometry3D.get_closest_point_to_segment(buste, main.origin, pointe).distance_to(buste))
		fige += int(_joueur.get_node("ArbreAnimation").gel > 0.0)
		if au_coup < 0 and porte.call():
			au_coup = distances.size() - 1
			avance = (pointe - _joueur.global_position).dot(_joueur.devant())
	print("  distances image par image, coup à la %d, figé %d images : %s" % [au_coup + 1, fige, " ".join(distances.map(func(d: float) -> String: return "%.2f" % d))])
	var passage := distances.slice(maxi(au_coup - ELAN, 0))
	return {"fige": fige, "ecart": passage.find(passage.min()) - mini(au_coup, ELAN), "au_plus_pres": passage.min(),
		"au_coup": distances[au_coup], "avance": avance}


# À quelle vitesse le pied posé glisse-t-il sur le sol (m/s, médiane) ?
func _glissement() -> Dictionary:
	var places := {"toes.l": [], "toes.r": []}
	for i in 90:
		await _images(1)
		for os: String in places:
			places[os].append((_corps.global_transform * _corps.get_bone_global_pose(_corps.find_bone(os))).origin)
	var glisses := []
	for os: String in places:
		var bas := INF
		for p: Vector3 in places[os]:
			bas = minf(bas, p.y)
		for i in 89:
			var a: Vector3 = places[os][i]
			var b: Vector3 = places[os][i + 1]
			if a.y < bas + PIED_POSE and b.y < bas + PIED_POSE:
				glisses.append(Vector2(b.x - a.x, b.z - a.z).length() * 60.0)
	glisses.sort()
	var vitesse := Vector2(_joueur.velocity.x, _joueur.velocity.z).length()
	print("  à %.1f m/s, le pied posé glisse à %.2f m/s (médiane de %d images)" % [vitesse, glisses[glisses.size() / 2], glisses.size()])
	return {"vitesse": vitesse, "glisse": glisses[glisses.size() / 2]}


func _pose() -> Array:
	return SUIVIS.map(func(os: String) -> Quaternion:
		return _corps.get_bone_global_pose(_corps.find_bone(os)).basis.get_rotation_quaternion())


static func _ecart(a: Array, b: Array) -> float:
	var pire := 0.0
	for i in a.size():
		pire = maxf(pire, rad_to_deg((a[i] as Quaternion).angle_to(b[i])))
	return pire


# Combien d'images entre l'ordre et le premier mouvement visible, puis la pose tenue ?
func _retard(id: String) -> Dictionary:
	_combat.rendre_les_sorts()
	var avant := _pose()
	var parti := true
	_mettre_l_ennemi_devant()
	if id == "frappe_auto":
		_ciblage.attaquer(_ennemi)
	else:
		if id == "coup_puissant":
			_ciblage.choisir(_ennemi)
		parti = _combat.lancer(id)
	var poses := []
	for i in 20:
		await _images(1)
		poses.append(_pose())
	var depart := 99
	var ample := 0.0
	for i in poses.size():
		ample = maxf(ample, _ecart(avant, poses[i]))
		if depart == 99 and ample > PARTI:
			depart = i + 1
	var moitie := 99
	for i in poses.size():
		if _ecart(avant, poses[i]) > ample * 0.5:
			moitie = i + 1
			break
	var net := 99
	for i in poses.size():
		if _ecart(avant, poses[i]) > NET:
			net = i + 1
			break
	print("  %s, écart image par image : %s" % [id, " ".join(poses.map(func(p: Array) -> String: return "%.0f" % _ecart(avant, p)))])
	print("  %s : bouge à l'image %d, net à l'image %d, à moitié fait à l'image %d (%.0f° en tout)%s" % [id, depart, net, moitie, ample, "" if parti else " — REFUSÉ"])
	_ciblage.perdre()
	return {"parti": parti, "depart": depart, "net": net}


# Ce que l'esquive fait vraiment, image par image : le geste n'y est pour rien.
func _esquive() -> Dictionary:
	_combat.rendre_les_sorts()
	var forme: CollisionShape3D = _joueur.get_node("Collision")
	var depart := _joueur.global_position
	var parti: bool = _combat.lancer("dash")
	var images := []
	for i in 40:
		await _images(1)
		var ici := _joueur.global_position - depart
		images.append([snappedf(Vector2(ici.x, ici.z).length(), 0.001), _combat._dash_restant > 0.0, _combat._occupe > 0.0,
			_combat._en_mort(), forme.disabled, snappedf(forme.global_position.y - _joueur.global_position.y, 0.001),
			_joueur.collision_layer])
	var compte := func(quoi: int) -> int: return images.filter(func(i: Array) -> bool: return i[quoi]).size()
	return {"parti": parti, "images": images, "distance": images[-1][0], "elan": compte.call(1), "occupe": compte.call(2),
		"protege": compte.call(3) + compte.call(4), "boite": (forme.shape as CapsuleShape3D).height}


func _comparer(avant: Dictionary, apres: Dictionary) -> void:
	print("\n-- Avant, après --")
	for touche in ["avancer", "reculer"]:
		_verifier(is_equal_approx(avant[touche]["vitesse"], apres[touche]["vitesse"]),
			"%s : même vitesse, %.1f m/s" % [touche, apres[touche]["vitesse"]])
		_verifier(apres[touche]["glisse"] < 1.0 and apres[touche]["glisse"] <= avant[touche]["glisse"],
			"%s : le pied glisse à %.2f m/s, contre %.2f avant" % [touche, apres[touche]["glisse"], avant[touche]["glisse"]])
	for id in ORDRES:
		var de_plus: int = PATIENCE.get(id, 0)
		_verifier(avant[id]["parti"] and apres[id]["parti"] and apres[id]["depart"] <= avant[id]["depart"] + de_plus
			and apres[id]["net"] <= avant[id]["net"] + de_plus, "%s : bouge dès l'image %d, contre %d avant ; net à la %d, contre %d" % [
				id, apres[id]["depart"], avant[id]["depart"], apres[id]["net"], avant[id]["net"]])
	var esquive: Dictionary = apres["esquive"]
	_verifier(esquive["parti"] and esquive["distance"] > 1.0 and esquive == avant["esquive"],
		"l'esquive : mêmes positions et même protection à chaque image (%.2f m contre %.2f, élan de %d images contre %d, libre après %d contre %d, intouchable %d contre %d, boîte de %.2f m)" % [
			esquive["distance"], avant["esquive"]["distance"], esquive["elan"], avant["esquive"]["elan"],
			esquive["occupe"], avant["esquive"]["occupe"], esquive["protege"], avant["esquive"]["protege"], esquive["boite"]])
	for touche in ["", "avancer"]:
		_verifier(apres["lame " + touche].all(_au_bon_moment),
			"les trois coups : la lame est sur l'ennemi à l'image où ils portent%s" % (" (en courant)" if touche != "" else ""))
	_verifier(_au_bon_moment(apres["puissant"]), "le coup puissant, à deux mains : pareil")
	_verifier(apres["lame "].all(func(lame: Dictionary) -> bool: return lame["fige"] > 0) and apres["puissant"]["fige"] > 0,
		"l'arrêt sur image la tient sur l'ennemi")


# La lame passe sur l'ennemi quand le coup porte, et elle est devant le héros.
static func _au_bon_moment(lame: Dictionary) -> bool:
	return lame["parti"] and lame["au_coup"] < lame["au_plus_pres"] + TOUT_PRES and lame["avance"] > 0.7


# La suite de trois coups, et la lame devant à l'instant du coup.
func _tester_les_coups() -> void:
	print("\n-- Les coups --")
	_verifier(_notes.any(func(l: String) -> bool: return l.contains("[gestes] ") and l.contains("réalistes")),
		"le journal dit quels gestes sont montrés")
	var arbre: AnimationChevalier = _joueur.get_node("ArbreAnimation")
	var suite := []
	for i in 3:
		suite.append(arbre.choisir_le_geste("1H_Melee_Attack_Chop"))
		arbre._depuis_coup = 0.0
	_verifier("Coup_Plongeant" in suite and "1H_Melee_Attack_Slice_Diagonal" in suite and "1H_Melee_Attack_Chop" in suite,
		"trois coups différents à la suite %s" % [suite])
	var gestes: AnimationLibrary = load(AnimationsKayKit.GESTES_REALISTES)
	var pilote: Skeleton3D = (load("res://assets/kaykit/adventurers/Characters/gltf/Knight.glb") as PackedScene).instantiate().find_children("*", "Skeleton3D", true, false)[0]
	root.add_child(pilote.owner)
	for geste: String in arbre.frappes:
		if not gestes.has_animation(geste) or geste.contains("Ranged"):
			continue
		var clip := gestes.get_animation(geste)
		var loin := []
		for i in roundi(clip.length * 60.0) + 1:
			loin.append(_pointe(pilote, clip, i / 60.0).z)
		var touche: float = loin[roundi(float(arbre.frappes[geste]) * 60.0)]
		_verifier(touche > 0.75 * float(loin.max()), "%s : lame devant à %.2f s (%.2f m sur %.2f au plus loin)" % [geste, arbre.frappes[geste], touche, loin.max()])
	pilote.owner.free()


# Le passage commun : un corps d'une autre taille court sans glisser et reste au sol ; un
# corps de dessin animé garde ses gestes.
func _tester_les_autres_corps() -> void:
	print("\n-- Les autres corps --")
	var allures: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AnimationChevalier.CHEMIN_REGLAGES))["allures"]
	for taille: float in [1.0, 1.5]:
		var corps := _corps_de_taille("res://assets/quaternius/rodeur/rodeur.glb", taille)
		for nom in ["Running_B", "Running_C"]:
			var debut := Time.get_ticks_msec()
			var course := GestesRealistes.pour(nom, corps, "S", "Mort")
			var duree := Time.get_ticks_msec() - debut
			var mesure := _course_sur_place(corps, course)
			_verifier(absf(mesure["recul"] / float(allures[nom]) - 1.0) < 0.15,
				"taille %.1f, %s : le pied posé recule à %.2f m/s pour %.1f voulus (%.2f s, calculé en %d ms)" % [
					taille, nom, mesure["recul"], allures[nom], course.length, duree])
			_verifier((course.duplicate() as Animation).has_meta("course"), "taille %.1f, %s : reconnu comme une course, agrandi il ralentira ses pas" % [taille, nom])
			_verifier(absf(mesure["bas"]) < 0.04, "taille %.1f, %s : il touche le sol (%.3f m)" % [taille, nom, mesure["bas"]])
		var coup := GestesRealistes.pour("1H_Melee_Attack_Chop", corps, "S", "Mort")
		_verifier(absf(coup.length - 1.0667) < 0.02, "taille %.1f : son coup garde sa durée" % taille)
		corps.free()
	var jouet := _corps_de_taille(SQUELETTE_KAYKIT, 1.0)
	_verifier(GestesRealistes.pour("Running_B", jouet, "S", "Mort") == null, "un squelette de dessin animé garde sa course")
	jouet.free()
	var brute: CharacterBody3D = (load("res://scripts/ennemi.gd") as GDScript).new()
	brute.donnees = {"famille": "squelette"}
	_verifier(not brute._garde_son_geste("2H_Melee_Idle"), "un ennemi prend le geste réaliste, même à deux mains")
	brute.donnees["armes_dans_le_modele"] = true
	_verifier(brute._garde_son_geste("2H_Melee_Idle") and not brute._garde_son_geste("Running_B"),
		"sculpté avec sa hache, il garde ses gestes à deux mains, et prend la course réaliste")
	_verifier(not brute._garde_son_geste("Idle"), "et l'attente réaliste")
	brute.id_pnj = "squelette_mage_feu"
	_verifier(brute._garde_son_geste("Idle_B") and not brute._garde_son_geste("Running_B"), "un mage garde son attente, le bâton droit")
	brute.free()


func _corps_de_taille(modele: String, taille: float) -> Skeleton3D:
	var scene := (load(modele) as PackedScene).instantiate()
	var origine: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	var corps := Skeleton3D.new()
	for i in origine.get_bone_count():
		corps.add_bone(origine.get_bone_name(i))
		corps.set_bone_parent(i, origine.get_bone_parent(i))
		var repos := origine.get_bone_rest(i)
		corps.set_bone_rest(i, Transform3D(repos.basis, repos.origin * taille))
	corps.reset_bone_poses()
	scene.free()
	root.add_child(corps)  # dehors, ses os ne suivraient pas la pose demandée
	return corps


# À quelle vitesse le pied posé recule, et la hauteur du plus bas des deux.
static func _course_sur_place(corps: Skeleton3D, course: Animation) -> Dictionary:
	var images := roundi(course.length * 60.0)
	var places := {"toes.l": [], "toes.r": []}
	for i in images + 1:
		_mettre(corps, course, i / 60.0)
		for os: String in places:
			places[os].append(corps.get_bone_global_pose(corps.find_bone(os)).origin)
	var reculs := []
	var plus_bas := INF
	for os: String in places:
		var bas: float = places[os].reduce(func(m: float, p: Vector3) -> float: return minf(m, p.y), INF)
		plus_bas = minf(plus_bas, bas - corps.get_bone_global_rest(corps.find_bone(os)).origin.y)
		for i in images:
			var a: Vector3 = places[os][i]
			var b: Vector3 = places[os][i + 1]
			if maxf(a.y, b.y) < bas + PIED_POSE:
				reculs.append(Vector2(b.x - a.x, b.z - a.z).length() * 60.0)
	reculs.sort()
	return {"recul": reculs[reculs.size() / 2], "bas": plus_bas}


static func _pointe(squelette: Skeleton3D, clip: Animation, t: float) -> Vector3:
	_mettre(squelette, clip, t)
	return squelette.get_bone_global_pose(squelette.find_bone("handslot.r")) * Vector3(0, 0.8, 0)


static func _mettre(squelette: Skeleton3D, clip: Animation, t: float) -> void:
	for piste in clip.get_track_count():
		var os := squelette.find_bone(clip.track_get_path(piste).get_concatenated_subnames())
		if clip.track_get_type(piste) == Animation.TYPE_ROTATION_3D:
			squelette.set_bone_pose_rotation(os, clip.rotation_track_interpolate(piste, t))
		elif clip.track_get_type(piste) == Animation.TYPE_POSITION_3D:
			squelette.set_bone_pose_position(os, clip.position_track_interpolate(piste, t))


# --- Les autres cartes --------------------------------------------------------------

func _tester_une_autre_carte(carte: String) -> void:
	print("\n-- Carte « %s » --" % carte)
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	Catalogue.forcer_systeme(SYSTEME, true)
	await _ouvrir(carte)
	_verifier(not Catalogue.systeme_actif(SYSTEME), "système éteint, même forcé")
	var realistes: AnimationLibrary = load(AnimationsKayKit.GESTES_REALISTES)
	var lecteur: AnimationPlayer = _joueur.get_node("AnimationPlayer")
	var changes := []
	for nom in lecteur.get_animation_list():
		var court := String(nom).get_file()
		if realistes.has_animation(court) and not _vient_de_kaykit(lecteur.get_animation(nom), court):
			changes.append(nom)
	_verifier(changes.is_empty(), "ses %d gestes sont ceux de KayKit %s" % [lecteur.get_animation_list().size(), changes])
	_verifier(not lecteur.has_animation("vie/Coup_Plongeant"), "sa suite de coups n'a pas changé")
	_verifier(not _notes.any(func(l: String) -> bool: return l.contains("[gestes] ")), "rien dans son journal")


# Les mêmes clés que le clip d'origine, os par os.
func _vient_de_kaykit(clip: Animation, nom: String) -> bool:
	for fichier: String in AnimationsKayKit.FICHIERS_ANIMATIONS:
		var scene := (load(fichier) as PackedScene).instantiate()
		var source: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
		var vrai := source.has_animation(nom)
		if vrai:
			var origine := source.get_animation(nom)
			vrai = is_equal_approx(origine.length, clip.length)
			var piste := _piste_du_bras(clip)
			var autre := _piste_du_bras(origine)
			vrai = vrai and piste >= 0 and clip.track_get_key_count(piste) == origine.track_get_key_count(autre) \
				and clip.track_get_key_value(piste, 0) == origine.track_get_key_value(autre, 0)
		scene.free()
		if vrai:
			return true
	return false


static func _piste_du_bras(clip: Animation) -> int:
	for piste in clip.get_track_count():
		if clip.track_get_type(piste) == Animation.TYPE_ROTATION_3D \
				and clip.track_get_path(piste).get_concatenated_subnames() == "upperarm.r":
			return piste
	return -1
