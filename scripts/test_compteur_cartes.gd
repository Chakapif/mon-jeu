extends SceneTree
## =============================================================================
## test_compteur_cartes.gd — Les cartes gagnées attendent la touche R
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_compteur_cartes.gd
## Sur Jeanzantest : un niveau ne met plus le jeu en pause, le compteur dit combien
## de cartes attendent, R ou un clic les ouvre une par une, Échap rend au combat.
## Celle de Luthien s'ouvre tout de suite. Code de sortie 1 si un test échoue.

const Cartes := preload("res://scripts/cartes.gd")
const Terminal := preload("res://scripts/terminal_test.gd")
const CHEMIN := "user://test_compteur_cartes.json"

var _echecs := 0
var _joueur: Node
var _cartes: Ameliorations
var _ecran: Node
var _compteur: Control


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


func _aller(scene: String) -> void:
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _images(20)


func _sur_jeanzantest() -> void:
	await _aller(Cartes.ACCUEIL)
	await _aller(Cartes.CARTES["jeanzantest"]["scene"])
	_ecran = current_scene.get_node("EcranChoix")
	_compteur = current_scene.get_node_or_null("Hud/Racine/CompteurCartes")


func _taper(touche: Key) -> void:
	for appui: bool in [true, false]:
		var evenement := InputEventKey.new()
		evenement.physical_keycode = touche
		evenement.keycode = touche
		evenement.pressed = appui
		root.push_input(evenement)
	await _images(2)


func _cliquer(point: Vector2) -> void:
	for appui: bool in [true, false]:
		var evenement := InputEventMouseButton.new()
		evenement.button_index = MOUSE_BUTTON_LEFT
		evenement.pressed = appui
		evenement.position = point
		evenement.global_position = point
		root.push_input(evenement)
	await _images(2)


# Le héros a [param combien] cartes de niveau qui l'attendent, et aucune autre.
func _devoir(combien: int) -> void:
	while _ecran.est_ouvert():
		_ecran.refermer()
	_cartes.reinitialiser()
	_joueur.personnage.definir_niveau(1)
	await _images(3)
	_joueur.personnage.gagner_niveaux(combien * int(Catalogue.reglage("niveaux_par_choix")))
	await _images(3)


# Une carte se prend avec les touches, comme en jeu : on lit, puis on tape.
func _prendre(touche := KEY_1) -> void:
	for i in 75:
		await process_frame
	await _taper(touche)


func _texte() -> String:
	return _compteur.texte() if _compteur != null and _compteur.is_visible_in_tree() else ""


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	_cartes = _joueur.ameliorations
	root.size = Vector2i(1280, 720)
	await _sur_jeanzantest()
	_verifier(_compteur != null, "le compteur est dans l'interface")
	if _compteur == null:
		quit(1)
		return
	await _le_compteur()
	await _une_par_une()
	await _echap_garde_les_memes()
	await _le_clic()
	await _ce_qui_l_empeche()
	await _luthien()
	await _le_ralenti()
	await _la_pause_d_un_autre()
	await _fermer_le_jeu()
	await _la_mort()
	await _les_autres_cartes()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _le_compteur() -> void:
	print("\n-- Rien ne s'ouvre tout seul --")
	await _devoir(0)
	_verifier(_texte() == "", "aucune carte : pas de compteur")
	await _taper(KEY_R)
	_verifier(not _ecran.est_ouvert() and not paused, "R sans carte ne fait rien")
	await _devoir(1)
	_verifier(_texte() == "+1 carte" and not _ecran.est_ouvert() and not paused, "une carte gagnée : « %s », le jeu continue" % _texte())
	await _devoir(3)
	_verifier(_texte() == "+3 cartes" and not _ecran.est_ouvert() and not paused, "trois d'un coup : « %s »" % _texte())
	var place := _compteur.get_global_rect()
	var barre: Rect2 = current_scene.get_node("Hud").barre_sorts.get_global_rect()
	_verifier(root.get_visible_rect().encloses(place) and not place.intersects(barre) and barre.position.x - place.end.x < 40.0,
		"juste à gauche des sorts %s" % [place])
	await _images(int(19.0 * 60.0))
	_verifier(not _compteur.bat(), "19 s : il ne bouge pas")
	await _images(int(2.0 * 60.0))
	_verifier(_compteur.bat(), "21 s : il bat")


func _une_par_une() -> void:
	print("\n-- R, une carte, R, une carte, Échap --")
	await _devoir(3)
	await _taper(KEY_R)
	_verifier(_ecran.est_ouvert() and paused and _ecran.cartes_affichees().size() == 3, "R ouvre trois cartes, jeu en pause")
	for i in 12:
		await _taper(KEY_R)
	_verifier(_ecran.est_ouvert() and _cartes.acquises().is_empty() and _cartes.choix_dus() == 3, "R martelé ne prend rien")
	await _prendre()
	_verifier(_cartes.choix_dus() == 2 and paused and _ecran.est_ouvert() and _ecran.titre() == "Encore 2 cartes",
		"une prise : « %s », toujours en pause" % _ecran.titre())
	_verifier(_texte() == "", "le compteur se cache pendant ce temps (« %s »)" % _texte())
	await _taper(KEY_R)
	_verifier(_ecran.cartes_affichees().size() == 3 and _ecran.titre() != "Encore 2 cartes", "R : la suivante")
	await _prendre(KEY_2)
	_verifier(_ecran.titre() == "Encore 1 carte", "« %s »" % _ecran.titre())
	await _taper(KEY_ESCAPE)
	_verifier(not _ecran.est_ouvert() and not paused and _cartes.choix_dus() == 1 and _texte() == "+1 carte",
		"Échap rend au combat, il en reste une : « %s »" % _texte())
	_verifier(not current_scene.get_node("MenuPause").est_ouvert(), "sans ouvrir le menu")
	await _taper(KEY_R)
	await _prendre(KEY_3)
	_verifier(not _ecran.est_ouvert() and not paused and _cartes.choix_dus() == 0 and _texte() == "", "la dernière prise, le combat reprend")


func _echap_garde_les_memes() -> void:
	print("\n-- Refermer sans choisir --")
	await _devoir(2)
	await _taper(KEY_R)
	var avant: Array = _ecran.cartes_affichees().map(func(carte: Dictionary) -> String: return carte["nom"])
	await _taper(KEY_ESCAPE)
	_verifier(not _ecran.est_ouvert() and not paused and _cartes.choix_dus() == 2, "refermé, rien n'est perdu")
	for tour in 5:
		await _taper(KEY_R)
		var apres: Array = _ecran.cartes_affichees().map(func(carte: Dictionary) -> String: return carte["nom"])
		if apres != avant:
			_verifier(false, "tour %d : %s au lieu de %s" % [tour, apres, avant])
			return
		await _taper(KEY_ESCAPE)
	_verifier(true, "les mêmes cartes à chaque fois %s" % [avant])


func _le_clic() -> void:
	print("\n-- À la souris --")
	await _devoir(1)
	await _cliquer(_compteur.get_global_rect().get_center())
	_verifier(_ecran.est_ouvert() and paused, "un clic sur le compteur ouvre aussi")
	await _taper(KEY_ESCAPE)
	await _cliquer(_compteur.get_global_rect().position - Vector2(30, 30))
	_verifier(not _ecran.est_ouvert(), "un clic à côté, non")
	_verifier(_compteur.focus_mode == Control.FOCUS_NONE and _compteur.find_children("*", "Control", true, false).all(
		func(c: Control) -> bool: return c.focus_mode == Control.FOCUS_NONE), "il ne prend jamais le clavier")


func _ce_qui_l_empeche() -> void:
	print("\n-- Pas par-dessus un autre écran --")
	await _devoir(1)
	var hud: Node = current_scene.get_node("Hud")
	hud._basculer_panneau(hud.panneau_sac)
	await _taper(KEY_R)
	_verifier(not _ecran.est_ouvert(), "sac ouvert")
	hud._fermer_tous_les_panneaux()
	current_scene.get_node("Carte").ouvrir()
	await _taper(KEY_R)
	_verifier(not _ecran.est_ouvert(), "grande carte ouverte")
	current_scene.get_node("Carte").fermer()
	var dialogue: Node = current_scene.get_node("Dialogue")
	dialogue.panneau.visible = true
	await _taper(KEY_R)
	_verifier(not _ecran.est_ouvert(), "en pleine discussion")
	dialogue.panneau.visible = false
	var terminaux := root.get_children().filter(func(n: Node) -> bool: return n.get_script() == Terminal)
	_verifier(terminaux.size() == 1, "un terminal")
	await _taper(KEY_ENTER)
	await _taper(KEY_R)
	_verifier(terminaux[0].est_ouvert() and not _ecran.est_ouvert(), "R dans le terminal n'ouvre rien")
	await _taper(KEY_ESCAPE)
	await _taper(KEY_R)
	_verifier(_ecran.est_ouvert(), "tout refermé, R ouvre")
	await _taper(KEY_ESCAPE)


func _luthien() -> void:
	print("\n-- La carte de Luthien s'ouvre tout de suite --")
	await _devoir(0)
	_cartes.offrir_choix()
	await _images(3)
	_verifier(_ecran.est_ouvert() and paused and "cadeau" in _ecran.titre(), "« %s »" % _ecran.titre())
	await _taper(KEY_ESCAPE)
	_verifier(not _ecran.est_ouvert() and _texte() == "+1 carte", "refermée, elle rejoint le compteur : « %s »" % _texte())
	_joueur.personnage.modifier_mana(-1)
	_joueur.ameliorations.change.emit()
	await _images(5)
	_verifier(not _ecran.est_ouvert(), "et ne se rouvre pas toute seule")
	await _devoir(2)
	_cartes.offrir_choix()
	await _images(3)
	_verifier(_ecran.est_ouvert(), "avec deux cartes de niveau en attente aussi")
	await _prendre()
	_verifier(_ecran.titre() == "Encore 2 cartes", "puis « %s »" % _ecran.titre())
	await _taper(KEY_ESCAPE)


func _le_ralenti() -> void:
	print("\n-- L'attente se compte en vrai temps --")
	await _devoir(1)
	Engine.time_scale = 0.2
	await _taper(KEY_R)
	await _prendre()
	Engine.time_scale = 1.0
	_verifier(not _ecran.est_ouvert() and _cartes.acquises().size() == 1, "jeu cinq fois plus lent : une carte se prend après 1,2 s")


func _la_pause_d_un_autre() -> void:
	print("\n-- La pause d'un autre --")
	await _devoir(0)
	paused = true
	_cartes.offrir_choix()
	await _images(3)
	_verifier(_ecran.est_ouvert(), "une carte s'ouvre par-dessus")
	await _prendre()
	_verifier(not _ecran.est_ouvert() and paused, "elle se ferme, l'autre pause reste")
	paused = false


func _fermer_le_jeu() -> void:
	print("\n-- Le jeu fermé avec des cartes en attente --")
	await _devoir(3)
	await _taper(KEY_R)
	var avant: Array = _ecran.cartes_affichees().map(func(carte: Dictionary) -> String: return carte["nom"])
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var chemin: String = sauvegarde.chemin
	sauvegarde.chemin = CHEMIN
	sauvegarde.sauvegarder(Vector3.ZERO, _joueur)
	paused = false
	await _aller(Cartes.ACCUEIL)
	_joueur.reinitialiser()
	sauvegarde.charger(_joueur)
	await _aller(Cartes.CARTES["jeanzantest"]["scene"])
	_ecran = current_scene.get_node("EcranChoix")
	_compteur = current_scene.get_node("Hud/Racine/CompteurCartes")
	_verifier(not _ecran.est_ouvert() and _texte() == "+3 cartes", "au retour, rien ne s'ouvre : « %s »" % _texte())
	await _taper(KEY_R)
	var apres: Array = _ecran.cartes_affichees().map(func(carte: Dictionary) -> String: return carte["nom"])
	_verifier(apres == avant, "R montre les mêmes cartes %s" % [apres])
	await _taper(KEY_ESCAPE)
	sauvegarde.chemin = chemin
	for fichier: String in [CHEMIN, CHEMIN + sauvegarde.SUFFIXE_SECOURS]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(fichier))


func _la_mort() -> void:
	print("\n-- La mort --")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _devoir(2)
	_joueur.personnage.definir_pv(0)
	await _images(3)
	await _taper(KEY_R)
	_verifier(not _ecran.est_ouvert() and _texte() == "", "mort : ni compteur, ni carte")
	_joueur.personnage.restaurer_tout()
	_cartes.reinitialiser()
	_joueur.personnage.definir_niveau(1)
	await _images(3)


func _les_autres_cartes() -> void:
	print("\n-- Les deux autres cartes ne changent pas --")
	for carte: String in ["jeu", "essai"]:
		await _aller(Cartes.ACCUEIL)
		await _aller(Cartes.CARTES[carte]["scene"])
		await _taper(KEY_R)
		_verifier(not current_scene.has_node("Hud/Racine/CompteurCartes") and not paused, "%s : pas de compteur, R ne fait rien" % carte)
