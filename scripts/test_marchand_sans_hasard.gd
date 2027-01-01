extends SceneTree
## =============================================================================
## test_marchand_sans_hasard.gd — Le marchand de la carte d'essai ne tire rien au sort
## =============================================================================
##   godot --headless --path . -s res://scripts/test_marchand_sans_hasard.gd
## Sans scène : les réglages de la carte d'essai, marchand.gd, gains_fixes.gd.
## - deux étals, deux hasards différents : exactement le même stock, et le hasard
##   n'avance pas ;
## - chaque article « toujours » en sa quantité du milieu ;
## - l'équipement suit la réputation : vert au départ, bleu à 5, violet à 9 ; aucun légendaire,
##   même écrit dans les données ;
## - ce qu'un boss ou une quête donne en violet ne se vend qu'en bleu : sa pièce reste meilleure ;
## - ce qui s'ouvrira, et à quelle réputation, se lit d'avance (équipement et outils) ;
## - sa tendance : celle utile à l'arme tenue ;
## - pas de tenue d'un autre style ; le stock refait est écrit au journal ;
## - sur la carte de jeu, le marchand d'avant (rien d'écrit au journal).
## Code de sortie 1 si un test échoue.

const GainsFixes := preload("res://scripts/gains_fixes.gd")
const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const ISAURE := "pnj_marchande_armes"
const THIBAULT := "pnj_marchand_armures"
const GASPARD := "pnj_marchand"
const BELLES := ["epique", "legendaire"]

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
	_tester_les_boss()
	_tester_ce_qui_s_ouvrira()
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
	print("\n-- Les couleurs suivent la réputation")
	var debut := _couleurs(_etal(0, 3))
	_verifier(debut.keys() == ["peu_commun"], "réputation 0 : tout l'équipement est vert %s" % debut)
	_verifier(_couleurs(_etal(4, 3)) == debut, "réputation 4 : toujours vert")
	var bleu := _couleurs(_etal(5, 3))
	_verifier(bleu.keys() == ["rare"], "réputation 5 : tout l'équipement est bleu %s" % bleu)
	_verifier(_couleurs(_etal(8, 3)) == bleu, "réputation 8 : toujours bleu")
	var violet := _couleurs(_etal(9, 3))
	_verifier(int(violet.get("epique", 0)) > 0 and int(violet.get("rare", 0)) > 0 and violet.size() == 2,
		"réputation 9 : du violet, et du bleu pour ce qui se gagne %s" % violet)
	_verifier(_couleurs(_etal(10, 3)) == violet, "réputation 10 : comme à 9")
	var legendaires := 0
	for reputation in 11:
		legendaires += int(_couleurs(_etal(reputation, 3)).get(Butin.LEGENDAIRE, 0))
	_verifier(legendaires == 0, "de 0 à 10 : aucun légendaire en vente")
	_verifier(GainsFixes.couleur_du_marchand(4) == "peu_commun" and GainsFixes.couleur_du_marchand(5) == "rare"
		and GainsFixes.couleur_du_marchand(8) == "rare" and GainsFixes.couleur_du_marchand(9) == "epique",
		"les paliers sont dans les données : vert, bleu à 5, violet à 9")
	# Écrit par erreur dans les données : il ne se vend pas quand même.
	var paliers: Array = GainsFixes.reglages()["marchand"]["paliers"]
	paliers.append({"reputation": 10, "rarete": Butin.LEGENDAIRE})
	var force := _couleurs(_etal(10, 3))
	paliers.pop_back()
	_verifier(force == violet, "un palier légendaire écrit dans les données : rien de légendaire en vente %s" % force)
	_journal.clear()
	_etal(5, 3)
	_verifier(_journal.size() == 1 and _journal[0].contains("réputation 5") and _journal[0].contains("équipement rare"),
		"le journal dit la réputation et la couleur : %s" % (_journal[0].left(120) if not _journal.is_empty() else "rien"))


# Les emplacements qu'une source fixe (boss, coffre, quête de l'histoire) donne en violet ou mieux.
func _emplacements_gagnes() -> Dictionary:
	var gagnes := {}
	var sources: Dictionary = GainsFixes.reglages()["sources"]
	for source: String in sources:
		for ecrit: Dictionary in sources[source].get("objets", []):
			if str(ecrit.get("rarete", "")) in BELLES:
				var ou: String = "arme" if ecrit["objet"] == "arme" else str(Catalogue.obtenir_objet(ecrit["objet"])["emplacement"])
				gagnes[ou] = gagnes.get(ou, []) + [source]
	for fiche: Dictionary in Recit.quetes():
		var dons: Variant = fiche.get("donne", {})
		for don: Variant in (dons if dons is Array else [dons]):
			if don is Dictionary and str(don.get("rarete", "")) in BELLES and don.has("emplacement"):
				gagnes[don["emplacement"]] = gagnes.get(don["emplacement"], []) + ["quete:" + str(fiche["id"])]
	return gagnes


func _tester_les_boss() -> void:
	print("\n-- Une pièce de boss reste meilleure que celle d'un marchand")
	var rangs: Array = Catalogue.lister_raretes().map(func(r: Dictionary) -> String: return r["id"])
	var gagnes := _emplacements_gagnes()
	_verifier(gagnes.has("cape") and gagnes.has("torse") and gagnes.has("arme"), "des emplacements se gagnent en violet : %s" % [gagnes.keys()])
	var etal := _etal(10, 3)
	var trop_belles := []
	var ailleurs := {}
	for cle: String in etal.stock:
		if not Butin.a_un_niveau(cle):
			continue
		var objet := Catalogue.obtenir_objet(cle)
		if gagnes.has(objet["emplacement"]):
			if rangs.find(objet["rarete"]) >= rangs.find("epique"):
				trop_belles.append(cle)
		else:
			ailleurs[objet["rarete"]] = true
	_verifier(trop_belles.is_empty(), "réputation 10 : rien de violet là où un boss ou une quête en donne %s" % [trop_belles])
	_verifier(ailleurs.keys() == ["epique"], "partout ailleurs, le marchand vend du violet %s" % [ailleurs.keys()])
	# La pièce écrite d'un boss, au même niveau que celles de l'étal : plus forte que tout ce qui s'y vend au même emplacement.
	var sources: Dictionary = GainsFixes.reglages()["sources"]
	var comparees := 0
	for source: String in sources:
		for ecrit: Dictionary in sources[source].get("objets", []):
			if not str(ecrit.get("rarete", "")) in BELLES or ecrit["objet"] == "arme":
				continue
			var sienne := Butin.cle(ecrit["objet"], ecrit["rarete"], 10)
			var ou: String = Catalogue.obtenir_objet(sienne)["emplacement"]
			var vendues := etal.stock.keys().filter(func(cle: String) -> bool:
				return Butin.a_un_niveau(cle) and Catalogue.obtenir_objet(cle)["emplacement"] == ou)
			var meilleure: int = vendues.map(func(cle: String) -> int: return Butin.force(cle)).max() if not vendues.is_empty() else 0
			comparees += 1
			_verifier(not vendues.is_empty() and Butin.force(sienne) > meilleure,
				"%s : %s vaut %d, le mieux en vente au même emplacement %d" % [source, sienne, Butin.force(sienne), meilleure])
	_verifier(comparees >= 2, "au moins deux pièces de boss comparées (%d)" % comparees)


func _tester_ce_qui_s_ouvrira() -> void:
	print("\n-- Ce qui s'ouvrira, et à quelle réputation")
	var armes: Array = GainsFixes.a_venir(ISAURE, 0)
	_verifier(armes.size() >= 8 and armes.all(func(a: Dictionary) -> bool:
		return a["reputation"] == 5 and Butin.objet_possede(a["cle"])["rarete"] == "rare" and Marchand.vendeur_de(a["cle"]) == ISAURE),
		"Isaure, réputation 0 : chaque arme et bouclier en bleu, à 5 (%d lignes)" % armes.size())
	_verifier(armes.any(func(a: Dictionary) -> bool: return a["cle"] == "epee:rare"), "dont l'épée bleue")
	_verifier(GainsFixes.a_venir(ISAURE, 5).is_empty(), "Isaure, réputation 5 : plus rien à ouvrir, le violet des armes se gagne")
	var armures: Array = GainsFixes.a_venir(THIBAULT, 5)
	_verifier(not armures.is_empty() and armures.all(func(a: Dictionary) -> bool:
		return a["reputation"] == 9 and Butin.objet_possede(a["cle"])["rarete"] == "epique"),
		"Thibault, réputation 5 : du violet à 9 (%d lignes)" % armures.size())
	_verifier(armures.any(func(a: Dictionary) -> bool: return a["cle"] == "bottes:epique")
		and not armures.any(func(a: Dictionary) -> bool: return Butin.objet_possede(a["cle"])["id"] in ["cuirasse", "cape", "casque"]),
		"des bottes violettes, mais ni cuirasse, ni cape, ni casque : ceux-là se gagnent")
	_verifier(GainsFixes.a_venir(THIBAULT, 9).is_empty() and GainsFixes.a_venir(THIBAULT, 10).is_empty(), "Thibault, réputation 9 : tout est ouvert")
	var outils: Array = GainsFixes.a_venir(GASPARD, 0)
	_verifier(outils.size() == 2 and outils.all(func(a: Dictionary) -> bool: return a["reputation"] == 2 and str(a["cle"]).ends_with(":cuivre")),
		"Gaspard, réputation 0 : la pioche et la hache de cuivre, à 2 %s" % [outils])
	# Ce qui est annoncé est bien ce qui se vend, le moment venu.
	var promis := {}
	for id_pnj: String in [ISAURE, THIBAULT, GASPARD]:
		for a: Dictionary in GainsFixes.a_venir(id_pnj, 4):
			promis[a["cle"]] = int(a["reputation"])
	var etal := _etal(5, 3)
	var tenus := promis.keys().filter(func(cle: String) -> bool:
		return promis[cle] != 5 or etal.stock.keys().any(func(vendue: String) -> bool: return vendue == cle or vendue.begins_with(cle + ":")))
	_verifier(not promis.is_empty() and tenus.size() == promis.size(), "annoncé à 4 pour 5 : en vente à 5 (%d sur %d)" % [tenus.size(), promis.size()])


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
