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
const ESSAYEE := "histoire_01"  # une ligne dont l'avis se donne à la main
const MAUVAISE := "baton"       # celle qui reçoit la croix
const Panneau := preload("res://scripts/panneau_essais.gd")
const PremiersPasPanneau := preload("res://scripts/premiers_pas_panneau.gd")
## Ce qu'une réponse du jeu dit quand le bouton ne mène nulle part.
const REFUS := ["n'existe pas", "inconnu", "Usage", "Impossible", "indisponible", "éteint", "ne marche que", "Aucun"]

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
	# Une partie neuve montre « Premiers pas » à la place de cette liste, et la cache : ici, comme
	# après « Plus tard ».
	PremiersPasPanneau.plus_tard = true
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
	var sans_detail := []
	for lignes_de: Dictionary in donnees["listes"].values():
		sans_detail += lignes_de["lignes"].filter(func(l: Dictionary) -> bool: return Panneau.detail_de(l["id"]) == "").map(func(l: Dictionary) -> String: return l["id"])
	_verifier(sans_detail.is_empty(), "chaque ligne dit quoi faire et quoi regarder %s" % [sans_detail])
	_verifier(sans_bouton.is_empty(), "carte d'essai et grand siège : chaque ligne a son bouton, aucune « à venir » %s" % [sans_bouton])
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
	# Sans écran, le journal de partie ne s'écrit pas (debug.gd) : la ligne le dit.
	var voulu := "logs/partie_" if root.get_node("Debug").module("log") != null else "Journal éteint"
	_verifier(_panneau._journal.visible and _panneau._journal.text.contains(voulu), "en haut, le fichier où tout va : %s" % _panneau._journal.text)
	var survol: String = _panneau._contenu.get_node(ESSAYEE + "/Case").tooltip_text
	_verifier(survol.begins_with(Panneau.detail_de(ESSAYEE)) and Panneau.detail_de(ESSAYEE).length() > 10, "au survol : ce qu'il faut faire et regarder")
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
		if ligne["commande"] in ["/lieu siege", "/garm", "/benkei"]:
			continue  # une autre carte, un autre monde : le siège s'essaie à la fin, les deux duels ont leur test
		var bouton := _panneau._contenu.get_node(ligne["id"]).get_node_or_null("Aller") as Button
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
		var refus := REFUS.filter(func(m: String) -> bool: return m in dit)
		_verifier(sur_place and (ligne["commande"] == "" or dit != "" and refus.is_empty()), "%s : %s %s" % [ligne["id"], ligne["commande"], dit.get_slice("\n", 0)])
		if ligne["retour"] != "":
			await _revenir(ligne, chat)
		if String(ligne["commande"]).begins_with("/monde "):
			await _voyager(ligne, chat)
		chat.lancer("/stop", "un test")
		chat.lancer("/degats normal", "un test")
		await _images(30)

	print("\n-- Ce qui est coché --")
	_panneau.liste.donner_avis(ESSAYEE, Liste.VA)
	await _images()
	_verifier(_panneau.liste.est_cochee(ESSAYEE) and FileAccess.file_exists(Liste.ETAT_LIVREE) and not FileAccess.file_exists(Liste.FICHIER),
		"gardé chez le joueur, dans son propre fichier")
	await _ouvrir("essai")
	_verifier(_panneau.liste.est_cochee(ESSAYEE), "retrouvé en rouvrant la carte")
	await _essayer_les_avis()

	# Une carte qui se ferme : la liste est déjà sortie quand un autre note encore.
	var liste: Node = _panneau.liste
	_panneau.remove_child(liste)
	root.get_node("Debug").noter("carte", "/lieu siege")  # le siège n'est essayé qu'à la fin : pas encore cochée
	_verifier(not liste.est_cochee("siege"), "sortie de la carte, elle n'écoute plus et ne fait pas d'erreur")
	_panneau.add_child(liste)
	root.get_node("Debug").noter("carte", "/lieu siege")
	_verifier(liste.est_cochee("siege"), "en jeu, la même ligne du journal la coche")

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
	_verifier(_rangees().size() == essai.size() and _panneau.liste.est_cochee(ESSAYEE), "effacée : celle du jeu revient, cochée pareil")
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

	await _essayer_le_siege(donnees["listes"]["grand_siege"]["lignes"])
	_effacer()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# ✓ et ✗ : l'avis du joueur, gardé ; la croix envoie une photo et une phrase au chat et au journal.
func _essayer_les_avis() -> void:
	print("\n-- ✓ et ✗ --")
	var notees: Array[String] = []
	var noter := func(texte: String) -> void: notees.append(texte)
	root.get_node("Debug").ligne_notee.connect(noter)
	var chat: Node = get_first_node_in_group("terminal")
	chat.prendre_image = func() -> Image: return Image.create(64, 36, false, Image.FORMAT_RGB8)
	var rangee: Node = _panneau._contenu.get_node(ESSAYEE)
	_verifier(rangee.has_node("Case") and rangee.has_node("Croix") and rangee.get_node("Case").button_pressed
		and not rangee.get_node("Croix").button_pressed, "chaque ligne a son ✓ et sa ✗ ; la ligne déjà cochée montre ✓")
	var mauvaise: Dictionary = _panneau.liste.lignes.filter(func(l: Dictionary) -> bool: return l["id"] == MAUVAISE)[0]
	_panneau._contenu.get_node(MAUVAISE + "/Croix").pressed.emit()
	await _images(10)
	_verifier(_panneau.liste.avis_de(MAUVAISE) == Liste.VA_PAS and _panneau._contenu.get_node(MAUVAISE + "/Croix").button_pressed
		and not _panneau._contenu.get_node(MAUVAISE + "/Case").button_pressed, "✗ : la ligne ne va pas, et ça se voit")
	_verifier(notees.any(func(t: String) -> bool: return t.begins_with("[avis] ✗") and MAUVAISE in t and mauvaise["texte"] in t and " en (" in t),
		"au journal : le choix, la ligne, son texte et le lieu")
	_verifier(chat.est_ouvert(), "le chat s'ouvre pour dire quoi")
	chat._commenter("la pierre reste éteinte")
	await _images(10)
	var dit: String = chat._conversations.onglets[0]["messages"].back()["texte"]
	_verifier(dit == "✗ %s : la pierre reste éteinte" % mauvaise["texte"], "dans le chat : %s" % dit)
	_verifier(notees.any(func(t: String) -> bool: return t.begins_with("[terminal] remarque") and "la pierre reste éteinte" in t and "image capture_" in t),
		"au journal : la phrase et sa photo")
	chat.fermer()
	_panneau._contenu.get_node(ESSAYEE + "/Case").pressed.emit()
	await _images()
	_verifier(_panneau.liste.avis_de(ESSAYEE) == "" and not _panneau._contenu.get_node(ESSAYEE + "/Case").button_pressed, "✓ une seconde fois : l'avis est retiré")
	_panneau._contenu.get_node(ESSAYEE + "/Case").pressed.emit()
	await _images()
	await _ouvrir("essai")
	_verifier(_panneau.liste.avis_de(ESSAYEE) == Liste.VA and _panneau.liste.avis_de(MAUVAISE) == Liste.VA_PAS
		and _panneau._contenu.get_node(MAUVAISE + "/Croix").button_pressed, "rouverte, la carte garde ✓ et ✗")
	# Un fichier d'avant les deux boutons : ce qui était coché compte comme ✓.
	var ancien := FileAccess.open(Liste.ETAT_LIVREE, FileAccess.WRITE)
	ancien.store_string(JSON.stringify({"lignes": [{"id": "tumulus", "coche": true, "facon": Liste.AU_CLIC}]}))
	ancien.close()
	await _ouvrir("essai")
	_verifier(_panneau.liste.avis_de("tumulus") == Liste.VA and _panneau._contenu.get_node("tumulus/Case").button_pressed,
		"une ancienne case cochée compte comme ✓")
	root.get_node("Debug").ligne_notee.disconnect(noter)
	_panneau.liste.donner_avis(ESSAYEE, Liste.VA)  # la suite compte sur elle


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
	_verifier(ids.all(func(id: String) -> bool: return Panneau.detail_de(id) != ""), "au siège aussi, chaque ligne a ce qu'il faut faire et regarder")
	# Chaque bouton, sans option ; « Revenir » change de carte : essayé à la fin.
	var chat: Node = get_first_node_in_group("terminal")
	for id: String in ids:
		var ligne: Dictionary = _panneau.liste.lignes.filter(func(l: Dictionary) -> bool: return l["id"] == id)[0]
		if ligne["commande"] == "/lieu essai":
			continue
		var messages: Array = chat._conversations.onglets[0]["messages"]
		var avant := messages.size()
		_panneau._contenu.get_node(id + "/Aller").pressed.emit()
		await _images(30)
		var dit: String = messages.back()["texte"] if messages.size() > avant else ""
		_verifier(dit != "" and REFUS.all(func(m: String) -> bool: return m not in dit), "%s : %s %s" % [id, ligne["commande"], dit.get_slice("\n", 0)])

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
	_verifier(root.get_node("Sauvegarde").carte == "essai" and _panneau.liste.sorte == Liste.LIVREE and _panneau._contenu.has_node(ESSAYEE), "« Revenir » ramène à la carte d'essai et à sa liste")


# Un autre monde : il y arrive derrière l'écran noir, il y a un portail pour en revenir, et la carte est rendue.
func _voyager(ligne: Dictionary, chat: Node) -> void:
	var passage: Node = load("res://scripts/mondes/passage_monde.gd").de(get_first_node_in_group("joueur"))
	for i in 600:
		if passage.ailleurs() and not passage._en_route:
			break
		await physics_frame
	var arrive: bool = passage.ailleurs()
	var fiche: Dictionary = passage.mondes().get(passage.nom, {})
	_verifier(arrive and not fiche.get("portail", {}).is_empty(), "%s : arrivé dans « %s », avec son portail de retour" % [ligne["id"], passage.nom])
	chat.lancer("/monde", "un test")
	for i in 600:
		if not passage.ailleurs() and not passage._en_route:
			break
		await physics_frame
	_verifier(arrive and not passage.ailleurs(), "%s : revenu sur la carte" % ligne["id"])


# « Revenir » défait la ligne : sur elle, ou seul à l'écran si le combat cache la liste.
func _revenir(ligne: Dictionary, chat: Node) -> void:
	# Cochée entre-temps, sa rangée a été refaite : le bouton se reprend à chaque fois.
	var sur_la_ligne := func() -> Button: return _panneau._contenu.get_node(ligne["id"] + "/Aller")
	var combat := get_first_node_in_group("boss_final")
	var en_combat: bool = combat != null and combat.en_cours()  # /phase, /plateforme, ou une quête de l'histoire qui y mène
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
