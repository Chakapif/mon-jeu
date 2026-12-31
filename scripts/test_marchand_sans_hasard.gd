extends SceneTree
## =============================================================================
## test_marchand_sans_hasard.gd — Le marchand de la carte d'essai ne tire rien au sort
## =============================================================================
##   godot --headless --path . -s res://scripts/test_marchand_sans_hasard.gd
## Sans scène : les réglages de la carte d'essai, marchand.gd, gains_fixes.gd.
## - deux étals, deux hasards différents : exactement le même stock, et le hasard
##   n'avance pas ;
## - chaque article « toujours » en sa quantité du milieu ;
## - l'équipement blanc, puis vert après deux quêtes rendues, jamais plus ; aucun légendaire ;
## - sa tendance : celle utile à l'arme tenue ;
## - pas de tenue d'un autre style ; le stock refait est écrit au journal ;
## - sur la carte de jeu, le marchand d'avant (rien d'écrit au journal).
## Code de sortie 1 si un test échoue.

const GainsFixes := preload("res://scripts/gains_fixes.gd")
const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")

var _echecs := 0
var _journal: PackedStringArray = []


## Des quêtes rendues, sans jouer les quêtes.
class QuetesRendues extends GestionnaireQuetes:
	var rendues := 0

	func total_rendues() -> int:
		return rendues


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	Catalogue.choisir_reglages("essai")
	_verifier(GainsFixes.actif(), "carte d'essai : sans hasard")
	_tester_le_meme_stock()
	_tester_les_couleurs()
	_tester_la_tendance()
	_tester_la_carte_de_jeu()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _etal(rendues: int, graine: int, arme := "epee") -> Marchand:
	var quetes := QuetesRendues.new()
	quetes.rendues = rendues
	var rng := RandomNumberGenerator.new()
	rng.seed = graine
	var etat := rng.state
	var etal := Marchand.new()
	etal.renouveler_si_besoin(quetes, rng, 10, arme)
	_verifier(rng.state == etat, "graine %d : le hasard n'a pas avancé" % graine)
	return etal


func _tester_le_meme_stock() -> void:
	print("\n-- Le même stock pour tous")
	seed(7)
	var temoin := randi()
	seed(7)
	var un := _etal(0, 1)
	var autre := _etal(0, 999)
	_verifier(randi() == temoin, "le hasard de Godot n'a pas avancé non plus")
	_verifier(not un.stock.is_empty() and un.stock == autre.stock, "deux hasards différents, le même stock : %d articles" % un.stock.size())
	for ligne: Dictionary in Catalogue.reglages_marchand().get("stock", []):
		if ligne.has("objet") and ligne.get("toujours", false):
			var attendu := GainsFixes.milieu(ligne.get("quantite", [1, 1]))
			_verifier(int(un.stock.get(ligne["objet"], 0)) == attendu, "%s : %d, le milieu de %s" % [ligne["objet"], attendu, ligne.get("quantite", [1, 1])])
	_journal.clear()
	var quetes := QuetesRendues.new()
	un.cycle = -1
	un.renouveler_si_besoin(quetes, RandomNumberGenerator.new(), 10, "epee")
	_verifier(_journal.size() == 1 and _journal[0].contains("marchand : stock refait") and _journal[0].contains("potion_vie ×"),
		"le stock refait est écrit au journal : %s" % (_journal[0] if not _journal.is_empty() else "rien"))
	var avant := un.stock.duplicate()
	un.proposer_une_tenue(root.get_node("Joueur"), RandomNumberGenerator.new())
	_verifier(un.stock == avant, "pas de tenue d'un autre style tirée au sort")


func _couleurs(etal: Marchand) -> Dictionary:
	var couleurs := {}
	for cle: String in etal.stock:
		var objet := Catalogue.obtenir_objet(cle)
		if str(objet.get("emplacement", "")) != "" and not cle.begins_with("longue_vue"):
			couleurs[objet["rarete"]] = int(couleurs.get(objet["rarete"], 0)) + 1
	return couleurs


func _tester_les_couleurs() -> void:
	print("\n-- Les couleurs")
	var debut := _couleurs(_etal(0, 3))
	_verifier(debut.keys() == ["commun"], "aucune quête rendue : de l'équipement blanc %s" % debut)
	var apres := _couleurs(_etal(2, 3))
	_verifier(apres.has("peu_commun") and not apres.has("rare") and not apres.has("epique") and not apres.has(Butin.LEGENDAIRE),
		"deux quêtes rendues : du vert, jamais plus %s" % apres)
	var tard := _couleurs(_etal(10, 3))
	_verifier(tard == apres, "dix quêtes rendues : toujours vert au plus %s" % tard)
	_verifier(GainsFixes.couleur_du_marchand(1) == "commun" and GainsFixes.couleur_du_marchand(2) == "peu_commun",
		"le palier est dans les données : blanc à une quête, vert à deux")


func _tester_la_tendance() -> void:
	print("\n-- La tendance")
	if not Caracteristiques.actif():
		_verifier(true, "pas de caractéristiques sur cette carte : rien à vérifier")
		return
	var utile := Caracteristiques.de_l_arme("arc")
	var etal := _etal(2, 5, "arc")
	var autres := etal.stock.keys().filter(func(cle: String) -> bool:
		var objet := Catalogue.obtenir_objet(cle)
		return Butin.a_un_niveau(cle) and objet["emplacement"] != "arme" and Butin.objet_possede(cle).get("tendance", "") != utile)
	_verifier(autres.is_empty(), "arc en main : chaque pièce penche vers %s %s" % [utile, autres])


func _tester_la_carte_de_jeu() -> void:
	print("\n-- Carte de jeu")
	Catalogue.choisir_reglages("")
	_verifier(not GainsFixes.actif(), "carte de jeu : le marchand d'avant")
	_journal.clear()
	var etal := Marchand.new()
	etal.renouveler_si_besoin(QuetesRendues.new(), RandomNumberGenerator.new(), 1, "epee")
	_verifier(not Array(_journal).any(func(l: String) -> bool: return l.contains("marchand : stock refait")),
		"rien d'écrit pour le marchand sans hasard")
	Catalogue.choisir_reglages("essai")
