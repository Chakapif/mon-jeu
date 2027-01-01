extends SceneTree
## =============================================================================
## test_porte_mcp.gd — L'assistant agit dans la partie ouverte (porte_mcp.gd)
## =============================================================================
##   godot --headless --path . -s res://scripts/test_porte_mcp.gd
## Le serveur MCP devant le vrai jeu : outils/porte_mcp/test_bout_en_bout.py

const Cartes := preload("res://scripts/cartes.gd")
const PorteMCP := preload("res://scripts/porte_mcp.gd")
const PassageFichiers := preload("res://scripts/passage_fichiers.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Butin := preload("res://scripts/butin.gd")
const DOSSIER := "user://test_porte"
const PARTIE := "user://test_porte/partie.json"
const TROP_FORT := 203
## Le code de la porte. Seul le passage écrit des fichiers, dans son dossier.
const CODE := ["porte_mcp", "actions_essai", "commandes_terminal", "lignes_ajoutees", "passage_fichiers"]
const JAMAIS := ["OS.execute", "OS.create_", "OS.shell_open", "OS.kill", "Expression", "GDScript", "source_code",
	"str_to_var", "Server", "Socket", "StreamPeer", "PacketPeer", "HTTP", "ENet", "JavaScript"]
const ECRIRE := ["FileAccess.WRITE", "READ_WRITE", "DirAccess", "ResourceSaver", "ConfigFile", "save_"]
const FICHE := "res://scripts/bdd/data/fiches_essais/actions_essai.json"
const DUREE_MAX := 400.0  # s


class FausseListe extends Node:
	var lignes := []

	func lire() -> Dictionary:
		return Commandes.reponse(true, "%d lignes" % lignes.size(), {"lignes": lignes})

	func ajouter(ligne: Dictionary) -> Dictionary:
		lignes.append(ligne)
		return Commandes.reponse(true, "Ajoutée")

	func cocher(id: String, coche: bool) -> Dictionary:
		for ligne in lignes:
			if ligne["id"] == id:
				ligne["coche"] = coche
		return Commandes.reponse(true, "Cochée")

	func retirer(id: String) -> Dictionary:
		lignes = lignes.filter(func(ligne: Dictionary) -> bool: return ligne["id"] != id)
		return Commandes.reponse(true, "Retirée")


var _echecs := 0
var _numero := 0
var _joueur: Node
var _sauvegarde: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _ouvrir(chemin: String) -> Node:
	var ancienne := current_scene
	if chemin != "":
		change_scene_to_file(chemin)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != ancienne and current_scene.is_node_ready():
			break
	await _images(30)
	return current_scene


func _lire(nom: String) -> String:
	return FileAccess.get_file_as_string(DOSSIER.path_join(nom))


func _ecrire(ligne: String) -> void:
	var chemin := DOSSIER.path_join("porte_demandes.jsonl")
	var fichier := FileAccess.open(chemin, FileAccess.READ_WRITE)
	fichier.seek_end()
	fichier.store_line(ligne)


# Comme le fait le serveur MCP : une ligne de demande, puis la réponse de même id.
func _demander(action: String, parametres = {}, en_plus := {}) -> Dictionary:
	_numero += 1
	var demande := {"id": "essai-%d" % _numero, "action": action, "parametres": parametres,
		"secret": JSON.parse_string(_lire("porte.json")).get("secret", "")}
	demande.merge(en_plus, true)
	_ecrire(JSON.stringify(demande))
	return await _reponse(demande["id"])


func _reponse(id: String, combien := 1) -> Dictionary:
	var fin := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < fin:
		await process_frame
		var siennes := []
		for ligne in _lire("porte_reponses.jsonl").split("\n", false):
			var lue = JSON.parse_string(ligne)
			if lue is Dictionary and lue["id"] == id:
				siennes.append(lue)
		if siennes.size() >= combien:
			return siennes.back()
	return {"ok": false, "texte": "(aucune réponse)", "donnees": {}}


func _dernier_message(terminal: Node) -> String:
	return terminal._conversations.onglets[0]["messages"].back()["texte"]


func _portes() -> Array:
	return root.get_children().filter(func(n: Node) -> bool: return n is PorteMCP)


func _nouvelle_porte() -> Node:
	var porte := PorteMCP.new()
	porte.passage = PassageFichiers.new(DOSSIER)
	root.add_child(porte)
	return porte


func _code_sans_commentaires(chemin: String) -> String:
	return "\n".join(Array(FileAccess.get_file_as_string(chemin).split("\n")).filter(
		func(ligne: String) -> bool: return not ligne.strip_edges().begins_with("#")))


func _copies() -> Array:
	return Array(DirAccess.get_files_at(DOSSIER)).filter(func(f: String) -> bool: return ".avant-assistant-" in f)


func _effacer() -> void:
	if DirAccess.dir_exists_absolute(DOSSIER):
		for fichier in DirAccess.get_files_at(DOSSIER):
			DirAccess.remove_absolute(DOSSIER.path_join(fichier))
		DirAccess.remove_absolute(DOSSIER)


func _lancer() -> void:
	create_timer(DUREE_MAX).timeout.connect(func() -> void:
		print("  [ECHEC] test arrêté en route : une erreur plus haut")
		quit(1))
	_effacer()
	_joueur = root.get_node("Joueur")
	_sauvegarde = root.get_node("Sauvegarde")
	var debug := root.get_node("Debug")

	print("\n-- Fermée partout où il faut --")
	await _ouvrir(Cartes.CARTES["jeu"]["scene"])
	debug.regler_terminal(true)
	await _images(5)
	_verifier(_portes().is_empty() and not Catalogue.systeme_actif("actions_essai"), "carte de jeu : fermée")
	for cas in [[true, ["--terminal"], false, true], [true, ["--debug"], false, false],
			[false, ["--terminal"], false, false], [true, ["--terminal"], true, false]]:
		_verifier(debug.porte_permise(cas[0], cas[1], cas[2]) == cas[3], "système %s, %s, version publiée %s : %s" % [
			"allumé" if cas[0] else "éteint", cas[1][0], "oui" if cas[2] else "non", "ouverte" if cas[3] else "fermée"])
	var refus := Commandes.executer("/objet_donner epee")
	_verifier("éteintes" in refus and _joueur.inventaire.compter("epee") == 0, "carte de jeu, tapé au chat : « %s »" % refus)

	# Même allumé par « /systeme » ou par des réglages repris de la carte d'essai.
	for reglages in ["", "essai+jeanzantest"]:
		Catalogue.choisir_reglages(reglages)
		Catalogue.forcer_systeme("actions_essai", true)
		var actif: bool = Catalogue.systeme_actif("actions_essai")
		_verifier(not actif and not debug.porte_permise(actif, ["--terminal"], false),
			"réglages « %s » : réservée à la carte d'essai, fermée" % (reglages if reglages != "" else "jeu"))
	Catalogue.choisir_reglages("")

	await _ouvrir(Cartes.CARTES["essai"]["scene"])
	_verifier(Catalogue.systeme_actif("actions_essai") and _portes().is_empty(), "carte d'essai sans --terminal : fermée")
	Catalogue.forcer_systeme("vagues", false)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	var terminal := get_first_node_in_group("terminal")
	terminal.dossier = DOSSIER
	current_scene.get_node("Essais/PanneauF1").invincible(true)

	print("\n-- Ce que son code ne fait jamais --")
	for nom: String in CODE:
		var interdits: Array = JAMAIS + ([] if nom == "passage_fichiers" else ECRIRE)
		var trouves := interdits.filter(_code_sans_commentaires("res://scripts/%s.gd" % nom).contains)
		_verifier(trouves.is_empty(), "%s.gd : ni commande du système, ni réseau%s %s" % [
			nom, "" if nom == "passage_fichiers" else ", ni fichier écrit", trouves])
	var neuve := PorteMCP.new()
	_verifier(neuve.passage._dossier == "user://messages", "le passage écrit dans le dossier du jeu")
	neuve.free()

	var journal: Array[String] = []
	debug.ligne_notee.connect(func(ligne: String) -> void: journal.append(ligne))

	print("\n-- L'annonce --")
	var porte := _nouvelle_porte()
	await _images(5)
	var annonce: Dictionary = JSON.parse_string(_lire("porte.json"))
	var noms: Array = annonce["actions"].map(func(a: Dictionary) -> String: return a["nom"])
	_verifier(annonce["secret"].length() == 32 and "etat" in noms and "kill" in noms and "systeme" in noms
		and not "print" in noms and not "aide" in noms, "%d actions, les commandes du chat avec" % noms.size())
	var secret: String = annonce["secret"]
	porte.free()
	_verifier(JSON.parse_string(_lire("porte.json")) == {"ouverte": false}, "fermée : le fichier le dit, sans secret")
	_ecrire(JSON.stringify({"id": "vieille", "secret": secret, "action": "heros", "parametres": {"pieces": 9}}))
	porte = _nouvelle_porte()
	await _images(20)
	_verifier(JSON.parse_string(_lire("porte.json"))["secret"] != secret, "un secret neuf à chaque ouverture")
	_verifier(not "vieille" in _lire("porte_reponses.jsonl") and _joueur.inventaire.pieces != 9,
		"une demande d'avant n'est pas rejouée")

	print("\n-- Ce qui est refusé --")
	var pieces: int = _joueur.inventaire.pieces
	for cas in [
			["heros", {"pieces": 5}, {"secret": secret}, "Secret"], ["heros", {"pieces": 5}, {"secret": null}, "Secret"],
			["executer", {"code": "quit()"}, {}, "inconnue"], ["heros", {"or": 5}, {}, "inconnu"],
			["heros", {"pieces": "beaucoup"}, {}, "entier"], ["heros", {"pieces": 1.5}, {}, "entier"],
			["heros", {"niveau": 5000}, {}, "va de"], ["heros", {"niveau": 61, "pieces": 5}, {}, "1 à 60"],
			["heros", {"vie": 0}, {}, "au moins 1"], ["heros", {}, {}, "Rien"], ["heros", [5], {}, "objet"],
			["objets_plafonner", {}, {}, "manque"], ["objet_donner", {"objet": "epe"}, {}, "epee"],
			["objet_donner", {"objet": "potion_vie", "niveau": 5}, {}, "équipe"],
			["ennemis_appeler", {"pnj": "gaspard"}, {}, "squelette"], ["teleporter", {"lieu": "lune"}, {}, "lac"]]:
		var reponse := await _demander(cas[0], cas[1], cas[2])
		_verifier(not reponse["ok"] and cas[3] in reponse["texte"], "%s %s : « %s »" % [cas[0], cas[1], reponse["texte"]])
	_ecrire("ceci n'est pas du JSON")
	_ecrire(JSON.stringify({"id": "enorme", "secret": secret, "x": "a".repeat(20000)}))
	_verifier((await _demander("etat"))["ok"], "une ligne illisible ou énorme est ignorée, la suite marche")
	_verifier(_joueur.inventaire.pieces == pieces and _joueur.personnage.obtenir_niveau() == 1, "rien n'a changé")

	print("\n-- Les objets de niveau %d --" % TROP_FORT)
	_sauvegarde.chemin = PARTIE
	_sauvegarde.demarrer()
	_sauvegarde.suivre(current_scene.get_node("Player"))
	await _images(5)
	_verifier(_sauvegarde.actif, "partie d'essai écrite à part")
	var sac: Inventaire = _joueur.inventaire
	var epee := "epee:rare:%d" % TROP_FORT
	var casque := "casque:epique:%d" % TROP_FORT
	for cle in [epee, "potion_vie", casque, "epee:rare:12"]:
		sac.ajouter(cle)
	_joueur.personnage.equipement.equiper_objet("arme", epee)
	_joueur.personnage.equipement.equiper_objet("casque", casque)
	_sauvegarde.coffre.ajouter(epee)
	_sauvegarde.coffre.ajouter(casque)
	_joueur.barre_objets[0] = epee
	_joueur.barre_objets[1] = "potion_vie"
	_joueur.marchand.rachats.append({"cle": casque, "quantite": 1, "prix": 7})
	_sauvegarde.au_sol.append({"cle": epee, "quantite": 1, "position": [0.0, 0.0, 0.0]})
	await _images(5)
	var avant := sac.cases()
	var copies := _copies().size()
	var reponse := await _demander("objets_plafonner", {"niveau": 60})
	await _images(5)
	_verifier(reponse["ok"] and reponse["texte"] == "8 objets ramenés au niveau 60", "« %s »" % reponse["texte"])
	var attendues := avant.duplicate(true)
	for pile in attendues:
		if not pile.is_empty():
			pile["cle"] = str(pile["cle"]).replace(":%d" % TROP_FORT, ":60")
	_verifier(sac.cases() == attendues, "sac : mêmes objets, mêmes cases")
	_verifier(sac.compter("epee:rare:12") == 1 and sac.compter("potion_vie") == 1, "les autres n'ont pas bougé")
	_verifier(_joueur.personnage.equipement.obtenir("arme") == "epee:rare:60"
		and _joueur.personnage.equipement.obtenir("casque") == "casque:epique:60", "équipement toujours porté")
	_verifier(_sauvegarde.coffre.compter("epee:rare:60") == 1 and _sauvegarde.coffre.compter("casque:epique:60") == 1,
		"coffre personnel")
	_verifier(_joueur.barre_objets.slice(0, 2) == ["epee:rare:60", "potion_vie"], "barre d'objets")
	_verifier(_joueur.marchand.rachats.back() == {"cle": "casque:epique:60", "quantite": 1, "prix": 7}, "à racheter, même prix")
	_verifier(_sauvegarde.au_sol.back()["cle"] == "epee:rare:60", "au sol")
	_verifier(_dernier_message(terminal) == "8 objets ramenés au niveau 60", "le joueur le lit dans l'onglet 1")
	_verifier(copies == 0 and _copies().size() == 1, "la partie est copiée avant le premier changement")
	var copie := _lire(_copies()[0])
	_verifier(copie.count(":%d" % TROP_FORT) >= 6 and not ":60" in copie, "la copie est bien celle d'avant")
	reponse = await _demander("objets_plafonner", {"niveau": 60})
	_verifier(reponse["ok"] and reponse["donnees"]["changes"] == 0 and _copies().size() == 1,
		"recommencer ne change rien : « %s »" % reponse["texte"])

	print("\n-- Un objet --")
	reponse = await _demander("objet_donner", {"objet": "ecu", "rarete": "rare", "niveau": 7})
	_verifier(reponse["donnees"].get("cle") == "ecu:rare:7:force" and sac.compter("ecu:rare:7:force") == 1, reponse["texte"])
	reponse = await _demander("objet_changer", {"cle": "ecu:rare:7:force", "niveau": 9, "rarete": "epique"})
	_verifier(sac.compter("ecu:epique:9:force") == 1 and sac.compter("ecu:rare:7:force") == 0, reponse["texte"])
	reponse = await _demander("objet_retirer", {"cle": "ecu:epique:9:force"})
	_verifier(reponse["ok"] and sac.compter("ecu:epique:9:force") == 0, reponse["texte"])
	_verifier(not (await _demander("objet_retirer", {"cle": "ecu:epique:9:force"}))["ok"], "retirer ce qu'on n'a pas : refusé")
	reponse = await _demander("objet_donner", {"objet": "cape", "rarete": "rare"})
	_verifier(reponse["donnees"].get("cle") == Butin.au_niveau(_joueur, "cape", "rare"), "sans niveau : celui du héros, « %s »" % reponse["texte"])
	reponse = await _demander("objet_donner", {"objet": "epee", "niveau": 3, "quantite": 200})
	_verifier(not reponse["ok"] and sac.compter("epee:commun:3") == 0, "sac trop petit : « %s »" % reponse["texte"])

	print("\n-- Le héros --")
	var p: Personnage = _joueur.personnage
	reponse = await _demander("heros", {"niveau": 60, "pieces": 12345, "reputation": 3})
	_verifier(p.obtenir_niveau() == 60 and sac.pieces == 12345 and _joueur.quetes.reputation() == 3, reponse["texte"])
	reponse = await _demander("heros", {"niveau": 10, "vie": 42, "mana": 5, "pieces": 0, "reputation": 0})
	_verifier(p.obtenir_niveau() == 10 and p.obtenir_pv() == 42 and "mana 5" in reponse["texte"] and sac.pieces == 0
		and _joueur.quetes.reputation() == 0, "et en arrière : " + reponse["texte"])
	var vie_au_niveau_10: int = p.obtenir_pv_max()
	p.perdre_les_niveaux()
	p.gagner_niveaux(9)
	_verifier(p.obtenir_pv_max() == vie_au_niveau_10, "vie maximum : celle d'un niveau 10 gagné en jouant")
	reponse = await _demander("teleporter", {"lieu": "lac"})
	var corps: Node3D = get_first_node_in_group("joueur")
	_verifier(reponse["ok"] and corps.global_position.distance_to(Vector3.ZERO) > 20.0, reponse["texte"])

	print("\n-- Les ennemis --")
	# Ceux de la carte vont et viennent : on ne compte que les siens.
	var appeles := func() -> int:
		return get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return "action" in e.get_meta("origine", "")).size()
	reponse = await _demander("ennemis_appeler", {"pnj": "squelette_guerrier", "nombre": 3})
	_verifier(appeles.call() == 3, reponse["texte"])
	reponse = await _demander("etat")
	var etat: Dictionary = reponse["donnees"]
	_verifier(etat["ennemis_proches"].size() >= 3 and etat["ennemis_proches"][0]["distance"] < 15.0, reponse["texte"])
	_verifier(etat["heros"]["niveau"] == 10 and etat["equipement"]["arme"]["cle"] == "epee:rare:60"
		and etat["sac"].size() == sac.places_prises() and etat["carte"] == "essai", "l'état est le bon")
	reponse = await _demander("ennemis_retirer")
	await _images(3)
	_verifier(appeles.call() == 0 and reponse["donnees"]["retires"] == 3, reponse["texte"])
	await _demander("ennemis_appeler", {"pnj": "squelette_guerrier"})
	reponse = await _demander("kill")
	_verifier("tué" in reponse["texte"], "/kill passe par la même liste : « %s »" % reponse["texte"])

	print("\n-- Chat ouvert, message, capture --")
	terminal.ouvrir()
	_verifier(paused and (await _demander("etat"))["ok"], "jeu en pause : elle répond")
	terminal.fermer()
	await _demander("message", {"texte": "Bonjour [b]toi[/b]"})
	_verifier(_dernier_message(terminal) == "Bonjour [b]toi[/b]", "message affiché tel quel")
	_verifier(not (await _demander("capture"))["ok"], "capture sans fenêtre : refusée, sans erreur")
	var chat_visible := []
	terminal.prendre_image = func() -> Image:
		chat_visible.append(terminal.visible)
		return Image.create(1600, 900, false, Image.FORMAT_RGB8)
	reponse = await _demander("capture")
	_verifier(chat_visible == [false] and terminal.visible, "l'image ne montre pas le chat : ses onglets sont privés")
	_verifier(reponse["ok"] and FileAccess.file_exists(DOSSIER.path_join(reponse["donnees"].get("image", "?"))),
		"capture : %s" % reponse["donnees"])

	print("\n-- Deux fois la même demande --")
	await _demander("heros", {"pieces": 100}, {"id": "double"})
	sac.gagner_pieces(1)
	_ecrire(JSON.stringify({"id": "double", "action": "heros", "parametres": {"pieces": 100},
		"secret": JSON.parse_string(_lire("porte.json"))["secret"]}))
	await _reponse("double", 2)
	_verifier(sac.pieces == 101, "elle n'agit qu'une fois")

	print("\n-- Au chat --")
	terminal.envoyer("/heros niveau=12")
	_verifier(p.obtenir_niveau() == 12, "/heros niveau=12 : « %s »" % _dernier_message(terminal))
	terminal.envoyer("/objets_plafonner 50")
	_verifier(sac.compter("epee:rare:50") == 1, "/objets_plafonner 50 : « %s »" % _dernier_message(terminal))
	terminal.envoyer("/objets_plafonner beaucoup")
	_verifier("entier" in _dernier_message(terminal), "« %s »" % _dernier_message(terminal))
	_verifier("réservée" in Commandes.executer("/message coucou"), "/message n'est pas pour le joueur")

	print("\n-- La liste « à tester » --")
	# Un double : la vraie liste est dans panneau_essais.gd, avec son propre test.
	for vraie in get_nodes_in_group("liste_a_tester"):
		vraie.remove_from_group("liste_a_tester")
	_verifier("Pas de liste" in (await _demander("essais_lire"))["texte"], "carte sans liste : dit clairement")
	var liste := FausseListe.new()
	liste.add_to_group("liste_a_tester")
	root.add_child(liste)
	var deja := journal.size()
	await _demander("essai_ajouter", {"texte": "Ouvrir la porte", "id": "porte", "trace": "tour ouverte"})
	var notees := journal.slice(deja)
	_verifier(not notees.is_empty() and not notees.any(func(l: String) -> bool: return "tour ouverte" in l or "Ouvrir" in l),
		"au journal, une ligne ajoutée ne se coche pas elle-même : %s" % [notees])
	await _demander("essai_cocher", {"id": "porte"})
	reponse = await _demander("essais_lire")
	_verifier(reponse["donnees"].get("lignes") == [{"texte": "Ouvrir la porte", "id": "porte", "fiche": "", "trace": "tour ouverte",
		"coche": true}], "ajouter, cocher, lire : %s" % reponse["donnees"])
	await _demander("essai_retirer", {"id": "porte"})
	_verifier(liste.lignes.is_empty(), "retirer")
	liste.free()

	print("\n-- La trace de sa fiche d'essai --")
	var trace := RegEx.create_from_string(JSON.parse_string(FileAccess.get_file_as_string(FICHE))["trace"])
	var tracees := journal.filter(func(ligne: String) -> bool: return trace.search(ligne) != null)
	for debut in ["[porte] objets_plafonner", "[terminal] /heros niveau=12"]:
		_verifier(tracees.any(func(ligne: String) -> bool: return ligne.begins_with(debut)), "au journal : « %s »" % debut)
	_verifier(not tracees.any(func(ligne: String) -> bool: return "ouverte" in ligne or "refusé" in ligne or "] etat" in ligne),
		"ouvrir la porte, lire ou être refusé ne compte pas comme un essai")

	print("\n-- Les réglages --")
	reponse = await _demander("reglages")
	var cles: Dictionary = reponse["donnees"]["reglages_d_essai"]
	_verifier(cles.get("foudre.portee") == true and reponse["donnees"]["systemes"]["bois"] == true, reponse["texte"])
	var vieille := current_scene
	reponse = await _demander("reglage", {"cle": "foudre.portee", "essai": false})
	_verifier(reponse["ok"], reponse["texte"])
	reponse = await _demander("reglages")
	_verifier(current_scene != vieille and reponse["donnees"].get("reglages_d_essai", {}).get("foudre.portee") == false,
		"une demande faite pendant le rechargement attend la nouvelle carte")
	await _images(30)
	_verifier(_portes().size() == 1 and _copies().size() == 1, "la porte reste ouverte, sans autre copie")

	await _ouvrir(Cartes.CARTES["jeu"]["scene"])
	_verifier("éteintes" in (await _demander("heros", {"pieces": 5}))["texte"], "carte de jeu : même une porte oubliée n'y change rien")
	debug._porte = porte
	debug.regler_porte(Catalogue.systeme_actif("actions_essai"))
	await _images(5)
	_verifier(_portes().is_empty() and JSON.parse_string(_lire("porte.json")) == {"ouverte": false}, "carte de jeu : elle se ferme")
	_effacer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
