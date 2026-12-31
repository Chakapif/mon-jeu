extends SceneTree
## =============================================================================
## test_assaut.gd — Les vagues de Luthien : données, formule, partie, phrases
## =============================================================================
##   godot --headless --path . -s res://scripts/test_assaut.gd
## Rien n'est posé dans une carte ici : les vagues jouées sont dans
## test_vagues_chateau.gd, la force des coups dans test_danger.gd.

const Assaut := preload("res://scripts/assaut.gd")
const NOMBRES := [36, 43, 52, 62, 75, 90, 107, 129, 155]
const EXPERIENCES := [300, 400, 550, 700, 900, 1100, 1350, 1650, 2000]
const DERNIERS := [12.0, 14.0, 26.0, 30.0, 32.0, 42.0, 45.0, 48.0, 56.0]
const SORTES := [
	{"squelette_guerrier": 36},
	{"squelette_bretteur": 6, "squelette_arbaletrier": 6, "squelette_guerrier": 31},
	{"brute": 1, "squelette_hache_bouclier": 4, "squelette_hache": 13, "squelette_arbaletrier": 5, "squelette_mage_foudre": 4, "squelette_guerrier": 25},
	{"squelette_bretteur": 50, "squelette_guerrier": 12},
	{"brute": 1, "elephant_guerre": 1, "squelette_hache_bouclier": 4, "squelette_hache": 10, "squelette_bretteur": 9, "squelette_arbaletrier": 6, "squelette_mage_foudre": 4, "squelette_guerrier": 40},
	{"brute": 2, "squelette_hache_bouclier": 22, "squelette_hache": 10, "squelette_arbaletrier": 10, "squelette_mage_foudre": 4, "squelette_guerrier": 42},
	{"brute": 3, "squelette_hache_bouclier": 4, "squelette_hache": 18, "squelette_bretteur": 14, "squelette_arbaletrier": 4, "squelette_mage_foudre": 4, "squelette_guerrier": 60},
	{"brute": 1, "infernal": 1, "squelette_hache_bouclier": 6, "squelette_hache": 18, "squelette_bretteur": 12, "squelette_arbaletrier": 4, "squelette_mage_feu": 14, "squelette_guerrier": 73},
	{"brute": 3, "elephant_guerre": 1, "infernal": 1, "squelette_hache_bouclier": 10, "squelette_hache": 22, "squelette_bretteur": 16, "squelette_arbaletrier": 9, "squelette_mage_foudre": 5, "squelette_mage_feu": 4, "squelette_guerrier": 84},
]
# Vagues 11 à 19 : guerriers, rapides, haches, briseurs, arbalétriers, mages, Brutes, éléphant.
const APRES_CETHIEL := [
	[89, 17, 22, 10, 9, 9, 3, 0], [90, 17, 23, 10, 9, 9, 3, 0], [90, 17, 23, 11, 9, 9, 3, 1],
	[91, 17, 23, 11, 10, 10, 3, 0], [90, 18, 23, 12, 10, 10, 4, 0], [91, 18, 24, 12, 10, 10, 4, 0],
	[89, 18, 24, 13, 11, 11, 4, 1], [92, 18, 24, 13, 11, 11, 4, 0], [92, 18, 25, 14, 11, 11, 4, 0],
]

var _echecs := 0


func _initialize() -> void:
	Catalogue.choisir_reglages("essai+jeanzantest")
	_les_donnees()
	_la_formule()
	_les_boss()
	_la_partie()
	_le_record()
	_le_butin()
	_les_phrases()
	_la_sauvegarde()
	_les_autres_cartes()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _nombre(groupes: Array) -> int:
	return groupes.reduce(func(somme: int, g: Dictionary) -> int: return somme + _taille(g), 0)


func _taille(groupe: Dictionary) -> int:
	return groupe["ennemis"].values().reduce(func(somme: int, n) -> int: return somme + int(n), 0)


# Chaque route, chaque ennemi existe, et aucun groupe ne dépasse la place prévue.
func _bien_formee(groupes: Array) -> bool:
	var reglages := Assaut.reglages()
	return groupes.all(func(g: Dictionary) -> bool:
		return reglages["routes"].has(g["route"]) and float(g["apres_s"]) >= 0.0 \
				and _taille(g) > 0 and _taille(g) <= int(reglages["maximum_vivants"]) \
				and g["ennemis"].keys().all(func(id: String) -> bool:
					return int(g["ennemis"][id]) > 0 and (reglages["speciaux"].has(id)
						or not Catalogue.obtenir_pnj(id).is_empty())))


func _sortes(groupes: Array) -> Dictionary:
	var sortes := {}
	for groupe: Dictionary in groupes:
		for id: String in groupe["ennemis"]:
			sortes[id] = sortes.get(id, 0) + int(groupe["ennemis"][id])
	return sortes


# Une ligne du tableau APRES_CETHIEL.
func _ligne(numero: int) -> Array:
	var sortes := _sortes(Assaut.composition(numero, 5))
	var mages: int = sortes.get("squelette_mage_foudre", 0) + sortes.get("squelette_mage_feu", 0)
	return ["squelette_guerrier", "squelette_bretteur", "squelette_hache", "squelette_hache_bouclier",
		"squelette_arbaletrier"].map(func(id: String) -> int: return sortes.get(id, 0)) \
		+ [mages, sortes.get("brute", 0), sortes.get("elephant_guerre", 0)]


# L'heure où un groupe est à la porte, comptée depuis le premier.
func _arrivee(groupe: Dictionary) -> float:
	return groupe["apres_s"] + groupe.get("recul_m", 0.0) / float(Assaut.reglages()["marche"]["allure"])


func _derniere_arrivee(groupes: Array) -> float:
	return groupes.map(_arrivee).max()


# À chaque départ, un petit groupe par route. [param petit] : la taille du plus petit.
func _trois_chemins(numeros: Array, graines: Array, petit: int) -> void:
	var tailles := []
	var ensemble := true
	var trous := [0.0]
	var melanges := true
	for numero: int in numeros:
		for graine: int in graines:
			var groupes := Assaut.composition(numero, graine)
			tailles.append_array(groupes.map(_taille))
			var departs := {}
			var chemins := {}
			for groupe: Dictionary in groupes:
				departs.get_or_add(groupe["apres_s"], []).append(groupe["route"])
				for id in ["brute", "squelette_hache_bouclier", "squelette_arbaletrier", "squelette_mage_foudre", "squelette_mage_feu"]:
					if groupe["ennemis"].has(id):
						chemins.get_or_add(id, {}).get_or_add(groupe["route"], 0)
						chemins[id][groupe["route"]] += int(groupe["ennemis"][id])
			for routes: Array in departs.values():
				routes.sort()
				ensemble = ensemble and routes == ["nord", "ouest", "sud"]
			var heures := groupes.map(_arrivee)
			heures.sort()
			for i in range(1, heures.size()):
				trous.append(heures[i] - heures[i - 1])
			for id in chemins:
				var parts: Array = chemins[id].values()
				var total: int = parts.reduce(func(somme: int, n: int) -> int: return somme + n, 0)
				melanges = melanges and parts.size() == mini(total, 3) and parts.max() - parts.min() <= 1
	_verifier(ensemble, "à chaque départ, un groupe par l'ouest, un par le nord, un par le sud")
	_verifier(tailles.min() >= petit and tailles.max() <= 8, "de petits groupes, de %d à %d" % [tailles.min(), tailles.max()])
	_verifier(trous.max() < 4.0, "jamais plus de %.1f s entre deux groupes à la porte" % trous.max())
	_verifier(melanges, "Brutes, briseurs et tireurs partagés entre les trois chemins")


func _les_donnees() -> void:
	print("\n-- Les vagues écrites --")
	_verifier(Assaut.actif() and Assaut.derniere() == 0, "allumé sur Jeanzantest, vagues sans fin")
	var bonnes := true
	for i in 9:
		var groupes := Assaut.composition(i + 1, 5)
		var gain := roundi(50.0 * Assaut.part_de_recompense(i + 1)) * _nombre(groupes)
		bonnes = bonnes and _nombre(groupes) == NOMBRES[i] and _bien_formee(groupes) \
				and absf(gain - EXPERIENCES[i]) <= EXPERIENCES[i] * 0.05
	_verifier(bonnes, "%s ennemis, routes et ennemis connus, expérience inchangée à 5 %% près (chacun en donne un nombre entier)" % [NOMBRES])
	var montee: Array = range(1, 9).map(func(i: int) -> float: return float(_nombre(Assaut.composition(i + 1, 5))) / _nombre(Assaut.composition(i, 5)))
	_verifier(montee.min() > 1.17 and montee.max() < 1.23, "un cinquième de plus à chaque vague (de %.2f à %.2f fois)" % [montee.min(), montee.max()])
	_verifier(range(1, 10).map(func(i: int) -> Dictionary: return _sortes(Assaut.composition(i, 5))) == SORTES, "les sortes de la fiche, vague par vague")
	_trois_chemins(range(1, 10), [5], 5)
	_verifier(range(1, 10).map(func(i: int) -> float: return snappedf(_derniere_arrivee(Assaut.composition(i, 5)), 0.01)) == DERNIERS,
		"les derniers arrivent %s s après les premiers, comme avant" % [DERNIERS])
	_verifier(Assaut.composition(10, 5).is_empty(), "vague 10 : aucune foule, c'est Cethiel")
	var copie := Assaut.composition(1, 5)
	copie[0]["ennemis"]["squelette_guerrier"] = 99
	_verifier(_nombre(Assaut.composition(1, 5)) == NOMBRES[0], "changer une vague reçue ne change pas les données")


func _la_formule() -> void:
	print("\n-- Les vagues calculées --")
	for cas in [[11, 159], [25, 187], [59, 217], [98, 217], [499, 217]]:
		var bonne := true
		for graine in range(1, 51):
			var groupes := Assaut.composition(cas[0], graine)
			bonne = bonne and _nombre(groupes) == cas[1] and _bien_formee(groupes)
		_verifier(bonne, "vague %d : %d ennemis, 50 graines" % cas)
	_verifier(range(11, 20).map(_ligne) == APRES_CETHIEL, "de la 11 à la 19, les sortes du tableau %s" % [range(11, 20).map(_ligne)])
	var loin := _ligne(499)
	_verifier(loin.slice(3) == [20, 14, 14, 4, 0] and loin[0] > 108, "très loin, encore une moitié de guerriers %s" % [loin])
	_verifier(range(21, 40).filter(func(n: int) -> bool: return _ligne(n)[7] == 1) == [21, 25, 29, 33, 37], "un éléphant toutes les quatre vagues")
	_verifier(Assaut.composition(34, 7) == Assaut.composition(34, 7), "même graine, même foule")
	var foules := {}
	for graine in range(1, 21):
		foules[str(Assaut.composition(34, graine))] = true
	_verifier(foules.size() > 3, "d'autres graines, d'autres foules (%d sur 20)" % foules.size())
	_trois_chemins([11, 19, 25, 34, 59, 98, 499], range(1, 21), 6)
	_la_vie_des_vagues()
	_les_touches_allumees()


func _la_vie_des_vagues() -> void:
	print("\n-- Plus de vie à chaque vague, un saut toutes les cinq --")
	var hausses := range(2, 101).map(func(n: int) -> float: return Assaut.vie_de(n) - Assaut.vie_de(n - 1))
	_verifier(hausses.min() > 0.0, "de la 1 à la 100, chaque vague est plus solide que celle d'avant (au moins +%.2f)" % hausses.min())
	for saut in [6, 11, 16, 21, 26]:
		var ce_saut: float = hausses[saut - 2]
		_verifier(ce_saut > 3.0 * hausses[saut - 3] and ce_saut > 3.0 * hausses[saut - 1], "vague %d : le saut se sent (+%.2f, contre +%.2f après)" % [saut, ce_saut, hausses[saut - 1]])
	_verifier([5, 6, 10, 11, 15, 16, 20, 21].map(Assaut.paliers) == [0, 1, 1, 2, 2, 3, 3, 4], "les sauts tombent aux vagues 6, 11, 16 et 21")
	_verifier(is_equal_approx(Assaut.vie_de(999), 1000.0), "1000 fois au plus")


# Un squelette ordinaire survit au Coup brutal éteint et tombe à l'allumé, avec l'arme de la
# couleur courante à cette vague, et les cartes de dégâts qu'on a alors.
func _les_touches_allumees() -> void:
	print("\n-- Une touche allumée tue, une éteinte non --")
	var personnage: Personnage = root.get_node("Joueur").personnage
	var brutal := float(Catalogue.obtenir_capacite("coup_brutal")["degats"])
	for cas in [[4, 6, 1.0], [5, 7, 1.0], [6, 8, 1.25], [7, 10, 1.25], [8, 11, 1.6], [9, 12, 1.6], [11, 14, 1.6], [12, 15, 1.6], [15, 17, 2.2],
			[16, 18, 2.2 * 1.2], [19, 20, 2.2 * 1.3], [21, 22, 3.0 * 1.15], [25, 25, 3.0 * 1.3]]:
		personnage.definir_niveau(cas[1])
		var vie := 75.0 * Styles.force_des_ennemis(root.get_node("Joueur"), "squelette").x * Assaut.vie_de(cas[0])
		var eteint: float = personnage.degats_au_niveau(roundi(brutal)) * float(cas[2])
		_verifier(eteint < vie * 0.95 and 2.0 * eteint >= vie, "vague %d, arme et cartes x%.2f : %d de vie, %d éteint, %d allumé" % [cas[0], cas[2], vie, eteint, 2.0 * eteint])
	personnage.definir_niveau(1)


func _les_boss() -> void:
	print("\n-- Un boss toutes les dix vagues --")
	var genres := []
	for numero in [10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110]:
		genres.append(Assaut.boss_de(numero).get("genre", ""))
	_verifier(genres == ["cethiel", "gardiens", "cethiel", "gardiens", "cethiel", "gardiens", "cethiel",
		"gardiens", "cethiel", "gardiens", "cethiel"], "Cethiel et les gardiens à tour de rôle")
	var forces := [10, 30, 50, 70].map(func(n: int) -> Array: return [Assaut.boss_de(n)["vie"], Assaut.boss_de(n)["degats"]])
	_verifier(range(1, 4).all(func(i: int) -> bool: return forces[i][0] > forces[i - 1][0] and forces[i][1] > forces[i - 1][1]),
		"toujours plus fort jusqu'à la 70 %s" % [forces])
	_verifier([10, 30, 50, 70, 90].all(func(n: int) -> bool: return Assaut.composition(n, 5).is_empty()), "aucune foule avec lui")
	_verifier(Assaut.boss_de(90) == Assaut.boss_de(70) and Assaut.boss_de(80) == Assaut.boss_de(60),
		"après la dernière ligne, les deux dernières reviennent")
	var sans := [0, -10, 1, 9, 11, 25, 98].all(func(n: int) -> bool: return Assaut.boss_de(n).is_empty())
	_verifier(sans, "aucun boss ailleurs")


func _la_partie() -> void:
	print("\n-- La partie --")
	var assaut := Assaut.new()
	for i in 3:
		assaut.reussir()
	_verifier(assaut.prochaine == 4 and assaut.vague_pour_la_chance() == 4, "trois vagues repoussées : la quatrième")
	assaut.vie = 0.58
	assaut.reussir()
	_verifier(is_equal_approx(assaut.vie, 0.73), "une vague repoussée : le château à 58 % regagne 15 %")
	assaut.vie = 0.9
	assaut.reussir()
	_verifier(is_equal_approx(assaut.vie, 1.0), "à 90 %, il s'arrête à 100")
	assaut.vie = 0.6
	var changes := [0]
	assaut.change.connect(func() -> void: changes[0] += 1)
	assaut.soigner(0.15)
	_verifier(is_equal_approx(assaut.vie, 0.75) and changes[0] == 1, "soigner(0.15) : 0,75, et le signal part")
	assaut.soigner(0.5)
	_verifier(is_equal_approx(assaut.vie, 1.0), "jamais plus qu'entier")
	_verifier(not assaut.abimer(1.0, 0) and is_equal_approx(assaut.vie, 1.0), "personne dedans : rien")
	assaut.abimer(1.0, 6)
	_verifier(is_equal_approx(assaut.vie, 1.0 - 0.00928), "6 dedans, une seconde : 9 points")
	assaut.abimer(1.0, 24)
	_verifier(is_equal_approx(assaut.vie, 1.0 - 0.03148), "24 dedans : 22 points au plus")
	var tient := func(combien: int) -> float:
		var seul := Assaut.new()
		var secondes := 0.0
		while not seul.abimer(0.1, combien):
			secondes += 0.1
		return secondes
	var durees := [1, 7, 15, 18, 30, 72].map(tient)
	_verifier(durees[0] > durees[1] and durees[1] > durees[2] and durees[2] > durees[3]
		and durees.slice(3).all(func(s: float) -> bool: return absf(s - 45.0) < 0.5),
		"il tient 45 s contre 18 squelettes ou plus, et plus longtemps contre moins %s" % [durees.map(roundi)])
	_verifier(assaut.abimer(100.0, 24) and assaut.vie == 0.0 and not assaut.abimer(1.0, 24),
		"il tombe une seule fois")
	Assaut.reglages()["derniere_vague"] = 10
	assaut.prochaine = 10
	_verifier(assaut.vague_atteinte(0) == 9, "avant la 10 : neuf vagues repoussées")
	assaut.reussir()
	_verifier(assaut.gagnee and assaut.prochaine == 10 and assaut.vague_pour_la_chance() == 10,
		"dernière vague repoussée : gagné")
	_verifier(assaut.vague_atteinte(0) == 10 and assaut.vague_atteinte(7) == 7, "vague atteinte : la dernière repoussée, ou celle en cours")
	assaut.meilleure_foule = 14
	assaut.nouvelle_partie()
	_verifier(assaut.prochaine == 1 and assaut.vie == 1.0 and not assaut.gagnee and assaut.meilleure_foule == 0
		and assaut.vague_pour_la_chance() == 1, "nouvelle partie : tout repart")
	Assaut.reglages()["derniere_vague"] = 0
	assaut.charger_dictionnaire({"prochaine": 10, "gagnee": true, "vie": 0.4, "tues": 700})
	_verifier(assaut.prochaine == 11 and not assaut.gagnee and assaut.tues == 700, "une partie déjà gagnée, rouverte : la vague 11 l'attend")
	assaut.prochaine = 10
	assaut.reussir()
	_verifier(assaut.prochaine == 11 and not assaut.gagnee, "sans fin : la vague 11 suit la 10")
	assaut.prochaine = 98
	assaut.reussir()
	_verifier(assaut.prochaine == 99 and assaut.vague_pour_la_chance() == 99, "et la 99 suit la 98")


func _bilan(victoire: bool, vague: int, tues: int, temps: float) -> Dictionary:
	return {"victoire": victoire, "vague": vague, "tues": tues, "temps_s": temps}


func _le_record() -> void:
	print("\n-- Le record --")
	for cas in [
			["victoire en 25 min, vague 9", _bilan(true, 10, 200, 1500.0), _bilan(false, 9, 300, 900.0)],
			["victoire en 20 min, en 25", _bilan(true, 10, 150, 1200.0), _bilan(true, 10, 200, 1500.0)],
			["victoire à la 10, mort à la 10", _bilan(true, 10, 100, 1500.0), _bilan(false, 10, 200, 900.0)],
			["vague 8 avec 10 tués, vague 7 avec 200", _bilan(false, 8, 10, 900.0), _bilan(false, 7, 200, 900.0)],
			["vague 7 : 80 tués, 79", _bilan(false, 7, 80, 900.0), _bilan(false, 7, 79, 100.0)],
			["mêmes tués, moins de temps", _bilan(false, 7, 80, 800.0), _bilan(false, 7, 80, 900.0)],
			["vague 12, victoire à la 10", _bilan(false, 12, 100, 1500.0), _bilan(true, 10, 200, 900.0)],
			["vague 34 : 900 tués, 880", _bilan(false, 34, 900, 5000.0), _bilan(false, 34, 880, 4000.0)]]:
		_verifier(Assaut.bat(cas[1], cas[2]) and not Assaut.bat(cas[2], cas[1]), cas[0])
	_verifier(Assaut.bat(_bilan(false, 1, 0, 5.0), {}), "tout bat un record vide")
	_verifier(not Assaut.bat(_bilan(false, 7, 80, 900.0), _bilan(false, 7, 80, 900.0)), "égalité : pas un record")
	_verifier(Assaut.bat(_bilan(false, 2, 0, 5.0), {"vague": "sept", "tues": -4}), "un record abîmé ne vaut rien")


func _le_butin() -> void:
	print("\n-- Un butin de plus en plus beau --")
	var chances := {}
	for rarete in ["commun", "peu_commun", "rare", "epique", "legendaire"]:
		chances[rarete] = 0.0
	var totaux := true
	for vague in range(1, 100):
		var parts := Assaut.raretes_du_butin(vague)
		totaux = totaux and is_equal_approx(parts.values().reduce(func(s, p): return s + p, 0.0), 100.0)
	_verifier(totaux, "total 100 à chaque vague, de 1 à 99")
	for cas in [[1, [60, 28, 10, 2, 0]], [5, [42, 28, 19, 8.5, 2.5]], [9, [24, 28, 28, 15, 5]], [98, [24, 28, 28, 15, 5]]]:
		var parts := Assaut.raretes_du_butin(cas[0])
		var pareil := true
		for i in 5:
			pareil = pareil and is_equal_approx(parts[chances.keys()[i]], float(cas[1][i]))
		_verifier(pareil, "vague %d : %s" % cas)


func _toutes_les_phrases(noeud, chemin := "") -> Array:
	if noeud is Array:
		return [[chemin, noeud]]
	var toutes := []
	for cle in noeud:
		if cle != "_":
			toutes += _toutes_les_phrases(noeud[cle], cle if chemin == "" else chemin + "." + cle)
	return toutes


func _les_phrases() -> void:
	print("\n-- Les phrases --")
	var valeurs := {"nombre": 90, "route": Assaut.d_ou(Assaut.composition(6, 5)), "vague": 34, "vie": 100}  # le nombre le plus long
	var longues := []
	var repetees := []
	var vides := []
	var listes := _toutes_les_phrases(Assaut.textes())
	for liste in listes:
		var avant := ""
		for i in 200:
			var phrase := Assaut.phrase(liste[0], valeurs)
			if phrase.length() > 110 or ";" in phrase or "—" in phrase or "{" in phrase:
				longues.append(phrase)
			if phrase == "":
				vides.append(liste[0])
			if phrase == avant and liste[1].size() > 1:
				repetees.append(liste[0])
			avant = phrase
	_verifier(listes.size() > 40 and longues.is_empty(), "%d listes, 110 caractères au plus, rien d'interdit %s" % [listes.size(), longues])
	_verifier(repetees.is_empty() and vides.is_empty(), "jamais deux fois de suite la même %s" % [repetees])
	_verifier(Assaut.phrase("sans_fin.autres", valeurs).begins_with("Quatre-vingt-dix, de partout."),
		"un nombre en tête de phrase prend sa majuscule")
	_verifier("32" in Assaut.phrase("moqueries.vague_3", {"vague": 34}), "le pari de Gaspard : deux vagues de moins")
	# Assez de phrases pour ne rien réentendre pendant 40 vagues, d'une partie à l'autre aussi.
	for cle in ["sans_fin.autres", "repoussee"]:
		var proches := []
		for graine in [3, 71, 900]:
			var vues := {}
			for numero in range(12, 99):
				var dite := Assaut.phrase_de_vague(cle, numero, graine, {"nombre": 5, "route": "ici"})
				if numero - vues.get(dite, -99) < 40:
					proches.append(numero)
				vues[dite] = numero
		_verifier(proches.is_empty(), "%s : 40 vagues sans réentendre la même" % cle)
	_verifier(Assaut.phrase_de_vague("repoussee", 34, 7) == Assaut.phrase_de_vague("repoussee", 34, 7)
		and range(1, 9).any(func(n: int) -> bool: return Assaut.phrase_de_vague("repoussee", n, 7) != Assaut.phrase_de_vague("repoussee", n, 8)),
		"rouvrir le dialogue ou le jeu redonne la même, une autre partie en donne une autre")
	_verifier(Assaut.d_ou([{"route": "ouest"}, {"route": "sud"}, {"route": "ouest"}]) == "par l'ouest, puis par le sud"
		and Assaut.d_ou([{"route": "nord"}]) == "par le nord"
		and Assaut.d_ou([{"route": "ouest"}, {"route": "sud"}, {"route": "nord"}]) == "de partout" and Assaut.d_ou([]) == "",
		"d'où ils viennent")
	var fausses := []
	for i in 9:
		for texte: String in Assaut.textes()["avant"].get(str(i + 1), []):  # à la 4, elle se tait
			if not "{nombre}" in texte or not "{route}" in texte or ["ouest", "nord", "sud", "partout"].any(func(mot: String) -> bool: return mot in texte):
				fausses.append(texte)
	_verifier(fausses.is_empty(), "avant chaque vague, Luthien dit le vrai nombre et la vraie route %s" % [fausses.slice(0, 2)])
	_verifier(Assaut.d_ou(Assaut.composition(1, 5)) == "de partout", "vague 1 : de partout")
	_verifier(Assaut.phrase("rien.du.tout") == "", "une clé inconnue ne casse rien")
	var lettres := [1, 10, 16, 17, 20, 21, 31, 40, 56, 70, 71, 80, 81, 91, 99].map(Assaut.en_lettres)
	_verifier(lettres == ["un", "dix", "seize", "dix-sept", "vingt", "vingt et un", "trente et un", "quarante",
		"cinquante-six", "soixante-dix", "soixante et onze", "quatre-vingts", "quatre-vingt-un",
		"quatre-vingt-onze", "quatre-vingt-dix-neuf"], "en lettres : %s" % [lettres])
	_verifier(Assaut.en_lettres(140) == "140", "au-delà de 99, en chiffres")


func _la_sauvegarde() -> void:
	print("\n-- La sauvegarde --")
	var assaut := Assaut.new()
	assaut.prochaine = 7
	assaut.vie = 0.42
	assaut.atteinte = true
	assaut.temps_s = 312.5
	assaut.tues = 88
	assaut.essai = true
	assaut.meilleure_foule = 13
	assaut.cethiel_battu = 2
	assaut.foule = {"vague": 7, "vivants": [["squelette_guerrier", 0, 1.5, 2.5, 0.5, 0]]}
	var graine: int = assaut.graine_de_la_partie()
	_verifier(graine > 0 and assaut.graine_de_la_partie() == graine, "la graine est tirée une fois")
	var ecrit: Dictionary = JSON.parse_string(JSON.stringify(assaut.vers_dictionnaire()))
	var relu := Assaut.new()
	for i in 3:
		relu = Assaut.new()
		relu.charger_dictionnaire(ecrit)
		ecrit = JSON.parse_string(JSON.stringify(relu.vers_dictionnaire()))
	_verifier(relu.prochaine == 7 and is_equal_approx(relu.vie, 0.42) and relu.atteinte and relu.tues == 88
		and is_equal_approx(relu.temps_s, 312.5) and relu.essai and relu.meilleure_foule == 13
		and relu.cethiel_battu == 2 and relu.graine_de_la_partie() == graine
		and relu.foule["vivants"].size() == 1, "relue trois fois : pareille")
	var abimee := Assaut.new()
	abimee.charger_dictionnaire({"prochaine": "sept", "vie": [], "temps_s": -5.0, "tues": 1e30, "gagnee": 3,
		"foule": "rien", "graine": -8})
	_verifier(abimee.prochaine == 1 and abimee.vie == 1.0 and abimee.temps_s == 0.0 and abimee.tues >= 0
		and not abimee.gagnee and abimee.foule == {} and abimee.graine_de_la_partie() > 0, "abîmée : valeurs sûres")
	for cas in [[99.0, 99], [-3.0, 1], [1e9, 100000], [4.0, 4]]:
		abimee.charger_dictionnaire({"prochaine": cas[0]})
		_verifier(abimee.prochaine == cas[1], "vague %s relue : %d" % cas)
	Assaut.reglages()["derniere_vague"] = 0
	abimee.charger_dictionnaire({"prochaine": 99.0})
	_verifier(abimee.prochaine == 99, "sans fin, la vague 99 se garde")
	Assaut.reglages()["derniere_vague"] = 10


func _les_autres_cartes() -> void:
	print("\n-- Les deux autres cartes --")
	for couche in ["", "essai"]:
		Catalogue.choisir_reglages(couche)
		_verifier(not Assaut.actif() and Assaut.new().vague_pour_la_chance() == 1,
			"éteint (%s)" % ("carte de jeu" if couche == "" else "carte d'essai"))
	Catalogue.choisir_reglages("essai+jeanzantest")
	_verifier(Catalogue.lister_erreurs().is_empty(), "aucune faute dans les données %s" % [Catalogue.lister_erreurs()])
