extends SceneTree
## =============================================================================
## test_elephant_demolit.gd — L'éléphant couche les arbres, et ne s'arrête plus
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_elephant_demolit.gd
## Sur la carte d'essai : un vrai arbre entre lui et le héros, puis une dalle dans le ciel
## avec une caisse, une clôture, et une route qui ne mène nulle part. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Arbres := preload("res://scripts/arbres.gd")
const Calques := preload("res://scripts/calques.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const DecorBrise := preload("res://scripts/decor_brise.gd")
const SYSTEME := "elephant_demolit"
const DALLE := Vector3(0, 300, 0)
const RECUL := 12.0  # m entre l'arbre et lui, au départ


## Aucune route : tout droit.
class SansChemin extends Node:
	func chemin(_de: Vector3, _a: Vector3) -> PackedVector3Array:
		return PackedVector3Array()
	func est_prete() -> bool:
		return false
	func par_un_passage(_route: PackedVector3Array) -> bool:
		return false


## Une route qui s'arrête à ses pieds : rien ne le rapproche.
class BoutDuChemin extends SansChemin:
	func chemin(de: Vector3, _a: Vector3) -> PackedVector3Array:
		return PackedVector3Array([de, de])


var _echecs := 0
var _scene: Node3D
var _joueur: CharacterBody3D
var _elephant: CharacterBody3D
var _bucheron: Node
var _lignes: Array[String] = []
var _stubs: Array[Node] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== L'éléphant détruit le décor ===")
	for carte: String in ["jeu", "jeanzantest"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		_verifier(not Catalogue.systeme_actif(SYSTEME), "carte « %s » : éteint" % carte)
	await _ouvrir()
	_verifier(Catalogue.systeme_actif(SYSTEME) and Catalogue.lister_erreurs().is_empty(), "carte d'essai : allumé, données sans faute")
	var arbre := _un_arbre_a_decouvert()
	_verifier(arbre != null, "un arbre à découvert")
	if arbre != null:
		await _tester_l_arbre(arbre)
		await _tester_eteint(arbre)
	_boite(DALLE + Vector3.DOWN * 0.5, Vector3(90, 1, 90))
	await _tester_ce_qui_se_casse()
	await _tester_une_caisse()
	await _tester_une_cloture()
	await _tester_au_bout_du_chemin()
	for stub in _stubs:
		stub.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(60)
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	_joueur.set_physics_process(false)  # c'est le test qui le place
	root.get_node("Joueur").personnage.invulnerable = true
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	for metier in get_nodes_in_group("metiers"):
		if metier.get("systeme") == "bois":
			_bucheron = metier


# Le sol à peu près plat, et rien de dur de part et d'autre : seul l'arbre est en cause.
func _un_arbre_a_decouvert() -> StaticBody3D:
	for corps: Node in _scene.find_children("Tree*", "StaticBody3D", true, false):
		if not Arbres.est_un_arbre(corps) or not Arbres.est_debout(corps) or corps.global_position.length() < 60.0:
			continue
		var ici: Vector3 = corps.global_position
		var plat := true
		for x: float in [-RECUL - 4.0, -RECUL, -6.0, 6.0, RECUL, 24.0]:
			var sol := _sol(ici + Vector3(x, 0, 0))
			plat = plat and absf(sol - ici.y) < 0.6 and sol > 0.2
		for z: float in [-2.0, 0.0, 2.0]:
			plat = plat and _rayon(ici + Vector3(-RECUL - 4.0, 1.5, z), ici + Vector3(24.0, 1.5, z), Calques.DECOR).is_empty()
		if plat:
			return corps
	return null


func _rayon(de: Vector3, a: Vector3, masque: int) -> Dictionary:
	return _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(de, a, masque, [_joueur.get_rid()]))


func _sol(ici: Vector3) -> float:
	var touche := _rayon(ici + Vector3.UP * 30.0, ici + Vector3.DOWN * 30.0, Calques.DECOR)
	return touche["position"].y if not touche.is_empty() else -100.0


func _poser_l_elephant(ou: Vector3, heros: Vector3, route: Node) -> void:
	if is_instance_valid(_elephant):
		_elephant.free()
	_stubs.append(route)
	_joueur.global_position = heros
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	_elephant = Apparition.creer("elephant_guerre")
	_elephant.position = ou
	_elephant.rotation.y = atan2(heros.x - ou.x, heros.z - ou.z)
	_elephant.set_meta("poste_bulle", true)  # il ne revient pas
	_scene.add_child(_elephant)
	for archer: Node in _elephant.equipage:
		archer.free()
	_elephant.equipage.clear()
	_elephant._navigation = route
	_elephant.distance_abandon = 0.0
	await _images(3)
	_elephant._changer_etat(_elephant.Etat.POURSUITE)


func _face_a(arbre: StaticBody3D) -> void:
	var ici := arbre.global_position
	var la := ici + Vector3(-RECUL, 0, 0)
	var heros := ici + Vector3(22.0, 0, 0)
	await _poser_l_elephant(Vector3(la.x, _sol(la) + 0.2, la.z), Vector3(heros.x, _sol(heros) + 0.05, heros.z), SansChemin.new())


func _tester_l_arbre(arbre: StaticBody3D) -> void:
	print("-- Un arbre sur son passage --")
	var sac: Inventaire = root.get_node("Joueur").inventaire
	var bois := sac.compter("buche")
	await _face_a(arbre)
	var depart := _elephant.global_position
	var couche := await _attendre(func() -> bool: return not Arbres.est_debout(arbre), 20.0)
	_verifier(couche >= 0.0, "il le couche en %.1f s" % couche)
	if couche < 0.0:
		return
	var pivot: Node3D = _bucheron._coupes[arbre]["pivot"]
	await _images(100)
	_verifier(is_instance_valid(pivot) and pivot.global_basis.y.y < 0.75, "l'arbre tombe pour de vrai")
	var passe := await _attendre(func() -> bool: return _elephant.global_position.x > arbre.global_position.x + 1.0, 15.0)
	_verifier(passe >= 0.0, "et il passe, sans s'arrêter devant (%.1f m faits)" % _elephant.global_position.distance_to(depart))
	_verifier(sac.compter("buche") == bois, "aucun bois dans le sac")
	_elephant.process_mode = Node.PROCESS_MODE_DISABLED
	await _attendre(func() -> bool: return not is_instance_valid(pivot), 8.0)
	_verifier(not is_instance_valid(pivot), "le tronc a disparu")
	_elephant.process_mode = Node.PROCESS_MODE_INHERIT
	var petite: Node = Navigation.pour(_elephant)
	await _attendre(func() -> bool: return petite._trous.has(arbre), 6.0)
	_verifier(petite._trous.has(arbre), "les autres ennemis passent là où il était")
	_verifier(_lignes.any(func(l: String) -> bool: return "couché(s) sur son passage" in l), "une ligne au journal")
	_elephant.free()
	_bucheron._coupes[arbre]["reste"] = 0.01
	await _images(10)
	_verifier(Arbres.est_debout(arbre) and not petite._trous.has(arbre), "l'arbre a repoussé, le chemin s'est refermé")


func _tester_eteint(arbre: StaticBody3D) -> void:
	print("-- Système éteint --")
	Catalogue.forcer_systeme(SYSTEME, false)
	await _face_a(arbre)
	await _attendre(func() -> bool: return _elephant.global_position.x > arbre.global_position.x, 15.0)
	_verifier(Arbres.est_debout(arbre) and _elephant.get_node_or_null("Demolisseur") == null, "il traverse l'arbre sans le toucher, comme avant")
	Catalogue.forcer_systeme(SYSTEME, true)


# Le vrai décor de la carte, sans l'éléphant.
func _tester_ce_qui_se_casse() -> void:
	print("-- Ce qui se casse, ce qui tient --")
	var noms := []
	for corps: StaticBody3D in _scene.find_children("*", "StaticBody3D", true, false):
		if not DecorBrise.fiche_de(corps).is_empty():
			noms.append(String(corps.name))
			if corps.collision_layer == 0 or corps.has_meta("calque_d_avant"):
				_verifier(false, "%s a retrouvé ses collisions après le calcul des chemins" % corps.name)
	_verifier("EtalArmes" in noms and "Rock_1_A" in noms and "Charrette" in noms, "étals, charrette, petits rochers : %s" % [noms])
	_verifier(not "MannequinGauche" in noms and not "MannequinDroit" in noms, "les mannequins de Roland, qui frappent, tiennent")
	_verifier(noms.all(func(n: String) -> bool: return not n.begins_with("Rocher") and not n.begins_with("Mur") and not n.begins_with("Donjon")),
		"les gros rochers et le château ne sont pas de ce décor-là")
	var decor: Node = DecorBrise.de(_joueur)
	var etal: StaticBody3D = _scene.find_child("EtalArmes", true, false)
	var isaure: Node3D = _scene.find_child("Isaure", true, false)
	var forme: CollisionShape3D = etal.find_children("*", "CollisionShape3D", true, false)[0]
	_verifier(decor.casser(etal, forme, Vector3.RIGHT) and not decor.casser(etal, forme, Vector3.RIGHT), "l'étal d'armes éclate, une seule fois")
	await _images(3)
	_verifier(not etal.visible and forme.disabled and isaure.is_visible_in_tree(), "il n'est plus là, et sa marchande n'a rien")
	var tas: Array = get_nodes_in_group("debris")
	_verifier(tas.size() == 1 and tas[0].find_children("*", "MeshInstance3D", true, false).size() >= 5
		and tas[0].find_children("*", "CollisionObject3D", true, false).is_empty(), "ses vrais morceaux volent, et n'arrêtent personne")
	await _attendre(func() -> bool: return get_nodes_in_group("debris").is_empty(), 20.0)
	_verifier(get_nodes_in_group("debris").is_empty(), "plus rien par terre")
	var petite: Node = Navigation.pour(_joueur)
	_verifier(petite._trous.has(etal), "les autres ennemis passent à sa place")
	decor._brises[etal]["reste"] = 0.01
	await _images(5)
	_verifier(etal.visible and not forme.disabled and not petite._trous.has(etal), "il est revenu")
	var notees := _lignes.filter(func(l: String) -> bool: return l.begins_with("[elephant] EtalArmes "))
	_verifier(notees.size() >= 2 and notees[0].begins_with("[elephant] EtalArmes brisé, en (") and ": bois, " in notees[0]
		and notees[-1].begins_with("[elephant] EtalArmes est revenu, en ("), "au journal, avec l'endroit et la matière : %s" % [notees])


func _tester_une_caisse() -> void:
	print("-- Une caisse sur son passage --")
	var caisse := _boite(DALLE + Vector3(0, 1, -6), Vector3(2, 2, 2), "CaisseEssai")
	var modele := MeshInstance3D.new()
	modele.mesh = BoxMesh.new()
	modele.mesh.size = Vector3(2, 2, 2)
	caisse.add_child(modele)
	await _poser_l_elephant(DALLE + Vector3(0, 0.1, -22), DALLE + Vector3(0, 0.05, 30), SansChemin.new())
	var fins := []
	_elephant.charge_finie.connect(func(resultat: String, _contre: Node) -> void: fins.append(resultat))
	var decor: Node = DecorBrise.de(_joueur)
	var casse := await _attendre(func() -> bool: return decor.est_brise(caisse), 20.0)
	_verifier(casse >= 0.0, "il la brise en %.1f s" % casse)
	var passe := await _attendre(func() -> bool: return _elephant.global_position.z > DALLE.z - 3.0, 20.0)
	_verifier(passe >= 0.0 and "mur" not in fins, "il passe sans qu'elle l'arrête (charges : %s)" % [fins])
	_verifier(_lignes.any(func(l: String) -> bool: return "CaisseEssai brisé" in l), "une ligne au journal")
	_elephant.free()
	caisse.free()
	decor._brises.clear()
	decor._a_ouvrir.clear()


# Deux pans dans un seul modèle, comme l'arène de la forteresse.
func _tester_une_cloture() -> void:
	print("-- Une clôture, pan par pan --")
	var corps := StaticBody3D.new()
	corps.name = "AreneEssai"
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var planche := BoxMesh.new()
	planche.size = Vector3(4, 1.5, 0.2)
	var formes: Array[CollisionShape3D] = []
	for x: float in [-3.0, 3.0]:
		outil.append_from(planche, 0, Transform3D(Basis.IDENTITY, Vector3(x, 0.75, 0)))
		var forme := CollisionShape3D.new()
		forme.shape = BoxShape3D.new()
		forme.shape.size = planche.size
		forme.position = Vector3(x, 0.75, 0)
		corps.add_child(forme)
		formes.append(forme)
	var modele := MeshInstance3D.new()
	modele.mesh = outil.commit()
	corps.add_child(modele)
	corps.position = DALLE + Vector3(20, 0, 0)
	_scene.add_child(corps)
	await _images(2)
	var entier: Mesh = modele.mesh
	var decor: Node = DecorBrise.de(_joueur)
	decor.casser(corps, formes[0], Vector3.BACK)
	await _images(3)
	_verifier(formes[0].disabled and not formes[1].disabled and corps.visible, "un pan tombe, l'autre tient")
	var tas: Node3D = get_nodes_in_group("debris")[-1]
	await _attendre(func() -> bool: return tas._poses, 10.0)
	var haut := 0.0
	for morceau: Dictionary in tas._corps:
		haut = maxf(haut, morceau["place"].y - DALLE.y)
	_verifier(haut < 1.0, "ses morceaux sont au sol, aucun ne flotte (le plus haut à %.2f m)" % haut)
	var boite := DecorBrise._boite_dessinee(modele.mesh)
	_verifier(boite.position.x > 0.9 and boite.end.x > 4.9, "il n'est plus dans le dessin non plus : %s" % boite)
	decor._brises[formes[0]]["reste"] = 0.01
	await _images(5)
	_verifier(modele.mesh == entier and not formes[0].disabled, "réparée, elle est entière")
	corps.free()


func _tester_au_bout_du_chemin() -> void:
	print("-- Aucun chemin ne mène au héros --")
	var mur := _boite(DALLE + Vector3(0, 3, 4), Vector3(20, 6, 1.5))
	await _images(3)
	await _poser_l_elephant(DALLE + Vector3(0, 0.1, -22), DALLE + Vector3(0, 0.05, 20), BoutDuChemin.new())
	var fins := []
	_elephant.charge_finie.connect(func(resultat: String, contre: Node) -> void: fins.append([resultat, contre]))
	await _images(120)
	_verifier(_elephant.global_position.z > DALLE.z - 19.0, "il avance quand même : %.1f m en 2 s" % (_elephant.global_position.z - DALLE.z + 22.0))
	await _attendre(func() -> bool: return not fins.is_empty(), 25.0)
	_verifier(not fins.is_empty() and fins[0] == ["mur", mur], "ce qui l'arrête, il le charge : %s" % [fins])
	mur.free()
	await _attendre(func() -> bool: return fins.size() > 1, 30.0)
	_verifier(fins.size() > 1, "l'obstacle parti, il reprend et charge le héros : %s" % [fins.slice(1)])
	_elephant.free()


func _boite(centre: Vector3, taille: Vector3, nom := "Boite") -> StaticBody3D:
	var corps := StaticBody3D.new()
	corps.name = nom
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = taille
	corps.add_child(forme)
	corps.position = centre
	_scene.add_child(corps)
	return corps


# Le temps qu'il a fallu, ou -1.
func _attendre(condition: Callable, secondes: float) -> float:
	for i in roundi(secondes * 60.0):
		if condition.call():
			return i / 60.0
		await physics_frame
	return -1.0


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
