extends SceneTree
## =============================================================================
## test_partie_de_main.gd — Une partie du jeu d'avant se relit sans rien perdre
## =============================================================================
##   godot --headless --path . -s res://scripts/test_partie_de_main.gd
## Quatre parties enregistrées par main 779f12996, avant les caractéristiques, avec ce que
## ce jeu-là en relisait (outils/ecrire_parties_de_main.gd). Tout doit être pareil, à la
## tendance des objets, à la place de la longue-vue et à l'arbre de talents près : ses points
## sont rendus, aucun sort ne se perd. Puis l'aller-retour : enregistrée, relue, enregistrée, rien ne
## bouge. Le jeu ne lit que des copies.

const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const PartieDeMain := preload("res://scripts/partie_de_main.gd")
const COPIE := "user://test_partie_de_main.json"
## Ce qui change exprès dans le fichier : le format, et une barre pleine qui suit son maximum.
const PEUT_CHANGER := ["/version", "/partie/joueur/personnage/points_de_vie", "/partie/joueur/personnage/mana"]

var _echecs := 0
var _joueur: Node
var _auto: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	_auto = root.get_node("Sauvegarde")
	_auto.chemin = COPIE
	Catalogue.choisir_reglages("essai")
	_verifier(Caracteristiques.actif(), "les caractéristiques sont allumées")
	for nom: String in PartieDeMain.HEROS:
		print("-- ", nom)
		_nettoyer()
		_tester(nom)
	_nettoyer()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with(COPIE.get_file()):
			DirAccess.remove_absolute("user://" + fichier)


# Relit la partie comme demarrer(), dans un jeu qui ne sait plus rien.
func _relire() -> Dictionary:
	_joueur.reinitialiser()
	_auto.coffre.vider()
	_auto.compte = {}
	_auto._vider_la_carte()
	var lu: Dictionary = _auto.charger(_joueur)
	_joueur.talents.remettre_l_arbre()
	return lu


func _tester(nom: String) -> void:
	var texte := FileAccess.get_file_as_string(PartieDeMain.fichier(nom))
	var de_main: Dictionary = JSON.parse_string(texte)
	var temoin: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PartieDeMain.fichier(nom).replace(".json", ".etat.json")))
	_verifier(int(de_main["version"]) == 5 and de_main == PartieDeMain.sans_tendance(de_main), "enregistrée par un jeu sans tendances")
	var voulu: Dictionary = temoin["etat"]
	var longue_vue := PartieDeMain.reprendre_l_arme(voulu, voulu["quantites"], voulu["sac"])
	if longue_vue != "":
		voulu["equipement"]["longue_vue"] = longue_vue
		var a_lui: Dictionary = de_main["partie"]["joueur"]
		PartieDeMain.reprendre_l_arme(a_lui["personnage"], a_lui["inventaire"], de_main["partie"]["places_sac"])
		a_lui["inventaire"][longue_vue] = a_lui["inventaire"].get(longue_vue, 0.0) + 1.0
		a_lui["longue_vue_a_sa_place"] = longue_vue
		print("  la longue-vue va à sa place, %s revient en main" % voulu["equipement"]["arme"])
	var copie := FileAccess.open(COPIE, FileAccess.WRITE)
	copie.store_string(texte)
	copie.close()

	var lu := _relire()
	var ici: Dictionary = de_main["partie"]["position"]
	_verifier(lu["reussite"] and lu["position"] == Vector3(ici["x"], ici["y"], ici["z"]), "relue, à la même place")
	var etat := PartieDeMain.etat(_joueur, _auto)
	var ecarts := PartieDeMain.sans_l_arbre(PartieDeMain.ecarts(voulu, PartieDeMain.sans_tendance(etat)))
	_verifier(ecarts.is_empty(), "niveau %d, %d objets portés, %d cases au sac, %d au coffre, %d points mis et %d restants, %d pièces : rien n'a changé %s" % [
		etat["niveau"], etat["equipement"].size(), etat["sac"].size(), etat["coffre"].size(), etat["points_mis"],
		etat["points_restants"], etat["argent"], ecarts])
	var manque := PartieDeMain.arbre_rendu(_joueur, voulu)
	_verifier(manque.is_empty(), "l'arbre a changé : %d points à placer, %d sorts à reprendre, aucun perdu %s" % [
		etat["points_restants"], _joueur.talents.talents_perdus().size(), manque])
	_verifier_les_tendances(etat)
	var barres := PartieDeMain.barres(_joueur)
	print("  MESURE avant %s, après %s" % [temoin["barres"], barres])
	for quoi: String in ["vie", "vie_max", "mana", "mana_max"]:
		_verifier(barres[quoi] >= int(temoin["barres"][quoi]), "%s : rien de perdu (%d, puis %d)" % [quoi, temoin["barres"][quoi], barres[quoi]])

	# L'aller-retour, dans le fichier lui-même : ce que l'état ci-dessus oublierait s'y voit.
	_verifier(_auto.sauvegarder(lu["position"], _joueur), "enregistrée par ce jeu")
	var premier := FileAccess.get_file_as_string(COPIE)
	ecarts = PartieDeMain.sans_l_arbre(PartieDeMain.ecarts(de_main, PartieDeMain.sans_tendance(JSON.parse_string(premier)))).filter(
		func(ligne: String) -> bool: return ligne.get_slice(" : ", 0) not in PEUT_CHANGER)
	_verifier(ecarts.is_empty(), "le fichier dit la même chose que celui de main %s" % [ecarts])
	lu = _relire()
	_verifier(lu["reussite"] and _auto.cles_refaites.is_empty(), "relue encore : plus aucun objet à refaire")
	# « compte » garde ce que le fichier disait : l'ancien arbre à la première lecture, le nouveau ensuite.
	ecarts = PartieDeMain.ecarts(etat, PartieDeMain.etat(_joueur, _auto)).filter(
		func(ligne: String) -> bool: return not ligne.begins_with("/compte/talents"))
	_verifier(ecarts.is_empty() and PartieDeMain.barres(_joueur) == barres, "rien ne bouge %s" % [ecarts])
	_auto.sauvegarder(lu["position"], _joueur)
	_verifier(FileAccess.get_file_as_string(COPIE) == premier, "enregistrée encore : le même fichier, à l'octet près")
	_verifier(Array(DirAccess.get_files_at("user://")).filter(func(f: String) -> bool:
		return f.begins_with(COPIE.get_file()) and "abime" in f).is_empty(), "rien n'a été jugé abîmé")

	# Un jeu où le système est éteint, comme main, relit cette partie sans perdre un objet.
	Catalogue.forcer_systeme("caracteristiques", false)
	lu = _relire()
	ecarts = PartieDeMain.sans_l_arbre(PartieDeMain.ecarts(voulu, PartieDeMain.sans_tendance(PartieDeMain.etat(_joueur, _auto))))
	ecarts += PartieDeMain.arbre_rendu(_joueur, voulu)
	_verifier(lu["reussite"] and ecarts.is_empty(), "relue caractéristiques éteintes : tout y est %s" % [ecarts])
	Catalogue.forcer_systeme("caracteristiques", true)


# Chaque objet de qualité a la sienne : une arme, celle de sa sorte ; le reste, celle de l'arme portée.
func _verifier_les_tendances(etat: Dictionary) -> void:
	var tenue: String = etat["arme_rangee"] if etat["arme_rangee"] != "" else str(etat["equipement"].get("arme", ""))
	var du_heros := Caracteristiques.de_l_arme(tenue)
	var cles: Array = etat["equipement"].values() + etat["quantites"].keys()
	for pile: Dictionary in etat["coffre"] + etat["au_sol"] + etat["marchand"]["rachats"]:
		if not pile.is_empty():
			cles.append(pile["cle"])
	var fausses := cles.filter(func(cle: String) -> bool:
		var objet := Butin.objet_possede(cle)
		if not Butin.a_un_niveau(cle) or objet["rarete"] == Butin.RARETE_COMMUNE:
			return objet.has("tendance")
		var est_une_arme: bool = Catalogue.obtenir_objet(cle)["emplacement"] == "arme"
		return objet.get("tendance", "") != (Caracteristiques.de_l_arme(cle) if est_une_arme else du_heros))
	_verifier(fausses.is_empty(), "%d objets, chacun a sa tendance (%s pour ce héros) %s" % [cles.size(), du_heros, fausses])
