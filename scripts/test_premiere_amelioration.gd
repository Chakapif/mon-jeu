extends SceneTree
## =============================================================================
## test_premiere_amelioration.gd — Les premières cartes sont pour le personnage
## =============================================================================
##   godot --headless --path . -s res://scripts/test_premiere_amelioration.gd
## Jeanzantest : que des cartes pour tous tant qu'il n'a que la dague rouillée, une
## seule carte de classe au premier choix avec une vraie arme, puis comme avant.
## Changer d'arme pendant qu'un choix attend ne retire pas de nouvelles cartes.

const JEANZANTEST := "essai+jeanzantest"
const DAGUE_ROUILLEE := "dague_rouillee"
const ARMES := ["epee", "hache:rare", "dague", "arc", "arbalete", "baton:legendaire"]

var _echecs := 0
var _joueur: Node
var _cartes: Ameliorations


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	Catalogue.choisir_reglages(JEANZANTEST)
	_joueur = root.get_node("Joueur")
	_cartes = _joueur.ameliorations
	_la_dague_rouillee()
	_une_vraie_arme()
	_la_suite()
	_niveau_ou_cadeau()
	_changer_d_arme()
	_fermer_le_jeu()
	_les_autres_cartes()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Une partie neuve, un choix dû. [param arme] vide : les mains nues.
func _partie_neuve(arme: String, acquises := {}) -> void:
	_joueur.personnage.definir_niveau(1)
	_cartes.charger_dictionnaire({"acquises": acquises, "offerts": 1})
	_porter(arme)


func _porter(arme: String) -> void:
	_joueur.personnage.equipement.retirer_objet("arme")
	if arme != "":
		_joueur.personnage.equipement.equiper_objet("arme", arme)


func _tirage() -> Array:
	return _cartes.tirage_en_cours(3).map(func(a: Dictionary) -> String: return a["id"])


func _du_personnage(ids: Array) -> Array:
	return ids.filter(func(id: String) -> bool: return Catalogue.obtenir_amelioration(id)["style"] == "")


# Les nombres de cartes du personnage vus sur [param essais] choix tout neufs.
func _comptes(arme: String, acquises := {}, essais := 60) -> Array:
	var vus := {}
	for i in essais:
		_partie_neuve(arme, acquises)
		var ids := _tirage()
		vus[_du_personnage(ids).size() if ids.size() == 3 else -1] = true
	return vus.keys()


func _la_dague_rouillee() -> void:
	print("\n-- La dague rouillée en main --")
	_verifier(_comptes(DAGUE_ROUILLEE) == [3], "premier choix : trois cartes du personnage %s" % [_comptes(DAGUE_ROUILLEE)])
	_verifier(_comptes("") == [3], "à mains nues aussi %s" % [_comptes("")])
	var vues := {}
	for i in 100:
		_partie_neuve(DAGUE_ROUILLEE)
		for id in _tirage():
			vues[id] = true
	_verifier(vues.size() == 5, "les cinq cartes du personnage sortent toutes %s" % [vues.keys()])
	_verifier(_comptes(DAGUE_ROUILLEE, {"vie": 1, "vitesse": 1}) == [3], "les choix suivants aussi, tant qu'il la tient")
	var reste_deux := {"vie": 5, "armure": 4, "vitesse": 4}
	_verifier(_comptes(DAGUE_ROUILLEE, reste_deux) == [2], "il n'en reste que deux : une carte de classe complète")
	reste_deux.merge({"double_saut": 1, "hauteur_saut": 2})
	_verifier(_comptes(DAGUE_ROUILLEE, reste_deux) == [0], "il n'en reste aucune : trois cartes de classe")


func _une_vraie_arme() -> void:
	print("\n-- Une vraie arme au premier choix --")
	for arme: String in ARMES:
		_verifier(_comptes(arme) == [2], "%s : deux cartes du personnage, une de classe %s" % [arme, _comptes(arme)])
		var etrangeres := _tirage().filter(func(id: String) -> bool:
			return not _cartes.eveillee(Catalogue.obtenir_amelioration(id)))
		_verifier(etrangeres.is_empty(), "%s : la carte de classe va avec elle" % arme)


func _la_suite() -> void:
	print("\n-- Ensuite, comme avant --")
	for arme: String in ARMES:
		_verifier(_comptes(arme, {"vie": 1}) == [1], "%s : deux cartes de classe, une du personnage %s" % [arme, _comptes(arme, {"vie": 1})])


func _niveau_ou_cadeau() -> void:
	print("\n-- Le premier choix, d'où qu'il vienne --")
	for source: String in ["niveau", "cadeau"]:
		_partie_neuve("epee")
		_cartes.reinitialiser()
		if source == "niveau":
			_joueur.personnage.definir_niveau(2 * int(Catalogue.reglage("niveaux_par_choix")))
		else:
			_cartes.offrir_choix()
			_cartes.offrir_choix()
		var premier := _tirage()
		_cartes.choisir(premier[0])
		var second := _tirage()
		_verifier(_du_personnage(premier).size() == 2 and _du_personnage(second).size() == 1 and _cartes.choix_dus() == 1,
			"%s : %s, puis %s" % [source, premier, second])
	_joueur.perdre_le_style()
	_joueur.personnage.definir_niveau(1)
	_cartes.offrir_choix()
	_porter("epee")
	_verifier(_du_personnage(_tirage()).size() == 2, "après une mort, la règle est revenue")


func _changer_d_arme() -> void:
	print("\n-- Changer d'arme pendant qu'un choix attend --")
	for acquises: Dictionary in [{}, {"vie": 1}]:
		var quand := "premier choix" if acquises.is_empty() else "choix suivant"
		var differents := {}
		var change := []
		var incoherents := []
		for partie in 20:
			_partie_neuve(DAGUE_ROUILLEE, acquises)
			var par_arme := {}
			for tour in 3:
				for arme: String in [DAGUE_ROUILLEE, "epee", "arc", "baton"]:
					_porter(arme)
					var ids := _tirage()
					var voulues := 3 if arme == DAGUE_ROUILLEE else 2 if acquises.is_empty() else 1
					if _du_personnage(ids).size() != voulues or ids.any(func(id: String) -> bool:
							return not _cartes.eveillee(Catalogue.obtenir_amelioration(id))):
						incoherents.append([arme, ids])
					if par_arme.get_or_add(arme, ids) != ids:
						change.append([arme, par_arme[arme], ids])
			differents[str(par_arme)] = true
		_verifier(incoherents.is_empty(), "%s : les cartes vont avec l'arme tenue %s" % [quand, incoherents.slice(0, 2)])
		_verifier(change.is_empty(), "%s : l'arme reprise redonne les mêmes cartes %s" % [quand, change.slice(0, 2)])
		_verifier(differents.size() > 10, "%s : d'une partie à l'autre, elles changent (%d sur 20)" % [quand, differents.size()])


func _fermer_le_jeu() -> void:
	print("\n-- Fermer le jeu ne change pas les cartes --")
	_partie_neuve(DAGUE_ROUILLEE)
	var dague := _tirage()
	_porter("arc")
	var arc := _tirage()
	var ecrit: Dictionary = JSON.parse_string(JSON.stringify(_cartes.vers_dictionnaire()))
	var forme: Dictionary = root.get_node("Sauvegarde").FORME_JOUEUR["ameliorations"]
	_verifier(ecrit.keys().all(func(cle: String) -> bool: return forme.has(cle)), "la sauvegarde connaît chaque champ %s" % [ecrit.keys()])
	_cartes.reinitialiser()
	_cartes.charger_dictionnaire(ecrit)
	var arc_relu := _tirage()
	_porter(DAGUE_ROUILLEE)
	_verifier(arc_relu == arc and _tirage() == dague, "les mêmes, à l'arc et à la dague %s %s" % [arc, dague])


func _les_autres_cartes() -> void:
	print("\n-- Ailleurs, rien ne change --")
	for reglages: String in ["", "essai"]:
		Catalogue.choisir_reglages(reglages)
		_verifier(not Catalogue.systeme_actif("ameliorations")
			and Catalogue.reglage("cartes_personnage_arme_de_depart") == 1.0
			and Catalogue.reglage("cartes_personnage_premier_choix") == 1.0, "« %s » : une carte du personnage, sans la règle" % reglages)
