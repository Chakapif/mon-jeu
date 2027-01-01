extends "res://scripts/test_sac_et_coffre.gd"
## =============================================================================
## test_clic_droit_ouvre.gd — Un clic droit bref ouvre le coffre et les portes
## =============================================================================
##   godot --headless --path . -s res://scripts/test_clic_droit_ouvre.gd
## Une caméra d'essai regarde l'objet de face : le clic passe par le vrai chemin
## (souris, interface, dialogue.gd). Les outils viennent de test_sac_et_coffre.gd.

const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Refus := preload("res://scripts/refus.gd")
const CENTRE := Vector2(640, 360)

var _camera: Camera3D
var _journal := Journal.new()


## Le fichier de partie, sans fichier : la dernière ligne « clic_droit ».
class Journal extends Node:
	var ligne := ""

	func info(categorie: String, message: String) -> void:
		if categorie == "clic_droit":
			ligne = message


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_coffre_manches.cfg"
	_nettoyer()
	root.size = Vector2i(1280, 720)

	await _ouvrir(Cartes.CARTES["essai"])
	_camera = Camera3D.new()
	_scene.add_child(_camera)
	_camera.make_current()
	root.get_node("Debug")._modules["log"] = _journal
	await _tester_coffre_personnel()
	await _tester_voisins()
	await _tester_porte("Tour_Guet")
	await _tester_porte("Donjon")
	await _tester_porte("TourSud")
	await _tester_mort()
	await _tester_sur_la_carte_de_jeu()

	root.get_node("Debug")._modules.erase("log")
	_journal.free()
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils -------------------------------------------------------------------

## Le héros à [param distance] devant l'objet, la caméra derrière lui, l'objet au
## centre de l'écran.
func _devant(objet: Node3D, distance: float, haut := 0.4, recul := 2.0) -> void:
	await _aller(objet.to_global(Vector3(0.0, 0.1, distance)))
	_camera.global_position = objet.to_global(Vector3(0.6, 1.6, recul))
	_camera.look_at(objet.to_global(Vector3(0.0, haut, 0.0)))
	_effacer_messages()
	_effacer_refus()
	await _images()


## La ligne de refus près du héros (refus.gd), "" sans elle.
func _refus() -> String:
	return Refus.texte(_scene)


func _effacer_refus() -> void:
	var ligne := get_first_node_in_group("joueur").get_node_or_null(Refus.NOM) as Label3D
	if ligne != null:
		ligne.hide()


# Tenu [param duree_ms] : des images passent. Bloquer le programme ferait une image
# figée, donc un clic bref (appui.gd, test_clic_bref.gd).
func _clic_droit(duree_ms := 0, mouvement := 0.0) -> void:
	_bouton(CENTRE, true, MOUSE_BUTTON_RIGHT)
	if mouvement > 0.0:
		var geste := InputEventMouseMotion.new()
		geste.relative = Vector2(mouvement, 0.0)
		geste.button_mask = MOUSE_BUTTON_MASK_RIGHT
		_souris(geste, CENTRE)
	if duree_ms > 0:
		await create_timer(duree_ms / 1000.0).timeout
	_bouton(CENTRE, false, MOUSE_BUTTON_RIGHT)
	await _images()


func _curseur() -> String:
	return _scene.get_node("Curseur").forme_pour(CENTRE)


# Pour un échec du curseur : sa forme, ce qui est visé, et l'objet sous le centre.
func _sous() -> String:
	var butin := _scene.get_node("ButinJoueur")
	var objet: Node3D = ToucheFouiller.sous(butin, CENTRE)
	return " (curseur « %s », visé : %s, objet : %s, à portée : %s, en combat : %s)" % [_curseur(),
		butin.sous_le_curseur(CENTRE), objet.name if objet != null else "aucun",
		objet.a_portee() if objet != null else false, _scene.get_node("Player/Regeneration").en_combat()]


# --- Les cas ------------------------------------------------------------------

func _tester_coffre_personnel() -> void:
	print("\n-- Le coffre personnel --")
	await _devant(_coffre, 2.5)
	_verifier(not _fenetre.est_ouverte(), "à portée, fermé")
	_verifier(_curseur() == "fouille", "le curseur devient une main ouverte, comme sur un coffre à butin%s" % _sous())
	await _clic_droit(500)
	_verifier(not _fenetre.est_ouverte(), "clic droit tenu : rien ne s'ouvre")
	await _devant(_coffre, 2.5)
	await _clic_droit(0, 40.0)
	_verifier(not _fenetre.est_ouverte(), "clic droit qui tourne la vue : rien ne s'ouvre")
	await _devant(_coffre, 2.5)
	await _clic_droit()
	_verifier(_fenetre.est_ouverte(), "clic droit bref : il s'ouvre")
	_verifier(_journal.ligne.begins_with("CoffrePersonnel#") and _journal.ligne.ends_with(" : utilisé"),
		"fichier de partie : « %s »" % _journal.ligne)
	await _touche(KEY_F)
	_verifier(not _fenetre.est_ouverte(), "F le referme")
	_clic_droit()
	await _clic_droit()
	_verifier(_fenetre.est_ouverte(), "double clic : il reste ouvert")

	_joueur.inventaire.vider()
	_auto.coffre.vider()
	_joueur.inventaire.ajouter("epee:rare")
	await _images()
	await _clic(_fenetre.grille_sac.get_child(0), MOUSE_BUTTON_RIGHT)
	_verifier(_auto.coffre.compter("epee:rare") == 1 and not _joueur.inventaire.possede("epee:rare"),
		"dans la fenêtre, le clic droit envoie toujours l'objet de l'autre côté")
	await _touche(KEY_ESCAPE)
	_verifier(not _fenetre.est_ouverte(), "Échap le ferme")

	await _devant(_coffre, 7.0)
	_verifier(_curseur() == "normal", "trop loin : curseur ordinaire")
	await _clic_droit()
	_verifier(not _fenetre.est_ouverte() and _refus() == "Trop loin" and _journal.ligne.contains(" : trop loin, à "),
		"trop loin : « %s », et dans le fichier de partie : « %s »" % [_refus(), _journal.ligne])


func _tester_voisins() -> void:
	print("\n-- Ce qui est à côté --")
	var ennemi: Node3D = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.est_vivant() and e.donnees["famille"] == "squelette")[0]
	var place := ennemi.global_position
	ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	await _devant(_coffre, 2.5, 0.4, 4.0)
	ennemi.global_position = _coffre.to_global(Vector3(0.12, 0.0, 0.8))  # sur la ligne de vue
	await _images()
	_verifier(_curseur() == "ennemi", "un ennemi devant le coffre : le curseur montre l'épée")
	await _clic_droit()
	_verifier(not _fenetre.est_ouverte(), "et le clic est pour lui")
	ennemi.global_position = place

	# Un coffre à butin trop loin du héros, mais voisin à l'écran.
	var butin: Node3D = get_nodes_in_group("coffres")[0]
	place = butin.global_position
	await _devant(_coffre, 5.0)
	butin.global_position = _coffre.to_global(Vector3(-0.5, 0.0, -2.5))
	await _images()
	_verifier(not butin.butin.is_empty() and not _scene.get_node("ButinJoueur").a_portee(butin), "un coffre à butin derrière, hors de portée")
	await _clic_droit()
	_verifier(_fenetre.est_ouverte() and _messages() == "", "le coffre personnel s'ouvre, sans « Trop loin pour fouiller » (%s)" % _messages())
	butin.global_position = place
	_fenetre.fermer()

	_camera.global_position = _coffre.to_global(Vector3(0.0, 1.5, -20.0))  # dehors, derrière le mur du fond
	_camera.look_at(_coffre.global_position)
	await _images()  # le clic part de là où la caméra est rendue
	_journal.ligne = ""
	await _clic_droit()
	# Pas les messages : un corps ou un coffre à butin voisin peut dire le sien.
	_verifier(not _fenetre.est_ouverte() and _journal.ligne == "", "à travers un mur : rien")


func _tester_porte(batiment: String) -> void:
	print("\n-- La porte : %s --" % batiment)
	var porte: Node3D = _scene.find_child(batiment + "*", true, false).find_child("PorteBattante", true, false)
	if porte.ouverte:  # celle du donjon l'est au départ
		await _devant(porte, 2.2)
		porte.basculer()
		await _fin_du_mouvement(porte)
	await _devant(porte, 2.2, 1.2, 4.0)
	_verifier(not porte.ouverte and _curseur() == "fouille", "fermée, la main ouverte dessus%s" % _sous())
	await _clic_droit(0, 40.0)
	_verifier(not porte.ouverte, "tourner la vue ne l'ouvre pas")
	await _devant(porte, 2.2, 1.2, 4.0)
	await _clic_droit()
	_verifier(porte.ouverte, "clic droit bref : elle s'ouvre")
	await _fin_du_mouvement(porte)
	# Celle du donjon se replie contre le mur : on ne voit le battant que du dedans.
	var battant: Node3D = porte._battants[0].get_child(0)
	if porte.deux_battants:
		_camera.global_position = porte.to_global(Vector3(0.0, 1.6, -4.0))
	_camera.look_at(battant.to_global(battant.mesh.get_aabb().get_center()))
	await _images()
	await _clic_droit()
	_verifier(not porte.ouverte, "clic droit sur le battant ouvert : elle se referme")
	await _fin_du_mouvement(porte)
	await _devant(porte, 6.0, 1.2, 4.0)
	_verifier(_curseur() == "normal", "trop loin : curseur ordinaire")
	await _clic_droit()
	_verifier(not porte.ouverte and _refus() == "Trop loin", "trop loin : « %s », au journal : « %s »" % [_refus(), _journal.ligne])


func _fin_du_mouvement(porte: Node3D) -> void:
	while porte._mouvement.is_running():
		await process_frame
	for i in 3:
		await physics_frame


func _tester_mort() -> void:
	print("\n-- Mort --")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _devant(_coffre, 2.5)
	_joueur.personnage.definir_pv(0)
	await _clic_droit()
	_verifier(not _fenetre.est_ouverte() and not _messages().contains("Trop loin") and _refus() == "",
		"mort : rien ne s'ouvre, rien n'est dit")
	await _attendre_le_retour()


func _tester_sur_la_carte_de_jeu() -> void:
	print("\n-- La carte de jeu --")
	_auto.fermer_carte()
	_nettoyer()
	await _ouvrir(Cartes.CARTES["jeu"])
	_verifier(get_nodes_in_group(ToucheFouiller.GROUPE).is_empty(), "rien de nouveau au clic droit")
	_auto.actif = false
