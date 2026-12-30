extends SceneTree
## Tests headless de la sauvegarde automatique :
##   godot --headless --path . --script res://scripts/test_sauvegarde_auto.gd
## Ne travaille que sur des fichiers à part, jamais sur la partie du joueur.

const Joueur := preload("res://scripts/joueur.gd")
const Sauvegarde := preload("res://scripts/sauvegarde.gd")

const CHEMIN := "user://test_auto.json"
const ICI := Vector3(3.0, 0.0, 3.0)
## Les fichiers du joueur : aucun test ne les écrit (#269).
const VRAIS := ["user://sauvegarde.json", "user://sauvegarde_jeu.json", "user://manches.cfg", "user://accueil.cfg"]

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--ecrivain="):
			_ecrire_sans_fin(argument.substr("--ecrivain=".length()))
			return
		if argument.begins_with("--disque-plein="):
			_ecrire_sur_disque_plein(argument.substr("--disque-plein=".length()))
			return
	_lancer()


func _lancer() -> void:
	var vrais := VRAIS.map(_empreinte)
	_nettoyer()
	await process_frame
	await _tester_quitter_et_relancer()
	await _tester_position_invalide()
	_tester_copie_de_secours()
	_tester_fichier_abime()
	_tester_objets_inconnus()
	_tester_disque_plein()
	_tester_version_refusee()
	_tester_valeurs_abimees()
	await _tester_zero_pv()
	_tester_quittee_en_combat()
	_tester_compte_et_capacites()
	await _tester_quete()
	await _tester_alerte_en_jeu()
	await _tester_arret_brutal()
	_tester_garde_fou()
	for i in VRAIS.size():
		_verifier(_empreinte(VRAIS[i]) == vrais[i], "%s intact (%s)" % [VRAIS[i], vrais[i]])
	_nettoyer()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _empreinte(chemin: String) -> String:
	return FileAccess.get_md5(chemin) if FileAccess.file_exists(chemin) else "absente"


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_auto"):
			DirAccess.remove_absolute("user://" + fichier)


## La partie en cours enregistrée ({position, joueur}), ou {}.
func _lire() -> Dictionary:
	var analyse = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return analyse.get("partie", {}) if typeof(analyse) == TYPE_DICTIONARY else {}


func _ecrire(donnees: Dictionary) -> void:
	var fichier := FileAccess.open(CHEMIN, FileAccess.WRITE)
	fichier.store_string(JSON.stringify(donnees))
	fichier.close()


func _relire_tout() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _ouvrir_scene() -> Node:
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _images(5)
	return scene


func _tester_quitter_et_relancer() -> void:
	print("\n-- Quitter puis relancer --")
	var auto: Node = root.get_node("Sauvegarde")
	var joueur: Node = root.get_node("Joueur")
	_verifier(not auto.actif, "en --headless, la sauvegarde automatique est coupée")

	auto.chemin = CHEMIN
	auto.demarrer()
	var scene := await _ouvrir_scene()
	var corps: CharacterBody3D = scene.get_node("Player")
	var perso: Personnage = joueur.personnage

	perso.ajouter_experience(Catalogue.experience_requise(1) + 7)
	await _images(2)
	_verifier(int(_lire().get("joueur", {}).get("personnage", {}).get("niveau", 0)) == 2, "écrite à la montée de niveau")

	joueur.inventaire.ajouter("epee")
	joueur.inventaire.ajouter("potion_vie", 4)
	joueur.equiper("arme", "epee")
	var quete: EtatQuete = joueur.quetes.enregistrer_quete("essai", 3)
	quete.commencer()
	quete.avancer_etape()
	perso.modifier_pv(-30)
	perso.depenser_mana(120)
	corps.global_position = ICI
	await _images(30)
	var attendu: Dictionary = joueur.vers_dictionnaire()
	var position := corps.global_position
	scene.free()  # quitter : le joueur sort de l'arbre
	_verifier(_lire().has("joueur"), "écrite en quittant")

	joueur.charger_dictionnaire(Joueur.new().vers_dictionnaire())
	auto.demarrer()
	scene = await _ouvrir_scene()
	corps = scene.get_node("Player")
	var relu: Dictionary = joueur.vers_dictionnaire()
	for cle in ["niveau", "experience", "points_de_vie", "mana", "equipement"]:
		_verifier(relu["personnage"][cle] == attendu["personnage"][cle], "%s : %s" % [cle, relu["personnage"][cle]])
	_verifier(relu["inventaire"] == attendu["inventaire"], "sac : %s" % [relu["inventaire"]])
	_verifier(relu["quetes"] == attendu["quetes"], "quête à l'étape 1")
	_verifier(corps.global_position.distance_to(position) < 0.1, "position : %s (quittée en %s)" % [corps.global_position, position])

	auto.demander_sauvegarde()
	perso.modifier_pv(-5000)
	await _images(3)
	var ecrit: Dictionary = _lire()["joueur"]["personnage"]
	var depart: Vector3 = scene.get_node("SpawnPoint").global_position
	var x := float(_lire()["position"]["x"])
	_verifier(int(ecrit["points_de_vie"]) == perso.obtenir_pv_max() and absf(x - depart.x) < 0.1, "à la mort : écrite après le retour au départ, rien de perdu")
	_verifier(_lire()["joueur"]["inventaire"] == JSON.parse_string(JSON.stringify(attendu["inventaire"])),
		"le sac survit à la mort")

	DirAccess.remove_absolute(CHEMIN)
	auto._minuterie.timeout.emit()
	await _images(2)
	_verifier(_lire().has("joueur") and auto._minuterie.wait_time == 60.0, "écrite par la minuterie (60 s)")
	DirAccess.remove_absolute(CHEMIN)
	auto.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_verifier(_lire().has("joueur"), "écrite à la fermeture de la fenêtre")
	scene.free()

	# Un vrai second processus relit la même partie et la réécrit en quittant.
	var avant: Dictionary = _lire()["joueur"]
	var sortie: Array = []
	var code := OS.execute(OS.get_executable_path(), [
		"--headless", "--path", ProjectSettings.globalize_path("res://"), "--quit-after", "120",
		"--", "--carte=essai", "--sauvegarde=" + ProjectSettings.globalize_path(CHEMIN),
	], sortie, true)
	var apres: Dictionary = _lire().get("joueur", {})
	var sac: Dictionary = apres.get("inventaire", {}).duplicate()
	# La carte d'essai, relancée ici, donne la hache, la pioche, l'arc, l'arbalète, la
	# longue-vue et les tenues.
	for donnee in ["hache_bucheron", "pioche", "arc", "arbalete", "longue_vue", "cuirasse", "cape_elfe", "robe_magicien"]:
		if not avant["inventaire"].has(donnee):
			_verifier(sac.erase(donnee), "donné par la carte d'essai : " + donnee)
	_verifier(
		code == 0 and sac == avant["inventaire"]
		and apres["personnage"]["niveau"] == avant["personnage"]["niveau"]
		and apres["personnage"]["equipement"] == avant["personnage"]["equipement"],
		"relancé dans un autre processus : mêmes niveau, sac, équipement"
	)


func _tester_position_invalide() -> void:
	print("\n-- Position invalide --")
	var auto: Node = root.get_node("Sauvegarde")
	for position in [Vector3(3, -40, 3), Vector3(5000, 0, 5000)]:
		var donnees := _relire_tout()
		donnees["partie"]["position"] = {"x": position.x, "y": position.y, "z": position.z}
		_ecrire(donnees)
		auto.demarrer()
		var scene := await _ouvrir_scene()
		var ecart: Vector3 = scene.get_node("Player").global_position - scene.get_node("SpawnPoint").global_position
		_verifier(Vector2(ecart.x, ecart.z).length() < 0.1, "%s renvoie au départ" % position)
		scene.free()
	auto.actif = false


func _tester_copie_de_secours() -> void:
	print("\n-- Copie de secours --")
	var auto := Sauvegarde.new()
	auto.chemin = CHEMIN
	var joueur := Joueur.new()
	auto.sauvegarder(Vector3(1, 0, 0), joueur)
	var premiere := _empreinte(CHEMIN)
	auto.sauvegarder(Vector3(2, 0, 0), joueur)
	_verifier(
		_empreinte(CHEMIN + Sauvegarde.SUFFIXE_SECOURS) == premiere and _empreinte(CHEMIN) != premiere,
		"la sauvegarde précédente est gardée à côté"
	)
	auto.free()
	joueur.free()


func _tester_fichier_abime() -> void:
	print("\n-- Fichier abîmé --")
	for fichier_ancien in DirAccess.get_files_at("user://"):
		if fichier_ancien.begins_with("test_auto.json.abime-"):
			DirAccess.remove_absolute("user://" + fichier_ancien)
	var auto: Node = root.get_node("Sauvegarde")
	DirAccess.remove_absolute(CHEMIN)
	var fichier := FileAccess.open(CHEMIN, FileAccess.WRITE)
	fichier.store_string('{"version": 4, "joueur": {"person')
	fichier.close()
	auto.demarrer()
	var mis_de_cote := Array(DirAccess.get_files_at("user://")).filter(
		func(f: String) -> bool: return f.begins_with("test_auto.json.abime-") and not f.ends_with(".precedent"))
	_verifier(auto.actif and not FileAccess.file_exists(CHEMIN) and mis_de_cote.size() == 1, "mis de côté : %s" % [mis_de_cote])
	auto.actif = false


func _tester_objets_inconnus() -> void:
	print("\n-- Objets qui n'existent plus --")
	var auto: Node = root.get_node("Sauvegarde")
	var ancien := Joueur.new()
	ancien.inventaire.ajouter("obj_0001", 2)
	ancien.inventaire.ajouter("epee")
	ancien.personnage.equipement.equiper_objet("casque", "obj_0002")
	auto.sauvegarder(Vector3.ZERO, ancien)
	var relu := Joueur.new()
	_verifier(
		auto.charger(relu)["reussite"] and relu.inventaire.vers_dictionnaire() == {"epee": 1}
		and relu.personnage.equipement.obtenir("casque") == "",
		"anciens identifiants ignorés, le reste est gardé"
	)
	ancien.free()
	relu.free()


# Issue #77, cas 1 : un processus limité à des fichiers de 1 Ko (ulimit) voit
# son écriture échouer comme sur un disque plein.
func _tester_disque_plein() -> void:
	print("\n-- Disque plein --")
	if not OS.has_feature("linux"):
		print("(test propre à Linux)")
		return
	var auto := Sauvegarde.new()
	auto.chemin = CHEMIN
	var joueur := Joueur.new()
	auto.sauvegarder(Vector3.ZERO, joueur)
	var avant := _empreinte(CHEMIN)
	# Par un fichier : OS.execute abîme les "$" passés en argument.
	var script := FileAccess.open("user://test_auto.sh", FileAccess.WRITE)
	script.store_string("trap '' XFSZ\nulimit -f 1\nexec \"$@\"\n")
	script.close()
	var code := OS.execute("/bin/bash", [
		ProjectSettings.globalize_path("user://test_auto.sh"),
		OS.get_executable_path(), "--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://scripts/test_sauvegarde_auto.gd",
		"--", "--disque-plein=" + ProjectSettings.globalize_path(CHEMIN),
	])
	_verifier(
		code == 3 and _empreinte(CHEMIN) == avant and not FileAccess.file_exists(CHEMIN + ".tmp"),
		"écriture impossible : sauvegarder() renvoie false, ancienne sauvegarde intacte (code %d)" % code
	)
	auto.free()
	joueur.free()


func _ecrire_sur_disque_plein(chemin: String) -> void:
	var auto := Sauvegarde.new()
	auto.chemin = chemin
	var joueur := Joueur.new()
	for i in 500:
		joueur.inventaire.ajouter("objet_%05d" % i)
	quit(0 if auto.sauvegarder(Vector3.ZERO, joueur) else 3)


# Issue #77, cas 2.
func _tester_version_refusee() -> void:
	print("\n-- Version plus récente --")
	var auto := Sauvegarde.new()
	auto.chemin = CHEMIN
	_ecrire({"version": 99, "partie": {"joueur": {"personnage": {"niveau": 12}}}})
	var ancienne := _empreinte(CHEMIN)
	var joueur := Joueur.new()
	var resultat := auto.charger(joueur)
	auto.sauvegarder(Vector3.ZERO, joueur)
	auto.sauvegarder(Vector3.ZERO, joueur)
	var gardee := Array(DirAccess.get_files_at("user://")).any(
		func(f: String) -> bool: return _empreinte("user://" + f) == ancienne)
	_verifier(resultat["raison"] == "version_incompatible" and gardee, "refusée, puis toujours là après deux écritures")
	auto.free()
	joueur.free()


# Issue #77, cas 3 : une seule valeur abîmée ne coûte qu'elle-même.
func _tester_valeurs_abimees() -> void:
	print("\n-- Valeurs abîmées --")
	var auto := Sauvegarde.new()
	auto.chemin = CHEMIN
	var source := Joueur.new()
	source.personnage.definir_niveau(12)
	source.personnage.definir_nom("Alaric")
	source.inventaire.ajouter("epee", 1)
	source.inventaire.ajouter("potion_vie", 3)
	auto.sauvegarder(Vector3(1, 0, 1), source)
	var saine := _relire_tout()
	for cas in ["nom", "quantite", "position", "version"]:
		var donnees := saine.duplicate(true)
		match cas:
			"nom": donnees["partie"]["joueur"]["personnage"]["nom"] = 42
			"quantite": donnees["partie"]["joueur"]["inventaire"]["epee"] = null
			"position": donnees["partie"]["position"]["x"] = null
			"version": donnees["version"] = null
		_ecrire(donnees)
		var joueur := Joueur.new()
		var resultat := auto.charger(joueur)
		var bien: bool
		if cas == "version":
			bien = resultat.get("raison") == "version_incompatible"
		else:
			bien = (resultat.get("reussite", false) and joueur.personnage.obtenir_niveau() == 12
				and joueur.inventaire.compter("potion_vie") == 3
				and joueur.inventaire.compter("epee") == (0 if cas == "quantite" else 1)
				and joueur.personnage.obtenir_nom() == ("Héros" if cas == "nom" else "Alaric")
				and resultat["position"].is_finite() == (cas != "position"))
		_verifier(bien, "%s abîmé : %s" % [cas, "refusée avec sa raison" if cas == "version" else "seule cette valeur est perdue"])
		joueur.free()
	source.free()
	auto.free()


# Issue #77, cas 4.
func _tester_zero_pv() -> void:
	print("\n-- Partie enregistrée à 0 PV --")
	var auto: Node = root.get_node("Sauvegarde")
	var joueur: Node = root.get_node("Joueur")
	var mort := Joueur.new()
	mort.personnage.definir_pv(0)
	auto.sauvegarder(ICI, mort)
	mort.free()
	auto.demarrer()
	var scene := await _ouvrir_scene()
	var ecart: Vector3 = scene.get_node("Player").global_position - scene.get_node("SpawnPoint").global_position
	_verifier(
		joueur.personnage.obtenir_pv() == joueur.personnage.obtenir_pv_max() and Vector2(ecart.x, ecart.z).length() < 0.1,
		"debout au départ, tous les PV"
	)
	scene.free()
	auto.actif = false


# Le combat final, sur une carte où la mort ne fait pas tout perdre. Quand elle fait
# tout perdre : test_boss_final_ossature.gd.
func _tester_quittee_en_combat() -> void:
	print("\n-- Partie quittée en plein combat final --")
	var auto: Node = root.get_node("Sauvegarde")
	var joueur: Node = root.get_node("Joueur")
	var parti := Joueur.new()
	parti.personnage.gagner_niveaux(7)
	parti.personnage.modifier_pv(-50)
	parti.inventaire.ajouter("potion_vie", 3)
	auto.sauvegarder(ICI, parti)
	_verifier(not _lire().has("quitter_tue"), "sans combat, aucune marque")
	auto.quitter_tue = true
	auto.sauvegarder(ICI, parti)
	_verifier(_lire().get("quitter_tue") == true, "la marque est écrite")
	auto.demarrer()
	_verifier(not auto.mort_en_quittant and joueur.personnage.obtenir_niveau() == 8 and auto._position_relue == null,
		"le jeu s'est arrêté net : rien n'est perdu, retour au départ")
	auto.quitter_tue = true
	auto._part_expres = true
	auto.sauvegarder(ICI, parti)
	auto._part_expres = false
	auto.demarrer()
	var neuf := Joueur.new()
	_verifier(joueur.personnage.obtenir_niveau() == 1
		and joueur.inventaire.vers_dictionnaire() == neuf.inventaire.vers_dictionnaire(), "quittée exprès puis relue, elle fait tout perdre")
	neuf.free()
	_verifier(auto.mort_en_quittant and auto._position_relue == null
		and joueur.personnage.obtenir_pv() == joueur.personnage.obtenir_pv_max(), "retour au départ, tous les PV")
	auto.sauvegarder(ICI, parti)
	_verifier(not _lire().has("quitter_tue"), "payée une fois, elle a disparu")
	var abimee := _relire_tout()
	abimee["partie"]["quitter_tue"] = "oui"
	abimee["partie"]["quitte_expres"] = true
	_ecrire(abimee)
	auto.demarrer()
	_verifier(not auto.mort_en_quittant and joueur.personnage.obtenir_niveau() == 8, "une marque abîmée ne coûte rien")
	parti.free()
	auto.actif = false


func _tester_compte_et_capacites() -> void:
	print("\n-- Compte, et capacité ajoutée à la classe --")
	var auto := Sauvegarde.new()
	auto.chemin = CHEMIN
	auto.compte = {"essai": 1.0}
	var joueur := Joueur.new()
	auto.sauvegarder(Vector3.ZERO, joueur)
	var donnees := _relire_tout()
	donnees["partie"]["joueur"]["personnage"]["sorts"] = {"connus": ["dash"], "barre": ["dash", "", "", ""]}
	_ecrire(donnees)
	auto.compte = {}
	var relu := Joueur.new()
	auto.charger(relu)
	_verifier(auto.compte == {"essai": 1.0}, "le compte est rangé à part et relu")
	_verifier(
		relu.personnage.sorts.connait("coup_rapide") and relu.personnage.sorts.obtenir_barre()[0] == "dash",
		"les capacités manquantes de la classe sont apprises, la barre garde sa place"
	)
	auto.free()
	joueur.free()
	relu.free()


# La quête (#69) : avancement sauvegardé, écriture demandée quand on la rend.
func _tester_quete() -> void:
	print("\n-- Quête --")
	var auto: Node = root.get_node("Sauvegarde")
	var joueur: Node = root.get_node("Joueur")
	var quetes: GestionnaireQuetes = joueur.quetes
	if not quetes.has_method("rendre"):
		print("(quête #69 pas encore dans cette branche : non testé)")
		return
	DirAccess.remove_absolute(CHEMIN)
	joueur.charger_dictionnaire(Joueur.new().vers_dictionnaire())
	auto.demarrer()
	var scene := await _ouvrir_scene()
	var id := "quete_squelettes"
	quetes.accepter(id)
	for i in 10:
		quetes.noter_mort("squelette")
	_verifier(quetes.rendre(id, joueur.personnage), "la quête se rend")
	await _images(2)
	var ecrite: Dictionary = _lire().get("joueur", {}).get("quetes", {}).get(id, {})
	_verifier(int(ecrite.get("fois_rendue", 0)) == 1, "écrite dès que la quête est rendue")
	quetes.accepter(id)
	quetes.noter_mort("squelette")
	scene.free()
	quetes.charger_dictionnaire({})
	auto.demarrer()
	_verifier(
		quetes.nombre_rendues(id) == 1 and quetes.situation(id) == "en_cours" and quetes.progres(id) == 1,
		"relue : rendue 1 fois, en cours à 1 squelette"
	)
	auto.actif = false


func _tester_alerte_en_jeu() -> void:
	print("\n-- Faute de données visible en jeu --")
	var copie := "user://test_auto_fautes"
	DirAccess.make_dir_recursive_absolute(copie)
	for nom in DirAccess.get_files_at("res://scripts/bdd/data"):
		if not nom.ends_with(".json"):
			continue
		var texte := FileAccess.get_file_as_string("res://scripts/bdd/data/" + nom)
		if nom == "objets.json":
			texte = texte.replace("\"valeur\": 40", "\"valeur\": \"quarante\"")
		var fichier := FileAccess.open(copie.path_join(nom), FileAccess.WRITE)
		fichier.store_string(texte)
		fichier.close()
	Catalogue.dossier = copie
	Catalogue.recharger()
	var scene := await _ouvrir_scene()
	var texte_affiche: Node = scene.get_node("AlerteDonnees").find_child("Texte", true, false) if scene.has_node("AlerteDonnees") else null
	_verifier(
		texte_affiche != null and texte_affiche.text.contains("objets.json") and texte_affiche.text.contains("epee"),
		"bandeau en jeu avec le fichier et l'entrée"
	)
	scene.free()
	var sac := Joueur.new()
	sac.inventaire.ajouter("epee")
	var auto := Sauvegarde.new()
	auto.chemin = CHEMIN
	auto.sauvegarder(Vector3.ZERO, sac)
	var relu := Joueur.new()
	auto.charger(relu)
	_verifier(relu.inventaire.compter("epee") == 1, "l'objet à l'entrée fautive reste dans le sac")
	Catalogue.dossier = ""
	Catalogue.recharger()
	auto.free()
	sac.free()
	relu.free()


# Processus fils : réécrit sans arrêt une grosse partie, jusqu'à être tué.
func _ecrire_sans_fin(chemin: String) -> void:
	var auto := Sauvegarde.new()
	auto.chemin = chemin
	var joueur := Joueur.new()
	for i in 20000:
		joueur.inventaire.ajouter("objet_%05d" % i)
	while true:
		auto.sauvegarder(Vector3.ZERO, joueur)


func _tester_arret_brutal() -> void:
	print("\n-- Arrêt brutal pendant une écriture --")
	var intactes := 0
	var coupees := 0
	for essai in 5:
		DirAccess.remove_absolute(CHEMIN)
		var fils := OS.create_process(OS.get_executable_path(), [
			"--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--script", "res://scripts/test_sauvegarde_auto.gd",
			"--", "--ecrivain=" + ProjectSettings.globalize_path(CHEMIN),
		])
		var limite := Time.get_ticks_msec() + 60000
		while not FileAccess.file_exists(CHEMIN) and Time.get_ticks_msec() < limite:
			await create_timer(0.05).timeout
		# On attend qu'un fichier temporaire soit en cours, puis on tue.
		while not FileAccess.file_exists(CHEMIN + ".tmp") and Time.get_ticks_msec() < limite:
			OS.delay_usec(100)
		OS.kill(fils)
		await create_timer(0.3).timeout
		if FileAccess.file_exists(CHEMIN + ".tmp"):
			coupees += 1
		if _lire().get("joueur", {}).get("inventaire", {}).size() == 20000:
			intactes += 1
		DirAccess.remove_absolute(CHEMIN + ".tmp")
	_verifier(intactes == 5, "%d/5 sauvegardes entières après arrêt brutal (%d coupées en pleine écriture)" % [intactes, coupees])


func _tester_garde_fou() -> void:
	print("\n-- Garde-fou --")
	var auto := Sauvegarde.new()
	var joueur := Joueur.new()
	_verifier(not auto.sauvegarder(Vector3.ZERO, joueur), "en --headless, la partie du joueur est refusée à l'écriture")
	auto.free()
	joueur.free()
	# Une manche recommencée, comme après une mort : la fin du test relit le carnet.
	root.get_node("Sauvegarde").recommencer()
