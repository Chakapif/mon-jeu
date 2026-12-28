extends SceneTree
## Des déplacements aussi fins que dans WoW, sur la carte d'essai : les pieds vont
## dans le sens de la marche, le regard reste devant, rien ne traîne ni ne saute.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_deplacements_fins.gd
## « -- avant » : système éteint, pour voir ce qui était imprécis. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const IMAGE_MS := 1000.0 / 60.0
const DALLE := Vector3(0, 300, 0)  # dans le ciel : rien ne gêne la course
const CAP := 0.4
const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite", "pivoter_gauche", "sauter"]
const OS_SUIVIS := ["hips", "chest", "head", "toes.l", "toes.r", "upperleg.l", "upperleg.r",
	"lowerleg.l", "lowerleg.r"]
const JAMBES := {"upperleg.l": "hips", "upperleg.r": "hips",
	"lowerleg.l": "upperleg.l", "lowerleg.r": "upperleg.r"}
const DIRECTIONS := {
	"avant": ["avancer"], "avant-gauche": ["avancer", "pas_gauche"], "gauche": ["pas_gauche"],
	"arrière-gauche": ["reculer", "pas_gauche"], "arrière": ["reculer"],
	"arrière-droite": ["reculer", "pas_droite"], "droite": ["pas_droite"],
	"avant-droite": ["avancer", "pas_droite"],
}

var _joueur: CharacterBody3D
var _chevalier: Node3D
var _squelette: Skeleton3D
var _os := {}  # nom -> attache : la pose affichée, toutes corrections comprises
var _journal: Node
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	await _tester_la_carte_de_jeu()
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	if "avant" in OS.get_cmdline_user_args():
		Catalogue.forcer_systeme("deplacements_fins", false)
	await _ouvrir("essai")
	_construire_les_dalles()
	_ouvrir_le_journal()
	await _tester_les_directions()
	_tester_le_journal()
	await _tester_les_departs_et_arrets()
	await _tester_la_rotation()
	await _tester_la_descente()
	await _tester_le_mur()
	await _tester_un_coup_de_cote()
	await _tester_l_arbalete()
	await _tester_chaque_arme()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 60:
		await physics_frame
	_joueur = current_scene.get_node("Player")
	_chevalier = _joueur.get_node("Knight")
	_squelette = _chevalier.find_children("*", "Skeleton3D", true, false)[0]
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_os = {}
	for nom: String in OS_SUIVIS:
		var attache := BoneAttachment3D.new()
		attache.bone_name = nom
		_squelette.add_child(attache)
		_os[nom] = attache


## Un sol plat, puis une descente raide (38°) ; un mur au bout, à gauche.
func _construire_les_dalles() -> void:
	var pente := deg_to_rad(38.0)
	for dalle in [[Vector3(400, 1, 400), Vector3(0, -0.5, 0), 0.0],
			[Vector3(20, 1, 60), Vector3(0, -30.0 * sin(pente) - 0.5 * cos(pente),
				200.0 + 30.0 * cos(pente) - 0.5 * sin(pente)), pente],
			[Vector3(1, 6, 100), Vector3(150, 3, 0), 0.0]]:
		var corps := StaticBody3D.new()
		var collision := CollisionShape3D.new()
		var boite := BoxShape3D.new()
		boite.size = dalle[0]
		collision.shape = boite
		corps.add_child(collision)
		corps.position = DALLE + dalle[1]
		corps.rotation.x = dalle[2]
		current_scene.add_child(corps)


func _poser(cap := CAP, ou := Vector3.ZERO) -> void:
	_tenir([])
	_joueur.global_position = DALLE + ou + Vector3.UP * 0.02
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = cap
	_chevalier.rotation.y = cap
	_joueur.get_node("CameraPivot").rotation.y = cap + PI
	_joueur.reset_physics_interpolation()
	await _images(40)


func _tenir(touches: Array) -> void:
	for touche in TOUCHES:
		if touche in touches:
			Input.action_press(touche)
		else:
			Input.action_release(touche)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


## L'orientation affichée d'un os par rapport au cap du héros (degrés).
func _angle(os: String) -> float:
	var devant := (_squelette.global_transform * (_os[os] as Node3D).transform).basis.z
	return rad_to_deg(angle_difference(_joueur.cap, atan2(devant.x, devant.z)))


func _tester_la_carte_de_jeu() -> void:
	print("-- Carte de jeu : rien ne change --")
	await _ouvrir("jeu")
	_verifier(not Catalogue.systeme_actif("deplacements_fins"), "système éteint")
	_verifier(_joueur.vitesse_rotation == 12.0 and is_equal_approx(_joueur.floor_snap_length, 0.1)
		and _joueur.get_node("CameraPivot").vitesse_pivot_clavier == 2.5, "rotation et accroche au sol d'avant")
	_verifier(_squelette.find_child("BassinCourse", false, false) == null, "le bassin n'est pas touché")


# --- Fichier de partie ---------------------------------------------------------

func _ouvrir_le_journal() -> void:
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal


func _tester_le_journal() -> void:
	var lignes := Array(FileAccess.get_file_as_string(_journal._chemin_fichier).split("\n", false)) \
		.filter(func(l: String) -> bool: return "[déplacements]" in l)
	var forme := RegEx.create_from_string("\\[INFO\\] \\[déplacements\\] bassin tourné de \\d+° vers sa (gauche|droite), (à reculons|en avant)$")
	_verifier(not lignes.is_empty() and lignes.size() < 8
		and lignes.all(func(l: String) -> bool: return forme.search(l) != null),
		"le fichier de partie le note, sans se répéter : %d ligne(s), %s" % [
			lignes.size(), "" if lignes.is_empty() else lignes[0]])
	var fichiers := [_journal._premier_fichier, _journal._chemin_fichier]
	root.get_node("Debug")._modules.clear()
	_journal.free()
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)


func _tester_les_directions() -> void:
	print("-- Huit directions --")
	for nom: String in DIRECTIONS:
		await _poser()
		_tenir(DIRECTIONS[nom])
		await _images(40)
		var recul: bool = "reculer" in DIRECTIONS[nom]
		var marche := atan2(_joueur.velocity.x, _joueur.velocity.z) + (PI if recul else 0.0)
		var ecart := 0.0   # du bassin à la marche
		var regard := 0.0
		var poussee := 0.0 # le pied posé part-il bien vers l'arrière de la marche ?
		var avant := {}
		for i in 60:
			await _images(1)
			ecart = maxf(ecart, absf(rad_to_deg(angle_difference(marche, _joueur.cap + deg_to_rad(_angle("hips"))))))
			regard = maxf(regard, absf(_angle("head")))
			for pied in ["toes.l", "toes.r"]:
				var ou := (_os[pied] as Node3D).global_position - _joueur.global_position
				if avant.has(pied) and ou.y < 0.12:
					poussee += (ou - (avant[pied] as Vector3)).dot(_joueur.velocity.normalized())
				avant[pied] = ou
		var allure := Vector2(_joueur.velocity.x, _joueur.velocity.z).length()
		_verifier(is_equal_approx(allure, 6.5 if recul else 10.0), "%s : %.1f m/s, inchangé" % [nom, allure])
		_verifier(ecart < 5.0, "%s : bassin dans le sens de la marche (écart %.0f°)" % [nom, ecart])
		_verifier(poussee < 0.0, "%s : les pieds poussent dans le bon sens" % nom)
		_verifier(regard < 20.0, "%s : le regard reste devant (%.0f°)" % [nom, regard])


func _tester_les_departs_et_arrets() -> void:
	print("-- Départs, arrêts, demi-tours --")
	await _poser()
	var depart := _joueur.get_global_transform_interpolated().origin
	_tenir(["avancer"])
	var attente := 0
	while _joueur.get_global_transform_interpolated().origin.distance_to(depart) < 0.02 and attente < 30:
		await process_frame
		attente += 1
	_verifier(attente <= 2, "départ vu en %.0f ms" % (attente * IMAGE_MS))
	_verifier(is_equal_approx(_joueur.velocity.length(), 10.0), "pleine vitesse aussitôt")
	await _images(40)
	_tenir(["reculer"])
	await _images(1)
	_verifier(_joueur.velocity.dot(_joueur.devant()) < -6.0, "demi-tour en une image")
	await _poser()
	_tenir(["avancer"])
	await _images(47)
	_tenir([])
	var avant := _pose_des_jambes()
	var saut := 0.0
	var fin := 0
	for i in 40:
		await _images(1)
		var pose := _pose_des_jambes()
		var ecart := 0.0
		for os: String in pose:
			ecart = maxf(ecart, rad_to_deg((pose[os] as Quaternion).angle_to(avant[os])))
		avant = pose
		saut = maxf(saut, ecart)
		if ecart > 2.0:
			fin = i + 1
	_verifier(_joueur.velocity == Vector3.ZERO, "arrêt net")
	_verifier(fin * IMAGE_MS <= 150.0, "les jambes s'arrêtent avec lui (%.0f ms)" % (fin * IMAGE_MS))
	_verifier(saut < 45.0, "sans à-coup (%.0f° en une image au plus)" % saut)


func _pose_des_jambes() -> Dictionary:
	var pose := {}
	for os: String in JAMBES:
		var parent: Transform3D = (_os[JAMBES[os]] as Node3D).transform
		pose[os] = (parent.basis.inverse() * (_os[os] as Node3D).transform.basis).get_rotation_quaternion()
	return pose


func _tester_la_rotation() -> void:
	print("-- Rotation --")
	await _poser()
	var camera: Node3D = _joueur.get_node("CameraPivot")
	camera.rotation.y = _joueur.cap + PI + PI / 2.0
	camera.aligner_le_heros()
	var images := 0
	while absf(angle_difference(_chevalier.rotation.y, _joueur.cap)) > PI / 20.0 and images < 60:
		await _images(1)
		images += 1
	_verifier(images * IMAGE_MS <= 100.0, "clic droit, vue à 90° : le héros la rejoint en %.0f ms" % (images * IMAGE_MS))
	await _poser()
	_tenir(["pivoter_gauche"])
	await _images(30)
	var allure: float = absf(angle_difference(CAP, _joueur.cap)) * 2.0
	_verifier(absf(allure - PI) < 0.15, "A et D : %.2f radians par seconde, comme WoW" % allure)


func _tester_la_descente() -> void:
	print("-- Descente raide --")
	await _poser(0.0, Vector3(0, 0, 195))
	_tenir(["avancer"])
	var en_l_air := 0
	for i in 60:
		await _images(1)
		en_l_air += 0 if _joueur.is_on_floor() else 1
	_verifier(_joueur.global_position.y < DALLE.y - 2.0, "il descend bien la pente")
	_verifier(en_l_air == 0, "les pieds ne quittent pas le sol (%d images en l'air)" % en_l_air)
	_tenir(["avancer", "sauter"])
	await _images(4)
	_verifier(not _joueur.is_on_floor() and _joueur.velocity.y > 5.0, "le saut part quand même")


func _tester_le_mur() -> void:
	print("-- Le long d'un mur --")
	var fige := Catalogue.reglage("fins_mur_bloquant_deg")  # plus face au mur que ça
	for biais in [30, 60, 80, 87]:  # 90 : droit dans le mur
		await _poser(deg_to_rad(biais), Vector3(148, 0, -20))
		_tenir(["avancer"])
		await _images(20)
		var debut := _joueur.global_position
		await _images(20)
		var allure := _joueur.global_position.distance_to(debut) * 3.0
		var attendue := 10.0 * cos(deg_to_rad(biais)) if 90 - biais > fige else 0.0
		_verifier(absf(allure - attendue) < 0.3,
			"à %d° : il glisse à %.1f m/s (%.1f attendu)" % [biais, allure, attendue])


func _tester_un_coup_de_cote() -> void:
	print("-- Un coup d'épée en courant --")
	var angles := {}
	for nom in ["avant", "gauche", "droite"]:
		await _poser()
		_tenir(DIRECTIONS[nom])
		await _images(30)
		_joueur.get_node("CombatJoueur").geste_joue.emit("1H_Melee_Attack_Chop", 0.6)
		await _images(24)
		angles[nom] = _angle("chest")
	for nom in ["gauche", "droite"]:
		var ecart: float = absf(rad_to_deg(angle_difference(deg_to_rad(angles[nom]), deg_to_rad(angles["avant"]))))
		_verifier(ecart < 5.0, "%s : le buste frappe droit devant (écart %.0f°)" % [nom, ecart])


func _tester_l_arbalete() -> void:
	print("-- Arbalète en joue --")
	var joueur := root.get_node("Joueur")
	if not joueur.inventaire.possede("arbalete"):
		joueur.inventaire.ajouter("arbalete")
	joueur.equiper("arme", "arbalete")
	await _images(5)
	for nom: String in ["à l'arrêt"] + DIRECTIONS.keys():
		await _poser()
		_tenir(DIRECTIONS.get(nom, []))
		await _images(20)
		_joueur.get_node("CombatJoueur").geste_joue.emit("2H_Ranged_Shoot", 0.6)
		await _images(70)
		var attache: BoneAttachment3D = _squelette.get_node("Equipement_arme")
		var canon := (_squelette.global_transform * attache.transform * (attache.get_child(0) as Node3D).transform).basis.z
		var ecart := rad_to_deg(angle_difference(_joueur.cap, atan2(canon.x, canon.z)))
		_verifier(absf(ecart) < 5.0, "%s : elle pointe devant (écart %.0f°)" % [nom, ecart])


# --- Le corps que l'on voit, avec chaque arme ----------------------------------
# Le rôdeur copie les poses du chevalier (heros_visible.gd) : on mesure donc SES os.

func _os_visible(os: String) -> Transform3D:
	var corps: Skeleton3D = _squelette.get_node("CopieDesPoses/Corps")
	var i := corps.find_bone(os)
	var pose := corps.global_transform * corps.get_bone_global_pose(i)
	# Ses os n'ont pas les mêmes axes : l'écart avec leur pose de repos, lui, se compare.
	return Transform3D(pose.basis.orthonormalized() * corps.get_bone_global_rest(i).basis.orthonormalized().inverse(), pose.origin)


## Vers où regarde un os du corps visible, par rapport au cap du héros (degrés).
func _angle_visible(os: String) -> float:
	var devant := _os_visible(os).basis.z
	return rad_to_deg(angle_difference(_joueur.cap, atan2(devant.x, devant.z)))


## La pointe de l'arme tenue, vue par le héros : x à sa gauche, z devant lui.
func _pointe() -> Vector3:
	var attache: BoneAttachment3D = _squelette.get_node("Equipement_arme")
	return (attache.global_transform * Vector3.UP - _joueur.global_position).rotated(Vector3.UP, -_joueur.cap)


func _tester_chaque_arme() -> void:
	print("-- Le héros que l'on voit, avec chaque arme --")
	var joueur := root.get_node("Joueur")
	joueur.inventaire.vider()
	for objet: Dictionary in Catalogue.lister_objets():
		if objet.get("emplacement", "") != "arme" or objet.get("modele", "") == "":
			continue
		var id: String = objet["id"]
		joueur.inventaire.ajouter(id)
		joueur.equiper("arme", id)
		await _images(5)
		var tir: String = objet["tenue"]["tir"] if objet.get("combat", "") == "distance" else ""
		var bassin := 0.0
		var regard := 0.0
		var main := 0.0
		var sol := INF
		var coups := {}
		for nom: String in DIRECTIONS:
			await _poser()
			_tenir(DIRECTIONS[nom])
			await _images(40)
			var recul: bool = "reculer" in DIRECTIONS[nom]
			var marche := atan2(_joueur.velocity.x, _joueur.velocity.z) + (PI if recul else 0.0)
			for i in 30:
				await _images(1)
				bassin = maxf(bassin, absf(rad_to_deg(angle_difference(marche, _joueur.cap + deg_to_rad(_angle_visible("hips"))))))
				regard = maxf(regard, absf(_angle_visible("head")))
				for pied in ["toes.l", "toes.r"]:
					sol = minf(sol, _os_visible(pied).origin.y - _joueur.global_position.y)
				var attache: BoneAttachment3D = _squelette.get_node("Equipement_arme")
				main = maxf(main, attache.global_position.distance_to(_os_visible("hand." + attache.bone_name.right(1)).origin))
			# Le même geste dans chaque direction : l'arme doit passer au même endroit.
			_joueur.get_node("CombatJoueur").geste_joue.emit(tir if tir != "" else "1H_Melee_Attack_Chop", 0.6)
			await _images(24)
			coups[nom] = _pointe()
		var ecart: float = coups.values().map(func(p: Vector3) -> float: return p.distance_to(coups["avant"])).max()
		_verifier(bassin < 5.0 and regard < 20.0, "%s : bassin dans la marche (%.0f°), regard devant (%.0f°)" % [id, bassin, regard])
		_verifier(main < 0.15 and sol > 0.0 and sol < 0.1, "%s : dans sa main (%.2f m), les pieds au sol (%.2f m)" % [id, main, sol])
		_verifier(ecart < 0.3, "%s : le coup passe au même endroit dans les huit directions (à %.2f m près)" % [id, ecart])
		if tir == "":
			continue
		# Le saut et le dash ont leur propre pose : le buste ne reste pas de côté.
		for geste in ["sauter", "dash"]:
			await _poser()
			_tenir(["avancer"])
			_joueur.get_node("CombatJoueur").geste_joue.emit(tir, 0.6)
			await _images(60)
			if geste == "dash":
				_joueur.get_node("CombatJoueur").lancer("dash")
			else:
				Input.action_press("sauter")
			regard = 0.0
			for i in 24:
				await _images(1)
				regard = maxf(regard, absf(_angle_visible("head")))
			_verifier(regard < 20.0, "%s : %s après un tir, le regard reste devant (%.0f°)" % [id, geste, regard])
