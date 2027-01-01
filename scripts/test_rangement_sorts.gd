extends SceneTree
## =============================================================================
## test_rangement_sorts.gd — /barre meilleurs, /barre 6 sort, /barre annuler, et la porte
## =============================================================================
##   godot --headless --path . -s res://scripts/test_rangement_sorts.gd
## Un héros par arme, sur la carte d'essai. Aucun point dépensé sans le dire, rien de perdu :
## tout se défait, et la partie se rouvre à l'identique. Une partie à part, jamais la vraie.

const BancTalents := preload("res://scripts/banc_talents.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const ActionsEssai := preload("res://scripts/actions_essai.gd")
const AideCommandes := preload("res://scripts/aide_commandes.gd")
const RangementSorts := preload("res://scripts/rangement_sorts.gd")
const CHEMIN := "user://test_rangement_sorts.json"
const HEROS := {"arc": ["elfe", "cape_elfe", "arc"], "epee": ["guerrier", "cuirasse", "epee"], "baton": ["mage", "robe_magicien", "baton"]}


class FauxJournal extends Node:
	var lignes: Array = []

	# Le panneau « À tester » y lit le nom du fichier du journal.
	func chemin_a_cote(debut: String, fin: String) -> String:
		return "user://logs/%sessai%s" % [debut, fin]

	func info(categorie: String, message: String) -> void:
		if categorie == "sorts":
			lignes.append(message)


var _echecs := 0
var _joueur: Node
var _auto: Node
var _journal := FauxJournal.new()


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	_auto = root.get_node("Sauvegarde")
	_auto.chemin = CHEMIN
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal
	Catalogue.choisir_reglages("essai")
	_joueur.reinitialiser()
	var scene: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 5:
		await process_frame
	ActionsEssai.declarer(self)
	_tester_les_donnees()
	for arme: String in HEROS:
		_tester_les_meilleurs(arme)
	_tester_ce_qui_manque()
	await _tester_une_case()
	await _tester_un_point()
	await _tester_a_l_identique()
	for arme: String in HEROS:
		await _tester_les_talents(arme)
		_tester_douze_points(arme)
	_verifier(["barre", "talents", "sort_ranger", "talent_mettre", "talents_lire"].all(AideCommandes.marche_ici), "toutes sont dans /aide")
	root.get_node("Debug")._modules.erase("log")
	scene.free()
	_nettoyer()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with(CHEMIN.get_file()):
			DirAccess.remove_absolute("user://" + fichier)


func _barre() -> Array:
	return _joueur.personnage.sorts.obtenir_barre()


# La tenue et l'arme du style, aucun point mis.
func _debutant(arme: String, niveau: int) -> void:
	BancTalents.savoir(_joueur, [])
	_joueur.talents.relire_les_arbres({})  # avant : sinon, l'arbre du héros d'avant se remet
	_joueur.reinitialiser()
	_joueur.personnage.gagner_niveaux(niveau - 1)
	for piece: Array in [["torse", HEROS[arme][1]], ["arme", HEROS[arme][2]]]:
		_joueur.inventaire.ajouter(piece[1])
		_joueur.equiper(piece[0], piece[1])
	_joueur.rangements = []


# Niveau 60, la tenue et l'arme du style ; tous ses sorts appris, sauf [param sans].
func _un_heros(arme: String, sans := []) -> void:
	_debutant(arme, 60)
	BancTalents.savoir(_joueur)  # de quoi remplir sa barre, sans y mettre ses douze points
	var t: RefCounted = _joueur.talents
	for passe in 2:
		for talent: Dictionary in t.talents(HEROS[arme][0]) + t.talents("tous"):
			if talent["id"] not in sans and t.points_restants() > 2 and t.pris_a_la_place(talent["id"]) == "":
				t.mettre(talent["id"])
	_joueur.rangements = []
	_journal.lignes.clear()


func _tester_les_donnees() -> void:
	var reglages := RangementSorts.reglages()
	var ids := []
	for liste: String in reglages["listes"]:
		ids += reglages["listes"][liste]
	var a_venir := ids.filter(func(id: String) -> bool: return Catalogue.obtenir_capacite(id).is_empty())
	_verifier(reglages["armes"].values().all(func(l: String) -> bool: return reglages["listes"].has(l))
		and a_venir.all(func(id: String) -> bool: return id in ["geant_chevalier", "pluie_fleches_elfe", "pluie_meteores_mage"]),
		"chaque arme a sa liste, chaque sort existe, sauf les coups ultimes à venir %s" % [a_venir])


func _tester_les_meilleurs(arme: String) -> void:
	print("-- ", arme)
	_un_heros(arme)
	var sorts: CarnetSorts = _joueur.personnage.sorts
	var points: int = _joueur.talents.points_restants()
	# Une barre mal rangée : les moins bons devant, le bouclier en case 4.
	var liste: Array = RangementSorts.reglages()["listes"][arme].filter(sorts.connait)
	var faibles: Array = liste.duplicate()
	faibles.reverse()
	faibles.erase("blocage")
	var avant: Array = faibles.slice(0, 3) + ["blocage"] + faibles.slice(3, 5)
	sorts.ranger(avant)
	var dit := Commandes.executer("/barre meilleurs")
	print("     ", dit.replace("\n", " / "))
	var voulus := liste.slice(0, 6)
	_verifier(_barre().all(func(id: String) -> bool: return id in voulus) and not _barre().has(""), "les six premiers de la liste %s" % [_barre()])
	_verifier(range(6).all(func(i: int) -> bool: return avant[i] not in voulus or _barre()[i] == avant[i]), "ceux qui y étaient gardent leur case")
	_verifier(_joueur.talents.points_restants() == points, "aucun point dépensé")
	_verifier(avant.all(sorts.connait), "les sorts sortis restent appris")
	_verifier(_journal.lignes.size() == 1 and _journal.lignes[0].begins_with("meilleurs (%s) : %s -> %s" % [arme, ", ".join(avant), ", ".join(_barre())]),
		"au journal %s" % [_journal.lignes])
	_verifier("déjà tes meilleurs sorts" in Commandes.executer("/barre meileurs"), "redemandé, avec une faute : rien ne bouge")
	dit = Commandes.executer("/barre annuler")
	_verifier(_barre() == avant and _joueur.rangements.is_empty(), "annulé : la barre d'avant « %s »" % dit)
	_verifier(Commandes.executer("/barre annuler") == "Rien à annuler.", "plus rien à annuler")


func _tester_ce_qui_manque() -> void:
	print("-- Ce qui manque")
	_un_heros("arc", ["tir_en_eventail", "fleche_explosive"])
	var dit := Commandes.executer("/barre meilleurs")
	_verifier("Pas encore appris : " in dit and "Flèche explosive" in dit and "Tir en éventail" in dit, "dit : %s" % dit.replace("\n", " / "))


func _tester_une_case() -> void:
	print("-- Un sort, une case")
	_un_heros("arc", ["fleche_explosive"])
	var avant := _barre()
	var dit := Commandes.executer("/barre 6 boul de feu")
	_verifier(_barre()[5] == "boule_de_feu", "« %s » %s" % [dit, _barre()])
	_verifier(avant.all(func(id: String) -> bool: return id == "" or _joueur.personnage.sorts.connait(id)), "rien d'oublié")
	Commandes.executer("/barre annuler")
	_verifier(_barre() == avant, "annulé")
	_verifier("tir puissant" in Commandes.executer("/barre 2 tir puissant").to_lower() and _barre()[1] == "coup_puissant", "par son nom à l'arc")
	Commandes.executer("/barre annuler")
	for cas: Array in [["/barre 9 dash", "pas de case 9"], ["/barre 0 dash", "pas de case 0"], ["/barre 3 fleche explosive", "pas encore appris"],
			["/barre 3 zorglub", "Aucun sort"], ["/barre 3", "Aucun sort"], ["/barre zorglub", "Usage"], ["/barre", "Ta barre : "]]:
		dit = Commandes.executer(cas[0])
		_verifier(cas[1] in dit and _barre() == avant and _joueur.rangements.is_empty(), "%s : « %s »" % [cas[0], dit.replace("\n", " / ")])
	var recus := {"case": 1.0, "sort": "dash"}
	_verifier(Commandes.refus_de("sort_ranger", recus) == "", "la porte accepte sort_ranger")
	var rendu: Dictionary = await Commandes.appeler("sort_ranger", recus)
	_verifier(rendu["ok"] and _barre()[0] == "dash" and rendu["donnees"]["barre"] == _barre(), "par la porte : %s" % rendu["texte"])


func _tester_un_point() -> void:
	print("-- Un point de talent, par la porte")
	_un_heros("arc", ["fleche_explosive"])
	var avant := _barre()
	var restants: int = _joueur.talents.points_restants()
	var rendu: Dictionary = await Commandes.appeler("talent_mettre", {"talent": "flèche explosive"})
	_verifier(rendu["ok"] and _joueur.talents.rang("fleche_explosive") == 1 and _joueur.talents.points_restants() == restants - 1, "un point, un des siens : %s" % rendu["texte"])
	_verifier(_journal.lignes.any(func(l: String) -> bool: return l.begins_with("point mis dans fleche_explosive, points %d -> %d" % [restants, restants - 1])), "au journal %s" % [_journal.lignes])
	rendu = await Commandes.appeler("talent_mettre", {"talent": "fleche_explosive"})
	_verifier(not rendu["ok"] and "Tu l'as déjà" in rendu["texte"], "refus du jeu : %s" % rendu["texte"])
	rendu = await Commandes.appeler("talent_mettre", {"talent": "tornade"})
	_verifier(not rendu["ok"] and _joueur.talents.refus("tornade") != "" and _joueur.talents.refus("tornade") in rendu["texte"],
		"refus du jeu, avec ses mots : %s" % rendu["texte"])
	var hud: CanvasLayer = current_scene.get_node("Hud")
	Commandes.executer("/talents ouvrir sicaire")
	_verifier(hud.panneau_talents.visible and hud.panneau_talents.onglet() == "sicaire", "/talents ouvrir sicaire : la fenêtre, au bon onglet")
	hud._fermer_tous_les_panneaux()
	var dit := Commandes.executer("/barre annuler")
	_verifier(_joueur.talents.rang("fleche_explosive") == 0 and _joueur.talents.points_restants() == restants and _barre() == avant, "annulé, le point est rendu : %s" % dit)
	var autre: Array = _joueur.talents.talents("elfe").filter(func(t: Dictionary) -> bool: return _joueur.talents.pris_a_la_place(t["id"]) != "")
	rendu = await Commandes.appeler("talent_mettre", {"talent": autre[0]["id"]})
	_verifier(not rendu["ok"] and "à la place" in rendu["texte"], "un choix déjà fait ne se défait pas d'une commande : %s" % rendu["texte"])


# Ses points libres dépensés pour lui, puis tout rendu.
func _tester_les_talents(arme: String) -> void:
	print("-- /talents meilleurs, ", arme)
	var t: RefCounted = _joueur.talents
	_debutant(arme, 50)
	BancTalents.savoir(_joueur, ["lancer_poignards"])  # une barre d'avant à retrouver
	_journal.lignes.clear()
	_verifier(t.points_restants() == 10 and t.points_mis() == 0, "10 points libres, rien d'appris")
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	_rouvrir()
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	var avant := FileAccess.get_file_as_string(CHEMIN)
	var barre := _barre()
	var dit := Commandes.executer("/talents meilleurs")
	print("     ", dit.replace("\n", " / "))
	_verifier(t.points_restants() == 0 and t.points_mis() == 10, "les 10 points sont mis, pas un de plus")
	_verifier(t._tient(t._rangs), "chaque rangée est ouverte dans les règles %s" % [t._rangs])
	_verifier("J'ai mis 10 points" in dit and "Ta barre" in dit, "le chat dit ce qui a été pris")
	var voulus: Array = RangementSorts.reglages()["listes"][arme].filter(_joueur.personnage.sorts.connait).slice(0, 6)
	_verifier(voulus.all(func(id: String) -> bool: return id in _barre()), "les meilleurs sorts sont dans la barre %s" % [_barre()])
	_verifier(_journal.lignes.any(func(l: String) -> bool: return l.begins_with("talents (%s) : " % arme) and "points 10 -> 0 ; barre : " in l), "au journal %s" % [_journal.lignes])
	dit = Commandes.executer("/talents meilleurs")
	_verifier("aucun point libre" in dit and t.points_mis() == 10, "plus de point libre : « %s »" % dit.replace("\n", " / "))
	var lu: Dictionary = await Commandes.appeler("talents_lire", {})
	_verifier(lu["donnees"]["points_libres"] == 0 and lu["donnees"]["talents"].size() == t.talents().size()
		and lu["donnees"]["talents"].all(func(l: Dictionary) -> bool: return l["rang"] == t.rang(l["id"]) and l["effet"] != ""), "talents_lire : %s" % lu["texte"])
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	var rangee := FileAccess.get_file_as_string(CHEMIN)
	_rouvrir()
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	_verifier(FileAccess.get_file_as_string(CHEMIN) == rangee, "partie rouverte : la même, à l'octet près")
	dit = Commandes.executer("/talents annuler")
	_verifier(t.points_restants() == 10 and t.points_mis() == 0 and _barre() == barre, "annulé après avoir rouvert : « %s »" % dit)
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	_verifier(FileAccess.get_file_as_string(CHEMIN) == avant, "le même fichier qu'avant, à l'octet près")


# Niveau 60, douze points : rien n'est laissé sans le dire, et tout se rend.
func _tester_douze_points(arme: String) -> void:
	print("-- douze points, ", arme)
	var t: RefCounted = _joueur.talents
	_debutant(arme, 60)
	var barre := _barre()
	var dit := Commandes.executer("/talents meilleurs")
	var reste: int = t.points_restants()
	print("     %d mis, %d gardés ; %s" % [t.points_mis(), reste, dit.replace("\n", " / ")])
	_verifier("J'ai mis %d points" % t.points_mis() in dit, "ce qui a été pris est dit")
	_verifier("Il ne t'en reste aucun" in dit if reste == 0 else "%d points gardés : " % reste in dit, "ce qui reste est dit, avec la raison")
	var utiles: Array = RangementSorts.reglages()["talents"][arme].filter(func(v: String) -> bool: return t.refus(v) == "" and t.pris_a_la_place(v) == "")
	_verifier(utiles.is_empty(), "plus un talent de la liste ne peut recevoir de point %s" % [utiles])
	_verifier(t._tient(t._rangs), "dans les règles du jeu")
	dit = Commandes.executer("/talents meilleurs")
	_verifier(("aucun point libre" if reste == 0 else "%d points gardés : " % reste) in dit, "redemandé : « %s »" % dit)
	Commandes.executer("/talents annuler")
	_verifier(t.points_mis() == 0 and t.points_restants() == 12 and _barre() == barre, "annulé : 12 points et la barre d'avant")


# Des rangements, la partie fermée puis rouverte, tout défait : le même fichier.
func _tester_a_l_identique() -> void:
	print("-- Aller et retour")
	_un_heros("arc", ["fleche_explosive"])
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	_rouvrir()
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	var avant := FileAccess.get_file_as_string(CHEMIN)
	await Commandes.appeler("talent_mettre", {"talent": "fleche_explosive"})
	Commandes.executer("/barre meilleurs")
	Commandes.executer("/barre 1 soin")
	_verifier(_joueur.rangements.size() == 3, "trois rangements")
	var barre := _barre()
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	_rouvrir()
	_verifier(_barre() == barre and _joueur.rangements.size() == 3 and _joueur.talents.rang("fleche_explosive") == 1, "partie rouverte : la barre rangée, et de quoi annuler %s" % [barre])
	for i in 3:
		Commandes.executer("/barre annuler")
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	_verifier(FileAccess.get_file_as_string(CHEMIN) == avant, "tout annulé : le même fichier, à l'octet près")
	_rouvrir()
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	_verifier(FileAccess.get_file_as_string(CHEMIN) == avant, "et rouvert encore une fois")


func _rouvrir() -> void:
	_joueur.reinitialiser()
	_verifier(_auto.charger(_joueur)["reussite"], "partie relue")
	_joueur.talents.remettre_l_arbre()
