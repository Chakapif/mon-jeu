extends SceneTree
## =============================================================================
## test_caracteristiques.gd — Force, Agilité… : le calcul, les objets, la sauvegarde
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_caracteristiques.gd
## Le système est éteint sur toutes les cartes : le test l'allume lui-même. Éteint,
## rien ne doit changer ; allumé, le tableau accepté par l'utilisateur doit sortir.
## Il est réservé à la carte d'essai : une carte qui en reprend les réglages
## (Jeanzantest) garde ses nombres, même quand il sera allumé à l'essai.

const ActionsEssai := preload("res://scripts/actions_essai.gd")
const Butin := preload("res://scripts/butin.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const EffetObjet := preload("res://scripts/effet_objet.gd")
const Fournisseur := preload("res://scripts/fournisseur_donnees_personnage_joueur.gd")
const Joueur := preload("res://scripts/joueur.gd")
const Regle := preload("res://scripts/regle_degats.gd")
const Sauvegarde := preload("res://scripts/sauvegarde.gd")

const SEIZE := ["epee", "bouclier_rond", "casque", "collier", "epaulieres", "cape", "cuirasse", "brassards",
	"gantelets", "ceinturon", "jambieres", "bottes", "anneau_vie", "anneau_vie", "gemme", "gemme"]
const RARETES := ["commun", "peu_commun", "rare", "epique", "legendaire"]
const NIVEAUX := [1, 25, 60]
## Le tableau du plan : dégâts à l'épée (en % de l'épique d'avant), vie en plus (en %).
const PLAN := {"commun": [77, 19], "peu_commun": [82, 21], "rare": [88, 33], "epique": [100, 41], "legendaire": [115, 50]}
const CHEMIN := "user://test_caracteristiques.json"
## Mesuré par _mesurer() sur le jeu d'avant les caractéristiques (main, dd82a4c1). Une
## ligne par héros : dégâts de l'arme, vie, mana, armure (‰), un coup de 100 reçu, puis
## coup puissant, boule de feu, foudre et poignards.
const AVANT := {
	"carte de jeu": [[9, 100, 1000, 300, 100, 59, 39, 49, 24], [13, 100, 1000, 480, 100, 63, 43, 53, 28], [30, 100, 1000, 700, 100, 80, 60, 70, 45],
		[31, 100, 1000, 700, 100, 81, 61, 71, 46], [44, 100, 1000, 700, 100, 94, 74, 84, 59], [102, 100, 1000, 700, 100, 152, 132, 142, 117],
		[62, 100, 1000, 700, 100, 112, 92, 102, 77], [88, 100, 1000, 700, 100, 138, 118, 128, 103], [207, 100, 1000, 700, 100, 257, 237, 247, 222]],
	"carte héritière": [[10, 1190, 1000, 360, 100, 107, 360, 600, 40], [16, 1304, 1000, 576, 100, 123, 414, 690, 46], [30, 1570, 1000, 700, 100, 160, 540, 900, 60],
		[34, 4046, 3400, 360, 340, 363, 1224, 2040, 136], [54, 4434, 3400, 576, 340, 416, 1404, 2340, 156], [102, 5338, 3400, 700, 340, 544, 1836, 3060, 204],
		[69, 8211, 6900, 360, 690, 736, 2484, 4140, 276], [110, 8998, 6900, 576, 690, 845, 2853, 4755, 317], [207, 10833, 6900, 700, 690, 1104, 3726, 6210, 414]],
}

var _nb := 0
var _echecs := 0
var _affichage_vu := false


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	load("res://scripts/talents.gd").sans_acquis = true  # ce que les niveaux ajoutent : test_talents_arc.gd
	for carte in ["", "essai"]:
		Catalogue.choisir_reglages(carte)
		_verifier(Catalogue.systeme_actif("caracteristiques") == (carte == "essai"), "allumé sur la carte d'essai, elle seule : « %s »" % carte)
		Catalogue.forcer_systeme("caracteristiques", false)
		_tester_eteint("carte de jeu" if carte == "" else "essai")
		if carte == "":
			_comparer_a_avant("carte de jeu")
	_tester_une_carte_heritiere()
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])
	Catalogue.forcer_systeme("caracteristiques", false)
	var avant := _un_heros("legendaire", 60)
	var vie_avant: int = avant.personnage.obtenir_pv_max()
	Catalogue.forcer_systeme("caracteristiques", true)
	_verifier(Caracteristiques.actif(), "essai : le test allume le système")
	_tester_les_cles()
	_tester_le_tableau()
	_tester_les_attaques()
	_tester_rien_de_perdu()
	_tester_la_vie_et_la_mana(avant, vie_avant)
	_tester_critique_et_hate()
	_tester_les_ajouts()
	_tester_la_potion_et_la_bombe()
	_tester_la_longue_vue()
	_tester_la_comparaison()
	_tester_la_cote()
	_tester_la_sauvegarde()
	_tester_les_actions_d_essai()
	await _tester_l_affichage()
	_verifier(_affichage_vu, "le test est allé au bout")
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


## Un joueur hors de l'arbre qui porte seize pièces, d'une tendance ou sans ("").
func _un_heros(rarete: String, niveau: int, tendance := "", arme := "epee") -> Joueur:
	var joueur := Joueur.new()
	joueur.personnage.definir_niveau(niveau)
	joueur.personnage._recalculer_maximums(true)
	joueur.inventaire.vider()
	var places := Equipement.emplacements()
	for id: String in SEIZE:
		var vraie: String = arme if id == "epee" else id
		var cle := Butin.cle(vraie, rarete, niveau, tendance)
		var libres := Equipement.emplacements_pour(Catalogue.obtenir_objet(vraie)["emplacement"]).filter(
			func(e: String) -> bool: return e in places)
		if not libres.is_empty():
			places.erase(libres[0])
			joueur.personnage.equipement.equiper_objet(libres[0], cle)
	return joueur


func _tester_eteint(carte: String) -> void:
	_verifier(not Caracteristiques.actif(), "%s : système éteint" % carte)
	var pareils := true
	for objet: Dictionary in Catalogue.lister_equipements():
		for rarete: String in RARETES:
			for niveau: int in NIVEAUX:
				var sans := Catalogue.obtenir_objet(Butin.cle(objet["id"], rarete, niveau))
				var avec := Catalogue.obtenir_objet(Butin.cle(objet["id"], rarete, niveau, "hate"))
				var facteur := float(Catalogue.obtenir_rarete(rarete)["multiplicateur"]) * Catalogue.facteur_de_niveau(niveau)
				for champ in ["degats", "armure", "pv_max", "mana_max"]:
					pareils = pareils and sans[champ] == roundi(objet[champ] * facteur) and avec[champ] == sans[champ]
				pareils = pareils and not avec.has("caracteristiques") and avec["valeur"] == sans["valeur"]
	_verifier(pareils, "%s : la qualité multiplie toujours tout, une tendance n'y change rien" % carte)
	var joueur := _un_heros("legendaire", 25, "force")
	var p := joueur.personnage
	joueur.inventaire.ajouter("casque:epique:25:hate")
	_verifier(p.caracteristique_de(Catalogue.obtenir_capacite("coup_puissant")) == ""
		and joueur.comparer("casque:epique:25:hate").is_empty()
		and not Fournisseur.new(joueur).obtenir_totaux().has("caracteristiques")
		and p.obtenir_pv_max() == p.pv_max_sans_equipement() + p._total_porte("pv_max"),
		"%s : ni caractéristique, ni comparaison, ni ligne au profil" % carte)
	joueur.free()


# Une carte qui reprend les réglages de la carte d'essai, comme Jeanzantest.
func _tester_une_carte_heritiere() -> void:
	CarteHeritiere.preparer()
	Catalogue.revenir_aux_differences()
	_tester_eteint("carte héritière")
	_comparer_a_avant("carte héritière")
	CarteHeritiere.ranger()


func _comparer_a_avant(carte: String) -> void:
	var mesures := _mesurer()
	var ecarts := range(mesures.size()).filter(func(i: int) -> bool: return mesures[i] != AVANT[carte][i])
	_verifier(mesures.size() == AVANT[carte].size() and ecarts.is_empty(), "%s : %d héros, les mêmes nombres qu'avant %s" % [
		carte, mesures.size(), ecarts.map(func(i: int) -> Array: return [mesures[i], AVANT[carte][i]])])


## Ce que vaut le héros, en nombres : se compare avec le jeu d'avant (AVANT).
func _mesurer() -> Array:
	var lignes := []
	for niveau: int in NIVEAUX:
		for porte: Array in [["commun", "arc"], ["rare", "baton"], ["legendaire", "epee"]]:
			var joueur := _un_heros(porte[0], niveau, "", porte[1])
			var p := joueur.personnage
			var ligne := [p.bonus_de_degats(), p.obtenir_pv_max(), p.obtenir_mana_max(), roundi(p.reduction_armure() * 1000), p.degats_subis(100)]
			for id: String in ["coup_puissant", "boule_de_feu", "foudre", "lancer_poignards"]:
				var sort := Catalogue.obtenir_capacite(id)
				ligne.append(p.degats_de(int(sort["degats"]), p.bonus_de_degats(), p.caracteristique_de(sort)))
			lignes.append(ligne)
			joueur.free()
	return lignes


func _tester_les_cles() -> void:
	_verifier(Butin.cle("epee", "rare", 25, "force") == "epee:rare:25:force" and Butin.cle("epee", "rare", 1, "hate") == "epee:rare:1:hate"
		and Butin.cle("epee", "commun", 25, "force") == "epee:commun:25", "clé : la tendance en quatrième, jamais sur un objet commun")
	var refusees := ["epee:rare:25:", "epee:rare:25:toto", "epee:rare:0:force", "epee:rare:025:force", "epee:rare::force", "epee:rare:25:force:hate"]
	_verifier(refusees.all(func(c: String) -> bool: return Catalogue.obtenir_objet(c).is_empty()), "clés abîmées refusées")
	_verifier(Butin.cle_permise("epee:rare:99:force") == "epee:rare:60:force", "le niveau reste borné à 60, la tendance suit")
	var objet := Butin.objet_possede("casque:epique:25:hate", 2)
	_verifier(objet == {"id": "casque", "rarete": "epique", "quantite": 2, "niveau": 25, "tendance": "hate"}, "forme détaillée : %s" % [objet])
	_verifier(Butin.avec_tendance("casque:epique", "hate") == "casque:epique:1:hate" and Butin.avec_tendance("arc:rare:9", "hate") == "arc:rare:9:agilite"
		and Butin.avec_tendance("casque:rare:9:force", "hate") == "casque:rare:9:force"
		and ["casque", "casque:commun:25", "potion_vie", "longue_vue", "", "Alaric", "a:b"].all(
			func(c: String) -> bool: return Butin.avec_tendance(c, "hate") == c), "tendance ajoutée à ce qui en veut une, une arme prend la sienne")
	var nombres := RARETES.map(func(r: String) -> int: return Catalogue.obtenir_objet(Butin.cle("jambieres", r, 60, "force")).get("caracteristiques", {}).size())
	_verifier(nombres == [0, 1, 2, 3, 4], "statistiques par qualité : %s" % [nombres])
	var sans_tendance := Catalogue.lister_equipements().filter(func(o: Dictionary) -> bool:
		return o["emplacement"] == "arme" and o["type"] != "outil" and not Caracteristiques.reglage("armes").has(o["id"]))
	_verifier(sans_tendance.is_empty(), "chaque arme a sa tendance %s" % [sans_tendance.map(func(o: Dictionary) -> String: return o["id"])])
	var six: Array = Caracteristiques.reglage("liste").map(func(f: Dictionary) -> String: return f["id"])
	var tendances: Dictionary = Caracteristiques.reglage("tendances")
	var bonnes := tendances.keys().filter(func(t: String) -> bool:
		return tendances[t].size() == 4 and tendances[t][0] == t and tendances[t].all(func(c: String) -> bool: return c in six))
	_verifier(tendances.size() == 6 and bonnes.size() == 6, "six tendances de quatre caractéristiques connues")
	_verifier(Catalogue.lister_emplacements().all(func(e: Dictionary) -> bool: return Caracteristiques.reglage("poids").has(e["accepte"])),
		"chaque emplacement a son poids")


func _tester_le_tableau() -> void:
	for rarete: String in PLAN:
		var lus: Array = []
		for niveau: int in NIVEAUX:
			var joueur := _un_heros(rarete, niveau, "force")
			var p := joueur.personnage
			var nu := float(p.pv_max_sans_equipement())
			var avant := (1.0 + 10.0 * 2.2 / 30.0) * Catalogue.facteur_de_niveau(niveau)
			lus.append([roundi(p.bilan()["arme"] / avant * 100.0), roundi((p.obtenir_pv_max() / nu - 1.0) * 100.0)])
			_verifier(is_equal_approx(p.bilan()["vie"], p.obtenir_pv_max()) and is_equal_approx(p.bilan()["mana"], p.obtenir_mana_max()),
				"%s, niveau %d : le bilan dit la vie et la mana du héros" % [rarete, niveau])
			joueur.free()
		_verifier(lus.all(func(l: Array) -> bool: return absi(l[0] - PLAN[rarete][0]) <= 1 and absi(l[1] - PLAN[rarete][1]) <= 1),
			"tout en %s, dégâts et vie aux niveaux 1, 25, 60 : %s (plan : %s)" % [rarete, lus, PLAN[rarete]])


func _tester_les_attaques() -> void:
	for cas: Array in [["epee", "force"], ["hache", "force"], ["arc", "agilite"], ["arbalete", "agilite"], ["dague", "agilite"], ["baton", "intelligence"]]:
		var joueur := _un_heros("legendaire", 60, cas[1], cas[0])
		var p := joueur.personnage
		var de := func(id: String) -> String: return p.caracteristique_de(Catalogue.obtenir_capacite(id) if id != "" else {})
		_verifier(de.call("coup_puissant") == cas[1] and de.call("") == cas[1] and de.call("lancer_poignards") == "agilite"
			and de.call("boule_de_feu") == "intelligence" and de.call("foudre") == "intelligence",
			"%s : ses coups suivent %s, les poignards l'agilité, les sorts l'intelligence" % cas)
		if cas[0] == "epee":
			var arme := p.bonus_de_degats()
			var attendu := roundi(100 * (p.caracteristique("force") / 1000.0 + arme / 30.0) * p.compensation("force"))
			_verifier(p.degats_de(100, arme, "force") == attendu and p.degats_de(100, arme) == roundi(100 * (6.9 + arme / 30.0))
				and p.compensation("force") > 1.0 and p.compensation("intelligence") > p.compensation("force"),
				"dégâts = base × (caractéristique + arme) × compensation : %d à l'épée, %d en sort, %d sans objets" % [attendu,
				p.degats_de(100, arme, "intelligence"), p.degats_de(100, arme)])
		joueur.free()
	var nu := Joueur.new()
	nu.personnage.equipement.retirer_objet("arme")
	_verifier(nu.personnage.caracteristique_de({}) == "force", "mains nues : la force")
	nu.free()


# Passer aux caractéristiques ne fait rien perdre : des objets de la tendance de l'arme,
# peu ou beaucoup, et chaque coup vaut en moyenne ce que valait l'arme de cette qualité.
func _tester_rien_de_perdu() -> void:
	var pire := 0.0
	var ici := ""
	for rarete: String in RARETES:
		for niveau: int in [1, 25, 40, 60]:
			for arme: String in ["epee", "arc", "baton"]:
				for pieces: int in [0, 1, 3, 9, 16]:
					var joueur := _un_heros(rarete, niveau, Caracteristiques.de_l_arme(arme) if rarete != "commun" else "", arme)
					var p := joueur.personnage
					var places := Equipement.emplacements()
					places.erase("arme")
					for place: String in (["arme"] + places).slice(pieces):
						p.equipement.retirer_objet(place)
					var qualite := float(Catalogue.obtenir_rarete(rarete)["multiplicateur"]) if pieces > 0 else 0.0
					var avant := Catalogue.facteur_de_niveau(niveau) * (1.0 + 10.0 * qualite / 30.0)
					var rythme := (1.0 + p.chance_de_critique()) * (1.0 + p.hate())
					for attaque: Dictionary in [{}, Catalogue.obtenir_capacite("boule_de_feu"), Catalogue.obtenir_capacite("lancer_poignards")]:
						var coup := p.degats_de(100000, p.bonus_de_degats(), p.caracteristique_de(attaque)) / 100000.0
						var ecart := absf(coup * rythme / avant - 1.0)
						if ecart > pire:
							pire = ecart
							ici = "%s %s, niveau %d, %d pièces, %s" % [arme, rarete, niveau, pieces, attaque.get("id", "l'arme")]
					joueur.free()
	_verifier(pire < 0.01, "à l'arme, en sort ou au poignard, en moyenne comme avant : %.2f %% d'écart au pire (%s)" % [pire * 100.0, ici])
	var de_force := _un_heros("legendaire", 60, "force")
	for autre: String in ["agilite", "intelligence", "endurance", "critique", "hate"]:
		var joueur := _un_heros("legendaire", 60, autre)
		joueur.personnage.equipement.equiper_objet("arme", "epee:legendaire:60:force")
		var ecarts := Caracteristiques.ecarts(de_force.personnage.bilan(), joueur.personnage.bilan())
		_verifier(ecarts["arme"] < -0.05, "à l'épée, tout en %s : un choix, pas un cadeau %s" % [autre, ecarts])
		joueur.free()
	de_force.free()


func _tester_la_vie_et_la_mana(ancien: Joueur, vie_avant: int) -> void:
	# Équipé avant d'allumer, sans tendance : rien n'est perdu, la base des bijoux reste.
	ancien.personnage._compter_l_equipement()
	_verifier(ancien.personnage.obtenir_pv_max() < vie_avant and ancien.personnage.obtenir_pv_max() > ancien.personnage.pv_max_sans_equipement(),
		"un bijou de vie garde sa base, plus sa qualité : %d puis %d" % [vie_avant, ancien.personnage.obtenir_pv_max()])
	ancien.free()
	var joueur := _un_heros("legendaire", 25, "endurance")
	var p := joueur.personnage
	p.definir_pv(roundi(p.obtenir_pv_max() * 0.5))
	var coups: Array = []
	p.pv_change.connect(func(pv: int, maximum: int) -> void: coups.append([pv, maximum]))
	var maximum := p.obtenir_pv_max()
	joueur.desequiper("jambes")
	_verifier(p.obtenir_pv_max() < maximum and coups.size() == 1 and absf(float(p.obtenir_pv()) / p.obtenir_pv_max() - 0.5) < 0.001,
		"une pièce d'endurance ôtée : %d → %d, la part de vie reste, un seul signal" % [maximum, p.obtenir_pv_max()])
	joueur.equiper("jambes", "jambieres:legendaire:25:endurance")
	_verifier(p.obtenir_pv_max() == maximum, "remise : la vie d'avant")
	var avant := p.obtenir_pv_max() - p.pv_max_sans_equipement()
	p.gagner_niveaux(3)
	_verifier(p.obtenir_niveau() == 28 and p.obtenir_pv_max() - p.pv_max_sans_equipement() == avant
		and is_equal_approx(p.caracteristique("force"), 3700.0), "trois niveaux de plus : la base monte, les objets restent")
	_verifier(p.degats_subis(100) == roundi(100.0 * p.pv_max_sans_equipement() / int(Catalogue.obtenir_classe(p.obtenir_classe())["points_de_vie"])),
		"les coups des ennemis ne suivent pas l'endurance")
	joueur.free()
	var mage := _un_heros("legendaire", 1, "intelligence", "baton")
	_verifier(mage.personnage.obtenir_mana_max() == mage.personnage.mana_max_sans_equipement() + 320,
		"1 point d'intelligence : 1 de mana (+%d)" % (mage.personnage.obtenir_mana_max() - mage.personnage.mana_max_sans_equipement()))
	mage.free()


func _tester_critique_et_hate() -> void:
	var lus: Array = []
	for niveau: int in NIVEAUX:
		var joueur := _un_heros("legendaire", niveau, "critique")
		lus.append(snappedf(joueur.personnage.caracteristique("critique") * 100.0, 0.1))
		joueur.free()
	_verifier(lus.max() - lus.min() <= 0.1 and absf(lus[0] - 19.2) <= 0.1, "tout en critique : %s %% aux niveaux 1, 25, 60" % [lus])
	var joueur := _un_heros("legendaire", 1, "hate")
	var au_un := joueur.personnage.caracteristique("hate")
	joueur.personnage.definir_niveau(60)
	_verifier(joueur.personnage.caracteristique("hate") < au_un * 0.2, "de vieux objets pèsent moins au niveau 60")
	joueur.personnage.caracteristiques.ajouter("essai", {}, {"critique": 2.0, "hate": 2.0})
	_verifier(joueur.personnage.caracteristique("critique") == 0.35 and joueur.personnage.caracteristique("hate") == 0.25, "jamais plus de 35 % et 25 %")
	joueur.free()


func _tester_les_ajouts() -> void:
	var joueur := _un_heros("rare", 1, "force")
	var p := joueur.personnage
	var force := p.caracteristique("force")
	var vie := p.obtenir_pv_max()
	p.caracteristiques.ajouter("talents", {"force": 50}, {"force": 0.05, "critique": 0.03, "endurance": 0.1})
	var origines := p.caracteristiques.origines_de(p, p.objets_de_combat())
	_verifier(is_equal_approx(p.caracteristique("force"), (force + 50.0) * 1.05) and is_equal_approx(origines["force"]["talents"], p.caracteristique("force") - force)
		and is_equal_approx(origines["critique"]["talents"], 0.03), "un talent ajoute 50 points, 5 %% de force et 3 %% de critique : %s" % [origines["force"]])
	_verifier(p.obtenir_pv_max() > vie and p.obtenir_pv() == p.obtenir_pv_max(), "10 %% d'endurance : la vie passe de %d à %d, pleine" % [vie, p.obtenir_pv_max()])
	p.caracteristiques.ajouter("enchantements", {"force": 10})
	p.caracteristiques.ajouter("talents", {"force": 20})
	_verifier(is_equal_approx(p.caracteristique("force"), force + 30.0) and p.obtenir_pv_max() == vie, "la même source remplace sa part, une autre s'ajoute")
	p.caracteristiques.ajouter("talents", {})
	p.caracteristiques.ajouter("enchantements", {})
	_verifier(p.caracteristique("force") == force, "vide : la part s'en va")
	_verifier(not JSON.stringify(p.vers_dictionnaire()).contains("talents"), "rien dans la sauvegarde")
	joueur.free()


# La potion de force multiplie le coup déjà compté avec la caractéristique ; une bombe
# lancée suit le niveau et l'arme, pas les objets d'une seule caractéristique.
func _tester_la_potion_et_la_bombe() -> void:
	var bombe: Dictionary = Catalogue.obtenir_objet("bombe_feu")["lancer"]
	var bombes: Array = []
	for id in ["force", "intelligence"]:
		var joueur := _un_heros("legendaire", 60, id)
		bombes.append(EffetObjet.degats(joueur.personnage, bombe))
		joueur.free()
	_verifier(bombes[0] > 0 and bombes[0] == bombes[1], "une bombe fait autant de dégâts avec des objets de force ou d'intelligence : %s" % [bombes])
	var heros := _un_heros("legendaire", 60, "force")
	var p := heros.personnage
	var sans := p.degats_portes(100, p.bonus_de_degats(), "force")
	var reference := p.degats_de(100, p.bonus_de_degats(), "force")
	p.effets.commencer("potion_force")
	var avec := p.degats_portes(100, p.bonus_de_degats(), "force")
	_verifier(sans == reference and avec == roundi(sans * 1.25) and p.degats_de(100, p.bonus_de_degats(), "force") == reference,
		"potion de force : l'épée passe de %d à %d, les ennemis ne durcissent pas" % [sans, avec])
	heros.free()


func _tester_la_longue_vue() -> void:
	var joueur := _un_heros("legendaire", 60, "force")
	var p := joueur.personnage
	var avant := [p.bilan().duplicate(), p.obtenir_pv_max(), p.caracteristique("force")]
	joueur.inventaire.ajouter("longue_vue")
	var arme := p.equipement.obtenir("arme")
	_verifier(joueur.equiper("longue_vue", "longue_vue") and joueur.tenir_la_longue_vue(true), "la longue-vue est prise en main")
	_verifier(p.equipement.obtenir("arme") == arme and avant == [p.bilan(), p.obtenir_pv_max(), p.caracteristique("force")]
		and joueur.comparer("epee:legendaire:60:force").is_empty(), "longue-vue en main : l'arme au dos compte toujours")
	joueur.free()


func _tester_la_comparaison() -> void:
	var joueur := _un_heros("legendaire", 60, "force")
	joueur.personnage.equipement.equiper_objet("torse", "cuirasse:epique:60:force")
	var compare := joueur.comparer("cuirasse:legendaire:60:intelligence")
	var ecarts: Dictionary = compare["ecarts"]
	_verifier(absf(ecarts["arme"] + 0.012) < 0.001 and absf(ecarts["sorts"] - 0.015) < 0.0015 and Caracteristiques.avis(ecarts) == "autre",
		"une cuirasse d'intelligence (épée −1,2 %%, sorts +1,5 %%) : %s" % [ecarts])
	var texte := Fournisseur.new(joueur).comparaison("cuirasse:legendaire:60:intelligence")
	_verifier(texte.contains("épée −1,") and texte.contains("sorts +1,") and texte.contains("armure +"), "en texte : %s" % texte.replace("\n", " "))
	_verifier(Caracteristiques.avis(joueur.comparer("cuirasse:legendaire:60:force")["ecarts"]) == "mieux"
		and Caracteristiques.avis(joueur.comparer("cuirasse:rare:60:force")["ecarts"]) == ""
		and joueur.comparer("cuirasse:epique:60:force").is_empty() and joueur.comparer("potion_vie").is_empty(),
		"la même en légendaire : mieux ; en rare : rien ; la même : rien à comparer")
	# Ce qui est annoncé est ce qui arrive.
	var avant := joueur.personnage.bilan().duplicate()
	joueur.inventaire.ajouter("cuirasse:legendaire:60:intelligence")
	joueur.equiper("torse", "cuirasse:legendaire:60:intelligence")
	_verifier(Caracteristiques.ecarts(avant, joueur.personnage.bilan()) == ecarts, "une fois équipée : les écarts annoncés")
	compare = joueur.comparer("arc:legendaire:60:agilite")
	_verifier(compare["arme"] == Catalogue.obtenir_objet("arc")["nom"] and compare["ecarts"]["arme"] < 0.0, "un arc : ses propres tirs, moins forts sans agilité")
	joueur.personnage.equipement.equiper_objet("anneau_2", "anneau_vie:peu_commun:60:force")
	var bague := joueur.comparer("anneau_vie:rare:60:force")
	_verifier(Caracteristiques.avis(bague["ecarts"]) == "mieux", "deux anneaux : comparé au moins bon")
	for i in 24:
		joueur.inventaire.ajouter(Butin.cle("jambieres", "epique", 20 + i, "hate"))
	var durees: Array = []
	for i in 5:
		var debut := Time.get_ticks_usec()
		Fournisseur.new(joueur).obtenir_inventaire()
		durees.append(snappedf((Time.get_ticks_usec() - debut) / 1000.0, 0.1))
	print("        sac de %d piles lu et comparé, en ms : %s" % [joueur.inventaire.cases().size(), durees])
	joueur.free()


func _tester_la_cote() -> void:
	Catalogue.forcer_systeme("caracteristiques", false)
	var avant := _cotes()
	Catalogue.forcer_systeme("caracteristiques", true)
	var apres := _cotes()
	_verifier(range(avant.size()).all(func(i: int) -> bool: return absi(avant[i] - apres[i]) <= 2), "le butin compare les objets comme avant")


func _cotes() -> Array:
	var cotes: Array = []
	for objet: Dictionary in Catalogue.lister_equipements():
		for rarete: String in RARETES:
			for niveau: int in NIVEAUX:
				cotes.append(Butin.force(Butin.cle(objet["id"], rarete, niveau, "hate")))
	return cotes


func _tester_la_sauvegarde() -> void:
	var auto := Sauvegarde.new()
	auto.chemin = CHEMIN
	Catalogue.forcer_systeme("caracteristiques", false)
	var ancien := _un_heros("legendaire", 60, "", "arc")
	ancien.inventaire.ajouter("epee:epique:40", 2)
	ancien.inventaire.ajouter("casque:rare", 3)
	ancien.inventaire.ajouter("casque:commun:12")
	ancien.inventaire.ajouter("potion_vie", 5)
	auto.coffre.ajouter("bottes:peu_commun:30", 2)
	ancien.marchand.stock = {"cape:rare:60": 1, "potion_mana": 2}
	auto.au_sol = [{"cle": "gemme:epique:8", "quantite": 1, "position": [0.0, 1.0, 2.0]}]
	_verifier(auto.sauvegarder(Vector3.ZERO, ancien) and _version() == 5, "éteint : la version 5, comme avant")
	Catalogue.forcer_systeme("caracteristiques", true)
	var relu := Joueur.new()
	var resultat := auto.charger(relu)
	var sac := relu.inventaire.vers_dictionnaire()
	_verifier(resultat["reussite"] and sac.get("epee:epique:40:force") == 2 and sac.get("casque:rare:1:agilite") == 3
		and sac.get("casque:commun:12") == 1 and sac.get("potion_vie") == 5, "sac relu, avec la tendance de l'arc en main : %s" % [sac])
	var portes := relu.personnage.equipement.vers_dictionnaire()
	_verifier(portes.size() == ancien.personnage.equipement.vers_dictionnaire().size()
		and portes.values().all(func(c: String) -> bool: return c.ends_with(":60:agilite")), "les seize pièces portées, toutes d'agilité")
	_verifier(auto.coffre.vers_dictionnaire() == {"bottes:peu_commun:30:agilite": 2} and auto.au_sol[0]["cle"] == "gemme:epique:8:agilite"
		and relu.marchand.stock == {"cape:rare:60:agilite": 1, "potion_mana": 2}, "le coffre, le sol et la boutique aussi")
	var vie := relu.personnage.obtenir_pv_max()
	_verifier(relu.personnage.obtenir_pv() == vie and vie > relu.personnage.pv_max_sans_equipement(), "vie pleine : %d" % vie)
	auto.sauvegarder(Vector3.ZERO, relu)
	var encore := Joueur.new()
	_verifier(_version() == 6 and auto.charger(encore)["reussite"] and encore.vers_dictionnaire() == relu.vers_dictionnaire(), "allumé : la version 6, relue à l'identique")
	Catalogue.forcer_systeme("caracteristiques", false)
	var eteint := Joueur.new()
	_verifier(auto.charger(eteint)["reussite"] and eteint.inventaire.vers_dictionnaire() == sac
		and eteint.personnage.equipement.vers_dictionnaire() == portes, "la version 6 se relit système éteint, sans perdre d'objet")
	Catalogue.forcer_systeme("caracteristiques", true)
	# Une ancienne partie, longue-vue à la place de l'arme : la tendance vient de l'arme
	# rangée, qui attendait dans le sac. Chacune retrouve sa place.
	ancien.inventaire.ajouter("baton:rare:60")
	ancien.personnage.arme_rangee = "baton:rare:60"
	ancien.personnage.equipement.equiper_objet("arme", "longue_vue")
	auto.sauvegarder(Vector3.ZERO, ancien)
	auto.charger(encore)
	_verifier(encore.personnage.equipement.obtenir("casque") == "casque:legendaire:60:intelligence" and encore.personnage.equipement.obtenir("arme") == "baton:rare:60:intelligence"
		and encore.longue_vue_portee() == "longue_vue" and not encore.inventaire.possede("baton:rare:60:intelligence"),
		"ancienne partie, longue-vue en main : l'arme rangée décide, et revient en main")
	for joueur: Joueur in [ancien, relu, encore, eteint]:
		joueur.free()
	auto.free()
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with(CHEMIN.get_file()):
			DirAccess.remove_absolute("user://" + fichier)


# Changer la qualité ou le niveau d'un objet pendant un essai lui laisse sa tendance.
func _tester_les_actions_d_essai() -> void:
	var sac: Inventaire = root.get_node("Joueur").inventaire
	sac.ajouter("casque:rare:25:agilite")
	ActionsEssai._objet_changer(self, {"cle": "casque:rare:25:agilite", "rarete": "epique", "niveau": 30})
	var change := sac.compter("casque:epique:30:agilite")
	ActionsEssai._objets_plafonner(self, {"niveau": 10})
	_verifier(change == 1 and sac.compter("casque:epique:10:agilite") == 1, "un objet changé ou ramené à un niveau garde sa tendance")
	sac.retirer("casque:epique:10:agilite")


func _version() -> int:
	return int(JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))["version"])


func _tester_l_affichage() -> void:
	root.size = Vector2i(1280, 720)  # sans fenêtre, elle est plus haute
	var scene: Node = load("res://scenes/essai.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	Catalogue.forcer_systeme("caracteristiques", true)
	var joueur: Joueur = root.get_node("Joueur")
	var heros := _un_heros("legendaire", 60, "force")
	joueur.personnage.charger_dictionnaire(heros.personnage.vers_dictionnaire())
	heros.free()
	for i in 20:
		await physics_frame
	var hud: CanvasLayer = scene.get_node("Hud")
	hud.bouton_profil.pressed.emit()
	for i in 5:
		await process_frame
	var liste: GridContainer = hud._caracteristiques
	_verifier(liste != null and liste.is_visible_in_tree() and liste.get_child_count() == 14, "profil : sept lignes")
	if liste == null:
		return
	var lignes: Array = []
	for i in 7:
		lignes.append("%s %s" % [liste.get_child(i * 2).text, liste.get_child(i * 2 + 1).text])
	print("        " + ", ".join(lignes))
	print("        " + liste.get_child(0).tooltip_text.replace("\n", " / "))
	print("        " + liste.get_child(8).tooltip_text.replace("\n", " / "))
	_verifier(lignes[0] == "Force %d" % roundi(joueur.personnage.caracteristique("force")) and not hud.etiquette_stats_profil.text.contains("Dégâts"),
		"la force du héros, à la place de la ligne des dégâts")
	var cadre: Rect2 = hud.panneau_profil.get_global_rect()
	var pieces: Rect2 = hud.panneau_equipement.get_global_rect()
	_verifier(root.get_visible_rect().encloses(cadre) and cadre.encloses(pieces) and pieces.encloses(liste.get_global_rect()),
		"tout tient : liste %s dans %s, dans le cadre %s, dans l'écran %s" % [liste.get_global_rect(), pieces, cadre, root.get_visible_rect()])
	var donnees: RefCounted = hud.fournisseur_donnees
	var effets: Array = donnees.effets_de("jambieres:legendaire:60:force")
	_verifier(effets.any(func(l: String) -> bool: return l.begins_with("Force +")) and effets.any(func(l: String) -> bool: return l.begins_with("Critique +") and l.ends_with(" %")),
		"une pièce : %s" % ", ".join(effets))
	print("        " + Regle._commande(PackedStringArray()).replace("\n", "\n        "))
	var combat: Node = scene.get_node("Player/CombatJoueur")
	var annonces := {}
	for id in ["coup_puissant", "boule_de_feu"]:
		combat._en_cours = joueur.capacite(id)  # comme en jeu : sa force suit l'attaque (force_des_sorts.gd)
		annonces[id] = combat._degats("degats")
		_verifier(Regle._commande(PackedStringArray()).contains("%s : %d" % [combat._en_cours["nom"], annonces[id]])
			and donnees._detail_du_sort(id).contains(", soit %d" % annonces[id]), "%s : %d en combat, dans /degats et dans l'info-bulle" % [id, annonces[id]])
	combat._en_cours = {}
	_affichage_vu = true
