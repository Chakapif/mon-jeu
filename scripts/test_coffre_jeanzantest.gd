extends SceneTree
## =============================================================================
## test_coffre_jeanzantest.gd — Le coffre personnel, avec la mort de Jeanzantest
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_coffre_jeanzantest.gd
## Ici la mort prend tout, coffre compris (test_partie_neuve.gd). Le coffre survit à la
## fermeture : à chaque étape, chaque objet existe une seule fois, en mémoire et dans
## le fichier, puis plus du tout.

const Cartes := preload("res://scripts/cartes.gd")
const FICHIER := "user://test_jz_coffre.json"
const ECRIT := "user://test_jz_coffre_jeanzantest.json"
const ARME := "epee:legendaire"
const POTION := "potion_vie"

var _echecs := 0
var _auto: Node
var _joueur: Node
var _coffre: Node3D
var _fenetre: CanvasLayer


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_nettoyer()
	root.size = Vector2i(1280, 720)
	_auto.chemin_carnet = "user://test_jz_coffre_manches.cfg"
	_auto._automatique = true  # comme en jeu, dans ce fichier
	_auto._autre_chemin = FICHIER

	await _ouvrir()
	_verifier(_coffre != null, "le coffre personnel est sur Jeanzantest")
	if _coffre != null:
		await _tester_ancienne_sauvegarde()
		await _tester_la_souris()
		await _tester_jeter()
		await _tester_les_accessoires()
		await _tester_la_fermeture()
		await _tester_la_mort()
		await _tester_quitter_mort()

	_auto.actif = false
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print("  [OK] " if ok else "  [ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_jz_coffre"):
			DirAccess.remove_absolute("user://" + fichier)


func _images(n := 4) -> void:
	for i in n:
		await process_frame


func _ouvrir() -> void:
	paused = false
	var scene: String = Cartes.CARTES["jeanzantest"]["scene"]
	change_scene_to_file(scene)
	while current_scene == null or current_scene.scene_file_path != scene or not current_scene.is_node_ready():
		await process_frame
	await _images(12)
	_retrouver_la_carte()


func _retrouver_la_carte() -> void:
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_coffre = current_scene.get_node_or_null("Essais/CoffrePersonnel")
	_fenetre = _coffre.fenetre if _coffre != null else null


# Comme fermer le jeu puis le relancer : l'accueil ne garde rien en mémoire.
func _relancer() -> void:
	paused = false
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(20)
	_verifier(_auto.coffre.cases().is_empty(), "sur l'accueil, le coffre n'est plus en mémoire")
	await _ouvrir()


func _lire() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ECRIT))


# Combien de fois [param cle] existe : porté, sac, coffre et sol.
func _compter(cle: String) -> int:
	return _joueur.personnage.equipement.vers_dictionnaire().values().count(cle) \
		+ _joueur.inventaire.compter(cle) + _auto.coffre.compter(cle) \
		+ _auto.au_sol.filter(func(f: Dictionary) -> bool: return f["cle"] == cle).size()


func _compter_ecrit(cle: String) -> int:
	var lu := _lire()
	var joueur: Dictionary = lu["partie"]["joueur"]
	var total: int = joueur["personnage"]["equipement"].values().count(cle) + int(joueur["inventaire"].get(cle, 0))
	for pile in lu["compte"].get("coffre", []):
		total += int(pile["quantite"]) if pile.get("cle") == cle else 0
	return total


func _aller_au_coffre() -> void:
	var corps: CharacterBody3D = current_scene.get_node("Player")
	corps.global_position = _coffre.global_transform * Vector3(0, 0.2, 3.0)
	corps.velocity = Vector3.ZERO
	for i in 5:
		await physics_frame
	await _images()


func _ouvrir_le_coffre() -> void:
	await _aller_au_coffre()
	if not _fenetre.est_ouverte():
		await _touche(KEY_F)


func _case(grille: Control, cle: String) -> Control:
	for case in grille.get_children():
		if case.cle == cle:
			return case
	return null


# --- Une sauvegarde d'avant le coffre ------------------------------------------

func _tester_ancienne_sauvegarde() -> void:
	print("\n-- Une sauvegarde d'avant, sans coffre --")
	_joueur.reinitialiser()
	_joueur.donner_le_depart()
	_joueur.personnage.definir_niveau(3)
	_joueur.inventaire.ajouter("cuirasse:rare")
	_joueur.equiper("torse", "cuirasse:rare")
	_joueur.inventaire.ajouter(POTION, 47)
	_joueur.inventaire.gagner_pieces(29601)
	_joueur.ameliorations.charger_dictionnaire({"acquises": {"vie": 2}, "paliers_choisis": 0})
	await _images()
	_auto.conclure()
	var ancienne := _lire()
	ancienne["compte"] = {}
	ancienne["partie"]["joueur"].erase("cadeaux")
	ancienne["partie"].erase("places_sac")
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(20)
	FileAccess.open(ECRIT, FileAccess.WRITE).store_string(JSON.stringify(ancienne))
	await _ouvrir()
	var perso: Personnage = _joueur.personnage
	_verifier(perso.obtenir_niveau() == 3 and perso.equipement.vers_dictionnaire() == {"arme": "dague_rouillee", "torse": "cuirasse:rare"}
		and _joueur.inventaire.vers_dictionnaire() == {POTION: 47, "hache_bucheron": 1}
		and _joueur.inventaire.pieces == 29601 and _joueur.ameliorations.nombre("vie") == 2,
		"rien de perdu : %s, %s, %d" % [perso.equipement.vers_dictionnaire(), _joueur.inventaire.vers_dictionnaire(), _joueur.inventaire.pieces])
	_verifier(_auto.coffre.cases().is_empty() and _auto.coffre.nombre_de_cases() == 100, "un coffre vide de 100 cases")


# --- Déposer et reprendre ------------------------------------------------------

func _tester_la_souris() -> void:
	print("\n-- Le sac et le coffre, à la souris (ranger_sac : %s) --" % Catalogue.systeme_actif("ranger_sac"))
	_joueur.inventaire.ajouter(ARME)
	await _aller_au_coffre()
	_verifier(_coffre.get_node("Invite").visible, "à portée : « %s »" % _coffre.get_node("Invite").text)
	await _ouvrir_le_coffre()
	_verifier(_fenetre.est_ouverte(), "F l'ouvre")
	var gauche: Control = _fenetre.grille_coffre
	var droite: Control = _fenetre.grille_sac
	await _glisser(_case(droite, ARME), gauche.get_child(42))
	_verifier(_auto.coffre.cases().size() == 43 and _auto.coffre.cases()[42]["cle"] == ARME and _joueur.inventaire.compter(ARME) == 0
		and _compter(ARME) == 1, "glissée du sac dans la case voulue du coffre")
	await _glisser(gauche.get_child(42), droite.get_child(20))
	_verifier(_joueur.inventaire.compter(ARME) == 1 and _auto.coffre.cases().is_empty(), "et du coffre au sac")
	await _glisser(_case(droite, ARME), gauche.get_child(0))
	await _glisser(_case(droite, POTION), gauche.get_child(0))
	_verifier(_joueur.inventaire.compter(ARME) == 1 and _auto.coffre.cases()[0]["cle"] == POTION
		and _compter(ARME) == 1 and _compter(POTION) == 47, "sur un autre objet : échange, rien de perdu ni doublé")
	await _clic_droit(gauche.get_child(0))
	await _clic_droit(_case(droite, ARME))
	_verifier(_auto.coffre.compter(ARME) == 1 and _joueur.inventaire.compter(POTION) == 47, "clic droit : de l'autre côté")
	_verifier(_compter(ARME) == 1 and _compter_ecrit(ARME) == 1 and _compter_ecrit(POTION) == 47, "une seule fois aussi dans le fichier")


# Le sac de Jeanzantest se range tout seul : jeter une arme et la reprendre marche
# aussi sans « ranger_sac ».
func _tester_jeter() -> void:
	print("\n-- Jeter un objet, le reprendre --")
	await _touche(KEY_ESCAPE)
	_joueur.inventaire.ajouter("dague:rare")
	var sol: Node = current_scene.get_node("Essais/ObjetsAuSol")
	await _touche(KEY_B)
	var grille: Control = current_scene.get_node("Hud").grille_objets
	await _glisser_vers(_case(grille, "dague:rare"), Vector2(200, 450))
	_verifier(_auto.au_sol.size() == 1 and _joueur.inventaire.compter("dague:rare") == 0 and _compter("dague:rare") == 1,
		"glissée hors du sac : au sol, une seule fois")
	await _touche(KEY_B)
	for i in 90:
		await physics_frame
	for objet in sol._corps_marques():
		sol.fouiller(objet)
	await _images()
	_verifier(_auto.au_sol.is_empty() and _joueur.inventaire.compter("dague:rare") == 1 and _compter("dague:rare") == 1, "reprise, une seule fois")


func _tester_les_accessoires() -> void:
	print("\n-- Le livre du magicien et l'anneau elfique, au coffre --")
	for cle in ["livre_magicien:epique", "anneau_elfique"]:
		_joueur.inventaire.ajouter(cle)
		_joueur.equiper("bouclier", cle)
		_joueur.desequiper("bouclier")
		await _ouvrir_le_coffre()
		await _clic_droit(_case(_fenetre.grille_sac, cle))
		_verifier(_auto.coffre.compter(cle) == 1 and _compter(cle) == 1 and _compter_ecrit(cle) == 1, "%s : rangé, une seule fois" % cle)
		await _clic_droit(_case(_fenetre.grille_coffre, cle))
		_verifier(_joueur.inventaire.compter(cle) == 1 and _auto.coffre.compter(cle) == 0 and _compter(cle) == 1, "%s : repris" % cle)
		_joueur.inventaire.retirer(cle)
	await _touche(KEY_ESCAPE)


# --- Mourir --------------------------------------------------------------------

func _tester_la_mort() -> void:
	print("\n-- Mourir : le coffre se vide aussi --")
	_joueur.inventaire.ajouter("hache:rare")
	_joueur.personnage.definir_niveau(4)
	await _ouvrir_le_coffre()
	_joueur.personnage.definir_pv(0)
	await _images()
	_verifier(not _fenetre.est_ouverte(), "mort : le coffre se ferme")
	_verifier(_compter_ecrit(ARME) == 0 and _compter_ecrit("hache:rare") == 0, "le fichier n'a déjà plus rien")
	await _attendre_la_carte_neuve()
	_tout_est_perdu("retour")


# L'écran de fin fermé, la carte se recharge derrière le noir.
func _attendre_la_carte_neuve() -> void:
	var carte := current_scene
	for i in 3000:
		await process_frame
		if current_scene == null:
			continue
		if current_scene == carte:
			_passer_l_ecran_de_fin()
		elif current_scene.is_node_ready():
			break
	_verifier(current_scene != carte, "la carte se recharge")
	# Tant que l'image revient du noir, rien ne peut le tuer.
	while current_scene.get_node("Player/RetourAuSpawn").en_cours():
		await process_frame
	await _images(12)
	_retrouver_la_carte()


func _tout_est_perdu(quand: String) -> void:
	_verifier(_joueur.personnage.obtenir_niveau() == 1 and _joueur.personnage.equipement.vers_dictionnaire() == {"arme": "dague_rouillee"}
		and _joueur.inventaire.pieces == 0 and _joueur.inventaire.compter(POTION) == 0 and _joueur.personnage.est_vivant()
		and [ARME, "hache:rare", "cuirasse:rare"].all(func(cle: String) -> bool: return _compter(cle) == 0)
		and _auto.coffre.cases().is_empty(), "%s : niveau, équipement, or, potions et coffre, plus rien" % quand)


# La reprendre, l'équiper, l'ôter, la remettre : toujours une seule.
func _reprendre_et_remettre() -> void:
	await _ouvrir_le_coffre()
	await _clic_droit(_case(_fenetre.grille_coffre, ARME))
	_joueur.equiper("arme", ARME)
	await _images()
	_verifier(_joueur.personnage.equipement.obtenir("arme") == ARME and _compter(ARME) == 1, "reprise et portée")
	_joueur.desequiper("arme")
	await _images()
	await _clic_droit(_case(_fenetre.grille_sac, ARME))
	_verifier(_auto.coffre.compter(ARME) == 1 and _compter(ARME) == 1, "remise au coffre")


# --- Quitter -------------------------------------------------------------------

func _tester_la_fermeture() -> void:
	print("\n-- Déposer une arme, quitter, relancer, la reprendre --")
	_verifier(_auto.coffre.compter(ARME) == 1, "l'arme est au coffre")
	_auto.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_verifier(_compter_ecrit(ARME) == 1, "écrite une fois en fermant la fenêtre")
	await _relancer()
	_verifier(_auto.coffre.compter(ARME) == 1 and _compter(ARME) == 1 and _joueur.inventaire.compter(POTION) == 47, "relancé : elle est au coffre")
	await _reprendre_et_remettre()


func _tester_quitter_mort() -> void:
	for noir in [false, true]:
		for fenetre in [true, false]:
			print("\n-- Quitter pendant la mort : %s, %s --" % ["écran noir" if noir else "pendant la chute",
				"fenêtre fermée" if fenetre else "retour à l'accueil"])
			_joueur.inventaire.ajouter("hache:rare")
			_auto.coffre.ajouter(ARME)
			_auto.demander_sauvegarde()
			await _images()
			_verifier(_compter_ecrit("hache:rare") == 1 and _compter_ecrit(ARME) == 1, "la partie d'avant est écrite")
			_joueur.personnage.definir_pv(0)
			await _images(20)
			var retour: Node = current_scene.get_node("Player/RetourAuSpawn")
			while noir and (retour._voile == null or retour._voile.color.a < 1.0):
				_passer_l_ecran_de_fin()
				await process_frame
			_verifier(retour.en_cours(), "la scène de la mort est en cours")
			if fenetre:
				_auto.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
			else:
				_auto.conclure()  # ce que fait « Changer de carte » (menu_pause.gd)
			_verifier(_compter_ecrit("hache:rare") == 0 and _compter_ecrit(ARME) == 0, "écrit : le sac et le coffre perdus")
			await _relancer()
			_tout_est_perdu("relancé")


# --- La souris et le clavier ----------------------------------------------------

func _souris(evenement: InputEventMouse, ou: Vector2) -> void:
	evenement.position = ou
	evenement.global_position = ou
	root.push_input(evenement, true)


func _bouton(ou: Vector2, appui: bool, bouton: MouseButton) -> void:
	var evenement := InputEventMouseButton.new()
	evenement.button_index = bouton
	evenement.pressed = appui
	_souris(evenement, ou)


func _bouger(ou: Vector2, masque: int) -> void:
	var evenement := InputEventMouseMotion.new()
	evenement.button_mask = masque
	evenement.relative = Vector2(20, 20)
	_souris(evenement, ou)


func _glisser(de: Control, vers: Control) -> void:
	await _glisser_vers(de, vers.get_global_rect().get_center())


func _glisser_vers(de: Control, arrivee: Vector2) -> void:
	var depart := de.get_global_rect().get_center()
	_bouger(depart, 0)
	_bouton(depart, true, MOUSE_BUTTON_LEFT)
	_bouger(depart + Vector2(14, -14), MOUSE_BUTTON_MASK_LEFT)
	_bouger(arrivee, MOUSE_BUTTON_MASK_LEFT)
	_bouton(arrivee, false, MOUSE_BUTTON_LEFT)
	await _images()


func _clic_droit(sur: Control) -> void:
	var ou := sur.get_global_rect().get_center()
	_bouger(ou, 0)
	_bouton(ou, true, MOUSE_BUTTON_RIGHT)
	_bouton(ou, false, MOUSE_BUTTON_RIGHT)
	await _images()


func _touche(code: Key) -> void:
	for appui in [true, false]:
		var evenement := InputEventKey.new()
		evenement.physical_keycode = code
		evenement.keycode = code
		evenement.pressed = appui
		root.push_input(evenement)
	await _images()


# Sur Jeanzantest, l'écran de fin attend « Recommencer » (vagues_chateau.gd).
func _passer_l_ecran_de_fin() -> void:
	var vagues := current_scene.get_node_or_null("Vagues")
	if vagues != null and vagues.get("_ecran") != null and vagues._ecran.est_ouvert():
		vagues._ecran._fermer()
