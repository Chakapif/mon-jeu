extends "res://scripts/test_porte_mcp.gd"
## =============================================================================
## test_porte_jeanzantest.gd — L'assistant agit sur Jeanzantest, dans les essais seulement
## =============================================================================
##   godot --headless --path . -s res://scripts/test_porte_jeanzantest.gd
## À lancer aussi avec « -- --terminal --porte-d-essai », les arguments du lanceur d'essai :
## la carte ouvre alors sa porte elle-même.
## Les demandes et la partie d'essai viennent de test_porte_mcp.gd.

const ActionsEssai := preload("res://scripts/actions_essai.gd")
const ARGUMENT := "--porte-d-essai"
const RECORD := "record_vagues"
const VRAIE_PORTE := "user://messages/porte.json"
const PLACES := ["torse", "casque", "arme", "bouclier"]

var _vagues: Node


func _lancer() -> void:
	create_timer(DUREE_MAX).timeout.connect(func() -> void:
		print("  [ECHEC] test arrêté en route : une erreur plus haut")
		quit(1))
	_effacer()
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	_joueur = root.get_node("Joueur")
	_sauvegarde = root.get_node("Sauvegarde")
	_sauvegarde.chemin_carnet = DOSSIER.path_join("manches.cfg")
	_sauvegarde._automatique = true  # comme en jeu, dans ce dossier
	_sauvegarde._autre_chemin = PARTIE

	await _sans_l_option()
	ActionsEssai.demande = true
	await _les_autres_cartes()
	await _la_carte_l_ouvre()
	var porte := _nouvelle_porte()
	await _images(5)
	await _lire_ne_marque_rien()
	await _refuser_ne_change_rien()
	await _changer_le_heros()
	await _toute_une_classe()
	await _une_vague()
	await _une_epreuve()
	await _sans_record()
	await _la_partie_suivante()
	await _heros_mort()

	porte.free()
	_sauvegarde.actif = false
	_effacer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _jeanzantest() -> void:
	await _ouvrir(Cartes.CARTES["jeanzantest"]["scene"])
	_vagues = current_scene.get_node("Vagues")
	get_first_node_in_group("terminal").dossier = DOSSIER
	current_scene.get_node("Essais/PanneauF1").invincible(true)


# Avec --terminal seul, comme dans une vraie partie.
func _sans_l_option() -> void:
	print("\n-- Sans l'option : rien --")
	var options := OS.get_cmdline_user_args()
	_verifier(ActionsEssai.demande == options.has(ARGUMENT), "allumé par « %s », éteint sans lui (%s)" % [ARGUMENT, ActionsEssai.demande])
	for cas in [[["--terminal"], false, false], [["--coffre-d-essai"], false, false], [["--terminal", ARGUMENT], false, true],
			[["--terminal", ARGUMENT], true, false]]:
		_verifier(ActionsEssai.demandee(PackedStringArray(cas[0]), cas[1]) == cas[2], "%s, version publiée %s : %s" % [
			" ".join(PackedStringArray(cas[0])), "oui" if cas[1] else "non", "un essai" if cas[2] else "une vraie partie"])
	ActionsEssai.demande = false
	DirAccess.remove_absolute(VRAIE_PORTE)
	await _jeanzantest()
	_verifier(not ActionsEssai.actif() and _portes().is_empty() and not FileAccess.file_exists(VRAIE_PORTE), "ni porte, ni fichier")
	for ligne in ["/heros niveau=9", "/objet_donner epee"]:
		var dit := Commandes.executer(ligne)
		_verifier("éteintes" in dit, "%s au chat : « %s »" % [ligne, dit])
	_verifier(_joueur.personnage.obtenir_niveau() == 1 and _joueur.inventaire.compter("epee") == 0 and not _joueur.assaut.essai,
		"la partie n'a pas bougé, son record compte")


func _les_autres_cartes() -> void:
	print("\n-- Avec l'option, les autres cartes --")
	for cas in [["", false], ["essai", true]]:
		Catalogue.choisir_reglages(cas[0])
		_verifier(ActionsEssai.actif() == cas[1] and not ActionsEssai.a_la_demande(),
			"carte %s : comme avant" % ("de jeu" if cas[0] == "" else "d'essai"))


# main.gd l'ouvre lui-même quand le test est lancé avec les deux arguments.
func _la_carte_l_ouvre() -> void:
	print("\n-- Avec l'option, sur Jeanzantest --")
	Catalogue.choisir_reglages("essai+jeanzantest")
	await _jeanzantest()
	var attendue := OS.get_cmdline_user_args().has("--terminal")
	_verifier(ActionsEssai.actif() and ActionsEssai.a_la_demande(), "les actions répondent")
	_verifier(_portes().size() == int(attendue) and FileAccess.file_exists(VRAIE_PORTE) == attendue,
		"avec --terminal, la carte ouvre sa porte (%s)" % ("oui" if attendue else "lancé sans : fermée"))
	_verifier(not Catalogue.systeme_actif("actions_essai"), "le système reste réservé à la carte d'essai")


# La partie, sans ce qui bouge tout seul.
func _partie() -> String:
	var assaut: Dictionary = _joueur.assaut.vers_dictionnaire()
	for cle in ["temps_s", "foule", "graine"]:
		assaut.erase(cle)
	return JSON.stringify([_joueur.inventaire.cases(), _joueur.personnage.equipement.vers_dictionnaire(), _joueur.inventaire.pieces,
		_joueur.personnage.obtenir_niveau(), _joueur.ameliorations.choix_dus(), assaut])


func _lire_ne_marque_rien() -> void:
	print("\n-- Lire --")
	var avant := _partie()
	var reponse := await _demander("etat")
	var etat: Dictionary = reponse["donnees"]
	_verifier(reponse["ok"] and etat["carte"] == "jeanzantest" and etat["heros"]["niveau"] == 1 and etat["heros"].has("vie")
		and etat["heros"]["pieces"] == _joueur.inventaire.pieces, reponse["texte"])
	_verifier(etat.get("assaut") == {"vague": 1.0, "en_cours": false, "chateau": 100.0, "coin": 0.0, "essai": false},
		"où en sont les vagues : %s" % [etat.get("assaut")])
	_verifier(_partie() == avant and not _joueur.assaut.essai and _copies().is_empty(), "lire ne marque ni ne copie rien")
	_verifier(not Commandes.change_la_partie("lumiere"), "éclaircir la carte n'est pas changer la partie : son record compte")


func _refuser_ne_change_rien() -> void:
	print("\n-- Ce qui est refusé --")
	var avant := _partie()
	for cas in [
			["style", {"mots": "nain"}, "Usage"], ["style", {"mots": "elfe rose"}, "Couleur"], ["style", {}, "Usage"],
			["niveau", {"mots": "99"}, "Usage"], ["carte", {"mots": "rien"}, "Usage"], ["ulti", {}, "niveau"],
			["vague", {"mots": "0"}, "De 1"], ["vague", {"mots": "stop"}, "Aucune vague"], ["vague", {"mots": "porte"}, "Aucune foule"],
			["epreuve", {"mots": "9"}, "Usage"], ["epreuve", {"mots": "depart"}, "Aucun coin"], ["chateau", {"mots": "0"}, "Usage"],
			["restart", {}, "confirmer"], ["restart", {"mots": "non"}, "Annulé"],
			["heros", {"niveau": 5000}, "va de"], ["heros", {"niveau": 2, "vie": 0}, "au moins 1"],
			["objet_donner", {"objet": "epe"}, "epee"], ["objet_donner", {"objet": "epee", "rarete": "violet"}, "Rareté"],
			["objet_donner", {"objet": "epee", "niveau": 12}, "niveau"], ["objet_donner", {"objet": "epee", "quantite": 200}, "place"]]:
		var reponse := await _demander(cas[0], cas[1])
		_verifier(not reponse["ok"] and cas[2] in reponse["texte"], "%s %s : « %s »" % [cas[0], cas[1], reponse["texte"].left(90)])
	_verifier(_partie() == avant and not _joueur.assaut.essai, "rien n'a changé, le record compte toujours")


# Demande, et vérifie que la partie, neuve de tout essai, vient d'être marquée.
func _agir(action: String, parametres := {}) -> Dictionary:
	_joueur.assaut.essai = false
	var reponse := await _demander(action, parametres)
	_verifier(reponse["ok"] and _joueur.assaut.essai, "%s %s : « %s », pas de record" % [action, parametres, reponse["texte"].left(90)])
	return reponse


func _changer_le_heros() -> void:
	print("\n-- Le héros --")
	var p: Personnage = _joueur.personnage
	await _agir("heros", {"niveau": 10, "pieces": 12345})
	_verifier(p.obtenir_niveau() == 10 and _joueur.inventaire.pieces == 12345 and _joueur.ameliorations.choix_dus() == 9, "niveau 10, ses neuf cartes à choisir")
	var copie: Dictionary = JSON.parse_string(_lire(_copies()[0])) if _copies().size() == 1 else {}
	_verifier(copie.get("partie", {}).get("joueur", {}).get("assaut", {}).get("essai") == false, "la partie d'avant est copiée, son record compte encore")
	await _agir("heros", {"niveau": 4, "vie": 50})
	_verifier(p.obtenir_niveau() == 4 and _joueur.ameliorations.choix_dus() == 3, "en arrière : les cartes des niveaux perdus partent (%d)" % _joueur.ameliorations.choix_dus())
	_verifier(p.obtenir_pv() < p.obtenir_pv_max(), "vie réglée : %d / %d" % [p.obtenir_pv(), p.obtenir_pv_max()])
	await _agir("objet_donner", {"objet": "arc", "rarete": "legendaire"})
	_verifier(_joueur.inventaire.compter("arc:legendaire") == 1, "un arc orange dans le sac, sans niveau")
	await _agir("immortel")
	await _agir("immortel")  # une seconde fois l'éteint
	_joueur.assaut.essai = false
	Commandes.executer("/heros pieces=5")
	_verifier(_joueur.inventaire.pieces == 5 and _joueur.assaut.essai, "/heros tapé au chat : pas de record non plus")


func _toute_une_classe() -> void:
	print("\n-- Toute une classe, d'une couleur --")
	for cas in [["elfe violet", "elfe", "epique"], ["guerrier orange", "guerrier", "legendaire"], ["mage blanc", "mage", "commun"]]:
		await _agir("style", {"mots": cas[0]})
		var portes: Array = PLACES.map(_joueur.personnage.equipement.obtenir)
		_verifier(Styles.style_de(_joueur.personnage.equipement) == cas[1] and Styles.set_complet(_joueur)
			and portes.all(func(cle: String) -> bool: return Catalogue.obtenir_objet(cle)["rarete"] == cas[2]), "%s : %s" % [cas[0], portes])


func _une_vague() -> void:
	print("\n-- Une vague --")
	await _agir("vague", {"mots": "3"})
	await _images(20)
	var etat: Dictionary = (await _demander("etat"))["donnees"]["assaut"]
	_verifier(_vagues.en_cours() and _vagues.numero == 3 and etat["vague"] == 3.0 and etat["en_cours"], "la vague 3 est partie : %s" % [etat])
	await _agir("vague", {"mots": "stop"})
	await _images(20)
	_verifier(not _vagues.en_cours(), "arrêtée")


func _une_epreuve() -> void:
	print("\n-- Une épreuve --")
	await _agir("epreuve", {"mots": "1"})
	await _images(20)
	var etat: Dictionary = (await _demander("etat"))["donnees"]["assaut"]
	_verifier(_joueur.assaut.epreuve.get("rang") == 1 and etat["coin"] == 1.0, "le coin 1 est ouvert : %s" % [etat])
	await _agir("vague", {"mots": "stop"})
	_verifier(_joueur.assaut.epreuve.is_empty(), "« vague stop » ferme aussi le coin")


func _sans_record() -> void:
	print("\n-- Le record --")
	_joueur.assaut.prochaine = 7
	_vagues._garder_le_record(_vagues._bilan_de_la_partie(false))
	_verifier(not _sauvegarde.compte.has(RECORD), "partie touchée : pas de record")
	_joueur.assaut.essai = false
	_vagues._garder_le_record(_vagues._bilan_de_la_partie(false))
	_verifier(_sauvegarde.compte.has(RECORD), "la même, sans y toucher, en aurait eu un")
	_sauvegarde.compte.erase(RECORD)
	_joueur.assaut.essai = true


# Le jeu reste ouvert : la porte est la même, la partie non.
func _la_partie_suivante() -> void:
	print("\n-- La partie suivante --")
	var avant := _copies()
	await _demander("restart")
	var ancienne := current_scene.get_instance_id()
	await _demander("restart")
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.get_instance_id() != ancienne and current_scene.is_node_ready():
			break
	await _images(30)
	_vagues = current_scene.get_node("Vagues")
	_verifier(_joueur.personnage.obtenir_niveau() == 1 and not _joueur.assaut.essai, "une partie neuve, son record compte de nouveau")
	await create_timer(1.1).timeout  # le nom d'une copie porte l'heure, à la seconde
	await _agir("heros", {"pieces": 77})
	var neuves := _copies().filter(func(nom: String) -> bool: return nom not in avant)
	var copie: Dictionary = JSON.parse_string(_lire(neuves[0])) if neuves.size() == 1 else {}
	_verifier(copie.get("partie", {}).get("joueur", {}).get("assaut", {}).get("essai") == false, "copiée elle aussi avant d'être changée (%d)" % neuves.size())
	await _agir("heros", {"pieces": 78})
	_verifier(_copies().size() == avant.size() + 1, "une seule copie par partie")


func _heros_mort() -> void:
	print("\n-- Le héros est mort --")
	current_scene.get_node("Essais/PanneauF1").invincible(false)
	_joueur.personnage.definir_pv(0)
	for cas in [["vague", {"mots": "2"}], ["style", {"mots": "elfe"}], ["epreuve", {"mots": "1"}], ["heros", {"pieces": 9}]]:
		var avant := _partie()
		var reponse := await _demander(cas[0], cas[1])
		_verifier(not reponse["ok"] and "mort" in reponse["texte"] and _partie() == avant, "%s : « %s »" % [cas[0], reponse["texte"]])
	_verifier(not _sauvegarde.compte.has(RECORD), "et sa mort ne laisse pas de record")
