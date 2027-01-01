extends SceneTree
## =============================================================================
## test_decouverte.gd — La découverte guidée, jouée du début à la fin par un pilote
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_decouverte.gd
##   ... -- --photos=<dossier>   avec un écran : des images des fenêtres, et rien d'autre
##   ... -- --chapitre=<id>      un seul chapitre, même pas encore « pret »
##   ... -- --heros=<json>       avec d'autres valeurs du chapitre, pour régler sa difficulté :
##                               {"niveau": 10, "rarete": "commun", "sorts": false}
##
## Le pilote ne triche pas sur ce qui compte : il appuie sur les vraies touches, clique les
## vrais boutons et se bat avec les sorts de la barre.

const Cartes := preload("res://scripts/cartes.gd")
const Partie := preload("res://scripts/partie_decouverte.gd")
const Petites := preload("res://scripts/petites_fenetres.gd")
const Immortel := preload("res://scripts/immortel.gd")
const CoupAnnonce := preload("res://scripts/coup_annonce.gd")
const Mannequin := preload("res://scripts/mannequin.gd")
const LongueVue := preload("res://scripts/longue_vue.gd")
const DRAGONS := "res://scripts/duel_dragons/pilote_dragons.gd"  # pas dans toutes les versions
const FEUX := "res://scripts/lieux/feux/pilote_feux.gd"
const KRAKEN := "res://scripts/boss_final/eau/pilote_kraken.gd"
const FOUDRE := "res://scripts/boss_final/foudre/pilote_foudre.gd"
const SIEGE := "res://scripts/grand_siege/pilote.gd"
const Plan := preload("res://scripts/plan_maison.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const HorlogeDuMonde := preload("res://scripts/horloge_du_monde.gd")
const IMAGE := 1.0 / 60.0
const DOSSIER := "user://test_decouverte"
const NORMALE := "user://test_decouverte_normale.json"

var _echecs := 0
var _seul_depuis := 0  # images sans aucun ennemi, l'étape pas faite
var _rappels := 0      # fois où il a rappelé des ennemis
var _finies := 0
var _photos := ""
var _seul := ""
var _valeurs := {}
var _lance := 0          # l'image où l'étape a été lancée la dernière fois
var _plus_bas := 1.0     # la plus petite part de vie depuis
var _durees := {}
var _pilote: RefCounted  # celui du combat en cours
var _pilote_de: Node      # et ce combat
var _maison := Vector3(26.6, 0.0, 159.0)  # celle de maquette.json, « depart »


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--photos="):
			_photos = argument.trim_prefix("--photos=")
		elif argument.begins_with("--chapitre="):
			_seul = argument.trim_prefix("--chapitre=")
		elif argument.begins_with("--heros="):
			_valeurs = JSON.parse_string(argument.trim_prefix("--heros="))
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _nettoyer() -> void:
	DirAccess.make_dir_recursive_absolute(DOSSIER)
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
		# Mort pendant l'étape : on y revient, et c'est à lui de relancer.
		if _d().etape_en_cours().has("commande") and not _d()._lancee and not _d().fini and root.get_node("Joueur").personnage.est_vivant():
			_d().y_aller()
			_lance = Engine.get_physics_frames()
			_plus_bas = 1.0
		var vie: Personnage = root.get_node("Joueur").personnage
		_plus_bas = minf(_plus_bas, float(vie.obtenir_pv()) / vie.obtenir_pv_max())
		if faire.is_valid():
			await faire.call()
		await physics_frame
		fin -= 1.0 / Engine.physics_ticks_per_second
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


# Dessiner coûte cher sans carte graphique : seulement le temps de la photo.
func _photo(nom: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 6:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(_photos.path_join("%s-%d.jpg" % [nom, root.size.y]), 0.9)
	RenderingServer.render_loop_enabled = false


# Ce que l'écran montre pour de bon : l'image change-t-elle, là où est la fenêtre, quand on la
# cache ? Sans cela, une fenêtre « visible » mais jamais dessinée passait pour bonne.
func _verifier_a_l_ecran(quand: String) -> void:
	var petites := get_first_node_in_group("petites_fenetres")
	var images: Array[Image] = []
	paused = true
	for montree: bool in [true, false]:
		petites.montrer_les_invitees(montree)
		await _images(3)
		RenderingServer.render_loop_enabled = true
		for i in 3:
			await RenderingServer.frame_post_draw
		images.append(root.get_texture().get_image())
		RenderingServer.render_loop_enabled = false
	petites.montrer_les_invitees(true)
	paused = false
	await _images(3)
	var echelle := Vector2(images[0].get_size()) / root.get_visible_rect().size
	for fenetre: Control in [_d().fenetres._objectif, _d().fenetres._touches]:
		var ou := Rect2i(fenetre.get_global_rect().position * echelle, fenetre.size * echelle).intersection(Rect2i(Vector2i.ZERO, images[0].get_size()))
		var changes := 0
		var vus := 0
		for x in range(ou.position.x, ou.end.x, 4):
			for y in range(ou.position.y, ou.end.y, 4):
				vus += 1
				var avant := images[0].get_pixel(x, y)
				var apres := images[1].get_pixel(x, y)
				if absf(avant.r - apres.r) + absf(avant.g - apres.g) + absf(avant.b - apres.b) > 0.06:
					changes += 1
		_verifier(vus > 200 and changes > vus * 0.4, "%s, %d de haut : « %s » se voit, %d %% de sa place change, en %s" % [
			quand, images[0].get_height(), fenetre.name, 100 * changes / maxi(vus, 1), ou])


func _les_photos() -> void:
	RenderingServer.render_loop_enabled = false
	DirAccess.make_dir_recursive_absolute(_photos)
	var tailles := [Vector2i(1920, 1080), Vector2i(1280, 720)]
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	current_scene.chemin_choix = ""
	for taille: Vector2i in tailles:
		root.size = taille
		await _images(3)
		await _photo("accueil")
	current_scene.ouvrir_la_decouverte()
	await _photo("attente")
	await _aller(Cartes.CARTES["essai"]["scene"])
	for i in 600:
		await process_frame
		if not _d().fini:
			break
	if _seul == "feux":
		tailles.clear()
	var combat: int = _d().chapitres.find_custom(func(c: Dictionary) -> bool: return c["id"] == "combat")
	for taille: Vector2i in tailles:
		root.size = taille
		_d().aller_au_chapitre(0)
		await _images(20)
		await _photo("change")
		await _verifier_a_l_ecran("chapitre 1")
		await _cliquer(root, "Toutes")
		await _photo("toutes-les-touches")
		await _cliquer(root, "Toutes")
		_d().aller_au_chapitre(combat, 2)
		_d().y_aller()
		var fin := Engine.get_physics_frames() + 480
		while Engine.get_physics_frames() < fin:
			_se_battre()
			await physics_frame
		Input.action_release("avancer")
		await _photo("vague")
		await _verifier_a_l_ecran("en combat")
		_d().fenetres.ouvrir_la_liste()
		await _images(3)
		await _photo("a-tester")
		_d().fenetres._montrer_le_bilan("combat")
		await _images(3)
		await _photo("bilan")
		_d().fenetres._demander_l_histoire()
		await _images(3)
		await _photo("histoire")
		_d().fenetres._montrer_le_fichier()
		await _images(3)
		await _photo("fichier")
		_d().fenetres.fermer()
	await _photo_des_feux()
	print("photos prises, %d échec(s)" % _echecs)
	_nettoyer()
	quit(1 if _echecs > 0 else 0)


# La torche en main, le premier bûcher pris : le pilote joue les deux premières étapes.
func _photo_des_feux() -> void:
	root.size = Vector2i(1920, 1080)
	_d().aller_au_chapitre(_d().chapitres.find_custom(func(c: Dictionary) -> bool: return c["id"] == "feux"))
	_d().y_aller()
	for i in 1800:
		if _etape() == "colline":
			break
		_faire(_etape())
		await physics_frame
	_verifier(_etape() == "colline", "le premier bûcher brûle")
	_pilote.lacher_tout()
	await _images(60)
	await _photo("feux")


func _lancer() -> void:
	_nettoyer()
	Partie.dossier = DOSSIER
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	var sauvegarde := root.get_node("Sauvegarde")
	sauvegarde._automatique = true
	sauvegarde._autre_chemin = NORMALE

	if _photos != "":
		await _les_photos()
		return
	await _l_accueil()
	await _la_carte()
	if _seul != "":
		await _un_chapitre(_seul)
	else:
		await _le_monde_attend()
		await _la_longue_vue()
		await _change()
		await _combat()
		await _autres_chapitres()
		await _le_siege()
		await _la_liste()
		await _reprendre()
		await _ailleurs()
	_nettoyer()
	_verifier(_finies == (3 if _seul != "" else 11), "toutes les parties sont allées au bout (%d)" % _finies)
	print("Ennemis rappelés par le pilote : %d fois" % _rappels)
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
	print("        mémoire à la fin de « %s » : %d Mo, %d nœuds, %d objets" % [id, OS.get_static_memory_usage() >> 20,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT)])
	await _images(3)
	var bilan: Node = _d().fenetres.find_child("Bilan", true, false)
	_verifier(bilan != null and paused, "le bilan de « %s » s'ouvre, jeu en pause" % id)
	if bilan == null:
		return
	await _cliquer(bilan, note)
	bilan.find_child("Carte", true, false).get_node("oui").pressed.emit()
	for choix: Dictionary in _d().chapitre_en_cours()["choix"]:
		bilan.find_child("Choix%d" % choix["issue"], true, false).get_node("changer").pressed.emit()
	bilan.find_child("Commentaire", true, false).text_changed.emit("un essai du pilote")
	var avancee: Dictionary = _d().avancee  # le chapitre suivant peut ouvrir une autre carte
	if not await _cliquer(bilan, "Suivant"):
		await _cliquer(bilan, "Finir")
	var garde: Dictionary = avancee["avis"].get(id, {})
	var ecrit := FileAccess.get_file_as_string(DOSSIER.path_join("mon-avis.txt"))
	_verifier(garde.get("note") == note and garde.get("carte") == "oui", "l'avis est gardé")
	_verifier("un essai du pilote" in ecrit and "Sur Jeanzantest : oui" in ecrit, "il est dans mon-avis.txt")
	_verifier(_seul != "" or id != "combat" or "#484, L'esquive parfaite et la mise à mort : à changer" in ecrit, "les choix provisoires aussi")


func _change() -> void:
	print("\n-- Chapitre « change » --")
	_debut("change")
	await _images(5)
	for fenetre: Control in [_d().fenetres._objectif, _d().fenetres._touches]:
		_verifier(fenetre.is_visible_in_tree() and fenetre.size.y < 420.0 and root.get_visible_rect().encloses(fenetre.get_global_rect()),
			"« %s » est à l'écran, sans avoir touché à F1 : %s" % [fenetre.name, fenetre.get_global_rect()])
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
	await _cliquer(root, "Toutes")
	_verifier(await _cliquer(root, "Fait"), "« Compris »")
	await _bilan("change", "super")
	_finies += 1


# Ce que ferait un joueur moyen : l'ennemi le plus proche, un dash au dernier moment ou le
# bouclier contre un gros coup, sinon le premier sort prêt. À appeler à chaque image.
func _se_battre(frapper := true) -> void:
	var joueur := root.get_node("Joueur")
	var combat := _heros().get_node("CombatJoueur")
	var ciblage := _heros().get_node("Ciblage")
	if not joueur.personnage.est_vivant():
		Input.action_release("avancer")
		return
	var ici := _heros().global_position
	var proches := get_nodes_in_group("ennemis").filter(func(e: Node3D) -> bool:
		return e.get_script() != Mannequin and e.est_vivant() and e.global_position.distance_to(ici) < 45.0)
	if proches.is_empty():
		Input.action_release("avancer")
		# Tous morts et l'étape pas faite : comme un joueur, il reclique « Les appeler ».
		if _d()._lancee and _d().etape_en_cours()["fait"].has("trace") and "ennemis_appeler" in _d().etape_en_cours().get("commande", ""):
			_seul_depuis += 1
			if _seul_depuis > 120:
				_seul_depuis = 0
				_rappels += 1
				await _cliquer(root, "Aller")
		return
	_seul_depuis = 0
	proches.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(ici) < b.global_position.distance_squared_to(ici))
	var cible: Node3D = proches[0]
	if ciblage.cible_actuelle() != cible:
		ciblage.choisir(cible)
	var auto := combat.get_node_or_null("CoupAutomatique")
	if auto != null:
		auto.engagee = frapper
	for ennemi: Node3D in proches:
		var gestes: Array = ennemi.gestes if "gestes" in ennemi else []
		for geste: Node in gestes:
			if geste.get_script() == CoupAnnonce and geste.annonce > 0.0 and geste.annonce < 0.2 and geste.touche(ici):
				Input.action_release("avancer")
				if not combat.lancer("dash"):
					combat.lancer("blocage")
				return
	var vers: Vector3 = (cible.global_position - ici) * Vector3(1, 0, 1)
	_heros().cap = atan2(vers.x, vers.z)
	var loin: float = vers.length() - combat._epaisseur(cible)  # un gros corps se touche depuis son bord
	if loin > 1.8:
		Input.action_press("avancer")
	else:
		Input.action_release("avancer")
	if joueur.personnage.obtenir_pv() < joueur.personnage.obtenir_pv_max() * 0.4:
		for potion: String in ["grande_potion_vie", "potion_vie"]:
			if joueur.inventaire.compter(potion) > 0 and joueur.attente_de(Catalogue.obtenir_objet(potion)).x <= 0.0:
				current_scene.get_node("Hud").objet_utilise.emit(potion)
				break
	if loin > 3.0 or not frapper:
		return
	var barre: Array = joueur.personnage.sorts.obtenir_barre()
	if _etape() == "mise_a_mort" and cible.personnage.obtenir_pv() < 0.2 * cible.personnage.obtenir_pv_max():
		if auto != null:
			auto.engagee = false  # la première case, et rien d'autre
		combat.lancer_case(0)
		return
	for case in barre.size():
		if barre[case] in ["", "dash", "blocage"] or float(joueur.capacite(barre[case]).get("incantation_s", 0.0)) > 0.0:
			continue
		if combat.recharge_restante(barre[case]) <= 0.0:
			combat.lancer_case(case)
			return


func _combat() -> void:
	print("\n-- Chapitre « combat » --")
	await _images(20)
	_debut("combat")
	for etape: Dictionary in _d().chapitre_en_cours()["etapes"]:
		var morts := int(_d().avancee["morts"].get("combat", 0))
		var depart := Engine.get_physics_frames()
		_verifier(await _cliquer(root, "Aller"), "« %s » : %s" % [etape["bouton"], etape["id"]])
		await _images(10)
		var reussie: bool = await _attendre_la_fin(etape["id"], 150.0, _se_battre.bind(etape["id"] != "esquive"))
		Input.action_release("avancer")
		_verifier(reussie, "%s : %d s, %d mort(s)" % [etape["id"], (Engine.get_physics_frames() - depart) / 60, int(_d().avancee["morts"].get("combat", 0)) - morts])
		if not reussie:
			_d().passer()
	await _bilan("combat", "moyen")
	_finies += 1


func _clic_droit(enfonce: bool) -> void:
	var evenement := InputEventMouseButton.new()
	evenement.button_index = MOUSE_BUTTON_RIGHT
	evenement.pressed = enfonce
	evenement.position = root.get_final_transform() * Vector2(640, 300)
	Input.parse_input_event(evenement)
	Input.flush_buffered_events()


# Une vague dont c'est l'heure attend la fin de l'étape, puis vient : elle n'est pas annulée.
func _le_monde_attend() -> void:
	print("\n-- Les vagues qui viennent seules --")
	await _commencee()
	var horloge := HorlogeDuMonde.de(current_scene)
	HorlogeDuMonde.imposee = 1  # un test l'arrête, d'ordinaire
	var fiche: Dictionary = horloge.memoire["evenements"]["vagues"]
	fiche["quand_s"] = horloge.memoire["temps_s"]
	var temps: float = horloge.memoire["temps_s"]
	await create_timer(3.0).timeout
	_verifier(horloge.en_cours() == "" and horloge.memoire["temps_s"] == temps, "pendant une étape, rien ne s'annonce : « %s »" % horloge.pourquoi_arretee())
	_d().fini = true
	await create_timer(3.0).timeout
	_verifier(horloge.en_cours() == "vagues", "l'étape finie, la vague qui attendait s'annonce")
	_d().fini = false
	var reste: float = horloge.dans("vagues")
	await create_timer(3.0).timeout
	_verifier(horloge.etat("vagues") == horloge.SIGNES and horloge.dans("vagues") == reste, "une étape reprend : elle reste en route, à %d s" % roundi(reste))
	horloge.finir("vagues")
	HorlogeDuMonde.imposee = 0


# Dans le sac dès le début ; viser fige le jeu, et le compte de l'étape avec.
func _la_longue_vue() -> void:
	print("\n-- La longue-vue --")
	var joueur := root.get_node("Joueur")
	var combien := func() -> int: return joueur.inventaire.compter("longue_vue") \
		+ joueur.personnage.equipement.vers_dictionnaire().values().count("longue_vue")
	_verifier(combien.call() == 1, "elle est donnée dès le premier chapitre")
	var ou: String = Catalogue.obtenir_objet("longue_vue")["emplacement"]
	_verifier(joueur.equiper(ou, "longue_vue") and joueur.tenir_la_longue_vue(true), "elle se prend en main")
	await _images(5)
	var etape: Dictionary = _d().etape_en_cours()
	var fait: Dictionary = etape["fait"]
	etape["fait"] = {"tenir_s": 100.0}
	_d()._lancee = true
	await create_timer(1.0).timeout
	var avant: float = _d().compte
	var vue := current_scene.find_children("*", "CanvasLayer", true, false).filter(
		func(n: Node) -> bool: return n.get_script() == LongueVue)
	_verifier(vue.size() == 1 and avant > 0.5, "l'étape compte le temps : %.1f s" % avant)
	if vue.size() == 1:
		_clic_droit(true)
		await create_timer(0.6).timeout  # un clic bref ne vise pas
		avant = _d().compte
		await create_timer(2.0).timeout
		_verifier(vue[0].est_ouverte() and paused and _d().compte == avant, "la visée fige le jeu et le compte : %.1f s" % _d().compte)
		_clic_droit(false)
		await create_timer(1.0).timeout
		_verifier(not paused and _d().compte > avant + 0.3, "le compte repart ensuite : %.1f s" % _d().compte)
	etape["fait"] = fait
	_d().aller_au_chapitre(_d().chapitre)
	await _images(10)
	_verifier(combien.call() == 1 and String(joueur.personnage.equipement.obtenir("arme")).begins_with("epee")
		and not joueur.longue_vue_en_main, "en changeant de chapitre, l'épée revient et la longue-vue reste, une seule")
	_finies += 1


# Ceux qui suivent, tels qu'un joueur les trouve : chaque étape avec son bouton.
func _autres_chapitres() -> void:
	while _d() != null and not _d().chapitre_en_cours().has("carte"):
		var id: String = _d().chapitre_en_cours()["id"]
		print("\n-- Chapitre « %s » --" % id)
		await _images(20)
		_debut(id)
		if id == "maison":
			await _la_mort()
		await _jouer_les_etapes()
		await _bilan(id, "super")
	_finies += 1


func _jouer_les_etapes() -> void:
	var id: String = _d().chapitre_en_cours()["id"]
	for etape: Dictionary in _d().chapitre_en_cours()["etapes"]:
		var depart := Engine.get_physics_frames()
		for fiche: Dictionary in etape["touches"]:
			if _d().fenetres.nom_de_touche(fiche) in ["", "?"]:
				_verifier(false, "%s : une touche n'a pas de nom, %s" % [etape["id"], fiche])
		if etape.has("commande") or etape.has("lieu"):
			_verifier(await _cliquer(root, "Aller"), "%s : bouton" % etape["id"])
		_pilote = null
		_lance = Engine.get_physics_frames()
		_plus_bas = 1.0
		var reussie: bool = await _attendre_la_fin(etape["id"], 400.0, _faire.bind(etape["id"]))
		for touche: String in ["avancer", "reculer", "pas_gauche", "pas_droite", "sauter", "descendre"]:
			Input.action_release(touche)
		if _pilote != null:
			if _pilote.has_method("lacher_tout"):
				_pilote.lacher_tout()
			_pilote = null
		_verifier(reussie, "%s : %d s, %d mort(s) ; le dernier essai %d s, vie au plus bas %d %%" % [etape["id"], (Engine.get_physics_frames() - depart) / 60,
			int(_d().avancee["morts"].get(id, 0)), (Engine.get_physics_frames() - _lance) / 60, roundi(_plus_bas * 100.0)])
		if not reussie:
			var cible: Node3D = _heros().get_node("Ciblage").cible_actuelle()
			print("        héros en %s, cible %s" % [_heros().global_position.snappedf(0.1), "aucune" if cible == null else "%s à %.1f m, vie %d sur %d" % [
				cible.name, cible.global_position.distance_to(_heros().global_position), cible.personnage.obtenir_pv(), cible.personnage.obtenir_pv_max()]])
			_d().passer()


# Au début d'un chapitre sans combat : trois morts, aucune aide, et rien de perdu.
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
			if int(_d().avancee["morts"].get("maison", 0)) == n + 1 and joueur.personnage.est_vivant() and not _d().fini:
				break
		await _images(200)
	_verifier(int(_d().avancee["morts"].get("maison", 0)) == 3, "trois morts comptées")
	var loin: float = _heros().global_position.distance_to(Vector3(26.6, _heros().global_position.y, 151.0))
	_verifier(loin < 10.0, "il est revenu au début du chapitre, à %.0f m" % loin)
	_verifier(joueur.personnage.obtenir_niveau() == niveau and joueur.inventaire.vers_dictionnaire() == sac, "ni niveau ni objet perdu")
	_verifier(_d().chapitre_en_cours()["id"] == "maison", "on reprend au même endroit")
	_verifier(_d().fenetres.find_child("CoupDeMain", true, false) == null, "aucune aide proposée : rien ne s'adoucit")
	joueur.personnage.restaurer_tout()
	_finies += 1


# Le dernier chapitre se joue sur une autre carte : elle s'ouvre seule, la partie de la première
# n'y change pas, et les feux allumés dans la découverte y comptent.
func _le_siege() -> void:
	print("\n-- Chapitre « siege », sur l'autre carte --")
	await _au_siege()
	_debut("siege")
	_verifier(root.get_node("Sauvegarde").chemin == DOSSIER.path_join("partie_grand_siege.json"), "sa partie à part : %s" % root.get_node("Sauvegarde").chemin)
	_verifier(get_first_node_in_group("liste_a_tester") == null, "la liste des essais ne s'ouvre pas ici non plus")
	_verifier(Partie.carte_a_ouvrir() == "grand_siege", "on reprendrait ici, sans passer par l'autre carte")
	await _jouer_les_etapes()
	await _bilan("siege", "pas_bien")
	var histoire: Node = _d().fenetres.find_child("Histoire", true, false)
	_verifier(histoire != null, "après le dernier chapitre, la question sur l'histoire")
	histoire.find_child("Texte", true, false).text = "la forteresse au début"
	await _cliquer(histoire, "Suite")
	_verifier("la forteresse au début" in FileAccess.get_file_as_string(DOSSIER.path_join("mon-avis.txt")), "la réponse est gardée")
	var fichier: Node = _d().fenetres.find_child("Fichier", true, false)
	_verifier(fichier != null, "puis le fichier à renvoyer")
	var zip := ZIPReader.new()
	_verifier(zip.open(DOSSIER.path_join("a-envoyer.zip")) == OK and "mon-avis.txt" in zip.get_files(), "le zip contient l'avis : %s" % zip.get_files())
	await _cliquer(fichier, "Fermer")
	_verifier(not paused, "le jeu reprend")
	_d().aller_au_chapitre(0)
	_verifier(_d().fenetres.find_child("Attente", true, false) != null, "l'attente est dite avant que l'image se fige")
	await _aller(Cartes.CARTES["essai"]["scene"])
	await _commencee()
	_verifier(_d().chapitre_en_cours()["id"] == "change", "un chapitre de la première carte y ramène")
	_finies += 1


func _au_siege() -> void:
	await _aller(Cartes.CARTES["grand_siege"]["scene"])
	await _commencee()


# La carte est là ; la découverte attend encore quelques images avant de mener le héros.
func _commencee() -> void:
	for i in 1200:
		await process_frame
		if _d() != null and not _d().fini:
			return


func _la_liste() -> void:
	print("\n-- F1, F2, les places --")
	await _touche(KEY_F2)
	await _images(3)
	var liste: Node = _d().fenetres.find_child("Chapitres", true, false)
	_verifier(liste != null and paused, "F2 ouvre la liste des chapitres")
	if liste != null:
		_verifier(liste.find_child("Onglets", true, false).get_tab_count() == _d().chapitres.size(), "un onglet par chapitre")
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
	var chat := get_first_node_in_group("terminal")
	_verifier(chat != null and chat.est_ouvert() and chat.sans_commandes, "Entrée ouvre le chat, qui ne lance aucune commande")
	await _touche(KEY_ESCAPE)
	await _images(3)
	_verifier(chat != null and not chat.est_ouvert() and not paused, "Échap le referme")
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
				var genes: Dictionary = petites._occupes(visible.size)
				genes["milieu"] = petites._milieu(visible.size)
				genes["chat"] = petites._chat_ferme(visible.size)  # ouvert, il passe par-dessus
				for nom: String in genes:
					for fenetre: Control in [objectif, touches]:
						if genes[nom].intersects(fenetre.get_global_rect()):
							ok = false
							print("        %s couvre « %s », en %s" % [fenetre.name, nom, genes[nom]])
				if not ok:
					print("        couvre ? visibles %s %s, dans l'écran %s %s, l'écran %s" % [objectif.visible, touches.visible,
						visible.encloses(objectif.get_global_rect()), visible.encloses(touches.get_global_rect()), visible])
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
	_verifier(_d().avancee["places"].has("Objectif") and root.get_node("Joueur").personnage.obtenir_niveau() >= 15, "place et niveau gardés")
	await _commencee()
	await _cliquer(root, "Aller")
	await _images(30)
	_verifier(await _cliquer(root, "Passer") and _d().etat_de("combat", "vague") == "passé", "« Passer » : c'est noté")
	_verifier(get_nodes_in_group("vagues").all(func(v: Node) -> bool: return not v.en_cours()), "et la vague s'arrête")
	_d().fenetres.fermer()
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
		_verifier(_d() == null and root.get_node("Sauvegarde").chemin == attendu
			and attendu.begins_with(NORMALE.get_basename()), "%s : pas de découverte, sa partie dans %s" % [carte, attendu])
		_verifier(Catalogue.systeme_actif(Partie.SYSTEME) == (carte == "essai"), "%s : système %s" % [carte, "allumé" if carte == "essai" else "éteint"])
		# Jeanzantest : chaque partie y repart de zéro (test_partie_neuve.gd). Carte d'essai : au château.
		_verifier(root.get_node("Sauvegarde").tout_perdu() == (carte == "jeanzantest") and root.get_node("Sauvegarde").quete_refaite() == (carte == "essai"),
			"%s : la mort y suit la règle de la carte" % carte)
		_verifier(get_nodes_in_group("mort_gratuite").is_empty(), "%s : aucune mort gratuite" % carte)
		if carte == "essai":
			_verifier(get_first_node_in_group("liste_a_tester") != null, "la liste des essais est revenue")
	_finies += 1


# Ce qu'il faut faire à une étape ; se battre si elle ne dit rien d'autre.
func _faire(id: String) -> void:
	match id:
		"esquive":
			_se_battre(false)
		"visite":
			await _cliquer(root, "Fait")
		"porte":
			await _appuyer_pres_de(_portes())
		"lit":
			await _entrer()
			await create_timer(11.0).timeout  # le calme qu'il faut avant de dormir
			await _appuyer_pres_de(get_nodes_in_group("lit_de_maison"))
			await create_timer(8.0).timeout
		"sol", "brasero":
			await _batir(id)
		"torche", "premier", "colline":
			_au_pilote(FEUX, LieuVivant.trouver(self, "feux"), "jouer")
		"roche", "couvee":
			var duel := get_first_node_in_group("duel_dragons")
			if duel != null and is_instance_valid(duel.cethiel) and root.get_node("Joueur").personnage.est_vivant():
				_au_pilote(DRAGONS, duel, "jouer", IMAGE)
				_pilote.pare_les_runes = Catalogue.systeme_actif("runes_a_parer")
		"decoller", "piquer":
			_planer(id)
		"vol":
			var duel := get_first_node_in_group("duel_dragons")
			if duel != null and _heros().get_node("VolPlane").actif():
				_au_pilote(DRAGONS, duel, "voler", IMAGE)
			else:
				_vers_le_tremplin(duel)
		"kraken", "boule":
			var p: Node = get_first_node_in_group("boss_final").plateforme
			if p != null and p.en_cours:
				_au_pilote(KRAKEN if id == "kraken" else FOUDRE, p, "jouer", IMAGE)
		"aube":
			var nuit: Node3D = current_scene.nuit
			if nuit.acte in [nuit.Acte.ATTENTE, nuit.Acte.PERDU]:
				_d().y_aller()  # perdue : comme un joueur, il reclique
			_au_pilote(SIEGE, nuit, "jouer", IMAGE)
			if _seul == "":  # ici, le déroulé ; seul (--chapitre=siege), il se bat pour de vrai
				_pilote.tient = 8.0
		_:
			_se_battre()


# Le pilote de ce combat, le même que dans ses propres tests. Un combat relancé en a un neuf.
func _au_pilote(script: String, combat: Node, geste: String, delta := 0.0) -> void:
	if combat == null:
		return
	if _pilote == null or _pilote_de != combat:
		_pilote = load(script).new(combat, _heros()) if script == SIEGE else load(script).new(_heros(), combat)
		_pilote_de = combat
	if delta > 0.0:
		_pilote.call(geste, delta)
	else:
		_pilote.call(geste)


# Le planeur : au sol, droit sur le tremplin le plus proche ; en vol plané, en avançant, le regard
# en bas jusqu'à avoir piqué quelques mètres, puis droit devant jusqu'à se poser.
func _planer(id: String) -> void:
	var vol: Node = _heros().get_node("VolPlane")
	var regard: Node3D = _heros().camera_rig.pitch_pivot
	Input.action_press("avancer")
	if not vol.actif():
		regard.rotation.x = 0.0
		var tremplins := get_nodes_in_group("tremplin").filter(func(t: Node) -> bool: return not t.eteint)
		tremplins.sort_custom(func(a: Node3D, b: Node3D) -> bool:
			return a.global_position.distance_to(_heros().global_position) < b.global_position.distance_to(_heros().global_position))
		if not tremplins.is_empty():
			var vers: Vector3 = (tremplins[0].global_position - _heros().global_position) * Vector3(1, 0, 1)
			_heros().cap = atan2(vers.x, vers.z)
		if (Engine.get_physics_frames() - _lance) % 120 == 0:
			var t: Area3D = tremplins[0] if not tremplins.is_empty() else null
			print("        planeur : héros en %s, vie %d, vol %s ; tremplin %s à %.1f m, en %s, il le touche : %s" % [
				_heros().global_position.snappedf(0.1), root.get_node("Joueur").personnage.obtenir_pv(), vol.etat,
				t.nom if t != null else "aucun", t.global_position.distance_to(_heros().global_position) if t != null else -1.0,
				t.global_position.snappedf(0.1) if t != null else Vector3.ZERO, t.overlaps_body(_heros()) if t != null else false])
		return
	var pique: float = vol._bilan.get("pique", 0.0)
	regard.rotation.x = deg_to_rad(-50.0 if id == "piquer" and vol.pique_possible() and pique < 8.0 else 0.0)


func _vers_le_tremplin(duel: Node) -> void:
	var tremplin: Node3D = duel.vol._tremplin if duel != null and is_instance_valid(duel.vol._tremplin) \
		else get_first_node_in_group("emplacement_tremplin")
	if tremplin == null:
		return
	var vers := (tremplin.global_position - _heros().global_position) * Vector3(1, 0, 1)
	_heros().cap = atan2(vers.x, vers.z)
	Input.action_press("avancer")


# H, le chiffre de la pièce, puis la première case où elle tient. Le brasero va sur le sol qu'il
# vient de bâtir, et lui à côté.
func _batir(piece: String) -> void:
	var chantier: Node = root.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_method("tout_reprendre"))[0]
	if ((_heros().global_position - _maison) * Vector3(1, 0, 1)).length() < 4.5:
		var porte := _le_plus_proche(_portes())
		var dehors: Vector3 = ((porte.global_position - _maison) * Vector3(1, 0, 1)).normalized()
		await _marcher_vers(porte.global_position - dehors * 1.5, 0.5)
		await _marcher_vers(porte.global_position + dehors * 6.0, 0.8)
	if not chantier.actif():
		await _touche(KEY_H)
	await _touche(KEY_1 if piece == "sol" else KEY_8)
	if chantier.piece != piece:
		print("        %s : la touche n'a pas choisi la pièce, mais %s" % [piece, chantier.piece])
		return
	var ici := Plan.case_de(_heros().global_position)
	var refus := ""
	for x in range(-3, 4):
		for z in range(-3, 4):
			var case := ici + Vector2i(x, z)
			var ou := Plan.sol(case) if piece == "sol" else Plan.meuble(case, piece)
			if piece == "brasero" and not chantier.maison.plan.a_un_sol(case):
				continue
			if piece == "brasero" and case == ici:
				await _marcher_vers(_heros().global_position + Vector3(0, 0, -5), 0.8)
			refus = chantier.refus(piece, ou)
			if refus == "" and chantier.poser(piece, ou):
				await _touche(KEY_H)
				return
	print("        %s : nulle part où le poser, « %s »" % [piece, refus])
	await create_timer(1.0).timeout


func _portes() -> Array:
	return root.find_children("*", "StaticBody3D", true, false).filter(func(n: Node) -> bool:
		return n.has_method("basculer") and n.has_method("forcer"))


func _le_plus_proche(choses: Array) -> Node3D:
	var ici := _heros().global_position
	choses.sort_custom(func(x: Node3D, y: Node3D) -> bool:
		return x.global_position.distance_squared_to(ici) < y.global_position.distance_squared_to(ici))
	return choses[0] if not choses.is_empty() else null


# À pied, en ligne droite. Renvoie ce qui reste à faire, en mètres.
func _marcher_vers(point: Vector3, jusqu_a: float) -> float:
	var vers := Vector3.ZERO
	for image in 240:
		vers = (point - _heros().global_position) * Vector3(1, 0, 1)
		if vers.length() < jusqu_a:
			break
		_heros().cap = atan2(vers.x, vers.z)
		Input.action_press("avancer")
		await physics_frame
	Input.action_release("avancer")
	return vers.length()


# Par la porte, jusqu'au milieu de la maison.
func _entrer() -> void:
	var porte := _le_plus_proche(_portes())
	if porte == null:
		return
	var vers_dedans: Vector3 = ((_maison - porte.global_position) * Vector3(1, 0, 1)).normalized()
	if ((_heros().global_position - _maison) * Vector3(1, 0, 1)).length() > 3.5:
		await _marcher_vers(porte.global_position - vers_dedans * 2.0, 0.4)
		if not porte.ouverte:
			await _touche(KEY_F)
			await create_timer(1.5).timeout
		await _marcher_vers(porte.global_position + vers_dedans * 2.0, 0.5)
	await _marcher_vers(_maison, 0.8)


func _appuyer_pres_de(choses: Array) -> void:
	var chose := _le_plus_proche(choses)
	if chose == null:
		return
	var reste := await _marcher_vers(chose.global_position, 1.3)
	if reste > 2.5:
		print("        pas atteint à pied, à %.1f m : %s, héros en %s" % [reste, chose.name, _heros().global_position.snappedf(0.1)])
	await _touche(KEY_F)
	await create_timer(1.0).timeout


# Pour essayer un chapitre avant de le mettre à « pret » : chaque étape, son bouton, et le temps.
func _un_chapitre(id: String) -> void:
	print("\n-- Chapitre « %s », seul --" % id)
	root.get_node("Debug").ligne_notee.connect(func(texte: String) -> void:
		if texte.get_slice("]", 0) in ["[decouverte", "[siege", "[duel", "[vol", "[tremplin", "[sécurité", "[lieu", "[boss final", "[boss eau"]:
			print("        ", texte))
	var tous: Array = _d().reglages["chapitres"]
	_d().chapitres = tous.filter(func(c: Dictionary) -> bool: return c["id"] == id)
	_d().chapitres[0].merge(_valeurs, true)
	print("        héros : ", _valeurs)
	if _valeurs.has("vague"):  # une autre vague que celle du chapitre
		for etape: Dictionary in _d().chapitres[0]["etapes"]:
			if etape["id"] == "vague":
				etape["commande"] = "/vague %d" % _valeurs["vague"]
				etape["fait"] = {"trace": "\\[vagues\\] vague %d finie" % _valeurs["vague"]}
	if _valeurs.has("etape"):
		_d().chapitres[0]["etapes"] = _d().chapitres[0]["etapes"].filter(func(e: Dictionary) -> bool: return e["id"] == _valeurs["etape"])
	var ailleurs: bool = _d().chapitres[0].has("carte")
	if ailleurs:  # ce que laisse le chapitre des feux
		var feux := LieuVivant.trouver(self, "feux")
		for i in 5:
			feux._allumer(feux.buchers[i], "pour l'essai")
	_d().aller_au_chapitre(0)
	await _images(30)
	if ailleurs:
		await _au_siege()
	_debut(id)
	await _jouer_les_etapes()
	await _bilan(id, "super")
	_finies += 1
