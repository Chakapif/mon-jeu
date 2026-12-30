extends "res://scripts/test_cadeaux_de_depart.gd"
## =============================================================================
## test_longue_vue_partout.gd — La longue-vue est sur toutes les cartes, tout le temps
## =============================================================================
##   godot --headless --path . -s res://scripts/test_longue_vue_partout.gd
## Parcourt toutes les cartes connues (cartes.gd), mondes compris : une carte neuve y entre
## seule. Pour chacune, une partie neuve, puis après la mort : elle est là, et elle s'ouvre.
## Puis les gestes d'un joueur, avec ses touches et ses clics : la prendre d'où qu'elle soit, viser,
## voler, la ranger. Sur chaque carte, dans chaque monde, sur les plateformes de Sauron, après la
## mort, dans une partie rouverte, dans une partie de la version 8b631b21e (parties_d_essai/), et
## au siège puis de retour, par le menu et avec son héros.

const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Gestes := preload("res://scripts/gestes_longue_vue.gd")
const VUE := "longue_vue"
## La seule carte qui a le droit de ne pas l'avoir : le game designer n'a pas encore décidé pour
## elle (#243). La même liste est dans catalogue.gd ; une carte ajoutée là-bas fait échouer ce test.
const EN_ATTENTE := {"jeanzantest": ["longue_vue"]}
## La carte de jeu l'aura, dans une PR à part.
const PAS_ENCORE := ["jeu"]
const PARTIES := "res://scripts/parties_d_essai/place_8b631b21e_%s_%s.json"
const A_LUI := "user://test_coffre_partout.json"  # le fichier du joueur, sauvegarde automatique comprise

var _gestes := Gestes.new(self, _verifier)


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
	await _parties_d_avant()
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


func _les_gestes(ou: String) -> void:
	await _gestes.chaque_facon(ou)
	_verifier(_combien() == 1, "%s : toujours une seule" % ou)


## Les autres mondes, par leur portail, puis chaque plateforme du combat contre Sauron.
func _ailleurs() -> void:
	var heros: CharacterBody3D = _scene.get_node("Player")
	var passage := PassageMonde.de(heros)
	for monde: String in PassageMonde.mondes():
		if monde.begins_with("_"):
			continue
		_joueur.prendre_la_longue_vue()
		_verifier(passage.partir(heros, monde), "monde « %s » : il part" % monde)
		await _gestes.jusqu_a(func() -> bool: return passage.ailleurs() and not passage._en_route, 900)
		_verifier(_joueur.longue_vue_en_main, "monde « %s » : allumée au départ, allumée à l'arrivée" % monde)
		await _les_gestes("monde « %s »" % monde)
		passage.revenir(heros)
		await _gestes.jusqu_a(func() -> bool: return not passage.ailleurs() and not passage._en_route, 900)
	for element: String in ["air", "eau", "feu", "terre", "foudre"]:
		print("  ", Commandes.executer("/plateforme " + element))
		var boss := get_first_node_in_group("boss_final")
		await _gestes.jusqu_a(func() -> bool: return boss.plateforme != null and boss.plateforme.element == element, 600)
		for i in 90:
			await physics_frame
		await _les_gestes("Sauron, plateforme %s" % element)
	_joueur.prendre_la_longue_vue()
	print("  ", Commandes.executer("/phase 0"))
	await _gestes.jusqu_a(func() -> bool: return not get_first_node_in_group("boss_final").en_cours(), 600)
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
	_verifier(not _joueur.personnage.est_vivant() and not _joueur.longue_vue_en_main and _gestes.il_est_dit("Tu es mort"),
		"un coup mortel : elle tombe de ses mains, et le chat le dit")
	await _gestes.jusqu_a(func() -> bool:
		return _joueur.personnage.est_vivant() and current_scene != null and current_scene.is_node_ready() \
			and not current_scene.get_node("Player/RetourAuSpawn").en_cours(), 2400)
	if current_scene != avant:
		await _attendre_la_carte(false)
	_scene = current_scene
	_hud = _scene.get_node("Hud")
	_verifier(_joueur.personnage.est_vivant() and _combien() == 1, "revenu à la vie : il l'a encore")


## Des parties écrites par la version 8b631b21e, où V se maintenait : au sac hors de la barre, ce
## qu'il avait en revenant du siège, dans la barre, ou à sa place.
func _parties_d_avant() -> void:
	print("\n-- Les parties de la version d'avant --")
	for carte: String in ["essai", "grand_siege"]:
		for cas: String in ["au_sac", "sac_et_case", "a_sa_place"]:
			_nettoyer()
			_joueur._longue_vue_retenue = {}  # le jeu vient d'être lancé
			_joueur.longue_vue_en_main = false
			await _rouvrir(JSON.parse_string(FileAccess.get_file_as_string(PARTIES % [carte, cas])), carte)
			_verifier(_combien() == 1 and not _joueur.longue_vue_en_main, "%s, %s : elle est là, rangée" % [carte, cas])
			await _gestes.appuyer(KEY_V)
			_verifier(_joueur.longue_vue_en_main, "%s, %s : le premier appui sur V la prend" % [carte, cas])
			await _les_gestes("partie d'avant, %s, %s" % [carte, cas])


## Le siège du menu a sa partie à lui : au retour, elle était au fond du sac, éteinte, et sa case
## vide. Le vrai siège se joue avec la sienne. Allumée, elle le reste, à l'aller comme au retour ;
## rangée aussi. Ici la sauvegarde automatique tourne, comme en jeu.
func _aller_retour() -> void:
	print("\n-- Entrer au siège, en sortir --")
	_nettoyer()
	_auto._automatique = true
	_auto._autre_chemin = A_LUI
	_joueur._longue_vue_retenue = {}
	await _changer_de_carte("essai")
	_joueur.poser_dans_barre(4, VUE)
	await _gestes.appuyer(KEY_V)
	for carte: String in ["grand_siege", "essai", "grand_siege", "essai"]:
		await _changer_de_carte(carte)
		_la_meme_chose("par le menu, " + carte, true)
		await _les_gestes("par le menu, " + carte)
		await _gestes.appuyer(KEY_V)
	_verifier(_auto.partir_en_visite("grand_siege"), "il part au vrai siège, avec sa partie")
	await _attendre_l_ouverture("grand_siege")
	_la_meme_chose("au vrai siège", true)
	await _les_gestes("au vrai siège")
	await _gestes.appuyer(KEY_V)
	print("  ", Commandes.executer("/lieu essai"))
	await _attendre_l_ouverture("essai")
	_la_meme_chose("de retour du vrai siège", true)
	await _les_gestes("de retour du vrai siège")
	await _changer_de_carte("grand_siege")
	await _changer_de_carte("essai")
	_la_meme_chose("rangée avant de partir", false)
	await _les_gestes("puis de retour")
	_auto._automatique = false


func _la_meme_chose(ou: String, allumee: bool) -> void:
	_verifier(_joueur.longue_vue_en_main == allumee and _joueur.barre_objets[4] == VUE and _combien() == 1,
		"%s : %s, dans sa case, comme avant de partir" % [ou, "en main" if allumee else "rangée"])


func _changer_de_carte(carte: String) -> void:
	await _gestes.changer_de_carte(carte)
	await _attendre_l_ouverture(carte)


func _attendre_l_ouverture(carte: String) -> void:
	await _gestes.attendre_la_carte(carte)
	await _attendre_la_carte(false)
	_auto.chemin = _auto.chemin_de(_auto.visite.get("de", carte))  # _attendre_la_carte() met le sien
