extends "res://scripts/test_longue_vue_a_sa_place.gd"
## =============================================================================
## test_longue_vue_relecture.gd — Une partie d'avant, longue-vue en main : rien de perdu
## =============================================================================
##   godot --headless --path . -s res://scripts/test_longue_vue_relecture.gd
## Avant, elle prenait la place de l'arme, et l'arme attendait dans le sac. On part de
## héros inventés, enregistrés par ce jeu-là (parties_d_essai/). Tous les objets sont comptés dans le
## fichier de départ, puis après chaque relecture et dans chaque fichier réécrit : portés, sac,
## coffre, au sol, à racheter. Le compte ne passe pas par le jeu.

const PartieDeMain := preload("res://scripts/partie_de_main.gd")
const COMMUNE := "longue_vue_commune"
## Ce que le rangement a le droit de changer dans une partie relue. Tout le reste est comparé.
const RANGEMENT := ["equipement", "arme_rangee", "sac", "quantites"]
## Écrites longue-vue en main par les deux dernières versions où elle prenait la place de l'arme
## (outils/ecrire_parties_a_la_longue_vue.gd). Elles donnaient déjà une tendance aux objets :
## leurs parties se comparent avec.
const VERSIONS := ["408477b17", "3a94bfc4f"]

var _avec_tendance := false


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_longue_vue_relecture.cfg"
	_auto.chemin = CHEMIN
	_nettoyer()
	root.size = Vector2i(1280, 720)
	Catalogue.choisir_reglages("essai")
	_tester_le_compte()
	for nom: String in PartieDeMain.HEROS:
		var partie := _lire_la_partie(nom)
		var portes: Dictionary = _perso_ecrit(partie)["equipement"]
		print("\n-- %s, telle quelle --" % nom)
		var tenue: String = portes.get("arme", "")
		_relire_trois_fois(partie, nom, _perso_ecrit(partie).get("arme_rangee", "") if tenue == VUE else tenue, VUE if tenue == VUE else "")
	for nom: String in ["bretteur", "archer"]:
		_tester_les_cas(nom)
	_tester_la_version_d_avant()
	_tester_ailleurs()
	_tester_a_sa_place()
	_tester_carte_sans_elle()
	await _tester_en_vrai()
	Immortel.voulu = false
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _fichier(nom: String) -> String:
	return PartieDeMain.DOSSIER + nom + ".json" if nom.begins_with("vue_") else PartieDeMain.fichier(nom)


func _lire_la_partie(nom: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(_fichier(nom)))


func _cle(valeur):
	return valeur if _avec_tendance else PartieDeMain.sans_tendance(valeur)


func _perso_ecrit(partie: Dictionary) -> Dictionary:
	return partie["partie"]["joueur"]["personnage"]


func _sac_ecrit(partie: Dictionary) -> Dictionary:
	return partie["partie"]["joueur"]["inventaire"]


# Clé sans tendance -> nombre d'exemplaires.
func _compter(portes: Array, sac: Dictionary, piles: Array) -> Dictionary:
	var total := {}
	for cle: String in portes:
		piles = piles + [{"cle": cle, "quantite": 1}]
	for cle: String in sac:
		piles = piles + [{"cle": cle, "quantite": sac[cle]}]
	for pile: Dictionary in piles:
		if not pile.is_empty():
			var cle: String = _cle(pile["cle"])
			total[cle] = int(total.get(cle, 0)) + int(pile["quantite"])
	return total


func _du_fichier(partie: Dictionary) -> Dictionary:
	var joueur: Dictionary = partie["partie"]["joueur"]
	var coffre = partie["compte"].get("coffre")
	var au_sol = partie["partie"].get("au_sol")
	var marchand = joueur.get("marchand", {})
	var rachats = marchand.get("rachats") if marchand is Dictionary else null
	return _compter(joueur["personnage"]["equipement"].values(), joueur["inventaire"],
		(coffre if coffre is Array else []) + (au_sol if au_sol is Array else []) + (rachats if rachats is Array else []))


func _de_la_memoire(etat: Dictionary) -> Dictionary:
	return _compter(etat["equipement"].values(), etat["quantites"], etat["coffre"] + etat["au_sol"] + etat["marchand"]["rachats"])


func _tester_le_compte() -> void:
	print("\n-- Le compte voit une perte et un double --")
	var partie := _lire_la_partie("bretteur")
	var juste := _du_fichier(partie)
	_verifier(juste.size() > 15, "%d sortes d'objets comptées" % juste.size())
	_sac_ecrit(partie)["epee:rare:25"] -= 1
	_verifier(PartieDeMain.ecarts(juste, _du_fichier(partie)).size() == 1, "une épée de moins : vue")
	_sac_ecrit(partie)["epee:rare:25"] += 2
	_verifier(PartieDeMain.ecarts(juste, _du_fichier(partie)).size() == 1, "une épée de trop : vue")


# Relit comme demarrer(), dans un jeu qui ne sait plus rien.
func _relire() -> Dictionary:
	_joueur.reinitialiser()
	_auto.coffre.vider()
	_auto.compte = {}
	_auto._vider_la_carte()
	var lu: Dictionary = _auto.charger(_joueur)
	_joueur.talents.remettre_l_arbre()
	return lu


## Relue, enregistrée, trois fois. [param arme], [param vue] : ce qui doit être à chaque place.
func _relire_trois_fois(partie: Dictionary, nom: String, arme: String, vue: String, coffre_change := false) -> void:
	_ecrire(partie)
	var depart := _du_fichier(partie)
	var temoin: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_fichier(nom).replace(".json", ".etat.json")))["etat"]
	var etat_d_avant := {}
	var fichier_d_avant := ""
	for tour in 3:
		var lu := _relire()
		var etat := PartieDeMain.etat(_joueur, _auto)
		var ecarts := PartieDeMain.ecarts(depart, _de_la_memoire(etat))
		_verifier(lu["reussite"] and ecarts.is_empty(), "relecture %d : %d objets de %d sortes, rien de perdu, rien en double %s" % [
			tour + 1, depart.values().reduce(func(a: int, b: int) -> int: return a + b, 0), depart.size(), ecarts])
		_verifier(_cle(_porte("arme")) == arme and _porte(VUE) == vue and _perso().arme_rangee == "",
			"  à l'arme : « %s », à la place de la longue-vue : « %s »" % [_porte("arme"), _porte(VUE)])
		var au_sac := {}
		for pile: Dictionary in etat["sac"]:
			if not pile.is_empty():
				au_sac[pile["cle"]] = int(au_sac.get(pile["cle"], 0)) + int(pile["quantite"])
		_verifier(PartieDeMain.ecarts(JSON.parse_string(JSON.stringify(au_sac)), etat["quantites"]).is_empty(), "  les cases du sac montrent tout ce qu'il contient")
		if tour == 0:
			var a_part := RANGEMENT + (["coffre", "compte"] if coffre_change else [])
			var reste := PartieDeMain.arbre_rendu(_joueur, temoin) + PartieDeMain.sans_l_arbre(PartieDeMain.ecarts(temoin, _cle(etat))).filter(
				func(ligne: String) -> bool: return ligne.get_slice(" : ", 0).get_slice("/", 1) not in a_part)
			_verifier(reste.is_empty(), "  coffre, sol, argent, niveau, points, sorts, quêtes, marchand, barre : pareils %s" % [reste])
		else:
			var bouge := PartieDeMain.ecarts(etat_d_avant, etat).filter(
				func(ligne: String) -> bool: return not ligne.begins_with("/compte/talents"))  # comme test_partie_de_main.gd
			_verifier(bouge.is_empty(), "  pareil qu'à la relecture d'avant %s" % [bouge])
		etat_d_avant = etat
		_verifier(_auto.sauvegarder(lu["position"], _joueur), "  enregistrée")
		ecarts = PartieDeMain.ecarts(depart, _du_fichier(_lire()))
		_verifier(ecarts.is_empty(), "  le fichier a les mêmes objets %s" % [ecarts])
		var texte := FileAccess.get_file_as_string(CHEMIN)
		_verifier(tour == 0 or texte == fichier_d_avant, "  le fichier %s" % ("est écrit" if tour == 0 else "n'a pas bougé d'un octet"))
		fichier_d_avant = texte


# La partie [param partie], [param vue] tenue à la place de son arme. Renvoie l'arme.
func _la_mettre_en_main(partie: Dictionary, vue: String, au_sac := true) -> String:
	var perso := _perso_ecrit(partie)
	var arme: String = perso["equipement"]["arme"]
	_sac_ecrit(partie).erase(VUE)
	perso["equipement"]["arme"] = vue
	perso["arme_rangee"] = arme
	if au_sac:
		_sac_ecrit(partie)[arme] = int(_sac_ecrit(partie).get(arme, 0)) + 1
	else:
		_sac_ecrit(partie).erase(arme)
	return arme


# Des dagues jusqu'à la dernière case.
func _remplir(partie: Dictionary) -> int:
	var places := int(Catalogue.reglages_butin()["cases_sac"])
	_sac_ecrit(partie)["dague"] = int(_sac_ecrit(partie).get("dague", 0)) + places - _joueur.inventaire.places_prises(_sac_ecrit(partie))
	_verifier(_joueur.inventaire.places_prises(_sac_ecrit(partie)) == places, "le sac est plein : %d cases" % places)
	return places


func _tester_les_cas(nom: String) -> void:
	for vue: String in [VUE, COMMUNE]:
		var qui: String = "%s, %s en main" % [nom, "la divine" if vue == VUE else "celle du marchand"]
		print("\n-- %s, l'arme au sac --" % qui)
		var partie := _lire_la_partie(nom)
		_relire_trois_fois(partie, nom, _la_mettre_en_main(partie, vue), vue)

		print("\n-- %s, l'arme n'est plus au sac --" % qui)
		partie = _lire_la_partie(nom)
		_la_mettre_en_main(partie, vue, false)
		_relire_trois_fois(partie, nom, "", vue)

		print("\n-- %s, aucune arme rangée --" % qui)
		partie = _lire_la_partie(nom)
		_la_mettre_en_main(partie, vue)
		_perso_ecrit(partie).erase("arme_rangee")
		_relire_trois_fois(partie, nom, "", vue)

		print("\n-- %s, sac plein --" % qui)
		partie = _lire_la_partie(nom)
		var arme := _la_mettre_en_main(partie, vue)
		var places := _remplir(partie)
		_relire_trois_fois(partie, nom, arme, vue)
		_verifier(_joueur.inventaire.places_prises() == places - 1, "l'arme a libéré sa case : %d prises" % _joueur.inventaire.places_prises())

		print("\n-- %s, sac plein, aucune arme rangée --" % qui)
		partie = _lire_la_partie(nom)
		_la_mettre_en_main(partie, vue, false)
		_perso_ecrit(partie)["arme_rangee"] = ""
		places = _remplir(partie)
		_relire_trois_fois(partie, nom, "", vue)
		_verifier(_joueur.inventaire.places_prises() == places, "rien ne déborde : %d prises" % _joueur.inventaire.places_prises())

	print("\n-- %s, la divine en main, celle du marchand au sac --" % nom)
	var deux := _lire_la_partie(nom)
	var la_sienne := _la_mettre_en_main(deux, VUE)
	_sac_ecrit(deux)[COMMUNE] = 1
	_relire_trois_fois(deux, nom, la_sienne, VUE)
	_verifier(_joueur.inventaire.compter(COMMUNE) == 1, "l'autre est restée au sac")


func _tester_la_version_d_avant() -> void:
	_avec_tendance = true
	for version: String in VERSIONS:
		for heros: String in ["bretteur", "archer"]:
			for cas: String in ["simple", "sac_plein", "arme_partie"]:
				var nom := "vue_%s_%s_%s" % [version, heros, cas]
				print("\n-- %s --" % nom)
				var partie := _lire_la_partie(nom)
				var arme: String = _perso_ecrit(partie)["arme_rangee"]
				_verifier(_perso_ecrit(partie)["equipement"]["arme"] == VUE and arme != "" and _sac_ecrit(partie).has(arme) == (cas != "arme_partie"),
					"longue-vue en main, « %s » rangée%s" % [arme, "" if cas != "arme_partie" else ", partie du sac depuis"])
				_relire_trois_fois(partie, nom, arme if cas != "arme_partie" else "", VUE)
	_avec_tendance = false


## Au sac, au coffre, en double : elle reste où elle est, autant de fois.
func _tester_ailleurs() -> void:
	var nom := "bretteur"
	print("\n-- Au sac, l'arme en main --")
	var partie := _lire_la_partie(nom)
	var arme: String = _perso_ecrit(partie)["equipement"]["arme"]
	_sac_ecrit(partie)[VUE] = 1
	_relire_trois_fois(partie, nom, arme, "")

	print("\n-- Au coffre --")
	partie = _lire_la_partie(nom)
	_sac_ecrit(partie).erase(VUE)
	partie["compte"]["coffre"][0] = {"cle": VUE, "quantite": 1}
	_relire_trois_fois(partie, nom, arme, "", true)
	_verifier(_auto.coffre.compter(VUE) == 1, "elle y est toujours")

	print("\n-- En double : une en main, une au sac, une au coffre --")
	partie = _lire_la_partie(nom)
	_la_mettre_en_main(partie, VUE)
	_sac_ecrit(partie)[VUE] = 1
	partie["compte"]["coffre"][0] = {"cle": VUE, "quantite": 1}
	_relire_trois_fois(partie, nom, arme, VUE, true)
	_verifier(_joueur.inventaire.compter(VUE) == 1 and _auto.coffre.compter(VUE) == 1, "les deux autres n'ont pas bougé")


## Des parties d'après : elle est écrite au sac, avec un mot qui dit laquelle va à sa place.
func _tester_a_sa_place() -> void:
	for vue: String in [VUE, COMMUNE]:
		print("\n-- %s à sa place, l'autre au sac, sac plein --" % vue)
		var partie := _lire_la_partie("bretteur")
		var arme: String = _perso_ecrit(partie)["equipement"]["arme"]
		_sac_ecrit(partie)[VUE] = 1
		_sac_ecrit(partie)[COMMUNE] = 1
		_remplir(partie)
		partie["partie"]["joueur"]["longue_vue_a_sa_place"] = vue
		_relire_trois_fois(partie, "bretteur", arme, vue)


func _tester_carte_sans_elle() -> void:
	print("\n-- Relue là où elle n'a pas de place --")
	Catalogue.forcer_systeme(VUE, false)
	Catalogue.forcer_systeme(COMMUNE, false)
	var partie := _lire_la_partie("bretteur")
	_relire_trois_fois(partie, "bretteur", _la_mettre_en_main(partie, VUE), "")
	_verifier(_joueur.inventaire.compter(VUE) == 1, "elle attend dans le sac")
	Catalogue.forcer_systeme(VUE, true)
	Catalogue.forcer_systeme(COMMUNE, true)


## La même chose, le jeu ouvert pour de bon, carte comprise.
func _tester_en_vrai() -> void:
	Immortel.voulu = true
	for vue: String in [VUE, COMMUNE]:
		print("\n-- Le jeu entier, fermé et rouvert trois fois : %s en main, sac plein --" % vue)
		var partie := _lire_la_partie("bretteur")
		var arme := _la_mettre_en_main(partie, vue)
		if vue == COMMUNE:
			_sac_ecrit(partie)[VUE] = 1  # sinon la carte en donne une neuve
		_remplir(partie)
		partie["partie"]["joueur"]["cadeaux"] = RECUS.duplicate()
		var depart := _du_fichier(partie)
		await _rouvrir(partie)
		for tour in 3:
			_verifier(PartieDeMain.sans_tendance(_porte("arme")) == arme and _porte(VUE) == vue, "ouverture %d : « %s » en main, « %s » à sa place" % [tour + 1, _porte("arme"), _porte(VUE)])
			_auto.sauvegarder(_scene.get_node("Player").global_position, _joueur)
			var ecarts := PartieDeMain.ecarts(depart, _du_fichier(_lire()))
			_verifier(ecarts.is_empty(), "  rien de perdu, rien en double %s" % [ecarts])
			await _rouvrir()
