extends SceneTree
## Tests headless du butin :
##   godot --headless --path . --script res://scripts/test_butin.gd

const Butin := preload("res://scripts/butin.gd")
const Joueur := preload("res://scripts/joueur.gd")

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer()


func _lancer() -> void:
	await process_frame
	_tester_base()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _tester_base() -> void:
	print("\n-- Raretés, prix, sac, bourse --")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var comptes := {}
	for i in 100000:
		var rarete := Butin.tirer_rarete(rng)
		comptes[rarete] = int(comptes.get(rarete, 0)) + 1
	for cas in [["commun", 60], ["peu_commun", 28], ["rare", 10], ["epique", 2]]:
		var part: float = comptes.get(cas[0], 0) / 1000.0
		_verifier(absf(part - cas[1]) < 0.5, "%s : %.2f %% (voulu %d)" % [cas[0], part, cas[1]])

	var rare := Catalogue.obtenir_objet(Butin.cle("epee", "rare"))
	_verifier(rare["degats"] == 16 and rare["nom"] == "Épée" and rare["rarete"] == "rare", "épée rare : 10 dégâts + 60 %")
	_verifier(Butin.prix("epee") == 40 and Butin.prix("epee:epique") == 88, "prix selon la rareté")
	_verifier(Butin.objet_possede("hache:rare", 2) == {"id": "hache", "rarete": "rare", "quantite": 2}, "forme d'un objet possédé")
	_verifier(Butin.tirer([{"objet": "potion_vie", "poids": 1}], rng)["rarete"] == "commun", "une potion est toujours commune")

	var joueur := Joueur.new()
	var sac: Inventaire = joueur.inventaire
	_verifier(sac.ramasser("potion_vie", 20) and sac.places_prises() == 1, "20 potions : une case")
	_verifier(sac.ramasser("potion_vie") and sac.places_prises() == 2, "la 21e ouvre une case")
	_verifier(sac.ramasser("epee", 22) and not sac.ramasser("hache"), "24 cases : la 25e est refusée")
	_verifier(sac.ramasser("potion_vie", 19) and not sac.ramasser("potion_vie"), "une pile entamée se complète encore")
	sac.gagner_pieces(30)
	_verifier(not sac.payer(31) and sac.payer(10) and sac.pieces == 20, "bourse : on ne paie pas plus qu'on a")
	var relu := Joueur.new()
	relu.charger_dictionnaire(JSON.parse_string(JSON.stringify(joueur.vers_dictionnaire())))
	_verifier(relu.inventaire.pieces == 20 and relu.inventaire.compter("epee") == 22, "bourse et sac relus")
	joueur.free()
	relu.free()
