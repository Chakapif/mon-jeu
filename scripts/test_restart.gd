extends SceneTree
## =============================================================================
## test_restart.gd — /restart : une partie neuve sans fermer le jeu, Jeanzantest seulement
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_restart.gd
## Par les vrais fichiers. Tapée une fois, rien ne change ; confirmée à temps, la partie
## est celle d'après une mort, à tout moment. Les autres cartes n'en savent rien.

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Aide := preload("res://scripts/aide_commandes.gd")
const Catalogue := preload("res://scripts/bdd/catalogue.gd")
const FICHIER := "user://test_restart.json"
const ECRIT := "user://test_restart_jeanzantest.json"
const MEMOIRE := "user://test_restart_jeanzantest_evenements.json"
const QUETE := "quete_vagues"
const IMAGES_PAR_S := 60
## Un combat contre Cethiel bien entamé, comme dans test_cethiel_au_reveil.gd.
const COMBAT := '{"acquis":{"iles":true},"etat":{"etape":2.0,"lieu_boss":[62.7087783813477,20.2459125518799,-66.1883926391602],"morts":[],"phase":"combat","releves":1.0,"vie_dragon":[7100,1]},"manche":10}'

var _echecs := 0
var _messages := OS.get_cache_dir().path_join("test_restart_%d" % OS.get_process_id())  # le chat du test
var _auto: Node
var _joueur: Node
var _neuve := {}      # ce qu'a une toute première partie
var _morts := 0       # fois où le héros est tombé à 0
var _ailleurs := {}   # carte -> ce qu'on y a laissé
var _reponses := {}   # carte -> ce que /restart y répondait avant


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_nettoyer()
	_auto.chemin_carnet = "user://test_restart_manches.cfg"
	_auto._automatique = true  # comme en jeu, dans ces fichiers-là
	_auto._autre_chemin = FICHIER
	_joueur.personnage.pv_change.connect(func(pv: int, _pv_max: int) -> void: _morts += int(pv <= 0))

	await _jouer_sur_les_autres_cartes()
	await _ouvrir("jeanzantest")
	_neuve = _etat()
	_dans_l_aide()
	if Commandes.existe("restart"):
		await _sans_confirmer()
		await _confirmer_trop_tard()
		await _avec_un_mot_derriere()
		await _comme_apres_une_mort()
		await _en_pleine_vague()
		await _contre_cethiel()
		await _devant_les_cartes()
		await _sans_partie_neuve()
		await _en_mourant()
	await _retrouver_les_autres_cartes()

	_auto.actif = false
	_nettoyer()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------

func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_restart"):
			DirAccess.remove_absolute("user://" + fichier)
	DirAccess.remove_absolute(ECRIT + ".tmp")  # le dossier de _sans_partie_neuve()
	for fichier in DirAccess.get_files_at(_messages) if DirAccess.dir_exists_absolute(_messages) else []:
		DirAccess.remove_absolute(_messages.path_join(fichier))
	DirAccess.remove_absolute(_messages)


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _ouvrir(carte: String) -> void:
	paused = false
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _attendre_la_carte(current_scene.get_instance_id() if current_scene != null else 0)


# Vrai si une autre carte que [param ancienne] est ouverte ; ses ennemis ne bougent pas.
func _attendre_la_carte(ancienne: int, images := 1800) -> bool:
	for i in images:
		await process_frame
		if current_scene != null and current_scene.get_instance_id() != ancienne and current_scene.is_node_ready() \
				and current_scene.has_node("Player") and not current_scene.get_node("Player/RetourAuSpawn").en_cours():
			break  # l'écran noir d'une mort est levé
	await _images(12)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	return current_scene != null and current_scene.get_instance_id() != ancienne


# Fermer le jeu ; _ouvrir() le relance.
func _quitter() -> void:
	_auto.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	paused = false
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(20)


func _commander() -> String:
	return Commandes.executer("/restart")


# Tout ce qu'a le héros. La graine des vagues est tirée au hasard, la vie se régénère.
func _etat() -> Dictionary:
	var etat: Dictionary = _joueur.vers_dictionnaire()
	if etat.has("assaut"):
		etat["assaut"].erase("graine")
		etat["assaut"].erase("foule")
		etat["assaut"]["temps_s"] = snappedf(etat["assaut"]["temps_s"], 10.0)
	etat.erase("attentes")
	etat.erase("combat")
	for cle in ["points_de_vie", "mana"]:
		etat["personnage"].erase(cle)
	etat["coffre"] = _auto.coffre.vers_dictionnaire()
	etat["au_sol"] = _auto.au_sol.size()
	return JSON.parse_string(JSON.stringify(etat))


func _ecarts(avant: Dictionary, apres: Dictionary) -> Array:
	return avant.keys().filter(func(cle: String) -> bool: return avant[cle] != apres.get(cle)).map(
		func(cle: String) -> String: return "%s : %s au lieu de %s" % [cle, apres.get(cle), avant[cle]])


# Le fichier de la partie, sans ce que le hasard et l'horloge y mettent.
func _fichier() -> Dictionary:
	var lu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ECRIT))
	lu["partie"]["joueur"]["assaut"].erase("graine")
	if lu["compte"].has("record_vagues"):
		lu["compte"]["record_vagues"]["temps_s"] = snappedf(lu["compte"]["record_vagues"]["temps_s"], 10.0)
	return lu


# De quoi remplir chaque endroit où une partie peut laisser quelque chose.
func _enrichir(vague: int) -> void:
	_joueur.personnage.definir_niveau(14)
	_joueur.inventaire.ajouter("cuirasse:rare")
	_joueur.equiper("torse", "cuirasse:rare")
	_joueur.inventaire.ajouter("potion_vie", 9)
	_joueur.inventaire.gagner_pieces(54321)
	_joueur.marchand.stock = {"hache:legendaire": 1}
	_joueur.bisous = 2
	_joueur.ameliorations.charger_dictionnaire({"acquises": {"vie": 2}, "paliers_choisis": 2})
	_joueur.quetes.passer("quete_premiers_os")
	_joueur.assaut.prochaine = vague + 1
	_joueur.assaut.tues = 40 * vague
	_joueur.assaut.temps_s = 300.0
	_auto.coffre.ajouter("dague:legendaire")
	_auto.au_sol = [{"cle": "ecu:rare", "quantite": 1, "position": [-110.0, 0.5, 60.0]}]
	_auto.compte["cethiel_battu"] = {"total": 1, "premiere": {}}
	await _images(6)


func _vagues() -> Node:
	return current_scene.get_node("Vagues")


func _au_depart() -> bool:
	return current_scene.get_node("Player").global_position.distance_to(current_scene.get_node("SpawnPoint").global_position) < 2.0


# Neuve, debout au départ, et rien ne vient pendant cinq secondes.
func _neuve_et_calme(quand: String) -> void:
	var ecarts := _ecarts(_neuve, _etat())
	_verifier(ecarts.is_empty() and _au_depart(), "%s : une partie neuve, au point de départ %s" % [quand, ecarts])
	var calme := true
	for i in 5 * IMAGES_PAR_S:
		await process_frame
		calme = calme and not _vagues().en_cours() and _vagues().restants() == 0 and not _evenement().est_la_manche()
	_verifier(calme and not _evenement()._acteur("boss").visible and _joueur.personnage.est_vivant() and not paused,
		"%s : aucune vague, aucun boss, le jeu tourne" % quand)


func _evenement() -> Node:
	return current_scene.get_node("Essais/EvenementManche")


# Les deux commandes ; vrai si la carte se recharge, sans mort ni écran de bilan.
func _recommencer(quand: String) -> void:
	var carte := current_scene.get_instance_id()
	var morts := _morts
	_commander()
	_commander()
	_verifier(_morts == morts and _vagues()._ecran == null and _vagues()._bilan.is_empty() and not current_scene.has_node("Player/RetourAuSpawn/EcranFin")
		and get_first_node_in_group("ecran_mort") == null, "%s : ni mort, ni écran de bilan" % quand)
	_verifier(await _attendre_la_carte(carte), "%s : la carte se recharge" % quand)


# --- Les cas ----------------------------------------------------------------------

func _dans_l_aide() -> void:
	print("\n-- Sur Jeanzantest --")
	_verifier("\n/restart : " in "\n" + Commandes.executer("/aide"), "/aide la montre : %s" % (
		Commandes.decrire("restart") if Commandes.existe("restart") else "absente"))


func _sans_confirmer() -> void:
	print("\n-- Tapée une seule fois --")
	await _enrichir(4)
	var avant := _etat()
	var carte := current_scene.get_instance_id()
	var dit := _commander()
	_verifier("/restart" in dit and "10 secondes" in dit and "record" in dit, "elle dit ce qui sera perdu : %s" % dit)
	await _images(3 * IMAGES_PAR_S)
	var ecarts := _ecarts(avant, _etat())
	_verifier(current_scene.get_instance_id() == carte and ecarts.is_empty(), "rien n'a changé %s" % [ecarts])


# La première demande date de trois secondes.
func _confirmer_trop_tard() -> void:
	print("\n-- Confirmée trop tard --")
	var avant := _etat()
	var carte := current_scene.get_instance_id()
	await _images(8 * IMAGES_PAR_S)
	var dit := _commander()
	await _images(IMAGES_PAR_S)
	var ecarts := _ecarts(avant, _etat())
	_verifier(current_scene.get_instance_id() == carte and ecarts.is_empty(), "onze secondes après, rien n'a changé %s" % [ecarts])
	_verifier("10 secondes" in dit, "elle redemande : %s" % dit)
	await _images(8 * IMAGES_PAR_S)
	_commander()
	_verifier(await _attendre_la_carte(carte), "confirmée neuf secondes après, elle compte")
	await _neuve_et_calme("à temps")


# Seul « /restart » tout seul confirme.
func _avec_un_mot_derriere() -> void:
	print("\n-- Avec un mot derrière --")
	for mot: String in ["non", "oui"]:
		await _enrichir(4)
		var avant := _etat()
		var carte := current_scene.get_instance_id()
		_commander()
		var dit := Commandes.executer("/restart " + mot)
		var rechargee := await _attendre_la_carte(carte, 2 * IMAGES_PAR_S)
		var ecarts := _ecarts(avant, _etat())
		_verifier(not rechargee and ecarts.is_empty(), "« /restart %s » ne confirme pas, rien n'a changé %s" % [mot, ecarts])
		_verifier("Annulé" in dit, "elle le dit : %s" % dit)
		carte = current_scene.get_instance_id()
		dit = _commander()
		rechargee = await _attendre_la_carte(carte, 2 * IMAGES_PAR_S)
		_verifier(not rechargee and "10 secondes" in dit, "la demande d'avant est annulée : /restart redemande")
		Commandes.executer("/restart " + mot)


func _comme_apres_une_mort() -> void:
	print("\n-- La même partie neuve qu'après une mort --")
	_auto.compte.clear()
	await _enrichir(4)
	var carte := current_scene.get_instance_id()
	_joueur.personnage.definir_pv(0)
	var ecrit_mort := _fichier()
	(await _attendre_le_bilan())._fermer()
	await _attendre_la_carte(carte)
	var mort := _etat()

	_auto.compte.clear()
	await _enrichir(4)
	carte = current_scene.get_instance_id()
	_commander()
	_commander()
	var ecrit_restart := _fichier()
	_verifier(await _attendre_la_carte(carte), "la carte se recharge")
	var ecarts := _ecarts(mort, _etat())
	_verifier(ecarts.is_empty(), "le héros a la même chose %s" % [ecarts])
	ecarts = _ecarts(ecrit_mort, ecrit_restart)
	_verifier(ecarts.is_empty(), "le fichier aussi, écrit tout de suite %s" % [ecarts])
	_verifier(ecrit_restart["compte"].keys() == ["record_vagues"] and int(ecrit_restart["compte"]["record_vagues"]["vague"]) == 4,
		"le record de la partie perdue est gardé : %s" % [ecrit_restart["compte"]])


func _attendre_le_bilan() -> Node:
	for i in 900:
		await process_frame
		if _vagues()._ecran != null and _vagues()._ecran.est_ouvert():
			break
	return _vagues()._ecran


func _en_pleine_vague() -> void:
	print("\n-- En pleine vague --")
	await _enrichir(2)
	_joueur.quetes.accepter(QUETE)
	for i in 60 * IMAGES_PAR_S:
		await process_frame
		if not _vagues().ennemis_vivants().is_empty():
			break
	_verifier(_vagues().numero == 3 and not _vagues().ennemis_vivants().is_empty(), "témoin : la vague 3 est là")
	_commander()
	await _images(IMAGES_PAR_S)
	_verifier(_vagues().numero == 3 and not _vagues().ennemis_vivants().is_empty(), "une seule fois : la vague continue")
	_commander()  # la première demande tient encore : celle-ci confirme
	await _attendre_la_carte(current_scene.get_instance_id())
	await _neuve_et_calme("en pleine vague")
	_verifier(int(_auto.compte["record_vagues"]["vague"]) == 4, "le record d'avant, meilleur, reste")
	_joueur.quetes.passer("quete_premiers_os")
	_joueur.quetes.accepter(QUETE)
	await _images(30)
	_verifier(_vagues().numero == 1, "Luthien lance ensuite la vague 1")
	await _recommencer("à peine lancée")


func _contre_cethiel() -> void:
	print("\n-- Contre Cethiel et le dragon vert, sur les îles --")
	await _enrichir(9)
	_joueur.quetes.accepter(QUETE)
	await _images(30)
	await _quitter()
	var fichier := FileAccess.open(MEMOIRE, FileAccess.WRITE)
	fichier.store_string(COMBAT)
	fichier.close()
	await _ouvrir("jeanzantest")
	await _images(30)
	_verifier(_vagues().numero == 10 and _evenement().est_la_manche() and _evenement()._acteur("boss").visible
		and _evenement()._corps_du_boss().est_vivant(), "témoin : le combat est en cours")
	current_scene.get_node("Player").global_position = Vector3(62.7, 21.0, -66.2)
	var vol := current_scene.get_node("Player/VolPlane")
	vol.decoller({}, true, "test")
	for i in 3 * IMAGES_PAR_S:
		await physics_frame
		if vol.en_vol_de_combat():
			break
	_verifier(vol.en_vol_de_combat(), "témoin : il vole contre le dragon vert, au-dessus des îles")
	await _recommencer("contre Cethiel")
	_verifier(not current_scene.get_node("Player/VolPlane").actif(), "il ne vole plus")
	await _neuve_et_calme("contre Cethiel")
	_pas_de_combat("contre Cethiel")
	await _quitter()
	await _ouvrir("jeanzantest")
	await _neuve_et_calme("jeu relancé ensuite")
	_pas_de_combat("jeu relancé ensuite")


func _pas_de_combat(quand: String) -> void:
	var lu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MEMOIRE))
	_verifier(lu["etat"].is_empty() and int(lu["manche"]) != 10 and lu["acquis"].get("iles", false),
		"%s : le combat est oublié, les îles restent, comme après une mort" % quand)


func _devant_les_cartes() -> void:
	print("\n-- Devant l'écran des cartes, avec les vraies touches --")
	_joueur.personnage.gagner_niveaux(5)  # une carte à chaque niveau gagné
	await _images(10)
	var choix := current_scene.get_node("EcranChoix")
	choix.ouvrir_un_choix()
	await _images(10)
	_verifier(choix.est_ouvert() and paused, "témoin : trois cartes, le jeu est en pause")
	var carte := current_scene.get_instance_id()
	await _taper("/restart")
	await _images(30)
	_verifier(current_scene.get_instance_id() == carte and choix.est_ouvert() and paused and _joueur.personnage.obtenir_niveau() == 6,
		"une seule fois : les cartes attendent toujours")
	await _taper("/restart")
	_verifier(await _attendre_la_carte(carte, 300), "deux fois : la carte se recharge")
	_verifier(not current_scene.get_node("EcranChoix").est_ouvert(), "plus de cartes à choisir")
	await _neuve_et_calme("devant les cartes")


# Le fichier ne peut pas s'écrire, ou mourir ne fait plus tout perdre : la carte reste ouverte.
func _sans_partie_neuve() -> void:
	print("\n-- La partie neuve ne peut pas s'ouvrir --")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _rester_sur_la_carte("« tout perdu à la mort » éteint")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)
	DirAccess.make_dir_absolute(ECRIT + ".tmp")  # à la place du fichier où la partie s'écrit d'abord
	await _rester_sur_la_carte("fichier impossible à écrire")
	DirAccess.remove_absolute(ECRIT + ".tmp")
	await _recommencer("le fichier s'écrit de nouveau")


func _rester_sur_la_carte(quand: String) -> void:
	await _enrichir(4)
	_joueur.quetes.accepter(QUETE)
	await _images(30)
	var vague: int = _vagues().numero
	var carte := current_scene.get_instance_id()
	_commander()
	var dit := _commander()
	await _images(30)
	_verifier(vague == 5 and current_scene.get_instance_id() == carte and not _vagues().en_cours() and _joueur.assaut.prochaine == 1,
		"%s : la carte reste ouverte, la vague 5 s'arrête, la prochaine est la première" % quand)
	_verifier(_joueur.personnage.obtenir_niveau() == 1 and _joueur.personnage.equipement.obtenir("torse") == ""
		and _joueur.ameliorations.acquises().is_empty(), "%s : niveau, équipement et cartes sont perdus" % quand)
	_verifier(_joueur.inventaire.pieces >= 54321 and _joueur.inventaire.possede("potion_vie") and _auto.coffre.possede("dague:legendaire"),
		"%s : or, potions et coffre restent" % quand)
	_verifier(not "Voilà une partie neuve" in dit and ["Pas de partie neuve", "première", "niveau", "équipement", "cartes", "or", "potions", "coffre"].all(
		func(mot: String) -> bool: return mot in dit), "%s : elle dit tout cela : %s" % [quand, dit])


func _taper(ligne: String) -> void:
	var terminal := get_first_node_in_group("terminal")
	terminal.dossier = _messages  # jamais dans les vrais messages du joueur
	_touche(KEY_ENTER)
	await _images(2)
	_verifier(terminal.est_ouvert(), "Entrée ouvre le chat")
	for lettre in ligne:
		_touche(OS.find_keycode_from_string(lettre.to_upper()) if lettre != "/" else KEY_SLASH, lettre.unicode_at(0))
	_verifier(terminal._ligne.text == ligne, "la frappe arrive dans le chat : « %s »" % terminal._ligne.text)
	_touche(KEY_ENTER)
	await _images(2)


func _touche(code: Key, unicode := 0) -> void:
	for appui in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.unicode = unicode
		e.pressed = appui
		root.push_input(e)


func _en_mourant() -> void:
	print("\n-- Demandée, puis il meurt --")
	await _enrichir(3)
	var carte := current_scene.get_instance_id()
	_commander()
	_joueur.personnage.definir_pv(0)
	await _images(5)
	var dit := _commander()
	await _images(10)
	_verifier(current_scene.get_instance_id() == carte and not "10 secondes" in dit, "la partie est déjà finie, elle le dit : %s" % dit)
	var bilan := await _attendre_le_bilan()
	_verifier(bilan != null, "le bilan de cette mort s'affiche comme avant")
	if bilan != null:
		bilan._fermer()
	await _attendre_la_carte(carte)
	carte = current_scene.get_instance_id()
	dit = _commander()
	await _images(30)
	_verifier(current_scene.get_instance_id() == carte and "10 secondes" in dit, "la partie suivante ne garde pas la demande")


# --- Les autres cartes --------------------------------------------------------------

func _jouer_sur_les_autres_cartes() -> void:
	print("\n-- Les autres cartes, avant --")
	for carte: String in ["jeu", "essai"]:
		await _ouvrir(carte)
		_joueur.personnage.definir_niveau(7)
		_joueur.inventaire.gagner_pieces(777)
		_joueur.inventaire.ajouter("epee")
		await _images(10)
		await _quitter()
		await _ouvrir(carte)
		_ailleurs[carte] = _etat()
		_reponses[carte] = [_commander(), Aide.expliquer("/restart")]
		_verifier(not Commandes.existe("restart") and _reponses[carte][0].begins_with("Commande inconnue"), "%s : %s" % [carte, _reponses[carte][0]])
		await _quitter()
	_ailleurs["fichiers"] = _fichiers_d_ailleurs()


func _fichiers_d_ailleurs() -> Dictionary:
	var empreintes := {}
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_restart") and not "jeanzantest" in fichier and not "manches" in fichier:
			empreintes[fichier] = FileAccess.get_md5("user://" + fichier)
	return empreintes


func _retrouver_les_autres_cartes() -> void:
	print("\n-- Les autres cartes, après --")
	await _quitter()
	_verifier(_ailleurs["fichiers"].size() >= 2 and _fichiers_d_ailleurs() == _ailleurs["fichiers"], "leurs %d fichiers n'ont pas bougé" % _ailleurs["fichiers"].size())
	for carte: String in ["jeu", "essai"]:
		await _ouvrir(carte)
		var ecarts := _ecarts(_ailleurs[carte], _etat())
		_verifier(ecarts.is_empty() and _joueur.inventaire.pieces == 777 and _auto.manche() == 1, "%s : la partie est comme on l'a laissée %s" % [carte, ecarts])
		_verifier(not Commandes.existe("restart") and not "/restart" in Commandes.executer("/aide")
			and [_commander(), Aide.expliquer("/restart")] == _reponses[carte], "%s : /restart y est inconnue, comme avant" % carte)
