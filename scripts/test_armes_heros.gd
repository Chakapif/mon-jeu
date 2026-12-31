extends SceneTree
## =============================================================================
## test_armes_heros.gd — Les armes moins cartoon de la carte d'essai
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_armes_heros.gd
## Dans le même sens que celles de KayKit qu'elles remplacent, à une taille réelle, la
## main autour du manche. Le rôdeur porte la hache tête haute, l'arbalète à deux mains et
## la crosse à l'épaule, le bâton debout. La carte de jeu et une carte qui
## hérite de l'essai gardent les anciennes.

const Cartes := preload("res://scripts/cartes.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const ArmeEnMain := preload("res://scripts/arme_en_main.gd")
const NOUVELLES := "res://assets/armes_heros/"
const KAYKIT := "res://assets/kaykit/adventurers/Assets/gltf/"
const TAILLE := 0.7  # "echelle_objets" du rôdeur
const LIGNES := "res://outils/armes/armes.json"
## objet : [ce qu'il remplace, emplacement, longueur sur le rôdeur (m, au moins et au plus)]
const ARMES := {
	"epee": ["sword_1handed", "arme", 0.9, 1.3], "epee_neant": ["sword_1handed", "arme", 0.9, 1.35],
	"hache": ["axe_1handed", "arme", 0.7, 1.0], "hache_neant": ["axe_1handed", "arme", 0.7, 1.0],
	"dague": ["dagger", "arme", 0.35, 0.65], "dague_neant": ["dagger", "arme", 0.35, 0.65],
	"arbalete": ["crossbow_1handed", "arme", 0.7, 1.0], "arbalete_neant": ["crossbow_1handed", "arme", 0.7, 1.0],
	"baton": ["staff", "arme", 1.45, 1.6], "baton_neant": ["staff", "arme", 1.45, 1.6],
	"arc": ["bow_withString", "arme", 1.2, 1.5], "arc_neant": ["bow_withString", "arme", 1.2, 1.5],
	"ecu": ["shield_badge", "bouclier", 1.3, 1.45], "bouclier_rond": ["shield_round", "bouclier", 0.5, 0.75],
}
## Une prise vaut pour un outil (le nom de son nœud) ou pour un modèle (le nom de son fichier).
const OUTILS := ["Pioche", "HacheBucheron"]
## Tenu dans la main gauche, sans poignée : sa place est dans « au_creux » de sa prise.
const LIVRE := "livre_magicien"
## Les armes à deux mains d'Isaure : leur seul modèle est le réaliste, sur toutes les cartes.
const A_DEUX_MAINS := ["epee_deux_mains", "lance", "marteau"]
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
	_verifier_les_lignes()
	_verifier_les_prises()
	for id: String in ARMES:
		if ARMES[id][1] == "bouclier":  # avec un arc, il irait dans le dos
			_donnees.equiper("arme", "epee")
		await _tenir(id, ARMES[id][1])
	_donnees.desequiper("bouclier")
	for suffixe: String in ["", "_neant"]:
		await _tester_la_hache("hache" + suffixe)
		await _tester_la_lame("epee" + suffixe)
		await _tester_la_lame("dague" + suffixe)
		await _tester_l_arbalete("arbalete" + suffixe)
		await _tester_le_baton("baton" + suffixe)
	await _tester_la_pierre()
	for id: String in ["ecu", "bouclier_rond"]:
		await _tester_le_bouclier(id)
	await _tester_le_livre()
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


# Changer une arme, c'est changer sa ligne : chacune en a une, et son modèle est là.
func _verifier_les_lignes() -> void:
	var lignes := {}
	for ligne: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(LIGNES))["armes"]:
		lignes[ligne["id"]] = ligne
	for fiche: Dictionary in Catalogue.lister_objets() + Catalogue.lister_capacites():
		var chemin := String(fiche.get("modele", ""))
		if not chemin.begins_with(NOUVELLES):
			continue
		var nom := chemin.get_file().get_basename()
		var ligne: Dictionary = lignes.get(nom.trim_suffix("_neant"), {})
		_verifier(FileAccess.file_exists("res://" + String(ligne.get("modele", "-"))), "%s : sa ligne et son modèle de départ" % nom)
		_verifier(not nom.ends_with("_neant") or ligne.get("neant", true), "%s : sa ligne fait aussi celle du Néant" % nom)


# Une faute dans un nom de prise ne se verrait pas : l'arme se tiendrait comme avant.
func _verifier_les_prises() -> void:
	for nom: String in JSON.parse_string(FileAccess.get_file_as_string(HerosVisible.chemin_fiches))["prises"]:
		_verifier(nom in OUTILS or nom == LIVRE or ResourceLoader.exists(NOUVELLES + nom + ".glb"),
			"prise « %s » : un outil, un modèle, ou une arme attendue" % nom)


func _garder_les_anciennes(carte: String) -> void:
	for id: String in ARMES:
		var avant := KAYKIT + String(ARMES[id][0]) + ".gltf"
		_verifier(Catalogue.obtenir_objet(id)["modele"] == avant, "%s : %s inchangé" % [carte, id])
	# L'épée à deux mains, la lance et le marteau n'ont jamais eu d'autre modèle : pas concernés.
	_verifier(Catalogue.lister_objets().all(func(o: Dictionary) -> bool:
		return String(o["id"]) in A_DEUX_MAINS or not String(o["modele"]).begins_with(NOUVELLES)),
		"%s : aucun objet n'a un nouveau modèle" % carte)
	_verifier(Catalogue.lister_capacites().all(func(c: Dictionary) -> bool: return not String(c.get("modele", "")).begins_with(NOUVELLES)),
		"%s : aucune capacité non plus" % carte)
	_donnees.inventaire.ajouter("epee")
	_donnees.inventaire.ajouter("baton")
	_donnees.equiper("arme", "epee")
	await _images(5)
	var attache := _pilote.get_node("Equipement_arme")
	_verifier(attache.get_child(0).scene_file_path == KAYKIT + "sword_1handed.gltf", "%s : son épée en main" % carte)
	var ancien := await _prendre("baton")
	_verifier(ancien.get_node_or_null("PierreDuBaton") == null, "%s : l'ancien bâton, sans lueur" % carte)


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
	_verifier(FileAccess.get_file_as_string(_journal._chemin_fichier).contains("équipé : %s" % id), "%s : journal, équipé" % id)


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


func _tester_la_hache(id: String) -> void:
	var hache := await _prendre(id)
	var manche := _vu_de_lui(hache.global_basis.y)
	_verifier(manche.y > 0.5 and manche.z > 0.2, "%s : au repos, la tête en haut et devant %s" % [id, manche.snappedf(0.01)])
	var tranchant := _vu_de_lui(-hache.global_basis.x)
	_verifier(tranchant.z > 0.3, "%s : le tranchant vers l'avant %s" % [id, tranchant.snappedf(0.01)])


func _tester_la_lame(id: String) -> void:
	var lame := await _prendre(id)
	var pointe := _vu_de_lui(lame.global_basis.y)
	_verifier(pointe.y < -0.3 and pointe.z > 0.5, "%s : au repos, la pointe vers le bas et l'avant %s" % [id, pointe.snappedf(0.01)])


func _tester_le_baton(id: String) -> void:
	var baton := await _prendre(id)
	var bois := _vu_de_lui(baton.global_basis.y)
	_verifier(bois.y > 0.9, "%s : debout au repos, la tête en haut %s" % [id, bois.snappedf(0.01)])


# La pierre bleue luit, et plus fort pendant un sort. Une seule petite lampe, sans ombre.
func _tester_la_pierre() -> void:
	var baton := await _prendre("baton")
	var pierre := baton.get_node_or_null("PierreDuBaton")
	_verifier(pierre != null and not pierre._matieres.is_empty(), "la pierre du bâton luit")
	if pierre == null:
		return
	var lampes := baton.find_children("*", "Light3D", true, false)
	_verifier(lampes.size() == 1 and not lampes[0].shadow_enabled and lampes[0].distance_fade_enabled,
		"une seule lampe, sans ombre, éteinte au loin")
	var fumees := baton.find_children("*", "CPUParticles3D", true, false)
	_verifier(fumees.size() == 1 and fumees[0].emitting and not fumees[0].local_coords,
		"une seule fumée, qui traîne derrière le bâton")
	_verifier(baton.find_children("*", "GPUParticles3D", true, false).is_empty(), "ni grains ni paillettes")
	if fumees.size() != 1:
		return
	var fumee: CPUParticles3D = fumees[0]
	_verifier(fumee.global_basis.y.dot(Vector3.UP) > 0.99, "la fumée monte droit, en main")
	var calme: float = lampes[0].light_energy
	var voile: float = fumee.material_override.albedo_color.a
	var tourne := fumee.tangential_accel_max
	_verifier(fumee.material_override.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED, "elle prend la lumière, elle n'en fait pas")
	_joueur.get_node("CombatJoueur").geste_joue.emit("Spellcast_Raise", 1.2)
	await _images(35)
	_verifier(pierre.eveil() > 0.8 and lampes[0].light_energy > 1.5 * calme,
		"elle s'éveille au sort (%.2f, puis %.2f)" % [calme, lampes[0].light_energy])
	_verifier(fumee.material_override.albedo_color.a > voile and fumee.tangential_accel_max > 1.5 * tourne,
		"la fumée s'épaissit et tourne plus vite pendant le sort")
	await _images(150)
	_verifier(pierre.eveil() == 0.0, "puis se calme")
	# Son coût, à chaque image : la pierre, sa lampe et sa fumée.
	var debut := Time.get_ticks_usec()
	for i in 600:
		pierre._process(1.0 / 60.0)
	var cout := float(Time.get_ticks_usec() - debut) / 600.0
	print("  coût du script de la pierre : %.1f µs par image, %d bouffées de fumée, une lampe sans ombre" % [cout, fumee.amount])
	_verifier(cout < 60.0, "elle coûte peu (%.1f µs par image)" % cout)
	var butin: Node = current_scene.get_children().filter(func(n: Node) -> bool:
		return n.get_script() == preload("res://scripts/butin_joueur.gd"))[0]
	butin.ranger_dans_le_dos(true)
	await _images(10)
	var au_dos := _joueur.find_child("PierreDuBaton", true, false) as Node3D
	var sienne: CPUParticles3D = au_dos.find_children("*", "CPUParticles3D", true, false)[0] if au_dos != null else null
	_verifier(sienne != null and sienne.global_basis.y.dot(Vector3.UP) > 0.99, "au dos, elle fume encore, droit")
	butin.ranger_dans_le_dos(false)
	await _images(10)


# Droit au bras, pointe en bas ; en garde, devant le buste et tourné vers l'ennemi.
func _tester_le_bouclier(id: String) -> void:
	_donnees.equiper("arme", "epee")
	_donnees.equiper("bouclier", id)
	await _images(40)
	var bouclier: Node3D = _pilote.get_node("Equipement_bouclier").get_child(0)
	_verifier(_vu_de_lui(bouclier.global_basis.y).y > 0.9, "%s : droit au repos (%.2f)" % [id, _vu_de_lui(bouclier.global_basis.y).y])
	_joueur.get_node("CombatJoueur")._recharges.clear()
	_verifier(_joueur.get_node("CombatJoueur").lancer("blocage"), "%s : il pare" % id)
	await _images(30)
	var face := _vu_de_lui(bouclier.global_basis.z)
	var place := (_joueur.get_node("Knight") as Node3D).global_transform.orthonormalized().affine_inverse() * bouclier.global_position
	_verifier(_vu_de_lui(bouclier.global_basis.y).y > 0.9 and face.z > 0.9, "%s : en garde, droit et de face %s" % [id, face.snappedf(0.01)])
	_verifier(place.z > 0.3 and absf(place.x) < 0.3, "%s : en garde, devant le buste %s" % [id, place.snappedf(0.01)])
	await _images(150)


# Le livre est contre sa cuisse, la paume sur la couverture, et non la main au travers.
func _tester_le_livre() -> void:
	_donnees.equiper("arme", "baton")
	_donnees.inventaire.ajouter(LIVRE)
	_donnees.equiper("bouclier", LIVRE)
	await _images(40)
	var livre: Node3D = _pilote.get_node("Equipement_bouclier").get_child(0)
	_verifier(livre.scene_file_path.get_file() == LIVRE + ".glb", "le livre : %s" % livre.scene_file_path.get_file())
	var boite := _boite(_points(livre.scene_file_path))
	var paume := livre.global_transform.affine_inverse() * _os("hand.l").lerp(_os("middle_01_l"), 0.8)
	_verifier(absf(paume.x) > boite.end.x * 0.7, "le livre : la paume sur la couverture, pas dans les pages %s" % paume.snappedf(0.01))
	_donnees.desequiper("bouclier")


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
