extends SceneTree
## =============================================================================
## test_decouverte.gd — La découverte guidée, jouée du début à la fin par un pilote
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_decouverte.gd
##   ... -- --photos=<dossier>   avec un écran : des images des fenêtres
##   ... -- --chapitre=<id>      un seul chapitre, même pas encore « pret »
##
## Le pilote ne triche pas sur ce qui compte : il appuie sur les vraies touches, clique les
## vrais boutons et se bat avec les sorts de la barre.

const Cartes := preload("res://scripts/cartes.gd")
const Partie := preload("res://scripts/partie_decouverte.gd")
const Petites := preload("res://scripts/petites_fenetres.gd")
const Immortel := preload("res://scripts/immortel.gd")
const CoupAnnonce := preload("res://scripts/coup_annonce.gd")
const DOSSIER := "user://test_decouverte"
const NORMALE := "user://test_decouverte_normale.json"

var _echecs := 0
var _finies := 0
var _photos := ""
var _seul := ""
var _durees := {}


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--photos="):
			_photos = argument.trim_prefix("--photos=")
		elif argument.begins_with("--chapitre="):
			_seul = argument.trim_prefix("--chapitre=")
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at(DOSSIER):
		DirAccess.remove_absolute(DOSSIER.path_join(fichier))
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_decouverte_normale"):
			DirAccess.remove_absolute("user://" + fichier)


func _d() -> Node:
	return get_first_node_in_group("decouverte")


func _heros() -> CharacterBody3D:
	return get_first_node_in_group("joueur")


func _aller(scene: String) -> void:
	for i in 1200:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene and current_scene.is_node_ready():
			break
	await _images(40)


func _touche(code: Key, duree := 0.05) -> void:
	for presse in [true, false]:
		var evenement := InputEventKey.new()
		evenement.physical_keycode = code
		evenement.keycode = code
		evenement.pressed = presse
		Input.parse_input_event(evenement)
		await create_timer(duree, true).timeout


func _etape() -> String:
	return _d().etape_en_cours()["id"]


# Attend que l'étape [param id] soit derrière. Faux si le temps est passé.
func _attendre_la_fin(id: String, secondes: float, faire := Callable()) -> bool:
	var chapitre: String = _d().chapitre_en_cours()["id"]
	var fin := secondes
	while fin > 0.0:
		if _d().etat_de(chapitre, id) != "":
			return true
		if faire.is_valid():
			await faire.call()
		await create_timer(0.1).timeout
		fin -= 0.1
	return _d().etat_de(chapitre, id) != ""


func _bouton(fenetre: Node, nom: String) -> Button:
	return fenetre.find_child(nom, true, false) as Button


func _cliquer(fenetre: Node, nom: String) -> bool:
	var bouton := _bouton(fenetre, nom)
	if bouton == null or not bouton.is_visible_in_tree():
		return false
	bouton.pressed.emit()
	await _images(3)
	return true


func _photo(nom: String) -> void:
	if _photos == "":
		return
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(_photos.path_join(nom + ".jpg"), 0.9)
	RenderingServer.render_loop_enabled = false


func _lancer() -> void:
	_nettoyer()
	Partie.dossier = DOSSIER
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	if _photos != "":
		RenderingServer.render_loop_enabled = false
	var sauvegarde := root.get_node("Sauvegarde")
	sauvegarde._automatique = true
	sauvegarde._autre_chemin = NORMALE

	await _l_accueil()
	await _la_carte()
	if _seul != "":
		await _un_chapitre(_seul)
	else:
		await _change()
		await _combat()
		await _la_mort()
		await _libre()
		await _la_liste()
		await _reprendre()
		await _ailleurs()
	_nettoyer()
	_verifier(_finies == (3 if _seul != "" else 9), "toutes les parties sont allées au bout (%d)" % _finies)
	print("Durées du pilote, en secondes de jeu : %s" % _durees)
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _l_accueil() -> void:
	print("\n-- L'accueil --")
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	var accueil := current_scene
	accueil.chemin_choix = ""
	var colonne := accueil.find_child("Decouverte", true, false)
	_verifier(colonne != null and colonne.get_node("Bouton").text == "Découverte guidée", "le bouton « Découverte guidée » est là")
	_verifier(accueil.boutons.size() >= 3 and accueil.find_child("JeuLibre", true, false) != null, "les cartes restent, sous « Jeu libre »")
	await _photo("accueil")
	Immortel.voulu = true  # comme si le jeu libre l'avait allumé
	colonne.get_node("Bouton").pressed.emit()
	_verifier(accueil.chargement.visible and "minute" in accueil.chargement.text, "l'attente est expliquée")
	_verifier(Partie.en_cours and not Immortel.voulu, "la découverte est ouverte, sans l'immortalité du jeu libre")
	_finies += 1


func _la_carte() -> void:
	print("\n-- La carte --")
	await _aller(Cartes.CARTES["essai"]["scene"])
	var sauvegarde := root.get_node("Sauvegarde")
	_verifier(_d() != null, "la découverte est posée")
	_verifier(sauvegarde.chemin == DOSSIER.path_join("partie.json"), "sa partie s'écrit à part : %s" % sauvegarde.chemin)
	_verifier(get_first_node_in_group("liste_a_tester") == null, "la liste des essais ne s'ouvre pas ici")
	for chapitre: Dictionary in _d().reglages["chapitres"]:
		for etape: Dictionary in chapitre["etapes"]:
			for fiche: Dictionary in etape["touches"]:
				if not fiche.has("sort") and _d().fenetres.nom_de_touche(fiche) in ["", "?"]:
					_verifier(false, "%s/%s : une touche n'a pas de nom, %s" % [chapitre["id"], etape["id"], fiche])
	_finies += 1


func _debut(id: String) -> void:
	_verifier(_d().chapitre_en_cours()["id"] == id, "chapitre « %s »" % id)
	_durees[id] = -Engine.get_physics_frames()


func _bilan(id: String, note: String) -> void:
	_durees[id] = roundi((_durees[id] + Engine.get_physics_frames()) / 60.0)
	await _images(3)
	var bilan: Node = _d().fenetres.find_child("Bilan", true, false)
	_verifier(bilan != null and paused, "le bilan de « %s » s'ouvre, jeu en pause" % id)
	if bilan == null:
		return
	await _photo("bilan-" + id)
	await _cliquer(bilan, note)
	bilan.find_child("Carte", true, false).get_node("oui").pressed.emit()
	for choix: Dictionary in _d().chapitre_en_cours()["choix"]:
		bilan.find_child("Choix%d" % choix["issue"], true, false).get_node("changer").pressed.emit()
	bilan.find_child("Commentaire", true, false).text_changed.emit("un essai du pilote")
	if not await _cliquer(bilan, "Suivant"):
		await _cliquer(bilan, "Finir")
	var garde: Dictionary = _d().avancee["avis"].get(id, {})
	var ecrit := FileAccess.get_file_as_string(DOSSIER.path_join("mon-avis.txt"))
	_verifier(garde.get("note") == note and garde.get("carte") == "oui", "l'avis est gardé")
	_verifier("un essai du pilote" in ecrit and "Sur Jeanzantest : oui" in ecrit, "il est dans mon-avis.txt")
	_verifier(_seul != "" or id != "combat" or "#484, L'esquive parfaite et la mise à mort : à changer" in ecrit, "les choix provisoires aussi")


func _change() -> void:
	print("\n-- Chapitre « change » --")
	_debut("change")
	await _photo("change")
	_verifier(await _attendre_la_fin("talents", 5.0, func() -> void:
		await _touche(KEY_N)
		await create_timer(0.5).timeout), "ouvrir les talents")
	current_scene.get_node("Hud")._fermer_tous_les_panneaux()
	Input.action_press("pivoter_gauche")
	_verifier(await _attendre_la_fin("tourner", 10.0), "tourner au clavier")
	Input.action_release("pivoter_gauche")
	for sort: Array in [["dash", "dash"], ["bouclier", "blocage"]]:
		var case: int = root.get_node("Joueur").personnage.sorts.obtenir_barre().find(sort[1])
		_verifier(case >= 0 and _d().fenetres.nom_de_touche({"sort": sort[1]}) == str(case + 1), "« %s » : la touche écrite est la bonne, %d" % [sort[1], case + 1])
		_verifier(await _attendre_la_fin(sort[0], 12.0, func() -> void:
			await _touche((KEY_1 + case) as Key)
			await create_timer(0.6).timeout), "lancer « %s » avec sa touche" % sort[1])
	_verifier(await _cliquer(root, "Toutes"), "« Toutes les touches »")
	_verifier(_d().fenetres._touches.find_child("Toutes", true, false).text == "Seulement les nouvelles", "elles sont là, et se rangent")
	await _photo("toutes-les-touches")
	await _cliquer(root, "Toutes")
	_verifier(await _cliquer(root, "Fait"), "« Compris »")
	await _bilan("change", "super")
	_finies += 1


# Le sort de la barre qui est prêt, dans l'ordre ; de quoi gagner sans finesse.
func _se_battre() -> void:
	var joueur := root.get_node("Joueur")
	var combat := _heros().get_node("CombatJoueur")
	var ciblage := _heros().get_node("Ciblage")
	if not joueur.personnage.est_vivant():
		return
	var cible: Node3D = ciblage.cible_actuelle()
	if cible == null or not cible.est_vivant():
		await _touche(KEY_TAB)
		return
	var vers: Vector3 = (cible.global_position - _heros().global_position) * Vector3(1, 0, 1)
	if vers.length() > 2.2:
		_heros().get_node("CameraPivot").set("yaw", 0.0)
		_heros().cap = atan2(vers.x, vers.z)
		Input.action_press("avancer")
	else:
		Input.action_release("avancer")
	if joueur.personnage.obtenir_pv() < joueur.personnage.obtenir_pv_max() * 0.4 and joueur.inventaire.compter("potion_vie") > 0:
		current_scene.get_node("Hud").objet_utilise.emit("potion_vie")
	var barre: Array = joueur.personnage.sorts.obtenir_barre()
	for i in barre.size():
		if barre[i] not in ["", "dash", "soin"] and combat.recharge_restante(barre[i]) <= 0.0:
			combat.lancer_case(i)
			break


func _combat() -> void:
	print("\n-- Chapitre « combat » --")
	await _images(20)
	_debut("combat")
	await _photo("combat")
	for etape: Dictionary in _d().chapitre_en_cours()["etapes"]:
		var morts := int(_d().avancee["morts"].get("combat", 0))
		var depart := Engine.get_physics_frames()
		_verifier(await _cliquer(root, "Aller"), "« %s » : %s" % [etape["bouton"], etape["id"]])
		await _images(10)
		await _photo("combat-" + etape["id"])
		var faire := _esquiver if etape["id"] == "esquive" else _se_battre
		var reussie: bool = await _attendre_la_fin(etape["id"], 150.0, faire)
		Input.action_release("avancer")
		_verifier(reussie, "%s : %d s, %d mort(s)" % [etape["id"], (Engine.get_physics_frames() - depart) / 60, int(_d().avancee["morts"].get("combat", 0)) - morts])
		if not reussie:
			_d().passer()
	await _bilan("combat", "moyen")
	_finies += 1


# Attend le gros coup annoncé et part au dernier moment : ce qu'on demande au joueur.
func _esquiver() -> void:
	var cible: Node3D = _heros().get_node("Ciblage").cible_actuelle()
	if cible == null:
		await _touche(KEY_TAB)
		return
	var combat := _heros().get_node("CombatJoueur")
	var vers: Vector3 = (cible.global_position - _heros().global_position) * Vector3(1, 0, 1)
	if vers.length() > 2.0:
		_heros().cap = atan2(vers.x, vers.z)
		Input.action_press("avancer")
	else:
		Input.action_release("avancer")
	var annonce: Node = null
	for coup: Node in cible.find_children("*", "", true, false):
		if coup.get_script() == CoupAnnonce:
			annonce = coup
	if annonce != null and annonce.annonce > 0.0 and annonce.annonce < 0.2 and combat.recharge_restante("dash") <= 0.0:
		Input.action_release("avancer")
		combat.lancer("dash")


# Dans le chapitre « libre » : trois morts, le coup de main, et rien de perdu.
func _la_mort() -> void:
	print("\n-- Mourir --")
	await _images(20)
	var joueur := root.get_node("Joueur")
	var sac: Dictionary = joueur.inventaire.vers_dictionnaire().duplicate()
	var niveau: int = joueur.personnage.obtenir_niveau()
	for n in 3:
		joueur.personnage.repit = false
		joueur.personnage.definir_pv(0)
		for i in 1500:
			await process_frame
			if int(_d().avancee["morts"].get("libre", 0)) == n + 1 and joueur.personnage.est_vivant() and not _d().fini:
				break
		await _images(200)
	_verifier(int(_d().avancee["morts"].get("libre", 0)) == 3, "trois morts comptées")
	_verifier(joueur.personnage.obtenir_niveau() == niveau and joueur.inventaire.vers_dictionnaire() == sac, "ni niveau ni objet perdu")
	_verifier(_d().chapitre_en_cours()["id"] == "libre" and _d().aide_proposee, "on reprend au même endroit, l'aide est proposée")
	await _photo("coup-de-main")
	_verifier(await _cliquer(root, "CoupDeMain"), "« Réessayer avec un coup de main »")
	var moitie: float = _d().reglages["coup_de_main"]["part_des_coups"]
	_verifier(Partie.part_des_coups == moitie and joueur.inventaire.compter("grande_potion_vie") > 0, "moins de dégâts, et des potions")
	var combat := _heros().get_node("CombatJoueur")
	var pris: Array = []
	for part: float in [1.0, moitie]:
		Partie.part_des_coups = part
		joueur.personnage.repit = false
		joueur.personnage.restaurer_tout()
		combat.recevoir_degats(200, true)
		pris.append(joueur.personnage.obtenir_pv_max() - joueur.personnage.obtenir_pv())
	_verifier(pris[0] > 0 and absf(pris[1] - pris[0] * moitie) <= 2.0, "un coup fait %d, puis %d" % pris)
	joueur.personnage.restaurer_tout()
	_finies += 1


func _libre() -> void:
	print("\n-- Chapitre « libre » --")
	_debut("libre")
	_verifier(await _cliquer(root, "Passer"), "« Passer » le combat")
	_verifier(_d().etat_de("libre", "bombe") == "passé" and _etape() == "chateau", "il est noté passé, et la suite s'ouvre")
	await _photo("libre")
	_verifier(await _cliquer(root, "Aller"), "« Y aller » au château")
	_verifier(await _cliquer(root, "Fait"), "« C'est fini »")
	await _bilan("libre", "pas_bien")
	var histoire: Node = _d().fenetres.find_child("Histoire", true, false)
	_verifier(histoire != null, "après le dernier chapitre, la question sur l'histoire")
	histoire.find_child("Texte", true, false).text = "la forteresse au début"
	await _photo("histoire")
	await _cliquer(histoire, "Suite")
	_verifier("la forteresse au début" in FileAccess.get_file_as_string(DOSSIER.path_join("mon-avis.txt")), "la réponse est gardée")
	var fichier: Node = _d().fenetres.find_child("Fichier", true, false)
	_verifier(fichier != null, "puis le fichier à renvoyer")
	await _photo("fichier")
	var zip := ZIPReader.new()
	_verifier(zip.open(DOSSIER.path_join("a-envoyer.zip")) == OK and "mon-avis.txt" in zip.get_files(), "le zip contient l'avis : %s" % zip.get_files())
	await _cliquer(fichier, "Fermer")
	_verifier(not paused, "le jeu reprend")
	_finies += 1


func _la_liste() -> void:
	print("\n-- F1, F2, les places --")
	await _touche(KEY_F2)
	await _images(3)
	var liste: Node = _d().fenetres.find_child("ATester", true, false)
	_verifier(liste != null and paused, "F2 ouvre « À tester »")
	if liste != null:
		_verifier(liste.find_child("Onglets", true, false).get_tab_count() == _d().chapitres.size(), "un onglet par chapitre")
		await _photo("a-tester")
	await _touche(KEY_ESCAPE)
	await _images(3)
	_verifier(not _d().fenetres.est_ouvert() and not paused and not current_scene.get_node("MenuPause").est_ouvert(), "Échap la ferme, sans ouvrir le menu")
	var objectif: Control = _d().fenetres._objectif
	var touches: Control = _d().fenetres._touches
	await _touche(KEY_F1)
	await _images(3)
	_verifier(not objectif.visible and not touches.visible, "F1 cache les deux fenêtres")
	await _touche(KEY_F1)
	await _images(3)
	_verifier(objectif.visible and touches.visible, "F1 les remontre")
	await _touche(KEY_ENTER)
	await _images(3)
	_verifier(get_nodes_in_group("terminal").all(func(t: Node) -> bool: return not t.est_ouvert()), "Entrée n'ouvre pas le chat")
	var petites := get_first_node_in_group("petites_fenetres")
	for ecran: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = ecran
		await _images(5)
		for numero: int in _d().chapitres.size():
			for rang: int in _d().chapitres[numero]["etapes"].size():
				_d().chapitre = numero
				_d().etape = rang
				_d().change.emit()
				await _images(4)
				var visible := root.get_visible_rect()
				var ok := objectif.visible and touches.visible and visible.encloses(objectif.get_global_rect()) \
					and visible.encloses(touches.get_global_rect()) and not objectif.get_global_rect().intersects(touches.get_global_rect())
				for nom: String in petites._occupes(visible.size):
					var pris: Rect2 = petites._occupes(visible.size)[nom]
					ok = ok and not pris.intersects(objectif.get_global_rect()) and not pris.intersects(touches.get_global_rect())
				if not ok:
					_verifier(false, "%s, %s/%d : %s et %s" % [ecran, _d().chapitres[numero]["id"], rang, objectif.get_global_rect(), touches.get_global_rect()])
		_verifier(true, "%s : regardé, rien ne se couvre sauf échec ci-dessus" % ecran)
	petites._tiree = -1
	objectif.position = Vector2(500, 300)
	petites._lacher()
	_verifier(_d().avancee["places"].has("Objectif"), "tirée à la souris, sa place est gardée")
	_finies += 1


func _reprendre() -> void:
	print("\n-- Fermer, puis reprendre --")
	_d().aller_au_chapitre(1, 2)
	await _images(5)
	current_scene.get_node("MenuPause").changer_de_carte()
	await _aller(Cartes.ACCUEIL)
	_verifier(not Partie.en_cours and FileAccess.file_exists(DOSSIER.path_join("partie.json")), "revenu à l'accueil, la partie de découverte est écrite")
	_verifier(not FileAccess.file_exists(NORMALE), "la partie normale n'a jamais été écrite")
	current_scene.chemin_choix = ""
	current_scene.ouvrir_la_decouverte()
	await _aller(Cartes.CARTES["essai"]["scene"])
	_verifier(_d().chapitre_en_cours()["id"] == "combat" and _etape() == "vague", "elle reprend au même endroit")
	_verifier(_d().avancee["places"].has("Objectif") and root.get_node("Joueur").personnage.obtenir_niveau() >= 20, "place et niveau gardés")
	_finies += 1


func _ailleurs() -> void:
	print("\n-- Ailleurs, rien --")
	for carte: String in ["essai", "jeanzantest", "jeu"]:
		change_scene_to_file(Cartes.ACCUEIL)
		await _images(10)
		current_scene.chemin_choix = ""
		current_scene.choisir(carte)
		await _aller(Cartes.CARTES[carte]["scene"])
		var attendu: String = root.get_node("Sauvegarde").chemin_de(carte)
		_verifier(_d() == null and Partie.part_des_coups == 1.0 and root.get_node("Sauvegarde").chemin == attendu
			and attendu.begins_with(NORMALE.get_basename()), "%s : pas de découverte, sa partie dans %s" % [carte, attendu])
		_verifier(Catalogue.systeme_actif(Partie.SYSTEME) == (carte == "essai"), "%s : système %s" % [carte, "allumé" if carte == "essai" else "éteint"])
		_verifier(root.get_node("Sauvegarde").tout_perdu() == (carte == "essai"), "%s : la mort coûte comme avant" % carte)
		_verifier(get_nodes_in_group("mort_gratuite").is_empty(), "%s : aucune mort gratuite" % carte)
		if carte == "essai":
			_verifier(get_first_node_in_group("liste_a_tester") != null, "la liste des essais est revenue")
	_finies += 1


# Pour essayer un chapitre avant de le mettre à « pret » : chaque étape, son bouton, et le temps.
func _un_chapitre(id: String) -> void:
	print("\n-- Chapitre « %s », seul --" % id)
	var tous: Array = _d().reglages["chapitres"]
	_d().chapitres = tous.filter(func(c: Dictionary) -> bool: return c["id"] == id)
	_d().aller_au_chapitre(0)
	await _images(30)
	_debut(id)
	for etape: Dictionary in _d().chapitres[0]["etapes"]:
		var depart := Engine.get_physics_frames()
		if etape.has("commande") or etape.has("lieu"):
			_verifier(await _cliquer(root, "Aller"), "%s : bouton" % etape["id"])
		await _photo("%s-%s" % [id, etape["id"]])
		var reussie: bool = await _attendre_la_fin(etape["id"], 600.0, _se_battre)
		Input.action_release("avancer")
		_verifier(reussie, "%s : %d s, %d mort(s)" % [etape["id"], (Engine.get_physics_frames() - depart) / 60, int(_d().avancee["morts"].get(id, 0))])
	await _bilan(id, "super")
	_finies += 1
