extends SceneTree
## Tests headless de l'arc et de l'arbalète, sur la carte d'essai :
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_armes_distance.gd

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Butin := preload("res://scripts/butin.gd")
const Explosion := preload("res://scripts/explosion.gd")
const SOL := Vector3(0.0, 300.0, 0.0)  # plateforme d'essai, loin du relief

var _nb := 0
var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _ennemi: CharacterBody3D
var _donnees: Node
var _messages: Array = []
var _poste_reel: Vector3


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	await process_frame
	_donnees = root.get_node("Joueur")
	var auto: Node = root.get_node("Sauvegarde")
	var chemin := "user://test_armes.json"
	for fichier in [chemin, chemin + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	auto.chemin = chemin
	auto.demarrer()
	await _ouvrir("res://scenes/essai.tscn")
	var sac: Inventaire = _donnees.inventaire
	_verifier(sac.compter("arbalete") == 1 and sac.compter("arc") == 1, "arbalète et arc dans le sac")
	_plateforme()
	await _tester_en_main()
	await _tester_portees()
	await _tester_visee()
	await _tester_obstacles()
	await _tester_charge()
	await _tester_changement()
	await _tester_provocation()
	await _tester_sauvegarde()
	await _tester_carte_de_jeu()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _secondes(s: float) -> void:
	await _images(int(s * Engine.physics_ticks_per_second))


func _ouvrir(chemin: String) -> void:
	_scene = load(chemin).instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _images(5)
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	# L'arme qui frappe seule a son test (test_coup_automatique) : ici elle
	# fausserait les comptes.
	var automatique := _combat.get_node_or_null("CoupAutomatique")
	if automatique != null:
		automatique.free()
	_combat.capacite_refusee.connect(func(_c): _messages.append("refus"))
	var nav := Navigation.pour(_scene)
	while not nav.est_prete():
		await _images(10)
	# Un coffre posé sur un point d'essai arrêterait la flèche.
	for coffre in get_nodes_in_group("coffres"):
		coffre.queue_free()
	# Le départ peut être loin d'eux : ils n'existent que près du héros.
	_joueur.global_position = Vector3(0.0, 1.0, 0.0)
	for i in 60:
		if _scene.get_node("Ennemis").get_child_count() > 0:
			break
		await _images(5)
	# Un seul ennemi, immobile : les autres ne doivent pas s'en mêler.
	for noeud in _scene.find_children("*", "", true, false):
		if noeud.is_in_group("postes_ennemis"):
			noeud.process_mode = Node.PROCESS_MODE_DISABLED
	await _images(2)
	_ennemi = _scene.get_node("Ennemis").get_child(0)
	for autre in get_nodes_in_group("ennemis"):
		if autre == _ennemi:
			continue
		if autre.get_parent() == _ennemi.get_parent():
			autre.free()
		else:
			autre.remove_from_group("ennemis")  # le dragon : son script reste
	_ennemi.set_physics_process(false)
	# Ni dragon ni boss : leurs attaques renvoient le joueur au départ.
	for noeud in _scene.find_children("*", "", true, false):
		var script: Script = noeud.get_script()
		if script != null and script.resource_path.get_file().begins_with("dragon"):
			noeud.process_mode = Node.PROCESS_MODE_DISABLED
	_poste_reel = _ennemi.global_position


func _bloc(position: Vector3, taille: Vector3) -> StaticBody3D:
	var corps := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	corps.add_child(forme)
	corps.position = position
	_scene.add_child(corps)
	return corps


func _plateforme() -> void:
	_bloc(SOL + Vector3(0.0, -0.5, 30.0), Vector3(60.0, 1.0, 120.0))


# Joueur au départ de la plateforme, tourné vers +Z ; l'ennemi à [param ecart].
func _placer(ecart: Vector3, cibler := true) -> void:
	get_nodes_in_group("projectiles_joueur").map(func(p): p.free())
	_joueur.global_position = SOL
	_joueur.velocity = Vector3.ZERO
	await _images(3)
	if not _ennemi.est_vivant():  # le tir puissant tue : un neuf pour la suite
		_remplacer_l_ennemi()
	_joueur.cap = 0.0
	_joueur.get_node("Knight").rotation.y = _joueur.decalage_orientation
	_ennemi.global_position = _joueur.global_position + ecart
	_ennemi.personnage.restaurer_tout()
	_donnees.personnage.restaurer_tout()
	_combat._recharges.clear()
	_combat._occupe = 0.0
	_ennemi._acharne = 0.0
	await _images(2)
	var ciblage: Node = _joueur.get_node("Ciblage")
	if cibler:
		ciblage.choisir(_ennemi)
	else:
		ciblage.perdre()
	_messages.clear()


func _remplacer_l_ennemi() -> void:
	var neuf: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	neuf.id_pnj = _ennemi.id_pnj
	neuf.position = _poste_reel
	var parent := _ennemi.get_parent()
	_ennemi.free()
	parent.add_child(neuf)
	neuf.set_physics_process(false)
	_ennemi = neuf


func _perdus() -> int:
	return _ennemi.pv_max - _ennemi.personnage.obtenir_pv()


# Dégâts de la capacité telle que le héros la lance, arme et niveau compris.
func _attendu(id := "tir_rapide") -> int:
	var fiche: Dictionary = _donnees.capacite(id)
	return mini(_donnees.degats_du_sort(int(fiche["degats"]), fiche, _combat.bonus_degats), _ennemi.pv_max)


func _tirer_et_attendre(id := "coup_rapide", duree := 2.5) -> bool:
	var parti: bool = _combat.lancer(id)
	await _secondes(duree)
	return parti


func _noms_de_la_barre() -> Array:
	return _scene.get_node("Hud").fournisseur_donnees.obtenir_sorts().map(func(s): return s.get("nom", ""))


func _os(emplacement: String) -> String:
	var squelette: Node = _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]
	var attache := squelette.get_node_or_null("Equipement_" + emplacement)
	return "" if attache == null else str(attache.bone_name)


# Écart de rotation entre le modèle tenu et le modèle tel qu'il est livré (sur
# main, rien ne le tourne).
func _arme_redressee() -> Vector3:
	var squelette: Node = _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]
	var tenu: Node3D = squelette.get_node("Equipement_arme").get_child(0)
	var livre: Node3D = load(str(Catalogue.obtenir_objet("arbalete")["modele"])).instantiate()
	var ecart := tenu.rotation_degrees - livre.rotation_degrees
	livre.free()
	return tenu.rotation_degrees if ecart.length() > 0.1 else Vector3.ZERO


func _tester_en_main() -> void:
	print("\n-- En main --")
	_donnees.equiper("arme", "arbalete")
	await _images(2)
	_verifier(_os("arme") == "handslot.r", "l'arbalète est en main droite")
	_verifier(_arme_redressee().is_equal_approx(Vector3(0.0, 90.0, 0.0)),
		"carte d'essai : arbalète redressée %s" % [_arme_redressee()])
	_verifier(_noms_de_la_barre().slice(0, 3) == ["Tir puissant", "Lever de bouclier", "Dash"],
		"barre : %s" % [_noms_de_la_barre()])
	_donnees.inventaire.ajouter("bouclier_rond")
	_donnees.equiper("bouclier", "bouclier_rond")
	_donnees.equiper("arme", "arc")
	await _images(2)
	_verifier(_os("arme") == "handslot.l" and _os("bouclier") == "chest", "avec l'arc, le bouclier passe dans le dos")
	_verifier(_donnees.personnage.equipement.obtenir("bouclier") == "bouclier_rond"
		and _combat.reduction_armure() > 0.0, "il protège toujours")
	_donnees.equiper("arme", "arbalete")
	await _images(2)
	_donnees.inventaire.ajouter("epee")
	_donnees.equiper("arme", "epee")
	await _images(2)
	_verifier(_os("bouclier") == "handslot.l", "avec l'épée, le bouclier revient en main")
	_donnees.equiper("arme", "arc")
	await _images(5)
	var animation := _joueur.find_children("*", "AnimationTree", true, false)
	if Catalogue.systeme_actif("animations_vivantes") and not animation.is_empty():
		var arbre: AnimationTree = animation[0]
		var pose: String = arbre.tree_root.get_node("clip_tenue").animation
		_verifier(arbre.active and pose.ends_with("Ranged_Bow_Idle")
			and arbre.get("parameters/tenue/blend_amount") == 1.0, "animations vivantes : l'arc garde sa pose (%s)" % pose)
		await _placer(Vector3(0.0, 0.0, 10.0))
		_combat.lancer("coup_puissant")
		await _images(10)
		var geste: String = arbre.tree_root.get_node("clip_action").animation
		_verifier(geste.ends_with("Ranged_Bow_Release"), "le tir montre le geste de l'arc (%s)" % geste)
		await _secondes(2.5)
		_verifier(arbre.get("parameters/tenue/blend_amount") == 1.0, "après le tir, la pose revient")
	else:
		_verifier(false, "animations vivantes : système ou arbre absent")
	_donnees.equiper("arme", "arbalete")


func _tester_portees() -> void:
	print("\n-- Portée --")
	for arme in ["arbalete", "arc"]:
		_donnees.equiper("arme", arme)
		for distance in [5.0, 39.0, 40.0]:
			await _placer(Vector3(0.0, 0.0, distance))
			await _tirer_et_attendre()
			_verifier(_perdus() == _attendu(), "%s, tir rapide à %.0f m : %d dégâts" % [arme, distance, _perdus()])
		await _placer(Vector3(0.0, 0.0, 41.0))
		var mana: int = _donnees.personnage.obtenir_mana()
		var parti := await _tirer_et_attendre()
		_verifier(not parti and _perdus() == 0 and not _messages.is_empty()
			and _donnees.personnage.obtenir_mana() >= mana
			and _joueur.get_node("Ciblage").cible_actuelle() == _ennemi, "%s, 41 m : « Trop loin », sans coût" % arme)
	await _placer(Vector3(0.0, 0.0, 40.0))
	await _tirer_et_attendre("coup_puissant")
	_verifier(_perdus() == mini(_attendu("tir_puissant"), _ennemi.pv_max), "tir puissant à 40 m : %d dégâts" % _perdus())
	await _placer(Vector3(0.0, 0.0, 41.0), false)
	_verifier(await _tirer_et_attendre() and _perdus() == 0, "41 m sans cible : la flèche s'arrête avant")


func _tester_visee() -> void:
	print("\n-- Visée --")
	await _placer(Vector3(12.0, 0.0, 30.0), false)
	await _tirer_et_attendre()
	_verifier(_perdus() == _attendu(), "sans cible : l'ennemi devant est visé")
	await _placer(Vector3(0.0, 0.0, -10.0), false)
	await _tirer_et_attendre()
	_verifier(_perdus() == 0 and _joueur.get_node("Knight").rotation.y == 0.0, "sans cible, ennemi dans le dos : tout droit")
	await _placer(Vector3(-4.0, 0.0, -8.0))
	await _tirer_et_attendre()
	_verifier(_perdus() == _attendu(), "cible choisie dans le dos : le joueur se retourne")

	for cibler in [true, false]:
		await _placer(Vector3(-4.0, 0.0, 35.0), cibler)
		_combat.lancer("coup_rapide")
		for i in int(2.5 * Engine.physics_ticks_per_second):
			if _perdus() == 0:
				_ennemi.global_position.x += 7.0 / Engine.physics_ticks_per_second
			await physics_frame
		_verifier(_perdus() == _attendu(), "cible qui court (%s) : touchée" % ("choisie" if cibler else "devant"))


func _tester_obstacles() -> void:
	print("\n-- Obstacles --")
	var mur := _bloc(SOL + Vector3(0.0, 2.0, 15.0), Vector3(12.0, 4.0, 1.0))
	await _placer(Vector3(0.0, 0.0, 25.0))
	var lance := await _tirer_et_attendre()
	_verifier(not lance and _perdus() == 0, "mur : « Pas de vue » %s" % [[lance, _perdus(), _messages]])
	await _placer(Vector3(0.0, 0.0, 25.0), false)
	await _tirer_et_attendre()
	_verifier(_perdus() == 0, "mur : la flèche s'y arrête")
	# Un mur levé après le départ arrête aussi une flèche qui suit sa cible.
	mur.position.y -= 50.0
	await _placer(Vector3(0.0, 0.0, 35.0))
	_combat.lancer("coup_rapide")
	await _secondes(0.4)
	mur.position.y += 50.0
	await _secondes(2.0)
	_verifier(_perdus() == 0, "mur levé en vol : la flèche s'y arrête")
	mur.free()

	# Un arbre et le relief, sur le vrai terrain.
	var arbre: Node3D = _scene.get_node("DecorsForest/Tree_01")
	var avant := arbre.global_position + Vector3(-4.0, 1.0, 0.0)
	var apres := arbre.global_position + Vector3(4.0, 1.0, 0.0)
	_verifier(not Explosion.voit(_scene, avant, apres, _ennemi), "un tronc arrête le tir")
	var relief := Explosion.obstacle(_scene, arbre.global_position + Vector3.UP * 30.0,
		arbre.global_position + Vector3.DOWN * 30.0)
	_verifier(not relief.is_empty(), "le relief arrête le tir")


# Réglage éteint dans les données : allumé ici, le temps de l'essai.
func _tester_charge() -> void:
	print("\n-- Tir puissant chargé --")
	_donnees.equiper("arme", "arbalete")
	var puissant := Catalogue.obtenir_capacite("tir_puissant")
	_verifier(int(puissant["charges_requises"]) == 0, "le réglage est éteint")
	puissant["charges_requises"] = 4
	await _placer(Vector3(0.0, 0.0, 10.0))
	_combat._charges = 0
	_verifier(not _combat.lancer("coup_puissant"), "sans charge, refusé")
	for i in 4:
		await _placer(Vector3(0.0, 0.0, 10.0))
		await _tirer_et_attendre("coup_rapide", 1.5)
	await _placer(Vector3(0.0, 0.0, 10.0))
	var charges: int = _combat._charges
	var parti := await _tirer_et_attendre("coup_puissant")
	_verifier(parti and _combat._charges == 0, "après 4 tirs au but, il part (%d charges)" % charges)
	puissant["charges_requises"] = 0


func _tester_changement() -> void:
	print("\n-- Changer d'arme en combat --")
	_donnees.equiper("arme", "arbalete")
	await _placer(Vector3(0.0, 0.0, 2.0))
	_combat.lancer("coup_puissant")
	await _secondes(1.0)
	_donnees.equiper("arme", "epee")
	await _images(2)
	_verifier(_noms_de_la_barre().slice(0, 2) == ["Coup puissant", "Lever de bouclier"], "épée : la mêlée revient")
	_verifier(not _combat.lancer("coup_puissant") and _combat.recharge_restante("coup_puissant") > 0.0,
		"la recharge de la case 1 reste")
	await _placer(Vector3(0.0, 0.0, 1.5))
	_combat.lancer("coup_rapide")
	await _images(3)
	_verifier(get_nodes_in_group("projectiles_joueur").is_empty(), "épée : aucun projectile")
	await _secondes(1.0)
	_verifier(_perdus() == _attendu("coup_rapide"), "épée : le coup porte (%d)" % _perdus())
	await _placer(Vector3(0.0, 0.0, 10.0))
	await _tirer_et_attendre()
	_verifier(_perdus() == 0, "épée : rien à 10 m")


# Deux points du vrai terrain à [param distance] l'un de l'autre, qui se voient.
func _terrain_degage(distance: float) -> Array:
	# La plaine de test_vitesse d'abord, puis autour du poste de l'ennemi.
	for centre in [Vector3(30.0, 0.0, -20.0), Vector3(30.0, 0.0, 0.0), _poste_reel]:
		var depart: Vector3 = _au_sol(centre)
		for i in 36:
			var but := _au_sol(depart + Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 36.0) * distance)
			if absf(but.y - depart.y) < 4.0 \
					and Explosion.voit(_scene, depart + Vector3.UP, but + Vector3.UP, _ennemi) \
					and _chemin_direct(depart, but) and _visible_en_rentrant(depart, but):
				return [depart, but + Vector3.UP * 0.1]
	return []


func _au_sol(point: Vector3) -> Vector3:
	var sol := Explosion.obstacle(_scene, Vector3(point.x, 100.0, point.z),
		Vector3(point.x, -50.0, point.z))
	return point if sol.is_empty() else sol.position


# Le squelette doit pouvoir venir sans détour, dans les deux sens.
func _chemin_direct(depart: Vector3, but: Vector3) -> bool:
	var chemin: PackedVector3Array = Navigation.pour(_scene).chemin(depart, but)
	if chemin.is_empty() or chemin[chemin.size() - 1].distance_to(but) > 2.0:
		return false
	var longueur := 0.0
	for i in range(1, chemin.size()):
		longueur += chemin[i - 1].distance_to(chemin[i])
	return longueur < depart.distance_to(but) * 1.25


# Le poste d'un squelette trop loin de chez lui : il y rentre en tournant le dos.
func _poste_derriere(depart: Vector3, but: Vector3) -> Vector3:
	return depart * 2.0 - but + (depart - but).normalized() * 26.0


# Il contourne les gros rochers en rentrant : un arbre pourrait alors le cacher.
func _visible_en_rentrant(depart: Vector3, but: Vector3) -> bool:
	var chemin: PackedVector3Array = Navigation.pour(_scene).chemin(depart, _poste_derriere(depart, but))
	if chemin.size() < 2:
		return false
	var vers := depart.direction_to(chemin[1])
	return range(1, 13).all(func(metres: int) -> bool:
		return Explosion.voit(_scene, but + Vector3.UP, depart + vers * metres + Vector3.UP, _ennemi))


# Touché de loin, un ennemi qui rentrait se retourne et vient.
func _tester_provocation() -> void:
	print("\n-- Touché de loin --")
	_donnees.equiper("arme", "arbalete")
	var points := _terrain_degage(30.0)
	_verifier(not points.is_empty(), "un terrain dégagé de 30 m")
	if points.is_empty():
		return
	for au_repos in [false, true]:
		await _placer(Vector3(0.0, 0.0, 10.0), false)
		_ennemi.global_position = points[0]
		_joueur.global_position = points[1]
		# Loin de chez lui (il rentre), ou chez lui, au repos.
		_ennemi.poste = points[0] if au_repos else _poste_derriere(points[0], points[1])
		_ennemi._changer_etat(_ennemi.Etat.REPOS)
		_ennemi.set_physics_process(true)
		await _images(10)
		if au_repos:
			_verifier(_ennemi.etat == _ennemi.Etat.REPOS, "à 30 m il ne voit rien")
		else:
			_verifier(_ennemi.etat == _ennemi.Etat.RETOUR, "trop loin de son poste, il rentre")
		var avant := _ennemi.global_position.distance_to(_joueur.global_position)
		_joueur.get_node("Ciblage").choisir(_ennemi)
		_combat.lancer("coup_rapide")
		# La distance part du coup reçu : pendant le vol de la flèche, celui qui
		# rentre s'éloigne encore.
		for i in int(3.0 * Engine.physics_ticks_per_second):
			if _perdus() > 0:
				break
			await physics_frame
		avant = _ennemi.global_position.distance_to(_joueur.global_position)
		await _secondes(3.0)
		var apres := _ennemi.global_position.distance_to(_joueur.global_position)
		_verifier(_perdus() == _attendu() and _ennemi.etat != _ennemi.Etat.RETOUR and apres < avant - 8.0,
			"touché : il poursuit (%.0f m puis %.0f m, état %d, dégâts %d, ennemi %s, joueur %s, départ %s)"
			% [avant, apres, _ennemi.etat, _perdus(), _ennemi.global_position, _joueur.global_position, points])
		_ennemi.set_physics_process(false)


func _tester_sauvegarde() -> void:
	print("\n-- Sauvegarde --")
	_donnees.equiper("arme", "arc")
	_joueur.global_position = SOL
	var auto: Node = root.get_node("Sauvegarde")
	auto.demander_sauvegarde()
	await _secondes(1.0)
	_scene.free()
	_donnees.reinitialiser()
	auto.demarrer()
	await _ouvrir("res://scenes/essai.tscn")
	_verifier(_donnees.personnage.equipement.obtenir("arme") == "arc" and _os("arme") == "handslot.l",
		"relu : l'arc est en main")
	_verifier(_donnees.inventaire.compter("arc") == 0 and _donnees.inventaire.compter("arbalete") == 1,
		"aucune arme donnée en double")
	_verifier(_noms_de_la_barre()[0] == "Tir puissant", "relu : la barre tire")
	_scene.free()
	auto.actif = false


# Système éteint : l'arbalète reste une arme de mêlée et l'arc n'existe pas.
func _tester_carte_de_jeu() -> void:
	print("\n-- Carte de jeu --")
	Catalogue.choisir_reglages("")  # comme l'accueil, avant de repartir à neuf
	_donnees.reinitialiser()
	await _ouvrir("res://scenes/main.tscn")
	_donnees.inventaire.ajouter("arbalete")
	_donnees.equiper("arme", "arbalete")
	await _images(2)
	_verifier(not Catalogue.systeme_actif("armes_a_distance") and _donnees.inventaire.compter("arc") == 0,
		"rien de donné")
	_verifier(_arme_redressee() == Vector3.ZERO, "carte de jeu : arbalète orientée comme sur main")
	_donnees.inventaire.ajouter("bouclier_rond")
	_donnees.equiper("bouclier", "bouclier_rond")
	await _images(2)
	_verifier(_os("bouclier") == "handslot.l", "carte de jeu : le bouclier reste en main")
	_verifier(_noms_de_la_barre()[0] == "Coup rapide"
		and Catalogue.capacite_selon_arme("coup_rapide", "arbalete")["effet"] == "frappe", "l'arbalète frappe")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var arcs := 0
	for i in 3000:
		var stock := Butin.tirer(Catalogue.reglages_marchand()["stock"], rng)
		var butin := Butin.butin_de(Catalogue.obtenir_pnj("squelette_arbaletrier"), rng)
		arcs += int(stock["id"] == "arc") + int(butin["id"] == "arc")
	_verifier(arcs == 0, "ni Gaspard ni le butin ne donnent d'arc")
	_scene.free()
