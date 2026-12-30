extends SceneTree
## =============================================================================
## test_a_tester_livree.gd — La liste « À tester » livrée avec le jeu
## =============================================================================
## Comme chez quelqu'un qui vient de télécharger le jeu : aucun fichier à lui, et sans
## --terminal.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_a_tester_livree.gd

const Liste := preload("res://scripts/liste_a_tester.gd")
const Fiches := preload("res://scripts/fiches_essais.gd")
const Cartes := preload("res://scripts/cartes.gd")
const COPIE := "user://essai_a_tester.json"

var _echecs := 0
var _panneau: Node


func _initialize() -> void:
	# Une erreur de script arrête _lancer() sans fermer Godot : sans ceci, il tournerait sans fin.
	create_timer(900.0, true, false, true).timeout.connect(func() -> void:
		print("  [ECHEC] pas fini en 900 s : une erreur de script plus haut ?")
		quit(1))
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _images(n := 5) -> void:
	for i in n:
		await process_frame


func _ouvrir(carte: String) -> void:
	var avant := current_scene
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	await _images(60)
	_panneau = current_scene.find_child("PanneauEssais", true, false)


func _effacer() -> void:
	for fichier: String in [Liste.FICHIER, Liste.ETAT, Liste.ETAT_FICHES, Liste.ETAT_LIVREE, COPIE]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)


func _rangees() -> Array:
	return _panneau._contenu.get_children().map(func(r: Node) -> String: return r.name)


func _lancer() -> void:
	root.size = Vector2i(1280, 720)
	root.get_node("Sauvegarde").actif = false
	_effacer()
	Liste.par_le_fichier = false
	await _ouvrir("essai")

	print("\n-- La liste --")
	var donnees := Liste.lire_la_livree()
	var fiches := {}
	for fiche: Dictionary in Fiches.lire():
		fiches[fiche["id"]] = fiche
	for faute: String in Liste.controler(donnees, Cartes.CARTES.keys(), fiches):
		_verifier(false, faute)
	var essai: Array = donnees["listes"]["essai"]["lignes"]
	_verifier(essai.size() >= 10, "%d lignes pour la carte d'essai, version « %s »" % [essai.size(), donnees["version"]])
	_verifier(donnees["listes"]["essai"]["allumee"] and donnees["listes"]["grand_siege"]["allumee"], "allumée sur la carte d'essai et au grand siège")
	var sans_bouton := []
	for lignes_de: Dictionary in donnees["listes"].values():
		sans_bouton += lignes_de["lignes"].filter(func(l: Dictionary) -> bool: return l.get("sans_bouton", false))
	_verifier(sans_bouton.is_empty(), "chaque ligne a son bouton %s" % [sans_bouton])
	var fausse := {"version": "", "listes": {"lune": {"allumee": true, "lignes": []}, "essai": {"allumee": true, "lignes": [
		{"id": "a", "texte": "Regarde le ciel", "commande": "/nimporte_quoi", "au_clic": true},
		{"id": "a", "texte": "Regarde le ciel", "au_clic": true}, {"id": "b", "texte": "Va voir /home/moi", "sans_bouton": true, "au_clic": true},
		{"id": "c", "texte": "Regarde le ciel", "lieu": "ici", "au_clic": true}, {"id": "d", "texte": "Regarde le ciel", "commande": "/vague 1"}, {"texte": "Sans nom"}]}}}
	var fautes := Liste.controler(fausse, Cartes.CARTES.keys(), fiches)
	_verifier(fautes.size() == 9, "neuf fautes voulues, %d trouvées %s" % [fautes.size(), fautes])

	print("\n-- Aucun fichier à soi --")
	_verifier(_panneau.liste.sorte == Liste.LIVREE and _panneau.liste.erreurs.is_empty(), "elle vient du jeu, sans erreur %s" % [_panneau.liste.erreurs])
	_verifier(_panneau.est_ouvert() and _panneau._titre.text == "À tester  0/%d" % essai.size(), "montrée dès l'ouverture : « %s »" % _panneau._titre.text)
	_verifier(_rangees() == essai.map(func(l: Dictionary) -> String: return l["id"]), "toutes ses lignes, dans l'ordre")
	_panneau.basculer()
	await _images()
	_verifier(_panneau.est_ouvert() and _panneau.liste.sorte == Liste.FICHES and _rangees().size() > 100, "F2 : toutes les fiches, %d" % _rangees().size())
	_panneau.basculer()
	await _images()
	_verifier(not _panneau.est_ouvert(), "F2 encore : plus rien")
	_panneau.basculer()
	await _images()
	_verifier(_panneau.est_ouvert() and _panneau.liste.sorte == Liste.LIVREE, "et encore : la liste revient")

	print("\n-- Chaque bouton --")
	var heros: Node3D = get_first_node_in_group("joueur")
	var joueur := root.get_node("Joueur")
	var chat: Node = get_first_node_in_group("terminal")
	var depart := heros.global_position
	for ligne: Dictionary in _panneau.liste.lignes.duplicate():
		if ligne["commande"] in ["/lieu siege", "/garm"]:
			continue  # une autre carte, un autre monde : essayés à la fin
		var bouton := _panneau._contenu.get_node(ligne["id"]).get_node_or_null("Aller") as Button
		if ligne["id"] == "garlon":
			continue  # la clairière de Garlon, un autre monde : essayée à la fin
		if bouton == null:
			_verifier(essai.any(func(l: Dictionary) -> bool: return l["id"] == ligne["id"] and (l.get("sans_bouton", false) or fiches.get(l.get("fiche", ""), {}).has("sans_bouton"))), "%s : pas de bouton, et c'est voulu" % ligne["id"])
			continue
		heros.global_position = depart  # comme en ouvrant la carte : une ligne ne compte pas sur la précédente
		joueur.personnage.immortel = true  # l'essai porte sur le bouton, pas sur le combat
		var messages: Array = chat._conversations.onglets[0]["messages"]
		var avant := messages.size()
		bouton.pressed.emit()
		var sur_place: bool = ligne["commande"] != "" or heros.global_position.distance_to(Vector3(ligne["lieu"][0], ligne["lieu"][1], ligne["lieu"][2])) < 1.0
		await _images(30)
		var dit: String = messages.back()["texte"] if messages.size() > avant else ""
		var refus := ["n'existe pas", "inconnu", "Usage", "Impossible", "indisponible", "éteint", "ne marche que", "Aucun"].filter(func(m: String) -> bool: return m in dit)
		_verifier(sur_place and (ligne["commande"] == "" or dit != "" and refus.is_empty()), "%s : %s %s" % [ligne["id"], ligne["commande"], dit.get_slice("\n", 0)])
		if ligne["retour"] != "":
			await _revenir(ligne, chat)
		chat.lancer("/stop", "un test")
		chat.lancer("/degats normal", "un test")
		await _images(30)

	print("\n-- Ce qui est coché --")
	_panneau.liste.cliquer("lit")
	await _images()
	_verifier(_panneau.liste.est_cochee("lit") and FileAccess.file_exists(Liste.ETAT_LIVREE) and not FileAccess.file_exists(Liste.FICHIER),
		"gardé chez le joueur, dans son propre fichier")
	await _ouvrir("essai")
	_verifier(_panneau.liste.est_cochee("lit"), "retrouvé en rouvrant la carte")

	# Une carte qui se ferme : la liste est déjà sortie quand un autre note encore.
	var liste: Node = _panneau.liste
	_panneau.remove_child(liste)
	root.get_node("Debug").noter("combat", "pluie de flèches : 3 s")
	_verifier(not liste.est_cochee("pluie"), "sortie de la carte, elle n'écoute plus et ne fait pas d'erreur")
	_panneau.add_child(liste)
	root.get_node("Debug").noter("combat", "pluie de flèches : 3 s")
	_verifier(liste.est_cochee("pluie"), "en jeu, la même ligne du journal la coche")

	print("\n-- Le fichier local passe avant --")
	Liste.par_le_fichier = true
	DirAccess.make_dir_recursive_absolute(Liste.DOSSIER)
	var local := FileAccess.open(Liste.FICHIER, FileAccess.WRITE)
	local.store_string("{\"id\": \"a_moi\", \"texte\": \"Une ligne à moi\"}\n")
	local.close()
	_panneau.liste.relire()
	await _images()
	_verifier(_panneau.liste.sorte == Liste.LOCALE and _rangees() == ["a_moi"], "la liste locale remplace celle du jeu %s" % [_rangees()])
	DirAccess.remove_absolute(Liste.FICHIER)
	_panneau.liste.relire()
	await _images()
	_verifier(_rangees().size() == essai.size() and _panneau.liste.est_cochee("lit"), "effacée : celle du jeu revient, cochée pareil")
	Liste.par_le_fichier = false

	print("\n-- Garm, dans un autre monde --")
	_effacer()
	await _ouvrir("essai")
	joueur.personnage.immortel = true
	chat = get_first_node_in_group("terminal")
	_panneau._contenu.get_node("garm/Aller").pressed.emit()
	await _images(240)
	var ailleurs := preload("res://scripts/mondes/passage_monde.gd").de(get_first_node_in_group("joueur"))
	_verifier(ailleurs != null and ailleurs.ailleurs(), "« Y aller » mène dans sa cour : %s" % chat._conversations.onglets[0]["messages"].back()["texte"].get_slice("\n", 0))

	print("\n-- Jeanzantest --")
	_effacer()
	await _ouvrir("jeanzantest")
	_verifier(not _panneau.est_ouvert() and _panneau.liste.sorte == Liste.FICHES and _panneau._titre.text.begins_with("Essais jouables"), "éteinte : rien ne change, F2 montre les fiches")
	var remplie := donnees.duplicate(true)
	remplie["listes"]["jeanzantest"] = {"allumee": true, "lignes": [{"id": "la_mienne", "texte": "Une ligne pour cette carte", "lieu": [0, 0.5, 0], "au_clic": true}]}
	_verifier(Liste.controler(remplie, Cartes.CARTES.keys(), fiches).is_empty(), "une ligne de plus passe le contrôle")
	var copie := FileAccess.open(COPIE, FileAccess.WRITE)
	copie.store_string(JSON.stringify(remplie))
	copie.close()
	var du_jeu: String = Liste.livree
	Liste.livree = COPIE
	await _ouvrir("jeanzantest")
	_verifier(_panneau.est_ouvert() and _rangees() == ["la_mienne"] and _panneau._contenu.has_node("la_mienne/Aller"), "allumée dans les données seulement : la liste est là, bouton compris")
	Liste.livree = du_jeu

	print("\n-- Garlon, dans sa clairière --")
	_effacer()
	await _ouvrir("essai")
	joueur.personnage.immortel = true
	chat = get_first_node_in_group("terminal")
	_panneau._contenu.get_node("garlon/Aller").pressed.emit()
	await _images(240)
	var dans_la_neige := preload("res://scripts/mondes/passage_monde.gd").de(get_first_node_in_group("joueur"))
	_verifier(dans_la_neige != null and dans_la_neige.ailleurs(), "« Y aller » mène dans la clairière : %s" % chat._conversations.onglets[0]["messages"].back()["texte"].get_slice("\n", 0))

	await _essayer_le_siege(donnees["listes"]["grand_siege"]["lignes"])
	_effacer()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# De la carte d'essai au siège par le bouton de la liste. Là-bas : celle du jeu, sauf si le
# joueur a la sienne, qui passe devant ici comme ailleurs. Puis le retour, par le bouton aussi.
func _essayer_le_siege(voulues: Array) -> void:
	print("\n-- Le grand siège --")
	var ids := voulues.map(func(l: Dictionary) -> String: return l["id"])
	_effacer()
	await _ouvrir("essai")
	await _passer("siege")
	_verifier(root.get_node("Sauvegarde").carte == "grand_siege" and _panneau.liste.sorte == Liste.LIVREE and _panneau.est_ouvert(), "« Y aller » mène au siège, sa liste s'ouvre avec la carte")
	_verifier(_rangees() == ids and _panneau.liste.erreurs.is_empty(), "ses %d lignes, sans erreur %s" % [ids.size(), _panneau.liste.erreurs])
	_verifier(ids.all(func(id: String) -> bool: return _panneau._contenu.has_node(id + "/Aller")), "un bouton à chacune")
	_verifier(root.get_visible_rect().encloses(_panneau._cadre.get_global_rect()) and root.get_visible_rect().encloses(_panneau._bouton.get_global_rect()), "tout tient à l'écran")
	_panneau._contenu.get_node("siege_longue_vue/Aller").pressed.emit()
	await _images(30)
	var dit: String = get_first_node_in_group("terminal")._conversations.onglets[0]["messages"].back()["texte"]
	_verifier("ongue-vue" in dit and "n'existe pas" not in dit, "la longue-vue y répond : %s" % dit.get_slice("\n", 0))

	Liste.par_le_fichier = true
	DirAccess.make_dir_recursive_absolute(Liste.DOSSIER)
	var local := FileAccess.open(Liste.FICHIER, FileAccess.WRITE)
	var d_ici := "{\"id\": \"a_moi\", \"texte\": \"Une ligne sans carte\", \"lieu\": [0, 0.5, 0]}\n"
	local.store_string(d_ici)
	local.close()
	await _ouvrir("grand_siege")
	_verifier(_panneau.liste.sorte == Liste.LIVREE and _rangees() == ids, "un fichier local sans ligne pour le siège : les boutons du siège restent")
	_verifier(FileAccess.get_file_as_string(Liste.FICHIER) == d_ici, "et le jeu n'a pas changé ce fichier")
	var fait: Dictionary = _panneau.liste.ajouter({"texte": "Encore une"})
	await _images()  # l'écran suit à l'image d'après
	_verifier(fait["ok"] and _rangees() == ids + ["encore_une"], "une ligne ajoutée au siège vient après les siennes %s" % [_rangees()])
	_verifier(FileAccess.get_file_as_string(Liste.FICHIER).begins_with(d_ici), "la ligne de la carte d'essai est toujours dans le fichier")
	await _ouvrir("essai")
	_verifier(_panneau.liste.sorte == Liste.LOCALE and _rangees() == ["a_moi"], "carte d'essai : la liste locale passe avant, sans les lignes du siège %s" % [_rangees()])
	local = FileAccess.open(Liste.FICHIER, FileAccess.WRITE)
	local.store_string(d_ici + "{\"carte\": \"grand_siege\", \"id\": \"au_siege\", \"texte\": \"Une ligne pour le siège\"}\n")
	local.close()
	await _ouvrir("grand_siege")
	_verifier(_panneau.liste.sorte == Liste.LOCALE and _rangees() == ["au_siege"], "une ligne locale qui nomme le siège y passe avant %s" % [_rangees()])
	fait = _panneau.liste.remplacer([])
	await _images()
	_verifier(fait["ok"] and FileAccess.get_file_as_string(Liste.FICHIER) == d_ici and _rangees() == ids, "vider la liste du siège garde celle de la carte d'essai %s" % [_rangees()])
	DirAccess.remove_absolute(Liste.FICHIER)
	Liste.par_le_fichier = false
	await _ouvrir("grand_siege")
	_verifier(_rangees() == ids, "sans lui, celle du siège revient")
	await _passer("siege_revenir")
	_verifier(root.get_node("Sauvegarde").carte == "essai" and _panneau.liste.sorte == Liste.LIVREE and _panneau._contenu.has_node("feux"), "« Revenir » ramène à la carte d'essai et à sa liste")


# « Revenir » défait la ligne : sur elle, ou seul à l'écran si le combat cache la liste.
func _revenir(ligne: Dictionary, chat: Node) -> void:
	# Cochée entre-temps, sa rangée a été refaite : le bouton se reprend à chaque fois.
	var sur_la_ligne := func() -> Button: return _panneau._contenu.get_node(ligne["id"] + "/Aller")
	var combat := get_first_node_in_group("boss_final")
	var en_combat: bool = combat.en_cours()
	var a_l_ecran: bool = _panneau._retour.is_visible_in_tree() and root.get_visible_rect().encloses(_panneau._retour.get_global_rect())
	_verifier(sur_la_ligne.call().text == "Revenir" and a_l_ecran == en_combat and _panneau.est_ouvert() != en_combat, "%s : « Revenir » %s" % [ligne["id"], "seul à l'écran" if en_combat else "sur la ligne"])
	(_panneau._retour if en_combat else sur_la_ligne.call()).pressed.emit()
	await _images(30)
	var dit: String = chat._conversations.onglets[0]["messages"].back()["texte"]
	_verifier(not combat.en_cours() and not _panneau._retour.visible and _panneau.est_ouvert() and sur_la_ligne.call().text == "Y aller" and "Aucun" not in dit, "%s : revenu, la liste aussi : %s" % [ligne["id"], dit.get_slice("\n", 0)])


## Appuie sur le bouton d'une ligne qui change de carte, et attend l'autre.
func _passer(id: String) -> void:
	var avant := current_scene
	_panneau._contenu.get_node(id + "/Aller").pressed.emit()
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	await _images(60)
	_panneau = current_scene.find_child("PanneauEssais", true, false)
