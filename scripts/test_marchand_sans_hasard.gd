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
## - le calcul avant et après : ce que vaut un héros habillé chez les marchands, à chaque palier,
##   et ce que cela coûte (les prix ne changent pas) ; habillé par les boss, il vaut plus ;
## - sa tendance : celle utile à l'arme tenue ;
## - pas de tenue d'un autre style ; le stock refait est écrit au journal ;
## - sur la carte de jeu et sur Jeanzantest, le marchand d'avant (rien d'écrit au journal).
## Code de sortie 1 si un test échoue.

const GainsFixes := preload("res://scripts/gains_fixes.gd")
const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const PiecesDesQuetes := preload("res://scripts/pieces_des_quetes.gd")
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
	_tester_le_calcul()
	_tester_l_etal_rebati()
	_tester_ce_qu_il_peut_acheter()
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
	_verifier(_journal.size() == 1 and _journal[0].contains("marchand : stock refait") and _journal[0].contains("potion_vie ×")
		and _journal[0].contains("prix : rare ×1.25") and _journal[0].contains("epique ×5"),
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
	_verifier(bleu.keys() == ["peu_commun", "rare"] and bleu["peu_commun"] == debut["peu_commun"] and bleu["rare"] == debut["peu_commun"],
		"réputation 5 : le bleu s'ajoute, le vert reste en vente %s" % bleu)
	_verifier(_couleurs(_etal(8, 3)) == bleu, "réputation 8 : comme à 5")
	var violet := _couleurs(_etal(9, 3))
	_verifier(violet.get("peu_commun", 0) == debut["peu_commun"] and violet.get("rare", 0) == debut["peu_commun"]
		and int(violet.get("epique", 0)) > 0 and int(violet.get("epique", 0)) < debut["peu_commun"] and violet.size() == 3,
		"réputation 9 : le violet s'ajoute là où il ne se gagne pas, le vert et le bleu restent %s" % violet)
	_verifier(_couleurs(_etal(10, 3)) == violet, "réputation 10 : comme à 9")
	var disparues: Array = []
	for reputation in range(1, 11):
		var avant := _etal(reputation - 1, 3)
		var apres := _etal(reputation, 3)
		for cle: String in avant.stock:
			if Butin.a_un_niveau(cle) and not apres.stock.has(cle):
				disparues.append("%s à %d" % [cle, reputation])
	_verifier(disparues.is_empty(), "de 0 à 10 : aucune pièce ne quitte l'étal quand la réputation monte %s" % [disparues])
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
	var refaits := Array(_journal).filter(func(ligne: String) -> bool: return ligne.contains("marchand : stock refait"))
	_verifier(refaits.size() == 1 and refaits[0].contains("réputation 5, équipement peu_commun + rare,"),
		"le journal dit la réputation et la couleur : %s" % (refaits[0].left(120) if not refaits.is_empty() else "rien"))
	_journal.clear()
	_etal(9, 3)
	refaits = Array(_journal).filter(func(ligne: String) -> bool: return ligne.contains("marchand : stock refait"))
	_verifier(refaits.size() == 1 and refaits[0].contains("réputation 9, équipement peu_commun + rare + epique (ce qui se gagne reste en dessous : ") and refaits[0].contains("torse rare"),
		"à 9, il dit aussi ce qui reste en dessous : %s" % (refaits[0].left(200) if not refaits.is_empty() else "rien"))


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
	_verifier(ailleurs.has("epique") and not ailleurs.has(Butin.LEGENDAIRE), "partout ailleurs, le marchand vend jusqu'au violet %s" % [ailleurs.keys()])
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
	var armes: Array = Marchand.a_venir(ISAURE, 0)
	_verifier(armes.size() >= 8 and armes.all(func(a: Dictionary) -> bool:
		return a["reputation"] == 5 and Butin.objet_possede(a["cle"])["rarete"] == "rare" and Marchand.vendeur_de(a["cle"]) == ISAURE),
		"Isaure, réputation 0 : chaque arme et bouclier en bleu, à 5 (%d lignes)" % armes.size())
	_verifier(armes.any(func(a: Dictionary) -> bool: return a["cle"] == "epee:rare"), "dont l'épée bleue")
	_verifier(Marchand.a_venir(ISAURE, 5).is_empty(), "Isaure, réputation 5 : plus rien à ouvrir, le violet des armes se gagne")
	var armures: Array = Marchand.a_venir(THIBAULT, 5)
	_verifier(not armures.is_empty() and armures.all(func(a: Dictionary) -> bool:
		return a["reputation"] == 9 and Butin.objet_possede(a["cle"])["rarete"] == "epique"),
		"Thibault, réputation 5 : du violet à 9 (%d lignes)" % armures.size())
	_verifier(armures.any(func(a: Dictionary) -> bool: return a["cle"] == "bottes:epique")
		and not armures.any(func(a: Dictionary) -> bool: return Butin.objet_possede(a["cle"])["id"] in ["cuirasse", "cape", "casque"]),
		"des bottes violettes, mais ni cuirasse, ni cape, ni casque : ceux-là se gagnent")
	_verifier(Marchand.a_venir(THIBAULT, 9).is_empty() and Marchand.a_venir(THIBAULT, 10).is_empty(), "Thibault, réputation 9 : tout est ouvert")
	var tout: Array = Marchand.a_venir(THIBAULT, 0)
	var a_cinq := tout.filter(func(a: Dictionary) -> bool: return a["reputation"] == 5)
	var a_neuf_ := tout.filter(func(a: Dictionary) -> bool: return a["reputation"] == 9)
	_verifier(a_cinq.size() > a_neuf_.size() and a_cinq.size() + a_neuf_.size() == tout.size() and a_neuf_.size() == armures.size()
		and tout.find(a_neuf_[0]) > tout.find(a_cinq[-1]),
		"Thibault, réputation 0 : tout en bleu à 5 (%d), puis le violet à 9 (%d), dans cet ordre" % [a_cinq.size(), a_neuf_.size()])
	var outils: Array = Marchand.a_venir(GASPARD, 0)
	_verifier(outils.map(func(a: Dictionary) -> String: return "%s à %d" % [a["cle"], a["reputation"]]) == [
		"hache_bucheron:cuivre à 2", "pioche:cuivre à 2", "hache_bucheron:fer à 5", "pioche:fer à 5",
		"hache_bucheron:or à 7", "pioche:or à 7", "hache_bucheron:cristal à 10", "pioche:cristal à 10"],
		"Gaspard, réputation 0 : ses outils, du cuivre à 2 au cristal à 10 %s" % [outils])
	# Ce qui est annoncé est bien ce qui se vend, le moment venu.
	var promis := {}
	for id_pnj: String in [ISAURE, THIBAULT, GASPARD]:
		for a: Dictionary in Marchand.a_venir(id_pnj, 4):
			promis[a["cle"]] = int(a["reputation"])
	var etal := _etal(5, 3)
	var tenus := promis.keys().filter(func(cle: String) -> bool:
		return promis[cle] != 5 or etal.stock.keys().any(func(vendue: String) -> bool: return vendue == cle or vendue.begins_with(cle + ":")))
	_verifier(not promis.is_empty() and tenus.size() == promis.size(), "annoncé à 4 pour 5 : en vente à 5 (%d sur %d)" % [tenus.size(), promis.size()])


# Un héros habillé de ces couleurs ({id: rareté}), une pièce par place, la plus forte, épée en main.
func _panoplie(couleurs: Dictionary, niveau: int) -> Array:
	var portes: Array = []
	for place: Dictionary in Catalogue.lister_emplacements():
		var mieux := ""
		for id: String in couleurs:
			if Catalogue.obtenir_objet(id)["emplacement"] != place["accepte"] or place["accepte"] == "arme" and id != "epee":
				continue
			var cle := Butin.cle(id, couleurs[id], niveau, "force")
			if mieux == "" or Butin.force(cle) > Butin.force(mieux):
				mieux = cle
		if mieux != "":
			portes.append(mieux)
	return portes


func _tester_le_calcul() -> void:
	print("\n-- Le calcul avant et après (héros de niveau 10, épée, tout acheté chez les marchands)")
	if not Caracteristiques.actif():
		_verifier(true, "pas de caractéristiques sur cette carte : rien à calculer")
		return
	var heros: Personnage = root.get_node("Joueur").personnage
	heros.definir_niveau(10)
	var gagnes := GainsFixes.emplacements_gagnes()
	var tout := func(rarete: String) -> Dictionary:
		var couleurs := {}
		for id: String in GainsFixes.couleurs_du_marchand(0):
			couleurs[id] = rarete
		return couleurs
	var des_boss: Dictionary = GainsFixes.couleurs_du_marchand(10)
	for id: String in des_boss:
		if gagnes.has(Catalogue.obtenir_objet(id)["emplacement"]):
			des_boss[id] = "epique"
	var cas := [
		["avant, aucune quête rendue : blanc", tout.call("commun")],
		["avant, deux quêtes rendues et jusqu'à la fin : vert", tout.call("peu_commun")],
		["après, réputation 0 : vert", GainsFixes.couleurs_du_marchand(0)],
		["après, réputation 5 : bleu", GainsFixes.couleurs_du_marchand(5)],
		["après, réputation 9 : violet, bleu là où cela se gagne", GainsFixes.couleurs_du_marchand(9)],
		["les pièces violettes des boss et des quêtes à la place des bleues", des_boss],
	]
	var bilans: Array = []
	for un: Array in cas:
		var portes := _panoplie(un[1], 10)
		var bilan: Dictionary = heros.caracteristiques.bilan(heros, portes)
		var prix := 0
		for cle: String in portes:
			prix += Marchand.prix_achat(cle)
		bilan["arrete"] = minf(bilan["armure"] / Catalogue.facteur_de_niveau(10) * float(Catalogue.reglages_butin()["reduction_par_point_armure"]),
			float(Catalogue.reglages_butin()["reduction_armure_max"]))
		bilans.append(bilan)
		print("        %s : %d pièces, coups ×%.2f, sorts ×%.2f, vie %d, mana %d, armure %d (arrête %.1f %% des coups), le tout pour %s"
			% [un[0], portes.size(), bilan["arme"], bilan["sorts"], bilan["vie"], bilan["mana"], bilan["armure"], bilan["arrete"] * 100.0, Butin.texte_monnaie(prix)])
	heros.definir_niveau(1)
	_verifier(bilans[2] == bilans[1], "réputation 0 : exactement le vert d'avant")
	var monte := func(avant: Dictionary, apres: Dictionary) -> bool:
		return apres["arme"] >= avant["arme"] and apres["vie"] >= avant["vie"] and apres["arrete"] >= avant["arrete"]
	_verifier(monte.call(bilans[2], bilans[3]) and bilans[3]["arrete"] > bilans[2]["arrete"], "à 5, le héros habillé chez eux vaut plus qu'à 0")
	_verifier(monte.call(bilans[3], bilans[4]) and bilans[4]["arrete"] > bilans[3]["arrete"], "à 9, plus qu'à 5")
	_verifier(bilans[5]["arme"] > bilans[4]["arme"] and bilans[5]["arrete"] > bilans[4]["arrete"] and bilans[5]["vie"] >= bilans[4]["vie"],
		"habillé par les boss et les quêtes, il frappe plus fort et encaisse mieux qu'habillé chez les marchands")
	for id: String in ["epee", "cuirasse", "bottes"]:
		print("        %s, niveau 10 : %s" % [id, ", ".join(["commun", "peu_commun", "rare", "epique"].map(func(rarete: String) -> String:
			return "%s %s" % [rarete, Butin.texte_monnaie(Marchand.prix_achat(Butin.cle(id, rarete, 10)))]))])
	var par_niveau := 1.0 + float(Catalogue.reglages_marchand()["prix_par_niveau"]) * 9.0
	_verifier(Marchand.prix_achat("epee:peu_commun:10") == roundi(Butin.prix("epee:peu_commun") * par_niveau) and Marchand.prix_achat("potion_vie") == Butin.prix("potion_vie"),
		"le vert et ce qui ne s'équipe pas gardent leur prix : la valeur de l'objet, sa couleur, et son niveau")
	_verifier(Marchand.prix_achat("epee:rare:10") == roundi(Butin.prix("epee:rare") * par_niveau * 1.25)
		and Marchand.prix_achat("bottes:epique:10") == roundi(Butin.prix("bottes:epique") * par_niveau * 5.0),
		"le bleu coûte un quart de plus que son prix d'avant, le violet cinq fois (« prix », butin.json)")
	_verifier(Marchand.prix_rachat("epee:rare:10") == floori(Butin.prix("epee:rare") * float(Catalogue.reglages_marchand()["multiplicateur_rachat"])),
		"ce que le marchand en donne ne change pas")


# Un étal brûlé garde quelques pièces, au niveau du héros ; rebâti, il est plein comme avant, sans
# qu'une pièce restée pendant le feu soit là deux fois.
func _tester_l_etal_rebati() -> void:
	print("\n-- L'étal brûlé, puis rebâti (héros de niveau 10)")
	var quetes := QuetesRendues.new()
	quetes.rendues = 5
	var etal := _etal(5, 3)
	var avant: Dictionary = etal.articles_de(THIBAULT).duplicate()
	var perdus := etal.piller(THIBAULT)
	var restees := etal.articles_de(THIBAULT).keys().filter(func(cle: String) -> bool: return Butin.a_un_niveau(cle) and int(etal.stock[cle]) > 0)
	_verifier(perdus > 0 and not restees.is_empty(), "le feu prend %d articles, %d pièces restent : %s" % [perdus, restees.size(), restees])
	etal.rebatir(THIBAULT, quetes, "epee")
	etal.renouveler_si_besoin(quetes, RandomNumberGenerator.new(), 10, "epee")
	var apres: Dictionary = etal.articles_de(THIBAULT)
	var en_double := apres.keys().filter(func(cle: String) -> bool: return Butin.a_un_niveau(cle) and int(apres[cle]) > int(avant.get(cle, 0)))
	_verifier(en_double.is_empty(), "rebâti : aucune pièce en plus d'exemplaires qu'avant le feu %s" % [en_double.map(func(cle: String) -> String:
		return "%s × %d" % [cle, apres[cle]])])
	_verifier(apres == avant, "rebâti : l'étal d'avant le feu, ni plus ni moins (%d articles pour %d)" % [apres.size(), avant.size()])


# La bourse supposée du héros au moment où sa réputation atteint [param reputation] : ce qu'il a
# gagné moins ses dépenses habituelles (« bourse_supposee », butin.json), au prorata des quêtes
# finies. {"pieces", "quetes" finies, "niveau" : celui de la quête qui suit}.
func _bourse_a(reputation: int) -> Dictionary:
	var supposee: Dictionary = GainsFixes.reglages()["marchand"]["bourse_supposee"]
	var points: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/essai/histoire/reputation.json"))["quetes"]
	var fiches := Recit.quetes()
	var finies := 0
	var mesurees := 0
	var acquise := 0
	for rang in fiches.size():
		var id := str(fiches[rang]["id"])
		if acquise < reputation:
			acquise += int(points.get(id, 0))
			finies = rang + 1
		if id.begins_with("%d_" % int(supposee["jusqu_a_la_quete"])):
			mesurees = rang + 1
	var en_argent := (float(supposee["argent_gagne"]) - float(supposee["argent_depense"])) * finies / maxi(mesurees, 1)
	return {"pieces": roundi(en_argent * int(Catalogue.reglages_butin().get("cuivre_par_argent", 100))), "quetes": finies,
		"niveau": int(fiches[mini(finies, fiches.size() - 1)].get("niveau", 1))}


func _armure_de(cle: String) -> float:
	return float(Catalogue.obtenir_objet(cle).get("armure", 0)) if cle != "" else 0.0


func _part_arretee(portes: Dictionary, niveau: int) -> float:
	var armure := 0.0
	for sorte: String in portes:
		armure += _armure_de(portes[sorte])
	return minf(armure / Catalogue.facteur_de_niveau(niveau) * float(Catalogue.reglages_butin()["reduction_par_point_armure"]),
		float(Catalogue.reglages_butin()["reduction_armure_max"])) * 100.0


# Ce que les [param finies] premières quêtes ont donné au héros, la meilleure armure par emplacement.
func _pieces_des_quetes(finies: int) -> Dictionary:
	var joueur := root.get_node("Joueur")
	var portes := {}
	for fiche: Dictionary in Recit.quetes().slice(0, finies):
		var dons: Variant = fiche.get("donne", {})
		joueur.personnage.definir_niveau(int(fiche.get("niveau", 1)))
		for don: Variant in (dons if dons is Array else [dons]):
			if not don is Dictionary or str(don.get("emplacement", "arme")) == "arme":
				continue
			var cle := PiecesDesQuetes.fabriquer(joueur, don)
			if cle != "" and _armure_de(cle) > _armure_de(portes.get(don["emplacement"], "")):
				portes[don["emplacement"]] = cle
	joueur.personnage.definir_niveau(1)
	return portes


# L'étal de cette réputation pour un héros de ce niveau : ses pièces d'équipement.
func _en_vente(reputation: int, niveau: int) -> Array:
	var quetes := QuetesRendues.new()
	quetes.rendues = reputation
	var etal := Marchand.new()
	etal.renouveler_si_besoin(quetes, RandomNumberGenerator.new(), niveau, "epee")
	return etal.stock.keys().filter(func(cle: String) -> bool:
		return Butin.a_un_niveau(cle) and Catalogue.obtenir_objet(cle)["emplacement"] != "arme")


# Le plus de coups qu'il peut arrêter avec sa [param bourse] : une pièce au plus par emplacement,
# choisie dans [param en_vente], à la place de celle qu'il porte. Le meilleur choix, pas un choix
# au fil de l'eau : {"part" (en %), "achetees"}. Les prix sont comptés par dizaines de cuivre.
func _le_mieux(portes: Dictionary, en_vente: Array, niveau: int, bourse: int) -> Dictionary:
	const PAS := 10
	var par_place := {}
	for cle: String in en_vente:
		var sorte := str(Catalogue.obtenir_objet(cle)["emplacement"])
		var gain := _armure_de(cle) - _armure_de(portes.get(sorte, ""))
		if gain > 0.0:
			par_place.get_or_add(sorte, []).append([ceili(Marchand.prix_achat(cle) / float(PAS)), gain, cle])
	var cases := floori(bourse / float(PAS))
	var gains: Array = []
	var achats: Array = []
	for b in cases + 1:
		gains.append(0.0)
		achats.append([])
	for sorte: String in par_place:
		var gains_avec := gains.duplicate()
		var achats_avec := achats.duplicate()
		for b in cases + 1:
			for choix: Array in par_place[sorte]:
				if choix[0] <= b and gains[b - choix[0]] + choix[1] > gains_avec[b]:
					gains_avec[b] = gains[b - choix[0]] + choix[1]
					achats_avec[b] = achats[b - choix[0]] + [choix[2]]
		gains = gains_avec
		achats = achats_avec
	var habille := portes.duplicate()
	for cle: String in achats[cases]:
		habille[str(Catalogue.obtenir_objet(cle)["emplacement"])] = cle
	return {"part": _part_arretee(habille, niveau), "achetees": achats[cases]}


# Combien de pièces de cette couleur sa bourse lui offre, les moins chères d'abord.
func _combien(en_vente: Array, rarete: String, bourse: int) -> int:
	var prix: Array = en_vente.filter(func(cle: String) -> bool: return Butin.objet_possede(cle)["rarete"] == rarete).map(Marchand.prix_achat)
	prix.sort()
	var nombre := 0
	for un: int in prix:
		if un <= bourse:
			bourse -= un
			nombre += 1
	return nombre


func _tester_ce_qu_il_peut_acheter() -> void:
	print("\n-- Ce qu'il peut vraiment acheter (bourse supposée : « bourse_supposee », butin.json)")
	_verifier(_bourse_a(5)["quetes"] == 6 and _bourse_a(9)["quetes"] == 11 and _bourse_a(5)["pieces"] == 5400 and _bourse_a(9)["pieces"] == 9900,
		"la bourse supposée : 54 d'argent à la réputation 5 (6 quêtes), 99 à la 9 (11 quêtes) %s %s" % [_bourse_a(5), _bourse_a(9)])
	var parts := {}
	var violettes := 0
	for reputation: int in [5, 9]:
		var bourse := _bourse_a(reputation)
		var niveau: int = bourse["niveau"]
		var portes := _pieces_des_quetes(bourse["quetes"])
		var vert_seul := _le_mieux(portes, _en_vente(0, niveau), niveau, bourse["pieces"])
		var etal := _en_vente(reputation, niveau)
		var mieux := _le_mieux(portes, etal, niveau, bourse["pieces"])
		parts[reputation] = [vert_seul["part"], mieux["part"]]
		print("        réputation %d : %d quêtes finies, niveau %d, bourse %s ; habillé par les quêtes il arrête %.1f %% des coups"
			% [reputation, bourse["quetes"], niveau, Butin.texte_monnaie(bourse["pieces"]), _part_arretee(portes, niveau)])
		print("          avant (du vert seulement) : au mieux %d pièce(s) %s, %.1f %%" % [vert_seul["achetees"].size(), vert_seul["achetees"], vert_seul["part"]])
		print("          après (%d pièces en vente) : au mieux %d pièce(s) %s, %.1f %%" % [etal.size(), mieux["achetees"].size(), mieux["achetees"], mieux["part"]])
		for part: float in [0.7, 1.3]:
			print("          avec une bourse de %s : %.1f %% (du vert seulement : %.1f %%)" % [Butin.texte_monnaie(roundi(bourse["pieces"] * part)),
				_le_mieux(portes, etal, niveau, roundi(bourse["pieces"] * part))["part"], _le_mieux(portes, _en_vente(0, niveau), niveau, roundi(bourse["pieces"] * part))["part"]])
		if reputation == 9:
			violettes = _combien(etal, "epique", bourse["pieces"])
			print("          pièces violettes à sa portée, les moins chères d'abord : %d ; avec 30 %% de bourse en plus : %d"
				% [violettes, _combien(etal, "epique", roundi(bourse["pieces"] * 1.3))])
		var part_rachat := float(Catalogue.reglages_marchand()["multiplicateur_rachat"])
		var a_perte := etal.filter(func(cle: String) -> bool:
			return Marchand.prix_rachat(cle) >= Marchand.prix_achat(cle) or Marchand.prix_rachat(cle) != floori(Butin.prix(cle) * part_rachat))
		_verifier(a_perte.is_empty(), "réputation %d : rien ne se revend plus cher qu'acheté, et tout se revend au prix d'avant %s" % [reputation, a_perte])
	_verifier(parts[5][1] >= parts[5][0] and parts[9][1] >= parts[9][0], "avec la même bourse, l'étal d'une réputation plus haute ne protège jamais moins que le vert seul")
	_verifier(parts[5][1] >= 46.0 and parts[5][1] <= 50.0, "à la réputation 5, entre 46 et 50 %% de coups arrêtés : %.1f %%" % parts[5][1])
	_verifier(parts[9][1] >= 50.0 and parts[9][1] <= 57.0, "à la réputation 9, 50 %% au moins, 57 au plus (visé : 50 à 55, voir la note « prix » de butin.json) : %.1f %%" % parts[9][1])
	_verifier(violettes >= 1 and violettes <= 2, "à la réputation 9, il s'offre une ou deux pièces violettes, pas sept : %d" % violettes)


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
	_verifier(Marchand.a_venir(GASPARD, 0).is_empty() and etal._a_la_couleur_de(9) and int(Catalogue.reglages_marchand()["edition"]) == 0,
		"rien d'annoncé, aucun étal refait pour une couleur, la même édition du stock")
	_verifier(Marchand.prix_achat("epee:rare") == Butin.prix("epee:rare") and Marchand.prix_achat("bottes:epique") == Butin.prix("bottes:epique"),
		"carte de jeu : le bleu et le violet gardent leur prix")
	print("\n-- Jeanzantest")
	Catalogue.choisir_reglages("essai+jeanzantest")
	_verifier(not GainsFixes.actif() and Marchand.a_venir(GASPARD, 0).is_empty() and int(Catalogue.reglages_marchand()["edition"]) == 3,
		"Jeanzantest : ni butin sans hasard, ni rien d'annoncé, et son édition du stock à lui")
	var du_niveau := 1.0 + float(Catalogue.reglages_marchand().get("prix_par_niveau", 0.0)) * 9.0
	_verifier(GainsFixes.part_du_prix("epique") == 1.0 and Marchand.prix_achat("epee:rare:10") == roundi(Butin.prix("epee:rare") * du_niveau)
		and Marchand.prix_achat("bottes:epique:10") == roundi(Butin.prix("bottes:epique") * du_niveau),
		"Jeanzantest : le bleu et le violet gardent leur prix")
	_journal.clear()
	var autre := Marchand.new()
	autre.renouveler_si_besoin(QuetesRendues.new(), RandomNumberGenerator.new(), 1, "epee")
	_verifier(autre._a_la_couleur_de(9) and not Array(_journal).any(func(l: String) -> bool: return l.contains("marchand : stock refait")),
		"son marchand tire toujours son stock au sort")
	Catalogue.choisir_reglages("essai")
