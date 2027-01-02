extends "res://scripts/test_horloge_du_monde.gd"
## =============================================================================
## test_lutrin_de_melusine.gd — Après la quête 14, le jeu rouvert, on enchante encore
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lutrin_de_melusine.gd
## L'histoire jouée jusqu'à la fin de la 14 : Mélusine est partie. La partie s'écrit, un autre Godot
## la rouvre, comme un joueur qui revient. D'un clic droit sur son lutrin, par le vrai chemin du
## clic, on enchante une épée pour de bon. Code 1 si échec.

const Histoire := preload("res://scripts/histoire/histoire.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const MOI := "res://scripts/test_lutrin_de_melusine.gd"
const ROUVERTE := "rouverte"
const EPEE := "epee:rare:25"
const OFFRANDE := "epee:commun:3"


func _lancer() -> void:
	root.size = Vector2i(1280, 720)
	_dragons_a_leur_heure = false
	if ROUVERTE in OS.get_cmdline_user_args():
		await _rouvrir()
		await _secondes(1.0)
		await _enchanter("la partie rouverte")
		quit(1 if _echecs > 0 else 0)
		return
	DirAccess.remove_absolute(CHEMIN)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _rouvrir()
	Histoire.ici(current_scene)._commande({"numero": "14"})
	await _secondes(1.0)
	_verifier(not _joueur.histoire.est_mort("melusine"), "au début de la 14, Mélusine est là")
	await _finir_la_14()
	_verifier(_joueur.histoire.est_mort("melusine"), "la 14 finie, elle est partie")
	await _enchanter("sans fermer le jeu")
	await _quitter()
	var sortie: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--fixed-fps", "60", "--audio-driver", "Dummy",
		"--path", ProjectSettings.globalize_path("res://"), "-s", MOI, "--", ROUVERTE], sortie, true)
	for ligne: String in "".join(sortie).split("\n"):
		if "[OK]" in ligne or "[ECHEC]" in ligne or "SCRIPT ERROR" in ligne or ligne.begins_with("--"):
			print(ligne)
	_verifier(code == 0 and "on enchante pour de bon" in "".join(sortie), "un autre Godot a rouvert la partie et enchanté (code %d)" % code)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


func _finir_la_14() -> void:
	var d = Histoire.ici(current_scene).deroulement
	for i in 40:
		if not str(d.quete_en_cours().get("id", "")).begins_with("14"):
			break
		d.finir_etape(str(d.etape_en_cours().get("id", "")))
		await physics_frame
	await _secondes(1.0)


func _enchanter(quand: String) -> void:
	print("\n-- %s --" % quand)
	_joueur.personnage.definir_niveau(25)
	_joueur.personnage.equipement.equiper_objet("arme", EPEE)
	_joueur.inventaire.ajouter(OFFRANDE)
	_joueur.inventaire.gagner_pieces(1000000)
	# Devant le lutrin, côté passage ; la caméra le regarde.
	var lutrin: Node3D = current_scene.get_node("Essais/Enchanteresse/Pupitre")
	_placer(lutrin.global_position + Vector3(0.0, 0.2, 2.2))
	await _secondes(0.3)
	var camera := Camera3D.new()
	current_scene.add_child(camera)
	camera.global_position = lutrin.global_position + Vector3(0.0, 2.2, 2.4)
	camera.look_at(lutrin.global_position + Vector3.UP * 0.8)
	camera.make_current()
	await _secondes(0.1)
	var dialogue: Node = current_scene.get_node("Dialogue")
	var fenetre: Node = current_scene.get_node("Essais/Enchanteresse/Fenetre")
	var sous := ToucheFouiller.sous(dialogue, camera.unproject_position(lutrin.global_position + Vector3.UP * 0.8))
	camera.queue_free()
	_verifier(sous != null and sous.clic_droit() and dialogue.est_ouvert(), "un clic droit sur le lutrin ouvre une fenêtre (%s)" % sous)
	if not dialogue.est_ouvert():
		return
	_verifier("Mélusine" in dialogue.texte.text and dialogue.bouton_accepter.visible, "elle dit « %s », avec le bouton « %s »" % [dialogue.texte.text, dialogue.bouton_accepter.text])
	dialogue.bouton_accepter.pressed.emit()
	await _secondes(0.5)
	_verifier(fenetre.est_ouverte() and not dialogue.est_ouvert(), "les enchantements s'ouvrent, et restent ouverts")
	fenetre.choisir_piece("arme")
	fenetre.choisir_enchantement("soif")
	fenetre.choisir_sacrifice(OFFRANDE)
	fenetre.bouton_enchanter.pressed.emit()
	fenetre.bouton_oui.pressed.emit()
	await _secondes(0.1)
	_verifier(_joueur.personnage.equipement.obtenir("arme") == EPEE + "::soif", "on enchante pour de bon : %s" % _joueur.personnage.equipement.obtenir("arme"))
	fenetre.fermer()
