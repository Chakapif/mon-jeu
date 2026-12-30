extends SceneTree
## =============================================================================
## test_boucliers_heros.gd — Les boucliers réalistes de la carte d'essai
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boucliers_heros.gd
## Même sens et taille réelle ; droits au bras, levés devant lui quand il pare ; la même
## armure qu'avant, quelle que soit la qualité. La carte de jeu, Jeanzantest et une carte
## qui hérite de l'essai gardent les anciens.

const Cartes := preload("res://scripts/cartes.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const NOUVELLES := "res://assets/armes_heros/"
const KAYKIT := "res://assets/kaykit/adventurers/Assets/gltf/"
const TAILLE := 0.7  # "echelle_objets" du héros
## bouclier : [ce qu'il remplace, hauteur sur le héros (m, au moins et au plus)]
const BOUCLIERS := {"ecu": ["shield_badge", 1.3, 1.45], "bouclier_rond": ["shield_round", 0.5, 0.75]}
const LEGENDAIRE := ":legendaire:60"

var _nb := 0
var _echecs := 0
var _joueur: CharacterBody3D
var _donnees: Node
var _pilote: Skeleton3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_donnees = root.get_node("Joueur")
	await _ouvrir("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute %s" % [Catalogue.lister_erreurs()])
	_verifier(Catalogue.systeme_actif("armes_realistes"), "système allumé sur la carte d'essai")
	_verifier(Catalogue.obtenir_capacite("blocage")["modele"] == NOUVELLES + "bouclier_rond.glb", "sans bouclier, celui qui apparaît pour parer est réaliste")
	var armures := {}
	_donnees.inventaire.ajouter("epee")
	for id: String in BOUCLIERS:
		_comparer(id)
		armures[id] = [Catalogue.obtenir_objet(id)["armure"], Catalogue.obtenir_objet(id + LEGENDAIRE)["armure"]]
		_donnees.equiper("arme", "epee")
		await _tenir(id, "bouclier")
		await _tester_le_bouclier(id)
		await _tester_le_bouclier(id + LEGENDAIRE)
	Catalogue.forcer_systeme("armes_realistes", false)
	for id: String in BOUCLIERS:
		_verifier(armures[id] == [Catalogue.obtenir_objet(id)["armure"], Catalogue.obtenir_objet(id + LEGENDAIRE)["armure"]], "%s : la même armure %s" % [id, armures[id]])
	Catalogue.revenir_aux_differences()
	for carte: String in ["jeu", "jeanzantest"]:
		await _ouvrir(carte)
		_garder_les_anciens(carte)
	CarteHeritiere.preparer()
	await _ouvrir("essai")
	_garder_les_anciens("carte qui hérite")
	CarteHeritiere.ranger()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _comparer(id: String) -> void:
	for cle: String in [id, id + LEGENDAIRE]:
		_verifier(Catalogue.obtenir_objet(cle).get("modele") == NOUVELLES + id + ".glb", "%s : le modèle choisi" % cle)
	var neuve := _boite(_points(NOUVELLES + id + ".glb"))
	var avant := _boite(_points(KAYKIT + String(BOUCLIERS[id][0]) + ".gltf"))
	_verifier(neuve.size.min_axis_index() == avant.size.min_axis_index(), "%s : à plat dans le même sens qu'avant" % id)
	var haut := neuve.size.y * TAILLE
	_verifier(haut > BOUCLIERS[id][1] and haut < BOUCLIERS[id][2], "%s : une taille réelle (%.2f m)" % [id, haut])


func _garder_les_anciens(carte: String) -> void:
	_verifier(not Catalogue.systeme_actif("armes_realistes"), "%s : système éteint" % carte)
	for id: String in BOUCLIERS:
		_verifier(Catalogue.obtenir_objet(id)["modele"] == KAYKIT + String(BOUCLIERS[id][0]) + ".gltf", "%s : %s inchangé" % [carte, id])
	_verifier(Catalogue.obtenir_capacite("blocage")["modele"] == KAYKIT + "shield_square.gltf", "%s : la parade garde le sien" % carte)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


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


# Une direction du monde, vue du héros : x vers sa gauche, y en haut, z devant lui.
func _vu_de_lui(direction: Vector3) -> Vector3:
	return (_joueur.get_node("Knight") as Node3D).global_basis.orthonormalized().inverse() * direction.normalized()


# Droit au bras, pointe en bas ; en garde, devant le buste et tourné vers l'ennemi.
func _tester_le_bouclier(id: String) -> void:
	_donnees.equiper("arme", "epee")
	if not _donnees.inventaire.possede(id):
		_donnees.inventaire.ajouter(id)
	_donnees.equiper("bouclier", id)
	_verifier(_donnees.personnage.equipement.obtenir("bouclier") == id, "%s : porté" % id)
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
