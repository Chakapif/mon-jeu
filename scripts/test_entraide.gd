extends SceneTree
## =============================================================================
## test_entraide.gd — Un ennemi blessé fait venir ceux qui sont près de lui
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_entraide.gd
##
## Une vraie flèche tirée de 35 m, sur une plateforme en l'air ; puis les murs du
## château et les postes de la carte d'essai.

const Cartes := preload("res://scripts/cartes.gd")
const Projectile := preload("res://scripts/projectile.gd")
const SOL := Vector3(0.0, 300.0, 0.0)
const GUERRIER := "squelette_guerrier"
const BUSTE := Vector3(0.0, 1.0, 0.0)
const DECOR := 1
const ARBRES := 4

var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _poses: Array = []
var _sans_chemin := SansChemin.new()


## Sur la plateforme, la carte des chemins est celle du sol, 300 m plus bas.
class SansChemin extends Node:
	func chemin(_depart: Vector3, _arrivee: Vector3) -> PackedVector3Array:
		return PackedVector3Array()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Un ennemi blessé appelle ses voisins ===")
	await _ouvrir("jeu")
	await _carte_de_jeu()
	await _ouvrir("essai")
	await _groupe(1, "blessé")
	await _groupe(100000, "tué d'un coup")
	await _pas_de_chaine()
	await _obstacles()
	await _pas_concernes()
	await _regles_gardees()
	await _tireur()
	_chateau()
	_vrais_postes()
	_sans_chemin.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	_poses.clear()  # ils partent avec la carte d'avant
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin:
		await process_frame
	_scene = current_scene
	await _images(5)
	for nom in ["EvenementManche", "Essais/IlesVolantes", "Essais/DragonVolant", "Essais/BossDragon", "Ennemis"]:
		var noeud := _scene.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = _scene.get_node("Player")
	var personnage: Personnage = root.get_node("Joueur").personnage
	personnage.definir_pv_max(1000000)
	personnage.definir_pv(1000000)
	_boite(SOL + Vector3(0.0, -0.5, 30.0), Vector3(60.0, 1.0, 120.0))


func _boite(ou: Vector3, taille: Vector3, calque := DECOR) -> StaticBody3D:
	var corps := StaticBody3D.new()
	corps.collision_layer = calque
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	corps.add_child(forme)
	corps.position = ou
	_scene.add_child(corps)
	return corps


func _poser(ecart: Vector3, id := GUERRIER, scene := "res://scenes/ennemi.tscn") -> Node3D:
	var e: Node3D = load(scene).instantiate()
	e.id_pnj = id
	e.position = SOL + ecart + Vector3.UP * 0.05
	_scene.add_child(e)
	e.reapparition = 0.0
	e._navigation = _sans_chemin
	_poses.append(e)
	return e


## Le joueur au départ de la plateforme, sans aucun ennemi.
func _vider() -> void:
	for e in _poses:
		e.free()
	_poses.clear()
	call_group("projectiles_ennemis", "queue_free")
	_joueur.global_position = SOL + Vector3.UP * 0.1
	_joueur.velocity = Vector3.ZERO
	await _images(5)


## La flèche du jeu (tir_rapide), du joueur jusqu'à ce qu'elle touche.
func _tirer(cible: Node3D, degats := 1) -> void:
	var tir: Dictionary = Catalogue.obtenir_capacite("tir_rapide")
	var fleche := Projectile.new()
	fleche.position = _joueur.global_position + BUSTE
	fleche.direction = (cible.global_position + BUSTE - fleche.position).normalized()
	fleche.vitesse = tir["vitesse_projectile"]
	fleche.portee = tir["portee"]
	fleche.acharnement = tir["acharnement"]
	fleche.degats = degats
	fleche.tireur = _joueur.get_rid()
	var arrivee := [false]
	fleche.touche_ennemi.connect(func() -> void: arrivee[0] = true)
	_scene.add_child(fleche)
	while is_instance_valid(fleche):
		await physics_frame
	_verifier(arrivee[0], "    la flèche touche")


func _au_repos(e: Node3D) -> bool:
	return e.etat == e.Etat.REPOS


func _carte_de_jeu() -> void:
	print("-- Carte de jeu : rien ne change --")
	await _vider()
	var vise := _poser(Vector3(0.0, 0.0, 35.0))
	var voisin := _poser(Vector3(5.0, 0.0, 35.0))
	await _images(5)
	await _tirer(vise)
	await _images(30)
	_verifier(not _au_repos(vise) and _au_repos(voisin), "le voisin à 5 m reste au repos")


func _groupe(degats: int, titre: String) -> void:
	print("-- Tir à 35 m : %s --" % titre)
	await _vider()
	var vise := _poser(Vector3(0.0, 0.0, 35.0))
	var voisin := _poser(Vector3(5.0, 0.0, 35.0))
	var loin := _poser(Vector3(0.0, 0.0, 55.0))
	await _images(30)
	_verifier([vise, voisin, loin].all(_au_repos), "à 35 m, personne ne voit le joueur")
	await _tirer(vise, degats)
	_verifier(vise.est_vivant() == (degats == 1), "le premier est %s" % titre)
	_verifier(voisin.etat == voisin.Etat.POURSUITE, "son voisin à 5 m prend le joueur pour cible")
	_verifier(voisin.get_node_or_null("SigneAlerte") != null, "un signe s'affiche au-dessus de lui")
	_verifier(_au_repos(loin) and loin.get_node_or_null("SigneAlerte") == null, "celui à 20 m ne bouge pas")
	await _images(360)
	var reste := voisin.global_position.distance_to(_joueur.global_position)
	_verifier(reste < 4.0, "6 s plus tard, le voisin est sur le joueur (%.1f m)" % reste)
	_verifier(voisin.get_node_or_null("SigneAlerte") == null, "son signe a disparu")
	_verifier(_au_repos(loin), "celui à 20 m n'a toujours pas bougé")


func _pas_de_chaine() -> void:
	print("-- Pas de réaction en chaîne --")
	await _vider()
	var rang: Array = [0.0, 6.0, 12.0, 18.0].map(func(x: float) -> Node3D: return _poser(Vector3(x, 0.0, 35.0)))
	await _images(5)
	await _tirer(rang[0])
	await _images(10)
	_verifier(not _au_repos(rang[1]) and _au_repos(rang[2]) and _au_repos(rang[3]),
		"quatre en ligne tous les 6 m : seul le deuxième est alerté")
	rang[1].vitesse = 0.0  # sinon il court, et s'éloigne du troisième
	await _tirer(rang[1])
	_verifier(not _au_repos(rang[2]) and _au_repos(rang[3]), "le deuxième, touché à son tour, alerte le troisième")


func _obstacles() -> void:
	print("-- Murs, arbres et hauteur --")
	for cas in [["mur", DECOR, false], ["arbre", ARBRES, true]]:
		await _vider()
		var vise := _poser(Vector3(0.0, 0.0, 35.0))
		var voisin := _poser(Vector3(5.0, 0.0, 35.0))
		var entre := _boite(SOL + Vector3(2.5, 2.0, 35.0), Vector3(0.6, 4.0, 4.0), cas[1])
		await _images(5)
		await _tirer(vise)
		_verifier(_au_repos(voisin) != cas[2], "%s entre les deux : %s" % [cas[0],
			"alerté" if cas[2] else "pas alerté"])
		entre.free()
	# Le bord d'une île, 6 m plus haut : aucun mur entre les deux.
	await _vider()
	var ile := _boite(SOL + Vector3(6.0, 5.5, 35.0), Vector3(6.0, 1.0, 6.0))
	var en_bas := _poser(Vector3(0.0, 0.0, 35.0))
	var en_haut := _poser(Vector3(3.5, 6.0, 35.0))
	await _images(10)
	await _tirer(en_bas)
	_verifier(_au_repos(en_haut) and en_haut.global_position.y > SOL.y + 5.0, "entre le sol et une île : pas alerté")
	ile.free()


func _pas_concernes() -> void:
	print("-- Ceux qui ne sont pas concernés --")
	await _vider()
	var vise := _poser(Vector3(0.0, 0.0, 35.0))
	var cethiel := _poser(Vector3(0.0, 0.0, 41.0), "dragon_boss", "res://scenes/boss.tscn")
	var mannequin := _poser(Vector3(5.0, 0.0, 35.0), "mannequin", "res://scenes/mannequin.tscn")
	await _images(5)
	await _tirer(vise)
	await _images(10)
	_verifier(cethiel.est_neutre() and cethiel.get_node_or_null("SigneAlerte") == null, "Cethiel reste neutre")
	_verifier(_au_repos(mannequin), "le mannequin ne bouge pas")
	_verifier(get_nodes_in_group("ennemis").all(func(e) -> bool:
		return not e.has_method("rejoindre") or e.donnees["attitude"] != "amical"), "aucun PNJ amical parmi les ennemis")
	await _vider()
	var voisin := _poser(Vector3(5.0, 0.0, 35.0))
	cethiel = _poser(Vector3(0.0, 0.0, 35.0), "dragon_boss", "res://scenes/boss.tscn")
	await _images(5)
	cethiel.subir_degats(1)
	_verifier(_au_repos(voisin), "blessée, Cethiel n'appelle pas les squelettes")


func _regles_gardees() -> void:
	print("-- Les règles d'avant restent --")
	await _vider()
	var vise := _poser(Vector3(0.0, 0.0, 35.0))
	var rentre := _poser(Vector3(5.0, 0.0, 50.0))
	await _images(5)
	rentre.global_position = SOL + Vector3(5.0, 0.05, 35.0)
	rentre._changer_etat(rentre.Etat.RETOUR)
	await _tirer(vise)
	_verifier(rentre.etat == rentre.Etat.RETOUR, "celui qui rentre à son poste continue")

	await _vider()
	vise = _poser(Vector3(0.0, 0.0, 35.0))
	var voisin := _poser(Vector3(5.0, 0.0, 35.0))
	await _images(5)
	_joueur.global_position = vise.global_position + Vector3(0.0, 20.0, -3.0)
	vise.subir_degats(1)
	_verifier(_au_repos(voisin), "joueur perché hors d'atteinte : personne n'est appelé")

	await _vider()
	voisin = _poser(Vector3(5.0, 0.0, 35.0))
	vise = _poser(Vector3(0.0, 0.0, 35.0))
	await _images(5)
	voisin.distance_abandon = 12.0
	await _tirer(vise)
	var plus_loin := 0.0
	for i in 1200:
		await physics_frame
		plus_loin = maxf(plus_loin, voisin.global_position.distance_to(voisin.poste))
	_verifier(plus_loin > 12.0 and voisin.global_position.distance_to(voisin.poste) < 6.0,
		"trop loin de son poste, l'alerté y retourne (parti à %.0f m, revenu à %.1f m)" % [
		plus_loin, voisin.global_position.distance_to(voisin.poste)])


func _tireur() -> void:
	print("-- Un arbalétrier alerté --")
	await _vider()
	var vise := _poser(Vector3(0.0, 0.0, 35.0))
	var tireur := _poser(Vector3(5.0, 0.0, 35.0), "squelette_arbaletrier")
	await _images(5)
	await _tirer(vise, 100000)
	await _images(480)
	var distance := tireur.global_position.distance_to(_joueur.global_position)
	_verifier(tireur.etat == tireur.Etat.ATTAQUE and distance > tireur.portee_attaque - 2.0,
		"il s'approche à sa portée et tire de là (%.1f m)" % distance)


## Deux squelettes de part et d'autre d'un vrai mur du château.
func _chateau() -> void:
	print("-- Murs du château --")
	for e in _poses:
		e.free()
	_poses.clear()
	var chateau: Node3D = _scene.get_node("Chateau")
	var essais := 0
	var perces := []
	var a := _poser(Vector3.ZERO)
	a.set_physics_process(false)
	for corps: Node in chateau.find_children("*", "StaticBody3D", true, false):
		for forme: CollisionShape3D in corps.find_children("*", "CollisionShape3D", true, false):
			var boite := forme.shape as BoxShape3D
			# Un pan de mur : assez haut, assez long, au niveau du sol. Éteint : il
			# n'est plus là (l'ancienne entrée du donjon ouvert).
			if boite == null or forme.disabled or boite.size.y < 3.0 or maxf(boite.size.x, boite.size.z) < 4.0:
				continue
			var mince := Vector3.RIGHT if boite.size.x < boite.size.z else Vector3.BACK
			var travers := (forme.global_basis * mince).normalized()
			var demi := minf(boite.size.x, boite.size.z) * 0.5 + 0.8
			var pied := forme.global_position - Vector3.UP * boite.size.y * 0.5
			if absf(travers.y) > 0.1 or demi > 3.5:
				continue
			essais += 1
			a.global_position = pied + travers * demi
			if a._se_fait_entendre(pied - travers * demi):
				perces.append("%s %s" % [corps.name, pied.snapped(Vector3.ONE * 0.1)])
	_verifier(essais >= 4 and perces.is_empty(), "%d pans de mur : aucun appel ne passe %s" % [essais, perces])


## Les groupes de la carte d'essai s'entendent : ni bosse ni rocher ne les coupe.
func _vrais_postes() -> void:
	print("-- Groupes de la carte --")
	var rayon := Catalogue.reglage("alerte_rayon_m")
	var postes: Array = _scene.get_node("BulleEnnemis").obtenir_postes().map(func(p): return p["position"])
	var a := _poser(Vector3.ZERO)
	a.set_physics_process(false)
	var paires := 0
	var sourds := []
	for i in postes.size():
		for j in range(i + 1, postes.size()):
			if postes[i].distance_to(postes[j]) > rayon:
				continue
			paires += 1
			a.global_position = postes[i]
			if not a._se_fait_entendre(postes[j]):
				sourds.append([postes[i].snapped(Vector3.ONE), postes[j].snapped(Vector3.ONE)])
	_verifier(paires > 20 and sourds.is_empty(), "%d paires de voisins à moins de %.0f m : toutes s'entendent %s" % [
		paires, rayon, sourds])


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
