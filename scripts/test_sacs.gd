extends SceneTree
## =============================================================================
## test_sacs.gd — Des sacs plus grands chez les marchands (carte d'essai)
## =============================================================================
##   godot --headless --path . -s res://scripts/test_sacs.gd
## Sans scène : les réglages de la carte d'essai, les autoloads Joueur et Sauvegarde.
## - quatre sacs, 40, 48, 56 et 64 cases, aux prix qui montent vite ; les petits chez
##   Gaspard, le plus grand chez Thibault seulement ;
## - chaque achat : payé, la taille avant et après au journal, tout reste à sa place ;
##   ni plus petit, ni le même, ni sans l'argent ;
## - à 64, plein : le butin attend, le coffre de 100 cases reprend ;
## - une partie rouverte garde ses 64 cases ; une partie d'avant reste à 32 ; la mort
##   garde la taille ;
## - sur la carte de jeu, rien.
## Code de sortie 1 si un test échoue.

const Sacs := preload("res://scripts/sacs.gd")
const Butin := preload("res://scripts/butin.gd")
const CHEMIN := "user://test_sacs.json"
const SACS := ["sac_40", "sac_48", "sac_56", "sac_64"]

var _echecs := 0
var _journal: PackedStringArray = []
var _joueur: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	await process_frame
	_joueur = root.get_node("Joueur")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	_tester_la_carte_de_jeu()
	Catalogue.choisir_reglages("essai")
	_joueur.reinitialiser()
	_joueur.inventaire.cases_achetees = 0
	_tester_les_etals()
	_tester_les_achats()
	_tester_le_sac_plein()
	_tester_la_sauvegarde()
	Catalogue.choisir_reglages("")
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _tester_la_carte_de_jeu() -> void:
	print("\n-- Carte de jeu")
	Catalogue.choisir_reglages("")
	_verifier(not Sacs.actif(), "aucun sac à vendre")
	var cases: int = _joueur.inventaire.nombre_de_cases()
	_joueur.inventaire.cases_achetees = 64
	_verifier(_joueur.inventaire.nombre_de_cases() == cases, "un sac acheté ailleurs ne change rien ici : %d cases" % cases)
	_joueur.inventaire.cases_achetees = 0


func _tester_les_etals() -> void:
	print("\n-- Les étals")
	_verifier(Sacs.actif() and _joueur.inventaire.nombre_de_cases() == 32, "carte d'essai : sac de départ, 32 cases")
	_verifier(SACS.map(func(cle: String) -> int: return Sacs.cases_du(cle)) == [40, 48, 56, 64], "quatre sacs : 40, 48, 56 et 64 cases")
	var prix: Array = SACS.map(func(cle: String) -> int: return Marchand.prix_achat(cle))
	var vite := true
	for i in range(1, prix.size()):
		vite = vite and prix[i] >= 2 * prix[i - 1]
	_verifier(vite and prix[0] >= 5000, "les prix montent vite : %s" % [prix.map(func(p: int) -> String: return Butin.texte_monnaie(p))])
	var etal := Marchand.new()
	etal.renouveler_si_besoin(GestionnaireQuetes.new(), RandomNumberGenerator.new())
	_verifier(SACS.all(func(cle: String) -> bool: return int(etal.stock.get(cle, 0)) >= 1), "les quatre sont en vente à chaque visite")
	var chez_gaspard := etal.articles_de("pnj_marchand").keys()
	var chez_thibault := etal.articles_de("pnj_marchand_armures").keys()
	var chez_isaure := etal.articles_de("pnj_marchande_armes").keys()
	_verifier(["sac_40", "sac_48", "sac_56"].all(func(cle: String) -> bool: return cle in chez_gaspard) and not "sac_64" in chez_gaspard,
		"les petits chez Gaspard, au château")
	_verifier("sac_64" in chez_thibault and SACS.filter(func(cle: String) -> bool: return cle in chez_thibault) == ["sac_64"]
		and not SACS.any(func(cle: String) -> bool: return cle in chez_isaure), "le plus grand chez Thibault seulement")


func _tester_les_achats() -> void:
	print("\n-- Les achats")
	var sac: Inventaire = _joueur.inventaire
	var etal := Marchand.new()
	etal.renouveler_si_besoin(GestionnaireQuetes.new(), RandomNumberGenerator.new())
	sac.pieces = 0
	_journal.clear()
	_verifier(etal.acheter("sac_40", sac) == "Pas assez de pièces." and sac.nombre_de_cases() == 32
		and Array(_journal).any(func(l: String) -> bool: return l.contains("sac refusé : sac_40")), "sans l'argent : refusé, et écrit")
	sac.ajouter("epee")
	sac.ajouter("potion_vie", 5)
	sac.deplacer(0, sac, 20)  # l'épée, rangée loin
	var avant := sac.cases()
	var tout := 0
	for cle: String in SACS:
		tout += Marchand.prix_achat(cle)
	sac.pieces = tout
	for cle: String in SACS:
		_journal.clear()
		var depart: int = sac.nombre_de_cases()
		var bourse: int = sac.pieces
		var refus := etal.acheter(cle, sac)
		_verifier(refus == "" and sac.nombre_de_cases() == Sacs.cases_du(cle) and sac.pieces == bourse - Marchand.prix_achat(cle)
			and not sac.possede(cle) and int(etal.stock.get(cle, 0)) >= 1,
			"%s : %d cases → %d, payé %s %s" % [cle, depart, sac.nombre_de_cases(), Marchand.prix_achat(cle), refus])
		_verifier(_journal.size() == 1 and _journal[0].contains("sac acheté : %s, %d cases → %d cases, pour " % [cle, depart, Sacs.cases_du(cle)]),
			"au journal : %s" % (_journal[0] if not _journal.is_empty() else "rien"))
		_verifier(sac.cases() == avant, "tout reste à sa place")
	sac.pieces = 100000000
	for cle: String in SACS:
		_verifier(etal.acheter(cle, sac).begins_with("Ton sac a déjà 64 cases") and sac.nombre_de_cases() == 64,
			"%s : ni plus petit, ni le même" % cle)
	sac.vider()


func _tester_le_sac_plein() -> void:
	print("\n-- Plein, à 64")
	var sac: Inventaire = _joueur.inventaire
	sac.vider()
	sac.ajouter("dague", 64)
	_verifier(sac.places_prises() == 64 and not sac.peut_recevoir("epee"), "64 dagues : il est plein, une épée de plus ne rentre pas")
	var coffre: Inventaire = root.get_node("Sauvegarde").coffre
	coffre.vider()
	_verifier(sac.deplacer(63, coffre, 0) == "" and coffre.compter("dague") == 1 and sac.peut_recevoir("epee"),
		"une dague au coffre de %d cases : une place se libère" % coffre.nombre_de_cases())
	coffre.vider()
	sac.vider()


func _tester_la_sauvegarde() -> void:
	print("\n-- La sauvegarde")
	var sauvegarde: Node = root.get_node("Sauvegarde")
	_verifier(sauvegarde.a_un_morceau(Sacs.MORCEAU), "la taille est rangée avec le compte")
	var ancien: String = sauvegarde.chemin
	sauvegarde.chemin = CHEMIN
	_joueur.inventaire.ajouter("potion_vie", 3)
	_verifier(sauvegarde.sauvegarder(Vector3.ZERO, _joueur), "une partie à 64 cases s'écrit")
	var lu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	_verifier(int(lu.get("compte", {}).get("morceaux", {}).get(Sacs.MORCEAU, 0)) == 64, "dans le compte : 64")
	_joueur.inventaire.cases_achetees = 0
	_verifier(sauvegarde.charger(_joueur)["reussite"] and _joueur.inventaire.nombre_de_cases() == 64
		and _joueur.inventaire.compter("potion_vie") == 3, "rouverte : 64 cases, et son contenu")
	_joueur.reinitialiser()
	_verifier(_joueur.inventaire.nombre_de_cases() == 64, "un héros neuf, après la mort : toujours 64 cases")
	# Une partie d'avant : rien dans le compte.
	lu["compte"].get("morceaux", {}).erase(Sacs.MORCEAU)
	var fichier := FileAccess.open(CHEMIN, FileAccess.WRITE)
	fichier.store_string(JSON.stringify(lu))
	fichier.close()
	_verifier(sauvegarde.charger(_joueur)["reussite"] and _joueur.inventaire.nombre_de_cases() == 32, "une partie d'avant : 32 cases")
	# Un sac de départ plein à ras bord : 32 cases prises, relues sans rien perdre, avant et après l'achat.
	_joueur.inventaire.vider()
	_joueur.inventaire.ajouter("dague", 32)
	_verifier(sauvegarde.sauvegarder(Vector3.ZERO, _joueur) and sauvegarde.charger(_joueur)["reussite"]
		and _joueur.inventaire.compter("dague") == 32 and _joueur.inventaire.nombre_de_cases() == 32, "32 cases pleines, relues : rien ne manque")
	_joueur.inventaire.cases_achetees = 40
	_joueur.inventaire.ajouter("dague", 8)
	_verifier(sauvegarde.sauvegarder(Vector3.ZERO, _joueur), "40 cases pleines s'écrivent")
	_joueur.inventaire.cases_achetees = 0
	_verifier(sauvegarde.charger(_joueur)["reussite"] and _joueur.inventaire.compter("dague") == 40
		and _joueur.inventaire.nombre_de_cases() == 40, "relues : les 40 y sont")
	_joueur.inventaire.vider()
	_joueur.inventaire.cases_achetees = 0
	_verifier(Sacs.lire("64") == 0 and Sacs.lire(-3) == 0 and Sacs.lire(500) == 0 and Sacs.lire(48.0) == 48, "une taille abîmée : le sac de départ")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CHEMIN))
	sauvegarde.chemin = ancien
