extends "res://scripts/test_cadeaux_de_depart.gd"
## =============================================================================
## test_longue_vue_partout.gd — La longue-vue est sur toutes les cartes, tout le temps
## =============================================================================
##   godot --headless --path . -s res://scripts/test_longue_vue_partout.gd
## Parcourt toutes les cartes connues (cartes.gd), mondes compris : une carte neuve y entre
## seule. Pour chacune, une partie neuve, puis après la mort : elle est là, et elle s'ouvre.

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
