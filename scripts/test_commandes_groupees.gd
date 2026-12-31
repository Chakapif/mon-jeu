extends SceneTree
## =============================================================================
## test_commandes_groupees.gd — Douze commandes au chat ; la porte ne change pas
## =============================================================================
##   godot --headless --path . -s res://scripts/test_commandes_groupees.gd

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Aide := preload("res://scripts/aide_commandes.gd")
const Groupees := preload("res://scripts/commandes_groupees.gd")
const Lancer := preload("res://scripts/onglet_lancer.gd")
const MESSAGES := "user://essai_commandes_groupees/"
## La liste acceptée. Une de plus demande un accord : range plutôt ta commande sous l'une
## d'elles (« groupe » et « mots » sur sa ligne de chat_lisible.json).
const DOUZE := ["lieu", "boss", "vague", "appeler", "stop", "kill", "immortel", "heros", "sorts", "poser", "montrer", "photo"]
## Tapé -> ce qui part.
const TRADUCTIONS := {
	"/boss sauron 3": ["/phase 3"], "/boss sauron": ["/phase 1"], "/boss feu": ["/plateforme feu"], "/boss Cethiel": ["/cethiel"],
	"/lieu lac": ["/lieu lac"], "/lieu pont des sabres": ["/monde pont_des_sabres"], "/lieu arene": ["/lieu arene"],
	"/lieu cour": ["/lieu chateau"], "/lieu maison": ["/lieu chateau"], "/lieu cour de garm": ["/monde cour_de_garm"],
	"/heros longue vue": ["/longue_vue"], "/heros longue vue commune": ["/longue_vue_commune"], "/lieu retour": ["/monde"],
	"/vague 5": ["/vague 5"], "/vague stop": ["/vague stop"],
	"/appeler squelette 3": ["/ennemis_appeler squelette_guerrier 3"], "/appeler sorcier": ["/ennemis_appeler squelette_mage_feu"],
	"/appeler golem 2": ["/ennemis_appeler squelette_golem 2"], "/appeler géant infernal": ["/geant infernal"],
	"/appeler infernal": ["/infernal"], "/appeler météorite ici": ["/meteorite ici"], "/appeler rocher": ["/rocher"],
	"/kill": ["/kill"], "/stop": ["/stop"], "/immortel": ["/immortel"],
	"/heros niveau 60": ["/heros niveau=60"], "/heros niveau=60": ["/heros niveau=60"], "/heros vie 500 mana 20": ["/heros vie=500 mana=20"],
	"/heros objet epee rare": ["/objet_donner epee rarete=rare"], "/heros objet potion_vie 5": ["/objet_donner potion_vie quantite=5"],
	"/heros degats 1000": ["/degats 1000"], "/heros attaque 10000": ["/degats 10000"],
	"/heros plafonner 30": ["/objets_plafonner 30"], "/heros retirer potion_vie 2": ["/objet_retirer potion_vie 2"],
	"/poser reparer": ["/mur reparer", "/porte reparer"], "/photo l'arbre vole": ["/print l'arbre vole"], "/photo": ["/print"],
}
## Les noms que des scripts appellent par la porte. Ni leur nom ni leurs paramètres ne bougent.
const PORTE := ["etat", "reglages", "reglage", "objet_donner", "objet_retirer", "objet_changer", "objets_plafonner", "heros", "teleporter", "monde",
	"ennemis_appeler", "ennemis_retirer", "essais_lire", "essai_ajouter", "essai_cocher", "essai_retirer", "immortel", "kill", "vague", "lieu", "systeme"]

var _echecs := 0
var _terminal: Node


func _initialize() -> void:
	# Une erreur de script arrête _lancer() sans fermer Godot : sans ceci, il tournerait sans fin.
	create_timer(400.0, true, false, true).timeout.connect(func() -> void:
		print("  [ECHEC] pas fini en 400 s : une erreur de script plus haut ?")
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
	await _images(20)
	_terminal = get_first_node_in_group("terminal")
	_terminal.dossier = MESSAGES


func _dit(texte: String) -> String:
	_terminal.envoyer(texte)
	return _terminal._conversations.onglets[0]["messages"].back()["texte"]


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	await _ouvrir("essai")
	_verifier(Groupees.actif(), "allumé sur la carte d'essai")

	print("\n-- Un tiret vaut une barre --")
	_verifier(_dit("-aide") == _dit("/aide"), "« -aide » répond comme « /aide »")
	_verifier(Groupees.se_lit(self, Aide.avec_barre("-aide")), "et le chat reste ouvert pour la lire")
	_verifier(Aide.avec_barre("-lieu lac") == "/lieu lac" and Aide.avec_barre("-Vague 3") == "/Vague 3", "avec sa suite, et une majuscule")
	for message: String in ["- aide moi", "-5 degrés ce matin", "-bonjour", "-", "--aide", "le mode-aide"]:
		_verifier(Aide.avec_barre(message) == message and _dit(message) == message, "« %s » reste un message" % message)
	_verifier(_terminal._completions("-lie") == _terminal._completions("/lie") and "lieu" in _terminal._completions("-lie")
		and _terminal._completions("-").is_empty(), "« -lie » propose /lieu, un tiret seul rien")

	print("\n-- Douze, pas une de plus --")
	var ids: Array = Groupees.groupes().map(func(g: Dictionary) -> String: return g["id"])
	_verifier(ids == DOUZE, "les douze acceptées, dans l'ordre %s" % [ids])
	for nom: String in Aide.noms().filter(func(n: String) -> bool: return n != "aide" and Aide.marche_ici(n)):
		var ou := Groupees.groupe_de(nom)
		if ou == "" or ou != Groupees.TECHNIQUE and Groupees.groupe(ou).is_empty() and not Aide.donnees()["commandes"].has(ou):
			_verifier(false, "/%s n'est rangée nulle part. Sur sa ligne de scripts/bdd/data/chat_lisible.json, écris \"groupe\": une des douze, et \"mots\" ; ou \"groupe\": \"technique\"" % nom)
	var aide := _dit("/aide")
	var lignes := aide.split("\n")
	_verifier(lignes.size() <= 13 and Array(lignes).all(func(l: String) -> bool: return l.begins_with("/") and " : " in l),
		"/aide : %d lignes, toutes à cliquer" % lignes.size())
	_terminal.ouvrir()
	await _images()
	var journal: RichTextLabel = _terminal._journal
	var haut := journal.get_paragraph_offset(journal.get_paragraph_count() - 1) - journal.get_paragraph_offset(journal.get_paragraph_count() - 2)
	_verifier(haut > 5.0 and haut * 14.0 <= journal.size.y, "les douze, la ligne tapée et « technique » tiennent sans défiler (%.0f pour %.0f)" % [haut * 14.0, journal.size.y])
	_terminal.fermer()
	var suivi: Node = current_scene.get_node_or_null("SuiviQuetes")
	root.size = Vector2i(1280, 720)
	for haut_des_quetes: float in [62.0, 150.0]:  # une quête suivie, puis trois
		suivi.panneau.custom_minimum_size.y = haut_des_quetes
		suivi.panneau.visible = true
		await _images()
		_terminal.ouvrir()
		await _images()
		var chat: Rect2 = _terminal._cadre.get_global_rect()
		_verifier(not chat.intersects(suivi.panneau.get_global_rect()) and chat.size.y >= 340.0,
			"en 1280x720, le chat (haut de %.0f) ne couvre pas les quêtes suivies (%.0f)" % [chat.size.y, haut_des_quetes])
		_terminal.fermer()
	suivi.panneau.custom_minimum_size.y = 0.0
	suivi._actualiser()
	_verifier("/ennemis_appeler" not in aide and "/plateforme" not in aide and "/etat : " in _dit("/aide technique"), "les anciens noms n'y sont pas, les outils sont dans /aide technique")
	_verifier(_terminal._completions("/") == Groupees.visibles() and _terminal._completions("/pla") == ["plateforme"], "la frappe propose les douze ; un ancien nom, seulement si on le commence")

	print("\n-- Ce qui part --")
	for tape: String in TRADUCTIONS:
		var compris: Dictionary = Groupees.traduire(self, tape)
		_verifier(compris.get("lignes", []) == TRADUCTIONS[tape], "%s -> %s" % [tape, compris])
	for ancien: String in ["/teleporter lac", "/ennemis_appeler squelette_guerrier", "/plateforme feu", "/cethiel", "/objet_donner epee", "/print", "/geste lave"]:
		_verifier(Groupees.traduire(self, ancien).is_empty(), "%s : l'ancien nom part tel quel" % ancien)

	print("\n-- Un mot de plus, écrit par un autre essai --")
	var fiches: Dictionary = Aide.donnees()["commandes"]
	var rien := func(_mots: PackedStringArray) -> String: return "fait"
	for ajout: Array in [["zz_vue", "heros", "zz vue"], ["zz_commune", "heros", "zz vue commune"], ["zz_ennemi", "reglage", "zz mot"], ["zz_outil", "technique", ""]]:
		Commandes.ajouter(ajout[0], "une nouveauté", rien)
		fiches[ajout[0]] = {"famille": "personnage", "exemple": "/" + ajout[0], "groupe": ajout[1]}
		if ajout[2] != "":
			fiches[ajout[0]]["mots"] = {ajout[2]: "/%s {suite|7}" % ajout[0]}
	_verifier(Groupees.traduire(self, "/heros zz vue 3").get("lignes") == ["/zz_vue 3"]
		and Groupees.traduire(self, "/heros zz vue").get("lignes") == ["/zz_vue 7"], "rangé par une ligne de données, avec sa valeur par défaut")
	_verifier(Groupees.traduire(self, "/heros zz vue commune").get("lignes") == ["/zz_commune 7"], "le mot le plus long d'abord")
	_verifier(Groupees.traduire(self, "/reglage zz mot vie 2").get("lignes") == ["/zz_ennemi vie 2"]
		and Groupees.traduire(self, "/reglage kill_rayon_m non").is_empty(), "sous une commande technique aussi, sans gêner ce qu'elle fait")
	for vraie: Array in [["/reglage ennemi vie 2 squelettes", "/ennemi vie 2 squelettes"], ["/reglage lumiere 0.5", "/lumiere 0.5"], ["/poser souris", "/souris"],
			["/poser tourner", "/tourner 45"], ["/poser agrandir 0.7", "/agrandir 0.7"], ["/poser deplacer", "/deplacer"], ["/poser retirer tout", "/retirer tout"],
			["/poser maison 24 16 2", "/poser maison 24 16 2"], ["/poser arbre mort", "/poser arbre mort"]]:
		_verifier(Groupees.traduire(self, vraie[0]).get("lignes") == [vraie[1]], "%s -> %s" % [vraie[0], Groupees.traduire(self, vraie[0])])
	_verifier("/zz_outil" in _dit("/aide technique") and "longue vue commune" in _dit("/heros"), "l'aide les montre")
	for nom: String in ["zz_vue", "zz_commune", "zz_ennemi", "zz_outil"]:
		Commandes.oublier(nom)
		fiches.erase(nom)

	print("\n-- Sans suite : les choix --")
	for seule: String in ["/lieu", "/boss", "/vague", "/appeler", "/heros", "/poser"]:
		var compris: Dictionary = Groupees.traduire(self, seule)
		_verifier(compris.has("dit") and compris["dit"].count("\n%s " % seule) >= 1 and Groupees.se_lit(self, seule), "%s montre ses choix" % seule)
	_verifier(not get_first_node_in_group("vagues").en_cours(), "et ne lance rien")
	_verifier("lequel" in Groupees.traduire(self, "/appeler mage").get("dit", ""), "deux possibles : il demande lequel")

	print("\n-- Les fautes --")
	for faute: Array in [["/bos sauron", ["/phase 1"]], ["/vagues 5", ["/vague 5"]], ["/boss sauronn 2", ["/phase 2"]], ["/apeler infernal", ["/infernal"]]]:
		_verifier(Groupees.traduire(self, faute[0]).get("lignes", []) == faute[1], "%s -> %s" % [faute[0], Groupees.traduire(self, faute[0])])
	for doute: String in ["/boos sauron", "/kil", "/killl", "/klil", "/stopp", "/stpo", "/sort", "/sortss", "/srots", "/skill"]:
		var compris: Dictionary = Groupees.traduire(self, doute)
		_verifier(compris.has("dit") and not compris.has("lignes"), "%s : propose, ne lance rien" % doute)
	_verifier("/boss sauron" in Groupees.traduire(self, "/zzzz").get("dit", "") or "/lieu : " in Groupees.traduire(self, "/zzzz").get("dit", ""), "un nom inconnu : la liste")

	print("\n-- /stop --")
	_dit("/vague 3")
	_dit("/appeler squelette 2")
	_dit("/appeler météorite")
	await _images()
	_verifier(get_first_node_in_group("vagues").en_cours() and _appeles() == 2, "une vague, deux squelettes appelés, une météorite")
	var fini := _dit("/stop")
	await _images()
	_verifier(not get_first_node_in_group("vagues").en_cours() and _appeles() == 0 and "météorite" in fini, fini)
	_verifier(_dit("/stop") == "Rien à arrêter.", "deux fois : rien à arrêter")

	print("\n-- Mêmes effets --")
	var joueur := root.get_node("Joueur")
	_dit("/heros pieces 4321")
	_verifier(joueur.inventaire.pieces == 4321, "/heros pieces 4321")
	_dit("/immortel")
	_verifier(joueur.personnage.immortel, "/immortel allume")
	_dit("/immortel")
	_verifier(not joueur.personnage.immortel, "/immortel éteint")
	_terminal.lancer("/vague", "un test")
	_verifier(get_first_node_in_group("vagues").en_cours(), "un bouton garde l'ancien sens : « /vague » lance les vagues")
	_dit("/stop")

	await _essayer_la_porte(joueur)

	print("\n-- F1 --")
	var panneau: Node = current_scene.get_node("Essais/PanneauF1")
	panneau.basculer()
	await _images()
	var titres: Array = panneau.find_child("Lancer", true, false)._sections.map(func(s: Dictionary) -> String: return s["nom"].get_slice(" : ", 0).to_lower())
	_verifier(titres.filter(func(t: String) -> bool: return t in DOUZE) == DOUZE.filter(func(id: String) -> bool: return id in titres)
		and titres.all(func(t: String) -> bool: return t in DOUZE or t in ["outils", "mes favoris", "essais"]), "« Lancer » suit les douze, puis les outils %s" % [titres])
	panneau.basculer()

	print("\n-- Jeanzantest --")
	await _ouvrir("jeanzantest")
	_verifier(not Groupees.actif() and "/style : " in _dit("/aide") and "/appeler" not in _dit("/aide"), "les anciens noms et l'ancienne aide")
	_verifier("inconnue" in _dit("/boss sauron"), "/boss n'y existe pas")
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _appeles() -> int:
	return get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return not e.is_queued_for_deletion() and e.get_meta("origine", "") == "appelé par une action d'essai").size()


# Ce que la porte annonce et répond est le même, système allumé ou éteint.
func _essayer_la_porte(joueur: Node) -> void:
	print("\n-- La porte --")
	var avant := JSON.stringify(Commandes.annoncer())
	Catalogue.forcer_systeme(Groupees.SYSTEME, false)
	_verifier(JSON.stringify(Commandes.annoncer()) == avant, "elle annonce les mêmes actions, avec ou sans les douze")
	Catalogue.forcer_systeme(Groupees.SYSTEME, true)
	var annoncees: Array = Commandes.annoncer().map(func(a: Dictionary) -> String: return a["nom"])
	for nom: String in PORTE:
		_verifier(nom in annoncees, "porte : %s" % nom)
	for visible_seulement: String in ["boss", "appeler", "photo"]:
		_verifier(visible_seulement not in annoncees, "« %s » est du chat, la porte ne l'a pas" % visible_seulement)
	for demande: Array in [["heros", {"pieces": 77}], ["etat", {}], ["objet_donner", {"objet": "potion_vie", "quantite": 2}],
			["ennemis_appeler", {"pnj": "squelette_guerrier", "nombre": 1}], ["ennemis_retirer", {}], ["teleporter", {"lieu": "depart"}], ["immortel", {}], ["immortel", {}]]:
		var recus: Dictionary = demande[1].duplicate()
		var refus := Commandes.refus_de(demande[0], recus)
		var reponse: Dictionary = await Commandes.appeler(demande[0], recus) if refus == "" else {}
		_verifier(refus == "" and reponse.keys() == ["ok", "texte", "donnees"] and reponse["ok"], "%s : %s" % [demande[0], refus + str(reponse.get("texte", ""))])
	_verifier(joueur.inventaire.pieces == 77, "et l'effet est là")
