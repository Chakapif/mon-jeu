extends SceneTree
## =============================================================================
## test_quete_en_jeu.gd — La quête de bout en bout, avec la souris et les touches
## =============================================================================
##   godot --headless --path . -s res://scripts/test_quete_en_jeu.gd
##
## Approcher (W), parler (clic droit sur le PNJ), accepter et rendre (clics),
## lire le journal (J), tuer les squelettes (1). Seule triche : la caméra est
## tournée directement vers la destination avant d'avancer ou de viser.

const QUETE := "quete_squelettes"
## Ce que demande la carte de jeu (décision du game designer, #62).
const VOULUS := 3
const AUTRE_SQUELETTE := "user://squelette_de_test.json"
const ACCELERATION := 4  # le jeu tourne 4 fois plus vite, avec le même pas

var _nb_tests := 0
var _nb_echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _pivot: Node3D
var _camera: Camera3D
var _personnage: Personnage
var _quetes: GestionnaireQuetes
var _pnj: Node3D
var _dialogue: CanvasLayer
var _hud: CanvasLayer


class Temoin extends Node:
	var recus: Array[String] = []

	func _unhandled_input(evenement: InputEvent) -> void:
		if evenement is InputEventMouseMotion and evenement.relative != Vector2.ZERO:
			recus.append("mouvement")
		elif evenement is InputEventMouseButton and evenement.button_index == MOUSE_BUTTON_RIGHT:
			recus.append("appui" if evenement.pressed else "relâche")


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== La quête en jeu ===")
	Engine.physics_ticks_per_second = 60 * ACCELERATION
	Engine.max_physics_steps_per_frame = 8 * ACCELERATION
	Engine.time_scale = ACCELERATION
	_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(_scene)
	await _attendre(0.5)
	_joueur = _scene.get_node("Player")
	_pivot = _joueur.get_node("CameraPivot")
	_camera = _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D/Camera3D")
	_pnj = _scene.get_node("Pnjs/Maelle")
	_dialogue = _scene.get_node("Dialogue")
	_hud = _scene.get_node("Hud")
	_personnage = root.get_node("Joueur").personnage
	_quetes = root.get_node("Joueur").quetes

	await _tester_approche()
	await _tester_clic_droit()
	await _tester_refus_puis_acceptation()
	await _tester_chasse()
	await _tester_retour()

	print("Bilan : %d / %d tests réussis" % [_nb_tests - _nb_echecs, _nb_tests])
	quit(1 if _nb_echecs > 0 else 0)


func _tester_approche() -> void:
	_verifier(_pnj.is_in_group("pnj_amicaux") and not _pnj.is_in_group("ennemis")
		and not _pnj.has_method("subir_degats"), "PNJ amical, hors des ennemis, invulnérable")
	_verifier(_pnj.etat_quete() == "a_donner" and _pnj.get_node("Marque").text == "!", "« ! » au départ")
	_verifier(_pnj.lecteur.current_animation == "pnj/Idle_A", "animation de repos")
	_verifier(_distance(_pnj) > 4.0 and _distance(_pnj) < 10.0,
		"à %.1f m du départ" % _distance(_pnj))
	var journal := await _lire_journal("aucune quête")
	_verifier(journal == ["Aucune quête pour le moment."], "journal vide expliqué")

	await _viser(_pnj)
	await _survoler(_point(_pnj))
	_verifier(_dialogue.invite.visible and _dialogue.invite.text == "Maëlle — Clic droit : parler",
		"survol : « %s »" % _dialogue.invite.text)
	await _clic_droit(_point(_pnj))
	_verifier(not _dialogue.est_ouvert() and _dialogue.invite.text == "Trop loin"
		and _distance(_pnj) > 4.0, "clic de loin : « Trop loin », sans dialogue ni déplacement")
	await _attendre(2.0)
	_verifier(await _aller_vers(_pnj, 2.5), "approché avec W : %.1f m" % _distance(_pnj))


func _tester_clic_droit() -> void:
	await _viser(_pnj)
	var sur_elle := _point(_pnj)

	await _clic_droit(sur_elle + Vector2(300.0, 0.0))
	_verifier(not _dialogue.est_ouvert(), "clic à côté : rien")

	var mur := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(6.0, 8.0, 0.2)
	mur.add_child(forme)
	_scene.add_child(mur)
	var vers := _camera.global_position - _pnj.global_position
	mur.global_position = _pnj.global_position + Vector3(vers.x, 0.0, vers.z).normalized() * 1.2
	mur.look_at(_pnj.global_position)
	await _attendre(0.1)
	await _clic_droit(sur_elle)
	_verifier(not _dialogue.est_ouvert(), "derrière un mur : rien")
	mur.free()

	await _appuyer(KEY_J)
	_verifier(_hud.panneau_journal.get_global_rect().has_point(sur_elle), "le journal cache le PNJ")
	await _clic_droit(sur_elle)
	_verifier(not _dialogue.est_ouvert(), "clic droit sur l'interface : ne parle pas au PNJ derrière")
	await _appuyer(KEY_J)

	# Sans fenêtre, Godot ne capture pas la souris : la caméra ne peut pas
	# tourner ici. On vérifie qu'elle reçoit bien tout le geste, grâce à un témoin
	# placé après elle dans l'ordre de réception.
	var temoin := Temoin.new()
	_scene.add_child(temoin)
	_scene.move_child(temoin, 0)
	_bouton_droit(sur_elle, true)
	await process_frame
	_bouger(sur_elle, Vector2(120.0, 0.0))
	await create_timer(0.4, true, false, true).timeout
	_bouton_droit(sur_elle, false)
	await process_frame
	_verifier(not _dialogue.est_ouvert() and temoin.recus == ["appui", "mouvement", "relâche"],
		"maintien avec mouvement : aucun dialogue, la caméra reçoit %s" % [temoin.recus])
	temoin.free()

	_bouton_droit(sur_elle, true)
	await process_frame
	_bouger(sur_elle, Vector2(40.0, 0.0))
	_bouton_droit(sur_elle, false)
	await process_frame
	_verifier(not _dialogue.est_ouvert(), "appui bref mais souris déplacée : aucun dialogue")

	await _viser(_pnj)
	_bouton_droit(_point(_pnj), true)
	await create_timer(0.4, true, false, true).timeout
	_bouton_droit(_point(_pnj), false)
	await process_frame
	_verifier(not _dialogue.est_ouvert(), "maintien immobile : aucun dialogue")

	# Point d'entrée commun : le clic bref désigne aussi un ennemi.
	var cliques: Array = []
	var noter := func(p: Node3D) -> void: cliques.append(p)
	_dialogue.personnage_clique.connect(noter)
	await _viser(_pnj)
	await _clic_droit(_point(_pnj))
	_verifier(cliques == [_pnj], "personnage_clique : le PNJ amical")
	_dialogue.fermer()
	var ennemi: Node3D = _scene.get_node("Ennemis/SqueletteDroite2")
	var poste := ennemi.global_position
	ennemi.set_physics_process(false)  # "process_mode" retirerait son corps
	# À l'opposé du PNJ, pour qu'il ne soit pas devant.
	var oppose := _joueur.global_position - _pnj.global_position
	ennemi.global_position = _joueur.global_position \
		+ Vector3(oppose.x, 0.0, oppose.z).normalized() * 6.0
	await _viser(ennemi)
	cliques.clear()
	await _attendre(0.1)
	await _clic_droit(_point(ennemi))
	_verifier(cliques == [ennemi] and not _dialogue.est_ouvert(),
		"personnage_clique : un ennemi, sans dialogue %s" % [cliques])
	ennemi.global_position = poste
	ennemi.set_physics_process(true)
	_dialogue.personnage_clique.disconnect(noter)


func _tester_refus_puis_acceptation() -> void:
	await _parler()
	var devant: Vector3 = _pnj.modele_racine.global_basis.z
	var vers := (_joueur.global_position - _pnj.global_position).normalized()
	_verifier(_dialogue.est_ouvert() and devant.dot(vers) > 0.95, "clic bref : panneau ouvert, PNJ tourné vers le joueur")
	_verifier(_dialogue.bouton_accepter.visible and _dialogue.bouton_refuser.visible
		and not _dialogue.bouton_rendre.visible, "« %s » [Accepter] [Refuser]" % _dialogue.texte.text)
	var mana := _personnage.obtenir_mana()
	await _cliquer(_dialogue.texte)
	_verifier(_personnage.obtenir_mana() == mana and _dialogue.est_ouvert()
		and _scene.get_node("Player/CombatJoueur")._occupe == 0.0, "clic dans le panneau : pas d'attaque")
	await _appuyer(KEY_ESCAPE)
	_verifier(not _dialogue.est_ouvert(), "Échap ferme")
	for i in 3:
		await _parler()
		await _appuyer(KEY_ESCAPE)
	await _parler()
	_verifier(_dialogue.est_ouvert(), "rouvert après plusieurs ouvertures et fermetures")
	await _cliquer(_dialogue.bouton_refuser)
	_verifier(not _dialogue.est_ouvert() and _quetes.situation(QUETE) == "a_donner"
		and _pnj.etat_quete() == "a_donner", "Refuser : la quête reste proposée")
	await _parler()
	await _cliquer(_dialogue.bouton_accepter)
	_verifier(_quetes.situation(QUETE) == "en_cours" and _pnj.etat_quete() == ""
		and _pnj.get_node("Marque").text == "", "Accepter : en cours, plus de « ! »")
	await _appuyer(KEY_ESCAPE)
	var journal := await _lire_journal("quête acceptée")
	_verifier("Trop de squelettes" in journal and "Donnée par : Maëlle" in journal
		and "Squelettes tués : 0 / 3" in journal and "Récompense : 1 niveau" in journal,
		"journal : quête acceptée")


func _tester_chasse() -> void:
	# Un squelette d'un autre identifiant, de la même famille, compte aussi.
	var entree: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalogue.CHEMIN_PNJS))[0]
	entree["id"] = "test_squelette_mage"
	FileAccess.open(AUTRE_SQUELETTE, FileAccess.WRITE).store_string(JSON.stringify([entree]))
	Catalogue.ajouter_pnjs(AUTRE_SQUELETTE)
	var autre: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	autre.id_pnj = "test_squelette_mage"
	autre.position = Vector3(20.0, 0.0, -5.0)
	_scene.get_node("Ennemis").add_child(autre)

	var reapparu_tue := false
	var identifiants := {}
	var mort_faite := false
	var premier_poste := Vector3.INF  # poste du premier squelette du monde abattu
	while _quetes.progres(QUETE) < VOULUS:
		if _quetes.progres(QUETE) == 1 and not mort_faite:
			mort_faite = true
			_scene.get_node("Player/CombatJoueur").recevoir_degats(100000)
			await _attendre(0.5)
			_verifier(_quetes.progres(QUETE) == 1 and _quetes.situation(QUETE) == "en_cours",
				"mort du joueur : le décompte reste à 1 / 3")
		if _quetes.progres(QUETE) == VOULUS - 1 and _hud.panneau_ouvert == null:
			await _appuyer(KEY_J)
		var cible: Node3D
		var second_tour: bool = _quetes.progres(QUETE) == 2 and premier_poste != Vector3.INF
		if second_tour:
			# Le premier squelette du monde abattu, une fois revenu, une seconde fois.
			cible = await _attendre_retour(premier_poste)
		else:
			cible = await _prochain_squelette()
		if cible == null:
			print("     aucune cible à %d / 3, joueur en %s" % [_quetes.progres(QUETE), _joueur.global_position])
			break
		var avant := _quetes.progres(QUETE)
		var poste := cible.global_position
		var nom_cible := String(cible.name)
		var id_cible: String = cible.id_pnj
		if not await _tuer(cible):
			print("     pas tué : %s en %s, joueur en %s" % [nom_cible,
				cible.global_position if is_instance_valid(cible) else "?", _joueur.global_position])
			break
		if second_tour:
			reapparu_tue = true
		if premier_poste == Vector3.INF and id_cible != "test_squelette_mage":
			premier_poste = poste
		identifiants[id_cible] = true
		print("     %s (%s) tué : %d / 3, niveau %d" % [nom_cible, id_cible,
			_quetes.progres(QUETE), _personnage.obtenir_niveau()])
		if _quetes.progres(QUETE) == avant:
			break
	_verifier(_quetes.progres(QUETE) == VOULUS, "%d squelettes tués au combat" % VOULUS)
	_verifier(reapparu_tue, "dont au moins un réapparu, tué une seconde fois")
	_verifier(identifiants.size() >= 2, "identifiants différents comptés : %s" % [identifiants.keys()])
	_verifier(_personnage.obtenir_niveau() == VOULUS + 1, "niveau après les squelettes : %d" % _personnage.obtenir_niveau())
	var ouvert := _textes_journal()
	print("     journal, objectif atteint : " + " | ".join(ouvert))
	_verifier("Squelettes tués : 3 / 3" in ouvert and "Retourne voir Maëlle." in ouvert,
		"journal resté ouvert, à jour tout seul")
	await _appuyer(KEY_J)
	_verifier(_pnj.etat_quete() == "a_rendre" and _pnj.get_node("Marque").text == "?", "« ? » au-dessus du PNJ")


func _tester_retour() -> void:
	# Les squelettes ne gênent plus le retour.
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.set_physics_process(false)
	await _teleporter(_scene.get_node("SpawnPoint").global_position)
	_verifier(await _aller_vers(_pnj, 2.5), "revenu près du PNJ : %.1f m" % _distance(_pnj))
	var niveau := _personnage.obtenir_niveau()
	await _parler()
	_verifier(_dialogue.bouton_rendre.visible, "« %s » [Rendre la quête]" % _dialogue.texte.text)
	await _cliquer(_dialogue.bouton_rendre)
	_verifier(_personnage.obtenir_niveau() == niveau + 1 and _quetes.nombre_rendues(QUETE) == 1,
		"rendue : niveau %d -> %d" % [niveau, _personnage.obtenir_niveau()])
	await _appuyer(KEY_ESCAPE)
	var journal := await _lire_journal("quête rendue")
	_verifier(journal == ["Terminées", "Trop de squelettes × 1"], "journal : partie « Terminées »")
	_verifier(_pnj.etat_quete() == "a_donner" and _pnj.get_node("Marque").text == "!",
		"répétable : « ! » aussitôt")
	await _parler()
	_verifier(_dialogue.est_ouvert() and not _dialogue.bouton_rendre.visible
		and _dialogue.bouton_accepter.visible and _personnage.obtenir_niveau() == niveau + 1,
		"reparler : « %s », pas de seconde récompense" % _dialogue.texte.text)
	await _cliquer(_dialogue.bouton_accepter)
	_verifier(_quetes.situation(QUETE) == "en_cours" and _quetes.progres(QUETE) == 0, "nouveau cycle : 0 / 3")
	await _cliquer(_dialogue.bouton_fermer)
	_verifier(not _dialogue.est_ouvert(), "Fermer")
	journal = await _lire_journal("deuxième cycle")
	_verifier("Squelettes tués : 0 / 3" in journal and "Trop de squelettes × 1" in journal,
		"journal : quête en cours et une ligne « × 1 »")
	DirAccess.remove_absolute(AUTRE_SQUELETTE)


# --- Gestes du joueur ---------------------------------------------------------

func _touche(code: Key, enfoncee: bool) -> void:
	var evenement := InputEventKey.new()
	evenement.physical_keycode = code
	evenement.keycode = code
	evenement.pressed = enfoncee
	Input.parse_input_event(evenement)


func _appuyer(code: Key) -> void:
	_touche(code, true)
	await process_frame
	_touche(code, false)
	await process_frame
	await process_frame


func _bouger(ou: Vector2, deplacement := Vector2.ZERO) -> void:
	var evenement := InputEventMouseMotion.new()
	evenement.position = ou
	evenement.relative = deplacement
	root.push_input(evenement, true)


func _bouton_droit(ou: Vector2, enfonce: bool) -> void:
	var evenement := InputEventMouseButton.new()
	evenement.button_index = MOUSE_BUTTON_RIGHT
	evenement.position = ou
	evenement.pressed = enfonce
	root.push_input(evenement, true)


func _survoler(ou: Vector2) -> void:
	_bouger(ou)
	await process_frame
	await process_frame


func _clic_droit(ou: Vector2) -> void:
	await _survoler(ou)
	_bouton_droit(ou, true)
	await process_frame
	_bouton_droit(ou, false)
	await process_frame


func _cliquer(cible: Control) -> void:
	await process_frame
	var ou := cible.get_global_rect().get_center()
	await _survoler(ou)
	for enfonce in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_LEFT
		clic.position = ou
		clic.pressed = enfonce
		root.push_input(clic, true)
		await process_frame
	await process_frame


## Tourne le héros et la caméra pour avoir la cible devant soi.
func _viser(cible: Node3D) -> void:
	var vers := cible.global_position - _joueur.global_position
	_pivot.rotation.y = atan2(-vers.x, -vers.z)
	_pivot.aligner_le_heros()
	await _attendre(0.2)
	await process_frame


## Point de l'écran sur le buste de la cible.
func _point(cible: Node3D) -> Vector2:
	return _camera.unproject_position(cible.global_position + Vector3(0.0, 1.2, 0.0))


func _parler() -> void:
	await _viser(_pnj)
	await _clic_droit(_point(_pnj))


## Avance avec W, le héros et la caméra tournés vers la destination.
func _aller_vers(cible: Node3D, distance: float, limite := 60.0) -> bool:
	var ecoule := 0.0
	_touche(KEY_W, true)
	while is_instance_valid(cible) and _distance(cible) > distance and ecoule < limite:
		var vers := cible.global_position - _joueur.global_position
		_pivot.rotation.y = atan2(-vers.x, -vers.z)
		_pivot.aligner_le_heros()
		await physics_frame
		ecoule += 1.0 / 60.0
	_touche(KEY_W, false)
	await physics_frame
	return is_instance_valid(cible) and _distance(cible) <= distance


func _prochain_squelette() -> Node3D:
	for essai in 120:
		var meilleur: Node3D = null
		for ennemi in get_nodes_in_group("ennemis"):
			if ennemi.est_vivant() and (meilleur == null or _distance(ennemi) < _distance(meilleur)):
				meilleur = ennemi
		if meilleur != null:
			return meilleur
		if essai == 0:
			# Ils ne reviennent pas tant qu'on reste près de leur poste.
			await _teleporter(_scene.get_node("SpawnPoint").global_position)
		await _attendre(1.0)  # réapparition
	return null


## Le squelette revenu à [param poste], ou null. Il faut s'en éloigner (10 m)
## pour qu'il revienne, sans aller si loin qu'il ne soit plus chargé.
func _attendre_retour(poste: Vector3) -> Node3D:
	await _teleporter(poste + Vector3(0.0, 0.0, 20.0))
	for essai in 120:
		for ennemi in get_nodes_in_group("ennemis"):
			var ecart: Vector3 = ennemi.global_position - poste
			if ennemi.est_vivant() and Vector2(ecart.x, ecart.z).length() < 3.0:
				return ennemi
		_personnage.restaurer_tout()
		await _attendre(1.0)
	return null


## Les squelettes sont n'importe où et les arbres barrent les lignes droites :
## on arrive à côté par téléportation, puis on frappe comme un joueur. Si un
## décor gêne, on essaie par un autre côté.
func _tuer(cible: Node3D) -> bool:
	for essai in 8:
		if not is_instance_valid(cible) or not cible.est_vivant():
			break
		var cote := Vector3(0.0, 0.0, 2.5).rotated(Vector3.UP, essai * TAU / 8.0)
		await _teleporter(cible.global_position + cote)
		for coup in 8:
			if not is_instance_valid(cible) or not cible.est_vivant():
				break
			await _viser(cible)
			await _aller_vers(cible, 1.4, 2.0)
			_personnage.restaurer_tout()  # ce n'est pas le combat qu'on teste
			await _appuyer(KEY_1)
			await _attendre(0.6)
	return not is_instance_valid(cible) or not cible.est_vivant()


func _teleporter(ou: Vector3) -> void:
	_joueur.global_position = ou + Vector3(0.0, 0.3, 0.0)
	_joueur.velocity = Vector3.ZERO
	await _attendre(0.3)


func _attendre(secondes: float) -> void:
	for i in ceili(secondes * 60):
		await physics_frame


func _distance(cible: Node3D) -> float:
	var vers := cible.global_position - _joueur.global_position
	return Vector2(vers.x, vers.z).length()


# --- Journal ------------------------------------------------------------------

func _textes_journal() -> Array:
	return _hud.liste_quetes.get_children().map(func(e): return e.text)


func _lire_journal(moment: String) -> Array:
	await _appuyer(KEY_J)
	_verifier(_hud.panneau_journal.visible, "J ouvre le journal")
	var textes := _textes_journal()
	print("     journal, %s : %s" % [moment, " | ".join(textes)])
	await _appuyer(KEY_J)
	return textes


func _verifier(condition: bool, intitule: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)
