extends "res://scripts/test_cadeaux_de_depart.gd"
## =============================================================================
## test_longue_vue_partout.gd — La longue-vue est sur toutes les cartes, tout le temps
## =============================================================================
##   godot --headless --path . -s res://scripts/test_longue_vue_partout.gd
## Parcourt toutes les cartes connues (cartes.gd), mondes compris : une carte neuve y entre
## seule. Pour chacune, une partie neuve, puis après la mort : elle est là, et elle s'ouvre.
## Puis les gestes d'un joueur, avec ses touches et ses clics : la prendre d'où qu'elle soit, viser,
## voler, la ranger. Sur chaque carte, dans chaque monde, sur les plateformes de Sauron, après la
## mort, une partie rouverte et un aller-retour au siège.

const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const VUE := "longue_vue"
## La seule carte qui a le droit de ne pas l'avoir : le game designer n'a pas encore décidé pour
## elle (#243). La même liste est dans catalogue.gd ; une carte ajoutée là-bas fait échouer ce test.
const EN_ATTENTE := {"jeanzantest": ["longue_vue"]}
## La carte de jeu l'aura, dans une PR à part.
const PAS_ENCORE := ["jeu"]


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_longue_vue_partout.cfg"
	_auto.chemin = CHEMIN
	_nettoyer()
	root.size = Vector2i(1280, 720)
	_verifier(Catalogue.EN_ATTENTE_DE_DECISION == EN_ATTENTE, "aucune autre carte n'est en attente : %s" % Catalogue.EN_ATTENTE_DE_DECISION)
	_une_carte_neuve()
	for carte: String in Cartes.CARTES:
		var reglages: String = Cartes.CARTES[carte]["reglages"]
		_verifier(carte in EN_ATTENTE or not reglages.get_slice("+", reglages.get_slice_count("+") - 1) in EN_ATTENTE,
			"%s : ne passe pas par les réglages d'une carte en attente" % carte)
		if carte in EN_ATTENTE or carte in PAS_ENCORE:
			Catalogue.choisir_reglages(reglages)
			_verifier(not Catalogue.systeme_actif(VUE), "%s : éteinte pour l'instant" % carte)
		else:
			await _sur_la_carte(carte)
	await _aller_retour()
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


## Un monde inventé, qui ne dit rien ; puis chaque carte essaie de l'éteindre dans son dossier.
func _une_carte_neuve() -> void:
	print("\n-- Une carte neuve --")
	for couches: String in ["essai+mondes/carte_neuve", "mondes/carte_neuve", "essai+jeanzantest+mondes/carte_neuve"]:
		Catalogue.choisir_reglages(couches)
		_verifier(Catalogue.systeme_actif(VUE), "%s : allumée sans rien écrire" % couches)
	var copie := "user://test_partout/"
	for dossier: String in ["", "essai/", "jeanzantest/"]:
		DirAccess.make_dir_recursive_absolute(copie + dossier)
		for fichier in DirAccess.get_files_at("res://scripts/bdd/data/" + dossier):
			DirAccess.copy_absolute("res://scripts/bdd/data/" + dossier + fichier, copie + dossier + fichier)
	for dossier: String in ["essai", "autre_carte", "mondes/carte_neuve"]:
		DirAccess.make_dir_recursive_absolute(copie + dossier)
		var ecrit := FileAccess.open(copie + dossier + "/systemes.json", FileAccess.WRITE)
		ecrit.store_string(JSON.stringify({VUE: false}))
		ecrit.close()
	Catalogue.dossier = copie
	for couches: String in ["essai", "essai+autre_carte", "essai+mondes/carte_neuve", "essai+jeanzantest+mondes/carte_neuve"]:
		Catalogue.choisir_reglages(couches)
		_verifier(Catalogue.systeme_actif(VUE), "%s : éteinte dans son dossier, allumée quand même" % couches)
	Catalogue.choisir_reglages("essai+jeanzantest")
	_verifier(not Catalogue.systeme_actif(VUE), "Jeanzantest, elle, suit son dossier")
	Catalogue.dossier = ""
	Catalogue.recharger()


func _sur_la_carte(carte: String) -> void:
	print("\n-- %s --" % Cartes.CARTES[carte]["nom"])
	_nettoyer()
	await _rouvrir({"version": 5, "compte": {}}, carte)
	_verifier(Catalogue.systeme_actif(VUE) and _combien() == 1, "partie neuve : elle est dans le sac")
	await _elle_s_ouvre("dès le départ")
	await _rouvrir({}, carte)
	_verifier(_combien() == 1, "partie reprise : toujours une")
	await _les_gestes("partie reprise")
	if carte == "essai":
		await _ailleurs()
	await _mourir()
	await _les_gestes("après une vraie mort")
	_joueur.reinitialiser()  # ce que la mort laisse, au pire : rien
	await _rouvrir({}, carte)
	_verifier(_combien() == 1, "tout perdu : elle revient")
	await _elle_s_ouvre("après la mort")


func _combien() -> int:
	var portes: Array = _joueur.personnage.equipement.vers_dictionnaire().values()
	return _joueur.inventaire.compter(VUE) + portes.count(VUE)


func _elle_s_ouvre(quand: String) -> void:
	var vue: Node = _scene.get_node_or_null("LongueVue")
	if vue == null:
		_verifier(false, "%s : rien ne la fait marcher sur cette carte" % quand)
		return
	_hud.objet_utilise.emit(VUE)
	await _images()
	if _joueur.has_method("tenir_la_longue_vue"):
		_joueur.tenir_la_longue_vue(true)
	for i in 120:  # posé au sol, et la carte a fini de s'ouvrir
		await physics_frame
	vue.ouvrir()
	_verifier(vue.est_ouverte() and paused, "%s : elle s'ouvre, le jeu se fige" % quand)
	vue.fermer()
	await _images()
	_verifier(not paused, "%s : refermée, le jeu repart" % quand)


# --- Les gestes d'un joueur ---------------------------------------------------------------

func _touche(code: Key, appuyee: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = appuyee
	Input.parse_input_event(e)
	await _images()


func _appui(code: Key) -> void:
	await _touche(code, true)
	await _touche(code, false)
	await _images()


func _droit(enfonce: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT
	e.pressed = enfonce
	e.position = root.get_final_transform() * Vector2(640, 300)
	Input.parse_input_event(e)
	Input.flush_buffered_events()


## Attend que [param vrai] le devienne, en pas de physique.
func _jusqu_a(vrai: Callable, au_plus := 600) -> bool:
	for i in au_plus:
		if vrai.call():
			return true
		await process_frame if paused else physics_frame
	return vrai.call()


## Les quatre endroits d'où il la prend, puis une visée et un vol, puis il la range.
func _les_gestes(ou: String) -> void:
	var heros: CharacterBody3D = _scene.get_node("Player")
	var vue: Node = _scene.get_node("LongueVue")
	var vol: Node = heros.get_node("VolMJ")
	var combat: Node = heros.get_node("CombatJoueur")
	combat.intouchable = true  # on juge ses gestes, pas ceux des ennemis
	_joueur.tenir_la_longue_vue(false)
	_hud._fermer_tous_les_panneaux()
	await _jusqu_a(func() -> bool: return heros.is_on_floor() and heros.is_physics_processing() and not vol.actif())
	_joueur.poser_dans_barre(4, VUE)
	var gestes := {"V": _appui.bind(KEY_V),
		"sa case de la barre": func() -> void: _hud.objet_utilise.emit(VUE),
		"un clic dans le sac": func() -> void: _hud.objet_utilise.emit(VUE),
		"un clic dans le profil": func() -> void: _hud.objet_retire.emit(VUE)}
	var rates := []
	for geste: String in gestes:
		for au_sac: bool in [true, false]:
			if au_sac and geste == "un clic dans le profil" or not au_sac and geste == "un clic dans le sac":
				continue
			if au_sac:
				_joueur.desequiper(VUE)
			elif _joueur.longue_vue_portee() == "":
				_joueur.equiper(VUE, VUE)
			await gestes[geste].call()
			await _images()
			if not (_joueur.longue_vue_en_main and _joueur.longue_vue_portee() == VUE and vol.permis):
				rates.append("%s, %s : pas prise" % [geste, "au sac" if au_sac else "à sa place"])
			await gestes[geste].call()
			await _images()
			if _joueur.longue_vue_en_main or _joueur.longue_vue_portee() != VUE or _combien() != 1:
				rates.append("%s : pas rangée" % geste)
	_verifier(rates.is_empty(), "%s : un geste la prend, le même la range %s" % [ou, rates])

	await _appui(KEY_V)
	_droit(true)
	var visee := await _jusqu_a(vue.est_ouverte, 120)
	_droit(false)
	var fermee := await _jusqu_a(func() -> bool: return not vue.est_ouverte() and not paused, 120)
	_verifier(visee and fermee and _joueur.longue_vue_en_main, "%s : clic droit tenu, il vise ; relâché, le jeu repart" % ou)
	await _touche(KEY_SPACE, true)
	var envole := await _jusqu_a(vol.actif, 120)
	var bas := heros.global_position.y
	await _jusqu_a(func() -> bool: return heros.global_position.y > bas + 2.0, 120)
	await _touche(KEY_SPACE, false)
	_verifier(envole and heros.global_position.y > bas + 2.0, "%s : Espace tenu, il vole (%.1f m)" % [ou, heros.global_position.y - bas])
	await _appui(KEY_V)
	var pose := await _jusqu_a(func() -> bool: return not vol.actif(), 900)
	_verifier(pose and not _joueur.longue_vue_en_main, "%s : V, il la range et retombe" % ou)
	combat.intouchable = false


## Les autres mondes, par leur portail, puis chaque plateforme du combat contre Sauron.
func _ailleurs() -> void:
	var heros: CharacterBody3D = _scene.get_node("Player")
	var passage := PassageMonde.de(heros)
	for monde: String in PassageMonde.mondes():
		if monde.begins_with("_"):
			continue
		_joueur.prendre_la_longue_vue()
		_verifier(passage.partir(heros, monde), "monde « %s » : il part" % monde)
		await _jusqu_a(func() -> bool: return passage.ailleurs() and not passage._en_route, 900)
		_verifier(_joueur.longue_vue_en_main, "monde « %s » : allumée au départ, allumée à l'arrivée" % monde)
		await _les_gestes("monde « %s »" % monde)
		passage.revenir(heros)
		await _jusqu_a(func() -> bool: return not passage.ailleurs() and not passage._en_route, 900)
	for element: String in ["air", "eau", "feu", "terre", "foudre"]:
		print("  ", Commandes.executer("/plateforme " + element))
		var boss := get_first_node_in_group("boss_final")
		await _jusqu_a(func() -> bool: return boss.plateforme != null and boss.plateforme.element == element, 600)
		for i in 90:
			await physics_frame
		await _les_gestes("Sauron, plateforme %s" % element)
	_joueur.prendre_la_longue_vue()
	print("  ", Commandes.executer("/phase 0"))
	await _jusqu_a(func() -> bool: return not get_first_node_in_group("boss_final").en_cours(), 600)
	await _images()
	_verifier(_joueur.longue_vue_en_main, "le combat contre Sauron fini : toujours en main")


## Elle en main, un coup mortel : la carte se rouvre, et elle se reprend.
func _mourir() -> void:
	var avant := _scene
	_joueur.prendre_la_longue_vue()
	_joueur.personnage.immortel = false
	_joueur.personnage.repit = false
	_joueur.personnage.protege = false
	_joueur.personnage.modifier_pv(-10000000)
	_verifier(not _joueur.personnage.est_vivant() and not _joueur.longue_vue_en_main, "un coup mortel : elle tombe de ses mains")
	await _jusqu_a(func() -> bool: return _joueur.personnage.est_vivant() and current_scene != null and current_scene.is_node_ready()
		and not current_scene.get_node("Player/RetourAuSpawn").en_cours(), 2400)
	if current_scene != avant:
		await _attendre_la_carte(false)
	_scene = current_scene
	_hud = _scene.get_node("Hud")
	_verifier(_joueur.personnage.est_vivant() and _combien() == 1, "revenu à la vie : il l'a encore")


## Le grand siège a sa partie à lui : au retour, la longue-vue y était au fond du sac, éteinte, et sa
## case vide. Allumée, elle le reste maintenant, à l'aller comme au retour.
func _aller_retour() -> void:
	print("\n-- Entrer au siège, en sortir --")
	for carte: String in ["essai", "grand_siege", "essai"]:
		_nettoyer()
		if _joueur.longue_vue_portee() != "":
			_joueur.poser_dans_barre(4, VUE)
			_joueur.prendre_la_longue_vue()
		var allumee: bool = _joueur.longue_vue_en_main
		await _rouvrir({"version": 5, "compte": {}}, carte)
		await _images()
		if allumee:
			_verifier(_joueur.longue_vue_en_main and _joueur.barre_objets[4] == VUE and _combien() == 1, "%s : en main et dans sa case, comme avant de partir" % carte)
		await _les_gestes("aller-retour, " + carte)
		_joueur.equiper(VUE, VUE)
