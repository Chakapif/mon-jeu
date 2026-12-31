extends SceneTree
## =============================================================================
## test_quetes.gd — Quêtes pilotées par les données, récompense, sauvegarde
## =============================================================================
##   godot --headless --path . -s res://scripts/test_quetes.gd

const Joueur := preload("res://scripts/joueur.gd")
const Sauvegarde := preload("res://scripts/sauvegarde.gd")

const QUETE := "quete_squelettes"
## Ce que demande la carte de jeu (décision du game designer, #62).
const VOULUS := 3

var _nb_tests := 0
var _nb_echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des quêtes ===")
	_tester_donnees()
	_tester_textes_d_essai()
	_tester_objet_au_choix()
	_tester_attente_du_donneur()
	_tester_repetable()
	_tester_reputation()
	_tester_deroule()
	_tester_recompense_aux_bords()
	_tester_seconde_quete()
	_tester_sauvegarde()
	print("Bilan : %d / %d tests réussis" % [_nb_tests - _nb_echecs, _nb_tests])
	quit(1 if _nb_echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)


func _etat(p: Personnage) -> String:
	return "niveau %d, expérience %d / %d" % [
		p.obtenir_niveau(), p.obtenir_experience(), p.obtenir_experience_requise()]


func _tuer(quetes: GestionnaireQuetes, nombre: int, famille := "squelette") -> void:
	for i in nombre:
		quetes.noter_mort(famille)


func _tester_donnees() -> void:
	var definition := Catalogue.obtenir_quete(QUETE)
	_verifier(definition["objectif"]["type"] == "tuer" and definition["objectif"]["cible"] == "squelette"
		and definition["objectif"]["quantite"] == VOULUS, "objectif lu dans les données : tuer %d squelettes" % VOULUS)
	_verifier(definition["recompense"] == {"niveaux": 1, "experience": 0}, "récompense : 1 niveau")
	for quete in Catalogue.lister_quetes():
		var textes: Dictionary = quete["textes"]
		_verifier(["proposition", "en_cours", "a_rendre", "terminee"].all(
			func(cle): return String(textes.get(cle, "")) != ""), "%s : les 4 textes" % quete["id"])


## Sur la carte d'essai, les squelettes sont à l'orée du bois : Maëlle le dit, sans côté écrit
## (il ne serait vrai que d'un endroit), et elle n'en demande que trois, pour essayer vite.
func _tester_textes_d_essai() -> void:
	var commune: Dictionary = Catalogue.obtenir_quete(QUETE).duplicate(true)
	Catalogue.choisir_reglages("essai")
	var essai := Catalogue.obtenir_quete(QUETE)
	var phrases := [essai["description"], essai["textes"]["proposition"], essai["textes"]["en_cours"]]
	_verifier(phrases.all(func(t: String) -> bool:
		return "à l'orée du bois" in t and not "abords" in t and not "du côté du château" in t \
			and RegEx.create_from_string("(?i)\\b(nord|sud|ouest)\\b|\\bl['’]est\\b").search(t) == null),
		"carte d'essai : les squelettes sont annoncés à l'orée du bois, sans côté écrit")
	_verifier(essai["textes"].keys() == commune["textes"].keys(), "carte d'essai : aucun texte oublié")
	_verifier(int(essai["objectif"]["quantite"]) == 3 and "trois" in essai["description"]
		and ["proposition", "en_cours", "proposition_suivante"].all(func(cle: String) -> bool:
			return "trois" in essai["textes"][cle]), "carte d'essai : trois squelettes, et Maëlle dit trois")
	Catalogue.choisir_reglages("")
	_verifier(Catalogue.obtenir_quete(QUETE) == commune and not "ouest" in commune["description"],
		"carte de jeu : la quête du game designer ne change pas")


## Sur la carte d'essai, on choisit un objet légendaire en rendant la quête.
func _tester_objet_au_choix() -> void:
	_verifier(GestionnaireQuetes.new().objets_au_choix(QUETE).is_empty(), "carte de jeu : pas d'objet au choix")
	Catalogue.choisir_reglages("essai")
	var joueur := Joueur.new()
	var quetes: GestionnaireQuetes = joueur.quetes
	var personnage: Personnage = joueur.personnage
	var sac: Inventaire = joueur.inventaire
	var cles := quetes.objets_au_choix(QUETE)
	_verifier(cles.size() == Catalogue.lister_equipements().size() and cles.all(func(cle: String) -> bool:
		var objet := Catalogue.obtenir_objet(cle)
		return objet.get("rarete", "") == "legendaire" and objet.get("emplacement", "") != ""),
		"carte d'essai : %d objets légendaires, tous équipables" % cles.size())
	quetes.accepter(QUETE)
	_verifier(not quetes.rendre(QUETE, personnage, sac, "epee:legendaire"), "pas avant les squelettes")
	_tuer(quetes, 3)
	var refuses := func(choisi: String) -> bool:
		return not quetes.rendre(QUETE, personnage, sac, choisi) \
			and quetes.situation(QUETE) == "a_rendre" and personnage.obtenir_niveau() == 1
	_verifier(refuses.call("") and refuses.call("epee") and refuses.call("potion_vie:legendaire"),
		"sans choix, ou hors de la liste : rien n'est donné ni perdu")
	_verifier(not quetes.rendre(QUETE, personnage) and quetes.situation(QUETE) == "a_rendre", "sans sac : refusé")
	var cases := sac.nombre_de_cases()  # 24 ou 32, selon la carte (cases_sac)
	sac.ajouter("dague", cases)
	_verifier(refuses.call("ecu:legendaire") and not sac.possede("ecu:legendaire") and sac.compter("dague") == cases,
		"sac plein (%d cases) : la quête attend, rien ne se perd" % cases)
	sac.retirer("dague")
	personnage.modifier_pv(-100000)
	_verifier(refuses.call("ecu:legendaire"), "mort : la quête attend")
	personnage.restaurer_tout()
	_verifier(quetes.rendre(QUETE, personnage, sac, "ecu:legendaire") and personnage.obtenir_niveau() == 2
		and sac.compter("ecu:legendaire") == 1, "rendue : 1 niveau et l'objet choisi")
	_verifier(not quetes.rendre(QUETE, personnage, sac, "ecu:legendaire")
		and sac.compter("ecu:legendaire") == 1, "rendre deux fois : un seul objet")
	sac.retirer("dague", cases - 1)  # de la place pour les récompenses suivantes
	for tour in [2, 3, 4]:
		quetes.accepter(QUETE)
		_tuer(quetes, 2)
		var avant := quetes.situation(QUETE)
		_tuer(quetes, 1)
		_verifier(avant == "en_cours" and quetes.situation(QUETE) == "a_rendre"
			and quetes.rendre(QUETE, personnage, sac, "arc:legendaire"), "quête n° %d : toujours trois squelettes" % tour)
	joueur.free()
	Catalogue.choisir_reglages("")


## Le donneur attend le joueur de l'objectif atteint jusqu'à la réponse suivante.
func _tester_attente_du_donneur() -> void:
	const DONNEUR := "pnj_villageoise"
	var joueur := Joueur.new()
	var quetes: GestionnaireQuetes = joueur.quetes
	var attentes: Array = [quetes.donneur_attend(DONNEUR)]
	quetes.accepter(QUETE)
	attentes.append(quetes.donneur_attend(DONNEUR))
	_tuer(quetes, 10)
	attentes.append(quetes.donneur_attend(DONNEUR))
	quetes.rendre(QUETE, joueur.personnage)
	attentes.append(quetes.donneur_attend(DONNEUR))
	_verifier(attentes == [false, false, true, true] and not quetes.donneur_attend("pnj_marchand"),
		"le donneur attend dès l'objectif atteint, et encore une fois la quête rendue")
	var copie := Joueur.new()
	copie.charger_dictionnaire(JSON.parse_string(JSON.stringify(joueur.vers_dictionnaire())))
	_verifier(copie.quetes.donneur_attend(DONNEUR), "son attente survit à la sauvegarde")
	copie.quetes.refuser(QUETE)
	_verifier(not copie.quetes.donneur_attend(DONNEUR) and copie.quetes.situation(QUETE) == "a_donner",
		"refuser : il n'attend plus, la quête reste proposée")
	quetes.accepter(QUETE)
	_verifier(not quetes.donneur_attend(DONNEUR), "accepter : il n'attend plus")
	var ancienne: Dictionary = joueur.vers_dictionnaire()
	ancienne["quetes"][QUETE].erase("attend_reponse")
	copie.charger_dictionnaire(ancienne)
	_verifier(not copie.quetes.donneur_attend(DONNEUR), "ancienne sauvegarde, sans ce champ : lue")
	copie.free()
	joueur.free()


## La quête du jeu se répète : trois cycles, avec une sauvegarde au milieu du
## deuxième.
func _tester_repetable() -> void:
	_verifier(Catalogue.obtenir_quete(QUETE)["repetable"], "la quête des squelettes est répétable")
	var sauvegarde := Sauvegarde.new()
	sauvegarde.chemin = "user://test_quetes.json"
	var joueur := Joueur.new()
	var signaux := []
	var noter := func(id, nombre): signaux.append([id, nombre])
	joueur.quetes.quete_rendue.connect(noter)
	for cycle in [1, 2, 3]:
		_verifier(joueur.quetes.situation(QUETE) == "a_donner" and joueur.quetes.accepter(QUETE)
			and joueur.quetes.progres(QUETE) == 0, "cycle %d : proposée, repart à 0 / 3" % cycle)
		_tuer(joueur.quetes, 1)
		if cycle == 2:
			sauvegarde.sauvegarder(Vector3.ZERO, joueur)
			joueur.free()
			joueur = Joueur.new()
			joueur.quetes.quete_rendue.connect(noter)
			_verifier(sauvegarde.charger(joueur)["reussite"] and joueur.quetes.progres(QUETE) == 1
				and joueur.quetes.nombre_rendues(QUETE) == 1 and joueur.quetes.situation(QUETE) == "en_cours",
				"sauvegarde au milieu du cycle 2 : 1 / 3, rendue 1 fois")
		_tuer(joueur.quetes, VOULUS - 1)
		var niveau: int = joueur.personnage.obtenir_niveau()
		var rendue: bool = joueur.quetes.rendre(QUETE, joueur.personnage)
		var encore: bool = joueur.quetes.rendre(QUETE, joueur.personnage)
		_verifier(rendue and not encore and joueur.personnage.obtenir_niveau() == niveau + 1
			and joueur.quetes.nombre_rendues(QUETE) == cycle,
			"cycle %d rendu : niveau %d -> %d, une seule récompense" % [
			cycle, niveau, joueur.personnage.obtenir_niveau()])
	_verifier(signaux == [[QUETE, 1], [QUETE, 2], [QUETE, 3]], "signal quete_rendue : %s" % [signaux])
	DirAccess.remove_absolute(sauvegarde.chemin)
	sauvegarde.free()
	joueur.free()


func _tester_reputation() -> void:
	var sauvegarde := Sauvegarde.new()
	sauvegarde.chemin = "user://test_quetes.json"
	var joueur := Joueur.new()
	_verifier(joueur.quetes.texte_reputation() == "Étranger (0 / 10)", "réputation de départ : Étranger")
	var montees := []
	for cycle in 12:
		joueur.quetes.accepter(QUETE)
		_tuer(joueur.quetes, 10)
		joueur.quetes.rendre(QUETE, joueur.personnage)
		montees.append(joueur.quetes.reputation_vient_de_monter())
	_verifier(joueur.quetes.reputation() == 10 and joueur.quetes.texte_reputation() == "Héros (10 / 10)"
		and montees.count(true) == 10 and not montees[10],
		"12 quêtes rendues : plafonnée, %s, %d montées" % [joueur.quetes.texte_reputation(), montees.count(true)])
	sauvegarde.sauvegarder(Vector3.ZERO, joueur)
	var relu := Joueur.new()
	_verifier(sauvegarde.charger(relu)["reussite"] and relu.quetes.reputation() == 10,
		"réputation retrouvée après chargement")
	DirAccess.remove_absolute(sauvegarde.chemin)
	sauvegarde.free()
	joueur.free()
	relu.free()


## Une quête qui ne se répète pas reste terminée.
func _tester_deroule() -> void:
	Catalogue.obtenir_quete(QUETE)["repetable"] = false
	var joueur := Joueur.new()
	var p: Personnage = joueur.personnage
	var quetes: GestionnaireQuetes = joueur.quetes
	_verifier(quetes.situation(QUETE) == "a_donner", "au départ : à donner")
	_verifier(not quetes.rendre(QUETE, p) and p.obtenir_niveau() == 1, "rien à rendre : pas de récompense")
	_tuer(quetes, 3)
	_verifier(quetes.accepter(QUETE) and quetes.situation(QUETE) == "en_cours"
		and quetes.progres(QUETE) == 0, "tués avant d'accepter : ne comptent pas (0 / 3)")
	_verifier(not quetes.accepter(QUETE), "pas acceptée deux fois")
	_tuer(quetes, 2, "troll")
	_verifier(quetes.progres(QUETE) == 0, "une autre famille ne compte pas")
	_tuer(quetes, VOULUS - 1)
	_verifier(quetes.progres(QUETE) == VOULUS - 1 and not quetes.rendre(QUETE, p) and p.obtenir_niveau() == 1,
		"2 / 3 : pas de récompense")
	p.ajouter_experience(500)  # ce que donnent des squelettes
	_tuer(quetes, 3)
	_verifier(quetes.situation(QUETE) == "a_rendre" and quetes.progres(QUETE) == VOULUS, "objectif atteint : 3 / 3")
	var avant := _etat(p)
	var niveau := p.obtenir_niveau()
	var experience := p.obtenir_experience()
	_verifier(quetes.rendre(QUETE, p) and p.obtenir_niveau() == niveau + 1
		and p.obtenir_experience() == experience,
		"rendue : %s -> %s (expérience gardée)" % [avant, _etat(p)])
	_verifier(not quetes.rendre(QUETE, p) and not quetes.accepter(QUETE) and p.obtenir_niveau() == niveau + 1
		and quetes.situation(QUETE) == "terminee" and quetes.nombre_rendues(QUETE) == 1,
		"non répétable : terminée, une seule récompense")
	joueur.free()
	Catalogue.recharger()


func _tester_recompense_aux_bords() -> void:
	var maximum := Catalogue.niveau_max()
	for niveau in [maximum - 1, maximum]:
		var joueur := Joueur.new()
		joueur.personnage.definir_niveau(niveau)
		joueur.quetes.accepter(QUETE)
		_tuer(joueur.quetes, 10)
		var rendue: bool = joueur.quetes.rendre(QUETE, joueur.personnage)
		_verifier(rendue and joueur.personnage.obtenir_niveau() == maximum
			and joueur.personnage.obtenir_experience() == 0 and joueur.quetes.nombre_rendues(QUETE) == 1,
			"depuis le niveau %d : terminée, %s" % [niveau, _etat(joueur.personnage)])
		joueur.free()

	var p := Personnage.new("Essai", 3)
	p.ajouter_experience(299)
	p.gagner_niveaux(1)
	_verifier(p.obtenir_niveau() == 4 and p.obtenir_experience() == 299,
		"299 / 300 puis un niveau offert : " + _etat(p))
	# Un palier plus petit que le précédent : l'expérience reste dans la limite.
	Catalogue.obtenir_palier(6)["seuil"] = Catalogue.obtenir_palier(5)["seuil"] + 100
	p.gagner_niveaux(1)
	_verifier(p.obtenir_niveau() == 5 and p.obtenir_experience() == 99,
		"nouveau palier de 100 : " + _etat(p))
	Catalogue.recharger()


## Une seconde quête du même genre : une entrée de données, aucune ligne de code.
func _tester_seconde_quete() -> void:
	var entrees: Array = JSON.parse_string(FileAccess.get_file_as_string(Catalogue.CHEMIN_QUETES))
	var seconde: Dictionary = entrees[0].duplicate(true)
	seconde["id"] = "quete_essai"
	seconde["repetable"] = false
	seconde["titre"] = "Chasse au troll"
	seconde["objectif"] = {"type": "tuer", "cible": "troll", "quantite": 3, "libelle": "Trolls tués"}
	seconde["recompense"] = {"niveaux": 2, "experience": 30}
	Catalogue._quetes["quete_essai"] = seconde

	var joueur := Joueur.new()
	var quetes: GestionnaireQuetes = joueur.quetes
	quetes.accepter(QUETE)
	quetes.accepter("quete_essai")
	quetes.noter_mort("troll")
	_tuer(quetes, 10)
	_verifier(quetes.situation(QUETE) == "a_rendre" and quetes.situation("quete_essai") == "en_cours"
		and quetes.progres("quete_essai") == 1, "deux quêtes à la fois, chacune sa cible : 1 / 3")
	_tuer(quetes, 2, "troll")
	_verifier(quetes.rendre("quete_essai", joueur.personnage) and joueur.personnage.obtenir_niveau() == 3
		and joueur.personnage.obtenir_experience() == 30,
		"seconde quête rendue : " + _etat(joueur.personnage))
	_verifier(quetes.quete_du_donneur(seconde["donneur"]) == QUETE, "le donneur parle d'abord de celle à rendre")
	joueur.free()
	Catalogue.recharger()


func _tester_sauvegarde() -> void:
	var sauvegarde := Sauvegarde.new()
	sauvegarde.chemin = "user://test_quetes.json"  # jamais la partie du joueur
	Catalogue.obtenir_quete(QUETE)["repetable"] = false
	for cas in [["a_donner", 0], ["en_cours", 1], ["a_rendre", VOULUS], ["terminee", VOULUS]]:
		var joueur := Joueur.new()
		if cas[0] != "a_donner":
			joueur.quetes.accepter(QUETE)
			_tuer(joueur.quetes, cas[1])
		if cas[0] == "terminee":
			joueur.quetes.rendre(QUETE, joueur.personnage)
		sauvegarde.sauvegarder(Vector3.ZERO, joueur)
		var relu := Joueur.new()
		var reussite: bool = sauvegarde.charger(relu)["reussite"]
		var niveau: int = relu.personnage.obtenir_niveau()
		_verifier(reussite and relu.quetes.situation(QUETE) == cas[0] and relu.quetes.progres(QUETE) == cas[1],
			"aller-retour %s : %s, %d / 3" % [cas[0], relu.quetes.situation(QUETE), relu.quetes.progres(QUETE)])
		if cas[0] == "en_cours":
			_tuer(relu.quetes, 7)
			_verifier(relu.quetes.situation(QUETE) == "a_rendre", "le décompte reprend après chargement")
		if cas[0] == "terminee":
			_verifier(not relu.quetes.rendre(QUETE, relu.personnage) and relu.personnage.obtenir_niveau() == niveau,
				"pas de seconde récompense après chargement")
		joueur.free()
		relu.free()
	DirAccess.remove_absolute(sauvegarde.chemin)
	sauvegarde.free()
	Catalogue.recharger()
