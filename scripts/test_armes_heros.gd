extends SceneTree
## =============================================================================
## test_armes_heros.gd — Les armes moins cartoon de la carte d'essai
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_armes_heros.gd
## Dans le même sens que celles de KayKit qu'elles remplacent, à une taille réelle, la
## main autour du manche. Le rôdeur porte le bâton droit et le pointe pour un sort,
## la hache tête haute, l'arbalète à deux mains et la crosse à l'épaule. La carte de jeu
## et une carte qui hérite de l'essai gardent les anciennes.

const Cartes := preload("res://scripts/cartes.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const ArmeEnMain := preload("res://scripts/arme_en_main.gd")
const NOUVELLES := "res://assets/armes_heros/"
const KAYKIT := "res://assets/kaykit/adventurers/Assets/gltf/"
const TAILLE := 0.7  # "echelle_objets" du rôdeur
## objet : [ce qu'il remplace, emplacement, longueur sur le rôdeur (m, au moins et au plus)]
const ARMES := {
	"epee": ["sword_1handed", "arme", 0.9, 1.3], "epee_neant": ["sword_1handed", "arme", 0.9, 1.35],
	"hache": ["axe_1handed", "arme", 0.7, 1.0], "hache_neant": ["axe_1handed", "arme", 0.7, 1.0],
	"dague": ["dagger", "arme", 0.35, 0.65], "dague_neant": ["dagger", "arme", 0.35, 0.65],
	"arbalete": ["crossbow_1handed", "arme", 0.7, 1.0], "arbalete_neant": ["crossbow_1handed", "arme", 0.7, 1.0],
	"baton": ["staff", "arme", 1.8, 2.1], "baton_neant": ["staff", "arme", 1.8, 2.1],
	"arc": ["bow_withString", "arme", 1.2, 1.5], "arc_neant": ["bow_withString", "arme", 1.2, 1.5],
	"ecu": ["shield_badge", "bouclier", 0.6, 1.0], "bouclier_rond": ["shield_round", "bouclier", 0.5, 0.75],
}
## Ce qu'une capacité montre : ce qui part de sa main, et le bouclier de garde.
const LANCES := {"lancer_poignards": "dague", "tir_rapide": "fleche", "tir_puissant": "fleche", "blocage": "bouclier_rond"}

var _nb := 0
var _echecs := 0
var _joueur: CharacterBody3D
var _donnees: Node
var _pilote: Skeleton3D
var _journal: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_donnees = root.get_node("Joueur")
	_ouvrir_un_journal()
	await _ouvrir("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute %s" % [Catalogue.lister_erreurs()])
	for id: String in ARMES:
		_comparer(id, ARMES[id][0])
	_comparer_les_lances()
	for id: String in ARMES:
		await _tenir(id, ARMES[id][1])
	_donnees.desequiper("bouclier")
	for suffixe: String in ["", "_neant"]:
		await _tester_le_baton("baton" + suffixe)
		await _tester_la_hache("hache" + suffixe)
		await _tester_l_arbalete("arbalete" + suffixe)
	await _ouvrir("jeu")
	await _garder_les_anciennes("carte de jeu")
	CarteHeritiere.preparer()
	await _ouvrir("essai")
	_verifier(Catalogue.systeme_actif("pique"), "une carte qui hérite a les réglages de la carte d'essai")
	await _garder_les_anciennes("carte qui hérite")
	CarteHeritiere.ranger()
	var fichier: String = _journal._chemin_fichier
	root.get_node("Debug")._modules.erase("log")
	_journal.free()
	DirAccess.remove_absolute(fichier)
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


# Le vrai module du journal, comme dans test_fichier_de_partie.gd.
func _ouvrir_un_journal() -> void:
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame
	await process_frame


func _ouvrir(carte: String) -> void:
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin:
			break
	await _images(10)
	_joueur = current_scene.get_node("Player")
	_joueur.get_node("StatsVitales").invincible = true
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_pilote = _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]


# Les points d'un modèle, dans le repère de sa racine.
func _points(chemin: String) -> PackedVector3Array:
	var racine: Node3D = load(chemin).instantiate()
	var points := PackedVector3Array()
	for maille: MeshInstance3D in racine.find_children("*", "MeshInstance3D", true, false) + ([racine] if racine is MeshInstance3D else []):
		var place := Transform3D.IDENTITY
		var noeud: Node = maille
		while noeud != racine:
			place = (noeud as Node3D).transform * place
			noeud = noeud.get_parent()
		points.append_array(place * maille.mesh.get_faces())
	racine.free()
	return points


static func _boite(points: PackedVector3Array) -> AABB:
	var boite := AABB(points[0], Vector3.ZERO)
	for point in points:
		boite = boite.expand(point)
	return boite


func _comparer(id: String, ancienne: String) -> void:
	var chemin: String = Catalogue.obtenir_objet(id)["modele"]
	_verifier(chemin == NOUVELLES + id + ".glb", "%s : %s" % [id, chemin.get_file()])
	var points := _points(chemin)
	var neuve := _boite(points)
	var avant := _boite(_points(KAYKIT + ancienne + ".gltf"))
	var axe := avant.size.max_axis_index()
	if id.begins_with("arbalete"):
		axe = Vector3.AXIS_Z  # son arc peut être plus large que son fût n'est long
	else:
		_verifier(neuve.size.max_axis_index() == axe or absf(avant.size.x - avant.size.y) < 0.2, "%s : même sens qu'avant" % id)
	var long := neuve.size[axe] * TAILLE
	_verifier(long > ARMES[id][2] and long < ARMES[id][3], "%s : une taille réelle (%.2f m)" % [id, long])
	if ARMES[id][1] == "arme":
		var pres := INF
		for point in points:
			pres = minf(pres, Vector2(point[(axe + 1) % 3], point[(axe + 2) % 3]).length() if absf(point[axe]) < 0.12 else INF)
		_verifier(pres < 0.07, "%s : la main est autour du manche (%.3f m)" % [id, pres])
	if id.begins_with("hache"):
		var part := -neuve.position.y / neuve.size.y
		_verifier(part < 0.18, "%s : tenue par le bas du manche (à %d %% de sa longueur)" % [id, roundi(part * 100.0)])


func _comparer_les_lances() -> void:
	for id: String in LANCES:
		_verifier(Catalogue.obtenir_capacite(id)["modele"] == NOUVELLES + LANCES[id] + ".glb", "%s : %s" % [id, LANCES[id]])
	var points := _points(NOUVELLES + "fleche.glb")
	var boite := _boite(points)
	_verifier(boite.size.max_axis_index() == Vector3.AXIS_Y and boite.size.y > 0.6 and boite.size.y < 0.9,
		"flèche : le long de Y, une taille réelle (%.2f m)" % boite.size.y)
	var plumes := points[0]  # le point le plus loin de l'axe
	for point in points:
		if Vector2(point.x, point.z).length() > Vector2(plumes.x, plumes.z).length():
			plumes = point
	_verifier(plumes.y < 0.0, "flèche : la pointe devant, les plumes derrière (%.2f)" % plumes.y)


func _garder_les_anciennes(carte: String) -> void:
	for id: String in ARMES:
		var avant := KAYKIT + String(ARMES[id][0]) + ".gltf"
		_verifier(Catalogue.obtenir_objet(id)["modele"] == avant, "%s : %s inchangé" % [carte, id])
	_verifier(Catalogue.lister_objets().all(func(o: Dictionary) -> bool: return not String(o["modele"]).begins_with(NOUVELLES)),
		"%s : aucun objet n'a un nouveau modèle" % carte)
	_verifier(Catalogue.lister_capacites().all(func(c: Dictionary) -> bool: return not String(c.get("modele", "")).begins_with(NOUVELLES)),
		"%s : aucune capacité non plus" % carte)
	_donnees.inventaire.ajouter("epee")
	_donnees.equiper("arme", "epee")
	await _images(5)
	var attache := _pilote.get_node("Equipement_arme")
	_verifier(attache.get_child(0).scene_file_path == KAYKIT + "sword_1handed.gltf", "%s : son épée en main" % carte)


func _tenir(id: String, emplacement: String) -> void:
	if not _donnees.inventaire.possede(id):
		_donnees.inventaire.ajouter(id)
	_donnees.equiper(emplacement, id)
	await _images(20)
	var objet := Catalogue.obtenir_objet(id)
	var attache := _pilote.get_node_or_null("Equipement_" + emplacement) as BoneAttachment3D
	var os: String = objet["main"] if emplacement == "arme" else "handslot.l"
	_verifier(attache != null and attache.bone_name == os and attache.get_child(0).scene_file_path == objet["modele"],
		"%s : dans la main (%s)" % [id, os])
	_verifier(attache.global_position.distance_to(_pilote.global_transform * HerosVisible.pose(_pilote, os).origin) < 0.02,
		"%s : au creux de la main que l'on voit" % id)
	_verifier(FileAccess.get_file_as_string(_journal._chemin_fichier).contains("équipé : %s (" % id), "%s : journal, équipé" % id)


# --- Les prises ----------------------------------------------------------------

func _prendre(id: String) -> Node3D:
	_donnees.equiper("arme", id)
	await _images(30)
	return _pilote.get_node("Equipement_arme").get_child(0)


# Une direction du monde, vue du héros : x vers sa gauche, y en haut, z devant lui.
func _vu_de_lui(direction: Vector3) -> Vector3:
	return (_joueur.get_node("Knight") as Node3D).global_basis.orthonormalized().inverse() * direction.normalized()


func _os(nom: String) -> Vector3:
	var corps: Skeleton3D = _pilote.get_node("CopieDesPoses/Corps")
	return corps.global_transform * corps.get_bone_global_pose(corps.find_bone(nom)).origin


func _bas_de(piece: Node3D) -> float:
	var bas := INF
	for point in _points(piece.scene_file_path):
		bas = minf(bas, (piece.global_transform * point).y)
	return bas - _joueur.global_position.y


# Le pire de [param mesure] sur une foulée et demie, en courant.
func _en_courant(mesure: Callable) -> float:
	Input.action_press("avancer")
	await _images(30)
	var pire := INF
	for i in 12:
		await _images(3)
		pire = minf(pire, mesure.call())
	Input.action_release("avancer")
	await _images(30)
	return pire


func _tester_le_baton(id: String) -> void:
	var baton := await _prendre(id)
	var droit := func() -> float: return _vu_de_lui(baton.global_basis.y).y
	_verifier(droit.call() > 0.97, "%s : droit au repos (%.2f)" % [id, droit.call()])
	var cote := _joueur.to_local(baton.global_position)
	_verifier(Vector2(cote.x, cote.z).length() < 0.6, "%s : près du corps (%.2f m)" % [id, Vector2(cote.x, cote.z).length()])
	var bas := _bas_de(baton)
	_verifier(bas > 0.02 and bas < 0.6, "%s : son pied ne touche pas le sol (%.2f m)" % [id, bas])
	_verifier(_vu_de_lui(baton.global_basis.x).z > 0.8, "%s : sa tête regarde devant (%.2f)" % [id, _vu_de_lui(baton.global_basis.x).z])
	var pire := await _en_courant(droit)
	_verifier(pire > 0.9, "%s : droit en courant (%.2f au pire)" % [id, pire])
	_joueur.get_node("CombatJoueur").geste_joue.emit("Spellcast_Shoot", 1.0)
	var devant := 0.0
	for i in 20:
		await _images(2)
		devant = maxf(devant, _vu_de_lui(baton.global_basis.y).z)
	_verifier(devant > 0.6, "%s : pointé devant pour un sort (%.2f)" % [id, devant])
	await _images(90)
	_verifier(droit.call() > 0.97, "%s : de nouveau droit après le sort (%.2f)" % [id, droit.call()])


func _tester_la_hache(id: String) -> void:
	var hache := await _prendre(id)
	var manche := _vu_de_lui(hache.global_basis.y)
	_verifier(manche.y > 0.5 and manche.z > 0.2, "%s : au repos, la tête en haut et devant %s" % [id, manche.snappedf(0.01)])
	var tranchant := _vu_de_lui(-hache.global_basis.x)
	_verifier(tranchant.z > 0.3, "%s : le tranchant vers l'avant %s" % [id, tranchant.snappedf(0.01)])


func _tester_l_arbalete(id: String) -> void:
	var arbalete := await _prendre(id)
	var gauche := func() -> Vector3:  # sa paume gauche, dans les axes de l'arbalète (m)
		var paume := _os("hand.l").lerp(_os("middle_01_l"), 0.8)
		return arbalete.global_transform.orthonormalized().affine_inverse() * paume
	var place: Vector3 = gauche.call()
	_verifier(Vector2(place.x, place.y).length() < 0.12 and place.z > 0.1, "%s : portée à deux mains %s" % [id, place.snappedf(0.01)])
	for allure: String in ["à l'arrêt", "en courant"]:
		if allure == "en courant":
			Input.action_press("avancer")
			await _images(30)
		_joueur.get_node("CombatJoueur").geste_joue.emit("2H_Ranged_Shoot", 0.6)
		await _images(45)
		var fut := _vu_de_lui(arbalete.global_basis.z)
		_verifier(fut.z > 0.95, "%s, en joue %s : droit devant %s" % [id, allure, fut.snappedf(0.01)])
		var crosse := arbalete.global_transform * Vector3(0.0, 0.0, -0.42)
		var loin := crosse.distance_to(_os("upperarm.r"))
		_verifier(loin < 0.2, "%s, en joue %s : la crosse à l'épaule (%.2f m)" % [id, allure, loin])
		place = gauche.call()
		_verifier(absf(place.x) < 0.08 and place.y < 0.0 and place.z > 0.1,
			"%s, en joue %s : la main gauche soutient le fût %s" % [id, allure, place.snappedf(0.01)])
		Input.action_release("avancer")
		await _images(150)
