extends SceneTree
## =============================================================================
## test_pierres_experience.gd — Les pierres d'expérience
## =============================================================================
##   godot --headless --path . -s res://scripts/test_pierres_experience.gd
## Sans scène : les réglages de la carte d'essai, l'autoload Joueur.
## - trois tailles, 99 par case, un vrai modèle et une image ;
## - s'en servir donne leur expérience, à tout niveau, sans dépasser le niveau maximum ;
##   au niveau maximum, elle reste dans le sac ;
## - au niveau maximum, l'expérience en trop devient des pierres (carte d'essai seulement),
##   le reste attend et se sauvegarde ;
## - chaque boss, lieu et coffre en donne un nombre fixe, à la première victoire ;
## - tout s'écrit au journal.
## Code de sortie 1 si un test échoue.

const PierresExperience := preload("res://scripts/pierres_experience.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")

var _echecs := 0
var _joueur: Node
var _journal: PackedStringArray = []
var _dits: Array = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _dire(texte: String, _couleur: Color) -> void:
	_dits.append(texte)


func _a_note(morceau: String) -> bool:
	return Array(_journal).any(func(ligne: String) -> bool: return morceau in ligne)


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	Catalogue.choisir_reglages("essai")
	_joueur.reinitialiser()
	_tester_les_objets()
	_tester_l_usage()
	_tester_le_niveau_max()
	_tester_les_sources()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _tester_les_objets() -> void:
	print("\n-- Trois tailles")
	var avant := 0
	for id: String in PierresExperience.PIERRES.duplicate():
		var objet := Catalogue.obtenir_objet(id)
		_verifier(PierresExperience.est_une_pierre(objet) and objet["pile_max"] == 99, "%s : %d points, 99 par case" % [id, objet.get("experience_contenue", 0)])
		_verifier(ResourceLoader.exists(objet["modele"]) and load(objet["modele"]) is PackedScene, "%s : un vrai modèle" % id)
		_verifier(ResourceLoader.exists(objet["icone"]), "%s : son image dans le sac" % id)
		_verifier(avant == 0 or int(objet["experience_contenue"]) < avant, "plus petite que la précédente")
		avant = int(objet["experience_contenue"])


func _tester_l_usage() -> void:
	print("\n-- S'en servir")
	var perso = _joueur.personnage
	_joueur.inventaire.ajouter("pierre_xp_moyenne", 3)
	var niveau: int = perso.obtenir_niveau()
	var xp: int = perso.obtenir_experience()
	_verifier(PierresExperience.utiliser(_joueur, "pierre_xp_moyenne", _dire), "une pierre sert")
	var contenue := int(Catalogue.obtenir_objet("pierre_xp_moyenne")["experience_contenue"])
	_verifier(perso.obtenir_niveau() > niveau or perso.obtenir_experience() == xp + contenue,
		"elle donne son expérience : niveau %d → %d" % [niveau, perso.obtenir_niveau()])
	_verifier(_joueur.inventaire.vers_dictionnaire().get("pierre_xp_moyenne", 0) == 2, "il en reste deux")
	_verifier(_a_note("pierre utilisée : pierre_xp_moyenne"), "le journal le dit")


func _tester_le_niveau_max() -> void:
	print("\n-- Au niveau maximum")
	var perso = _joueur.personnage
	perso.gagner_niveaux(Catalogue.niveau_max())
	_verifier(perso.obtenir_niveau() == Catalogue.niveau_max(), "niveau %d" % perso.obtenir_niveau())
	_verifier(not PierresExperience.utiliser(_joueur, "pierre_xp_moyenne", _dire), "une pierre ne sert plus")
	_verifier(_joueur.inventaire.vers_dictionnaire().get("pierre_xp_moyenne", 0) == 2, "elle reste dans le sac")
	_verifier(_a_note("pierre refusée"), "le journal dit le refus")
	var grande := int(Catalogue.obtenir_objet("pierre_xp_grande")["experience_contenue"])
	var petite := int(Catalogue.obtenir_objet("pierre_xp_petite")["experience_contenue"])
	perso.ajouter_experience(grande + petite + 1)
	var sac: Dictionary = _joueur.inventaire.vers_dictionnaire()
	_verifier(sac.get("pierre_xp_grande", 0) == 1 and sac.get("pierre_xp_petite", 0) == 1 and _joueur.reste_pierres == 1,
		"l'expérience en trop devient des pierres, les plus grosses d'abord : %s, reste %d" % [sac, _joueur.reste_pierres])
	_verifier(_a_note("expérience en trop → pierres"), "le journal le dit")
	var relu: Dictionary = _joueur.vers_dictionnaire()
	_joueur.reinitialiser()
	_joueur.charger_dictionnaire(relu)
	_verifier(_joueur.reste_pierres == 1, "le reste attend, sauvegardé avec la partie")
	Catalogue.choisir_reglages("")
	Catalogue.choisir_reglages("essai")
	var autre := Personnage.depuis_classe("Autre", Personnage.CLASSE_PAR_DEFAUT)
	autre.gagner_niveaux(Catalogue.niveau_max())
	var avant: Dictionary = _joueur.inventaire.vers_dictionnaire()
	autre.ajouter_experience(grande)
	_verifier(_joueur.inventaire.vers_dictionnaire() == avant, "un autre personnage que le héros n'en donne pas au héros")
	Catalogue.choisir_reglages("")
	var sur_le_jeu := int(_joueur.inventaire.vers_dictionnaire().get("pierre_xp_grande", 0))
	_joueur.personnage.ajouter_experience(grande)
	_verifier(_joueur.inventaire.vers_dictionnaire().get("pierre_xp_grande", 0) == sur_le_jeu, "carte de jeu : rien ne change")
	Catalogue.choisir_reglages("essai")


func _tester_les_sources() -> void:
	print("\n-- Des sources fixes")
	_joueur.reinitialiser()
	var garm := GainsFixes.gagner(_joueur, "ennemi:garm")
	_verifier(garm.any(func(b: Dictionary) -> bool: return b["id"] == "pierre_xp_grande" and b["quantite"] == 1), "Garm : une grande pierre, la première fois")
	for butin: Dictionary in garm:  # gagné une fois quand tout est ramassé (GainsFixes.pris)
		GainsFixes.pris(_joueur, butin)
	_verifier(GainsFixes.gagner(_joueur, "ennemi:garm").is_empty(), "pas la deuxième, une fois tout ramassé")
	var coffre := GainsFixes.contenu(_joueur, "coffre:CoffreDepart")
	_verifier(coffre.any(func(b: Dictionary) -> bool: return b["id"] == "pierre_xp_petite"), "un coffre : une petite pierre")
	var tout := 0
	for source: String in GainsFixes.reglages()["sources"]:
		for ecrit: Dictionary in GainsFixes.reglages()["sources"][source].get("objets", []):
			if PierresExperience.est_une_pierre(Catalogue.obtenir_objet(ecrit["objet"])):
				tout += int(ecrit.get("quantite", 1)) * int(Catalogue.obtenir_objet(ecrit["objet"])["experience_contenue"])
	print("        en tout, les sources fixes donnent %d points en pierres" % tout)
	_verifier(tout > 0, "des pierres à gagner")
