extends SceneTree
## =============================================================================
## test_chute_des_ennemis.gd — Un ennemi qui tombe de haut (« chute_ennemis »)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_chute_des_ennemis.gd
##
## Éteint sur nos cartes : rien ne change. Allumé, avec la règle voulue pour
## Jeanzantest (issue 347) : blessé, ou tué. Mort, il compte comme tué par le joueur
## et son butin est à portée, même poussé hors de la carte.

const Cartes := preload("res://scripts/cartes.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const DegatsDeChute := preload("res://scripts/degats_de_chute.gd")
const SCENE_ENNEMI := preload("res://scenes/ennemi.tscn")
const DALLE := Vector3(0.0, 100.0, 0.0)
const DEHORS := Vector3(3000.0, 0.0, 3000.0)
const REGLE := {"chute_degats_par_m": 0.0, "chute_pv_part_par_m": 0.08, "chute_sans_danger_m": 10.0, "chute_sans_danger_comptee": 0.0}


## Le journal de partie, gardé en mémoire.
class FauxJournal extends Node:
	var lignes: Array[String] = []

	func info(categorie: String, message: String) -> void:
		lignes.append("[%s] %s" % [categorie, message])


var _echecs := 0
var _scene: Node
var _corps: CharacterBody3D
var _perso: Personnage
var _journal := FauxJournal.new()
var _fini_avant := 0


func _initialize() -> void:
	_fini_avant = Time.get_ticks_msec() + 420000
	process_frame.connect(_surveiller)
	_lancer.call_deferred()


# Une erreur de script arrête le déroulé sans quitter : on ne l'attend pas.
func _surveiller() -> void:
	if Time.get_ticks_msec() > _fini_avant:
		_fini_avant += 1000000
		_verifier(false, "test figé")
		quit(1)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _lancer() -> void:
	print("=== Chute des ennemis ===")
	_perso = root.get_node("Joueur").personnage
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal
	await _ouvrir("essai")

	print("-- Éteint --")
	_verifier(Catalogue.reglage("chute_ennemis") == 0.0, "carte d'essai : éteint")
	_verifier(await _perte_en_tombant(40.0) == 0, "40 m : rien, comme avant")
	await _troisieme_sortie()

	print("-- Allumé --")
	Catalogue._reglages["chute_ennemis"] = 1.0
	await _comme_le_heros()
	for cle: String in REGLE:
		Catalogue._reglages[cle] = REGLE[cle]
	_verifier(await _perte_en_tombant(9.8) == 0, "règle de Jeanzantest, 9,8 m : rien")
	await _blesse()
	await _tue()
	await _pousse_dans_le_vide()
	await _hors_de_la_carte()
	await _sans_mal()

	print("-- Carte de jeu --")
	_scene.free()
	await _ouvrir("jeu")
	_verifier(Catalogue.reglage("chute_ennemis") == 0.0, "carte de jeu : éteint")

	root.get_node("Debug")._modules.clear()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	_scene = load(Cartes.CARTES[carte]["scene"]).instantiate()
	for nom: String in ["EvenementManche", "BulleEnnemis", "Ennemis"]:
		var noeud := _scene.find_child(nom, true, false)
		if noeud != null:
			noeud.free()
	root.add_child(_scene)
	current_scene = _scene
	_corps = _scene.get_node("Player")
	for dragon in get_nodes_in_group("dragon_attaques"):
		dragon.reglages["actives"] = false
	_bloc(DALLE + Vector3.DOWN, Vector3(120.0, 2.0, 120.0))
	_poser_le_heros(DALLE + Vector3.UP * 0.05)
	_perso.invulnerable = true
	# Toujours un butin, pour savoir s'il est à portée.
	Catalogue.reglages_butin()["categories"] = [{"categorie": "pieces", "poids": 1}]
	await _images(60)


func _bloc(ou: Vector3, taille: Vector3) -> StaticBody3D:
	var bloc := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = taille
	bloc.add_child(forme)
	_scene.add_child(bloc)
	bloc.global_position = ou
	return bloc


func _poser_le_heros(ou: Vector3) -> void:
	_corps.get_node("VolPlane").arreter()
	_corps.global_position = ou
	_corps.velocity = Vector3.ZERO
	_corps.reset_physics_interpolation()


# Réveillé : endormi, un ennemi ne tombe pas (ennemi.gd). Plus lent que tout : il
# tombe droit.
func _creer(ou: Vector3) -> CharacterBody3D:
	var ennemi := SCENE_ENNEMI.instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	ennemi.position = ou
	ennemi.set_meta("poste_bulle", true)  # pas de réapparition
	_scene.add_child(ennemi)
	ennemi.vitesse = 0.01
	ennemi.distance_abandon = 0.0
	ennemi._changer_etat(ennemi.Etat.POURSUITE)
	return ennemi


func _lacher(hauteur: float) -> CharacterBody3D:
	var ennemi := _creer(DALLE + Vector3(8.0, hauteur, 0.0))
	await _au_sol(ennemi)
	return ennemi


func _au_sol(ennemi: CharacterBody3D) -> void:
	for i in 600:
		await physics_frame
		if not ennemi.est_vivant() or i > 10 and ennemi.is_on_floor():
			break
	await _images(5)


func _perte_en_tombant(hauteur: float) -> int:
	var ennemi := await _lacher(hauteur)
	var perdu: int = ennemi.personnage.obtenir_pv_max() - ennemi.personnage.obtenir_pv()
	ennemi.free()
	return perdu


func _lignes(debut: String) -> Array:
	return _journal.lignes.filter(func(l: String) -> bool: return l.begins_with(debut))


# Ce qu'il fait gagner, et ce qu'il laisse : le héros vient le fouiller.
func _verifier_la_mort(ennemi: CharacterBody3D, avant: Array, cas: String) -> void:
	_verifier(not ennemi.est_vivant(), "%s : mort" % cas)
	_verifier(_gagne() != avant, "%s : compté comme tué par le joueur (niveau et expérience : %s -> %s)" % [cas, avant, _gagne()])
	_poser_le_heros(ennemi.global_position + Vector3(1.0, 0.1, 0.0))
	await _images(30)
	var pieces: int = root.get_node("Joueur").inventaire.pieces
	_verifier(_corps.is_on_floor() and absf(_corps.global_position.y - ennemi.global_position.y) < 1.0,
		"%s : le héros marche jusqu'au corps, en %s" % [cas, ennemi.global_position.snappedf(0.1)])
	var butin: Node = _scene.get_node("ButinJoueur")
	_verifier(butin.fouiller(ennemi) and root.get_node("Joueur").inventaire.pieces > pieces, "%s : son butin est ramassé" % cas)
	_poser_le_heros(DALLE + Vector3.UP * 0.05)
	await _images(10)


func _gagne() -> Array:
	return [_perso.obtenir_niveau(), _perso.obtenir_experience()]


# La règle de la carte d'essai, telle qu'elle y est : rien jusqu'à 10 m, puis 8 % de sa vie
# par mètre. 12 m : 2 m de trop, donc 16 %.
func _comme_le_heros() -> void:
	var ennemi := await _lacher(12.0)
	var pv_max: int = ennemi.personnage.obtenir_pv_max()
	var perdu: int = pv_max - ennemi.personnage.obtenir_pv()
	_verifier(absi(perdu - roundi(pv_max * 0.16)) <= maxi(roundi(pv_max * 0.01), 1),
		"règle de la carte d'essai, 12 m : %d points de vie sur %d (16 %%)" % [perdu, pv_max])
	var heros: int = _perso.obtenir_pv_max()
	_verifier(DegatsDeChute.degats(12.0, heros) == roundi(heros * 0.16),
		"comme le héros : %d points de vie sur %d (16 %%)" % [DegatsDeChute.degats(12.0, heros), heros])
	ennemi.free()


func _blesse() -> void:
	var lignes := _lignes("[chute] ").size()
	var ennemi := await _lacher(15.0)
	var pv_max: int = ennemi.personnage.obtenir_pv_max()
	var perdu: int = pv_max - ennemi.personnage.obtenir_pv()
	_verifier(ennemi.est_vivant() and absi(perdu - roundi(pv_max * 0.40)) <= maxi(roundi(pv_max * 0.01), 1),
		"15 m : %d points de vie sur %d (40 %%), en vie" % [perdu, pv_max])
	var neuves := _lignes("[chute] ").slice(lignes)
	_verifier(neuves.size() == 1 and neuves[0].begins_with("[chute] chute d'un ennemi : squelette_guerrier#")
		and neuves[0].ends_with("de 15 m, %d points de vie, reste %d" % [perdu, pv_max - perdu]), "au journal : %s" % [neuves])
	await _images(60)
	_verifier(pv_max - ennemi.personnage.obtenir_pv() == perdu, "debout ensuite : rien de plus")
	ennemi.free()


func _tue() -> void:
	var avant := _gagne()
	var ennemi := await _lacher(30.0)
	await _verifier_la_mort(ennemi, avant, "30 m")
	ennemi.free()


# Repoussé pour de vrai (controles_ennemi.gd), du haut d'une tour de 30 m.
func _pousse_dans_le_vide() -> void:
	var tour := _bloc(DALLE + Vector3(8.0, 15.0, 0.0), Vector3(4.0, 30.0, 4.0))
	await _images(2)
	var avant := _gagne()
	var ennemi := _creer(DALLE + Vector3(8.0, 30.05, 0.0))
	await _images(30)
	_verifier(ennemi.is_on_floor() and ennemi.global_position.y > DALLE.y + 29.0, "un squelette est debout en haut de la tour")
	_verifier(Controles.de(ennemi).repousser(Vector3.RIGHT, 5.0), "il est repoussé")
	await _images(60 * 4)
	_verifier(ennemi.global_position.y < DALLE.y + 1.0, "il est tombé au pied de la tour, en %s" % ennemi.global_position.snappedf(0.1))
	await _verifier_la_mort(ennemi, avant, "poussé dans le vide")
	ennemi.free()
	tour.free()
	await _images(2)


# Poussé d'un bord, plus rien dessous : il meurt là où il a quitté le sol.
func _hors_de_la_carte() -> void:
	var avant := _gagne()
	var bord := DALLE + Vector3(59.0, 0.05, 0.0)
	var ennemi := _creer(DALLE + Vector3(8.0, 0.05, 0.0))  # son poste est ailleurs
	await _images(10)
	ennemi.global_position = bord
	await _images(60)
	ennemi.global_position = DEHORS
	await _images(60 * 4)
	_verifier(ennemi.global_position.distance_to(bord) < 1.0, "hors de la carte : son corps est au dernier sol touché")
	await _verifier_la_mort(ennemi, avant, "hors de la carte")
	ennemi.free()


# Éteint, il revient deux fois à son poste ; la troisième, il y reste.
func _troisieme_sortie() -> void:
	var avant := _gagne()
	var ennemi := _creer(DALLE + Vector3(8.0, 0.05, 0.0))
	await _images(30)
	for fois in 3:
		_verifier(ennemi.est_vivant(), "sortie n° %d : encore en vie avant" % (fois + 1))
		ennemi.global_position = DEHORS
		ennemi._changer_etat(ennemi.Etat.POURSUITE)
		await _images(60 * 4)
	await _verifier_la_mort(ennemi, avant, "troisième sortie")
	ennemi.free()


func _sans_mal() -> void:
	# Déplacé d'un coup : rapporté par une vague, reposé par un contrôle (PR 302).
	var ennemi := _creer(DALLE + Vector3(8.0, 40.0, 0.0))
	await _images(10)
	ennemi.global_position = DALLE + Vector3(8.0, 1.0, 0.0)
	await _au_sol(ennemi)
	_verifier(ennemi.personnage.obtenir_pv() == ennemi.personnage.obtenir_pv_max(), "déplacé d'un coup : rien")
	ennemi.free()

	# Les boss, comme pour les sorties de la carte.
	var boss: CharacterBody3D = get_first_node_in_group("boss")
	boss.process_mode = Node.PROCESS_MODE_INHERIT
	boss.circuit = PackedVector3Array()
	boss.deplacer_poste(DALLE + Vector3(-30.0, 0.1, 0.0))
	boss.global_position = DALLE + Vector3(-30.0, 30.0, 0.0)
	await _images(60 * 4)
	_verifier(boss.global_position.y < DALLE.y + 3.0 and boss.personnage.obtenir_pv() == boss.personnage.obtenir_pv_max(),
		"Cethiel, 30 m : rien (en %s)" % boss.global_position.snappedf(0.1))
