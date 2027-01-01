extends SceneTree
## =============================================================================
## test_commandes_des_joueurs.gd — Un joueur ne lance aucune commande de maître du jeu
## =============================================================================
##   godot --headless --path . -s res://scripts/test_commandes_des_joueurs.gd
## Le repère de la version des joueurs et celui des testeurs sont forcés : c'est notre code, pas le paquet.
## La liste des commandes est prise dans le jeu, carte ouverte. Chacune est tapée au chat : les commandes
## de MJ sont refusées et leur fonction n'est jamais appelée ; les libres marchent ; un mot inconnu reste
## un message. Code 1 si échec.

const Joueurs := preload("res://scripts/commandes_des_joueurs.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Dossier := preload("res://scripts/dossier_de_test.gd")
const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const MaitreDuJeu := preload("res://scripts/maitre_du_jeu.gd")
const Terminal := preload("res://scripts/terminal_test.gd")
const ICI := "user://essai_commandes_des_joueurs"

var _echecs := 0
var _appelees := PackedStringArray()


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _lancer() -> void:
	_verifier(MaitreDuJeu.oui(), "lancé depuis le dépôt : maître du jeu, rien n'est retiré")
	VersionJoueurs.force = 1
	Dossier.force = 1
	Terminal.captures_gardees_depuis = 1 << 62
	_verifier(not MaitreDuJeu.oui(), "version des joueurs : aucun maître du jeu")
	await _sur_une_carte("res://scenes/essai.tscn", true)
	await _sur_une_carte("res://scenes/main.tscn", false)
	VersionJoueurs.force = -1
	Dossier.force = -1
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _attendre(condition: Callable, secondes: float) -> bool:
	var fin := Time.get_ticks_msec() + int(secondes * 1000)
	while not condition.call() and Time.get_ticks_msec() < fin:
		await process_frame
	return condition.call()


func _derniere() -> Dictionary:
	var lignes := FileAccess.get_file_as_string(ICI + "/du_joueur.jsonl").split("\n", false)
	return JSON.parse_string(lignes[-1]) if not lignes.is_empty() else {}


func _sur_une_carte(scene: String, avec_histoire: bool) -> void:
	change_scene_to_file(scene)
	var la := await _attendre(func() -> bool: return current_scene != null and current_scene.scene_file_path == scene \
		and get_first_node_in_group("terminal") != null and current_scene.has_node("Player"), 300.0)
	for i in 30:
		await process_frame
	var chat := get_first_node_in_group("terminal")
	_verifier(la and chat.sans_commandes, "%s : le chat est là, sans commande de MJ" % scene.get_file())
	if not la:
		return
	chat.dossier = ICI
	chat._numero = -1
	var joueur := root.get_node("Joueur")
	var noms := Array(Joueurs.toutes())
	var libres := Joueurs.libres().keys()
	_verifier(noms.size() > 60 and libres.all(func(n: String) -> bool: return n in noms), "%d commandes prises dans le jeu, dont les libres : %s" % [noms.size(), ", ".join(libres)])
	# Leurs fonctions sont remplacées par un compteur, qui dit laquelle serait partie.
	var vraies := {}
	for nom: String in Commandes._table:
		if not nom in libres:
			vraies[nom] = Commandes._table[nom]["fonction"]
			Commandes._table[nom]["fonction"] = func(_recus) -> Variant:
				_appelees.append(nom)
				return Commandes.reponse(true, "partie") if not Commandes.parametres(nom).is_empty() else "partie"
	var avant := JSON.stringify(joueur.vers_dictionnaire())
	var lancees: int = Commandes.lancees
	var mal := PackedStringArray()
	var essais := 0
	for nom: String in noms:
		if nom in libres:
			continue
		for ligne: String in ["/" + nom, "/%s 3" % nom, "/%s niveau=60" % nom.to_upper()]:
			essais += 1
			chat.envoyer(ligne)
			var ecrite := _derniere()
			if ecrite.get("texte") != ligne or ecrite.get("resultat") != MaitreDuJeu.REFUS:
				mal.append(ligne)
	_verifier(mal.is_empty(), "%d lignes de MJ tapées : toutes refusées (« %s ») et gardées dans le fichier %s" % [essais, MaitreDuJeu.REFUS, ", ".join(mal)])
	_verifier(_appelees.is_empty() and Commandes.lancees == lancees and JSON.stringify(joueur.vers_dictionnaire()) == avant, "aucune n'est partie, le héros n'a pas changé %s" % ", ".join(_appelees))
	for nom: String in vraies:
		Commandes._table[nom]["fonction"] = vraies[nom]
	for ligne: String in ["/bonjour tout le monde", "le loup / la bête", "-kill", "/"]:
		chat.envoyer(ligne)
		_verifier(_derniere().get("texte") == ligne and not _derniere().has("resultat"), "« %s » reste un message" % ligne)
	chat.envoyer("/aide")
	var aide: String = _derniere().get("resultat", "")
	_verifier(aide.count("\n") == libres.size() and libres.all(func(n: String) -> bool: return aide.contains("/%s : " % n)) and aide.contains("/print")
		and not noms.any(func(n: String) -> bool: return not n in libres and aide.contains("/" + n + " ")), "/aide : les %d libres et la capture, rien d'autre" % libres.size())
	chat.envoyer("/stop")
	_verifier(_derniere().get("resultat", "") not in ["", MaitreDuJeu.REFUS, Joueurs.RIEN], "/stop répond : %s" % _derniere().get("resultat", ""))
	if not avec_histoire:
		chat.envoyer("/histoire_passer")
		_verifier(_derniere().get("resultat") == Joueurs.RIEN, "sans histoire sur la carte, /histoire_passer le dit")
		return
	var histoire: Node = load("res://scripts/histoire/histoire.gd").ici(current_scene)
	_verifier(histoire != null, "l'histoire est là")
	if histoire == null:
		return
	var etape_avant := str(histoire.deroulement.etape_en_cours().get("id", ""))
	chat.envoyer("/histoire_passer jusqu'au bout")
	var etape_apres := str(histoire.deroulement.etape_en_cours().get("id", ""))
	_verifier(str(_derniere().get("resultat", "")).begins_with("étape passée") and etape_avant != "" and etape_apres != etape_avant, "/histoire_passer fait avancer d'une étape : %s -> %s" % [etape_avant, etape_apres])
	etape_avant = etape_apres
	chat.envoyer("/histoire passer")
	etape_apres = str(histoire.deroulement.etape_en_cours().get("id", ""))
	_verifier(str(_derniere().get("resultat", "")).begins_with("étape passée") and etape_apres != etape_avant, "/histoire passer, avec une espace, fait pareil : %s -> %s" % [etape_avant, etape_apres])
	chat.envoyer("/histoire 12")
	_verifier(_derniere().get("resultat") == MaitreDuJeu.REFUS, "/histoire 12 reste refusée")
	# Les boutons livrés et l'histoire passent par lancer() et Commandes.executer() : rien ne les arrête.
	Commandes.ajouter("essai_du_bouton", "", func(_mots) -> String: return "fait")
	_verifier(chat.lancer("/essai_du_bouton", "un bouton") == "fait" and Commandes.executer("/essai_du_bouton") == "fait", "un bouton et l'histoire lancent toujours leurs commandes")
	chat.envoyer("/essai_du_bouton")
	_verifier(_derniere().get("resultat") == MaitreDuJeu.REFUS, "une commande ajoutée demain est refusée d'office")
	Commandes.oublier("essai_du_bouton")
