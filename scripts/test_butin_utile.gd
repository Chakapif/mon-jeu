extends SceneTree
## =============================================================================
## test_butin_utile.gd — Une trouvaille sert à quelque chose, tant que c'est possible
## =============================================================================
##   godot --headless --path . -s res://scripts/test_butin_utile.gd
## Un objet qui ne peut pas battre ce que le joueur a déjà est remplacé par un
## objet pour l'emplacement le plus en retard. Compte aussi les légendaires et les
## trouvailles utiles, sur les mêmes parties simulées que test_niveau_objets.gd.

const Butin := preload("res://scripts/butin.gd")
const ButinJoueur := preload("res://scripts/butin_joueur.gd")
const Joueur := preload("res://scripts/joueur.gd")

const PARTIES := 60
const ETAPES := [10, 30, 60, 260]  # ennemis battus ; un niveau par ennemi, 60 au plus
const ESSAIS := 200

var _nb := 0
var _echecs := 0
var _rng := RandomNumberGenerator.new()


## Un corps à fouiller, sans carte autour.
class Corps extends Node3D:
	var butin := {}

	func est_vivant() -> bool:
		return false

	func distance_bord(_point: Vector3) -> float:
		return 0.0

	func prendre_butin() -> void:
		butin = {}


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _lancer() -> void:
	_rng.seed = 9
	_tester_la_carte_de_jeu()
	Catalogue.choisir_reglages("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "essai : données valides %s" % [Catalogue.lister_erreurs()])
	_tester_la_bonne_tendance()
	_tester_les_brassards()
	_tester_le_plus_en_retard()
	_tester_une_place_vide()
	_tester_un_objet_deja_utile()
	_tester_les_armes()
	_tester_le_frein()
	_tester_tout_au_maximum()
	_tester_le_coffre()
	_tester_la_fouille()
	_compter()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


## Un joueur de niveau 60 qui porte tout en [param rarete], sauf [param sauf]
## ({objet: rareté}, "" : rien à cet emplacement). Comme en jeu, tout a une tendance :
## ici, celle de son arme.
func _joueur(rarete: String, sauf := {}, arme := "epee") -> Node:
	var joueur: Node = Joueur.new()
	joueur.personnage.definir_niveau(60)
	joueur.inventaire.vider()
	for emplacement in Catalogue.lister_emplacements():
		joueur.personnage.equipement.retirer_objet(emplacement["id"])
	for id in [arme, "bouclier_rond", "casque", "collier", "epaulieres", "cape", "cuirasse", "brassards",
			"gantelets", "ceinturon", "jambieres", "bottes", "anneau_vie", "anneau_esprit", "gemme", "grimoire"]:
		var sienne: String = sauf.get(id, rarete)
		if sienne != "":
			var cle := Butin.avec_tendance(Butin.cle(id, sienne, 60), Butin.tendance_utile(joueur, id))
			joueur.inventaire.ajouter(cle)
			joueur.equiper(Catalogue.obtenir_objet(id)["emplacement"], cle)
	return joueur


## Ce que donnent [constant ESSAIS] fouilles du même objet : {clé: combien}.
func _fouilles(joueur: Node, id: String, rarete := "commun") -> Dictionary:
	var recus := {}
	for i in ESSAIS:
		var cle := _trouver(joueur, id, rarete, _rng)
		recus[cle] = recus.get(cle, 0) + 1
	return recus


# Comme butin_joueur.gd.
func _trouver(joueur: Node, id: String, rarete: String, rng: RandomNumberGenerator) -> String:
	var trouve := Butin.trouvaille(joueur, {"id": id, "rarete": rarete, "quantite": 1}, rng)
	return Butin.creer_objet(joueur, trouve["id"], trouve["rarete"], rng)


func _ids(recus: Dictionary) -> Array:
	var ids := {}
	for cle: String in recus:
		ids[cle.get_slice(":", 0)] = true
	var tries := ids.keys()
	tries.sort()
	return tries


# Les mêmes, la tendance à part : elle est tirée au sort.
func _sans_tendance(recus: Dictionary) -> Dictionary:
	var sommes := {}
	for cle: String in recus:
		var courte := ":".join(cle.split(":").slice(0, 3))
		sommes[courte] = sommes.get(courte, 0) + recus[cle]
	return sommes


func _ameliore(joueur: Node, cle: String) -> bool:
	return Butin.cote(joueur, cle) > joueur.meilleure_force(Catalogue.obtenir_objet(cle)["emplacement"])


func _tester_la_carte_de_jeu() -> void:
	print("\n-- Carte de jeu : rien ne change --")
	var joueur: Node = Joueur.new()
	for id in ["hache", "casque"]:
		var cle := Butin.cle(id, "legendaire")
		joueur.inventaire.ajouter(cle)
		joueur.equiper(Catalogue.obtenir_objet(id)["emplacement"], cle)
	_verifier(_fouilles(joueur, "casque") == {"casque": ESSAIS} and _fouilles(joueur, "epee") == {"epee": ESSAIS},
		"casque et hache légendaires portés : un casque reste un casque, une épée une épée")
	joueur.free()


# À qualité égale, la cote met devant la tendance de l'arme : les vrais dégâts le disent
# aussi, pour chaque arme et à chaque emplacement.
func _tester_la_bonne_tendance() -> void:
	print("\n-- La bonne tendance fait vraiment frapper plus fort --")
	for arme in ["epee", "arc", "baton"]:
		var joueur := _joueur("epique", {}, arme)
		var bonne := Butin.tendance_utile(joueur, "casque")
		var fautes := []
		for id in ["bouclier_rond", "casque", "collier", "epaulieres", "cape", "cuirasse", "brassards",
				"gantelets", "ceinturon", "jambieres", "bottes", "gemme", "grimoire"]:
			var autre := Butin.cle(id, "epique", 60, "endurance")
			var la_bonne := Butin.cle(id, "epique", 60, bonne)
			joueur.inventaire.ajouter(autre)
			joueur.equiper(Catalogue.obtenir_objet(id)["emplacement"], autre)
			joueur.inventaire.vider()
			if not _ameliore(joueur, la_bonne) or joueur.comparer(la_bonne)["ecarts"].get("arme", 0.0) <= 0.0:
				fautes.append(la_bonne)
			joueur.inventaire.ajouter(la_bonne)
			joueur.equiper(Catalogue.obtenir_objet(id)["emplacement"], la_bonne)
			joueur.inventaire.vider()
			if _ameliore(joueur, autre) or joueur.comparer(autre)["ecarts"].get("arme", 0.0) >= 0.0:
				fautes.append(autre)
		_verifier(bonne == {"epee": "force", "arc": "agilite", "baton": "intelligence"}[arme] and fautes.is_empty(),
			"%s : « %s » bat « endurance » partout, pas l'inverse %s" % [arme, bonne, fautes])
		joueur.free()


# Le défaut vu en jeu.
func _tester_les_brassards() -> void:
	print("\n-- Brassards légendaires portés, des brassards verts trouvés --")
	var joueur := _joueur("rare", {"brassards": "legendaire"})
	var recus := _fouilles(joueur, "brassards", "peu_commun")
	_verifier(not "brassards" in _ids(recus), "jamais d'autres brassards %s" % [_ids(recus)])
	_verifier(recus.keys().all(func(cle): return _ameliore(joueur, cle)), "chaque objet reçu est meilleur que le sien")
	_verifier(_ids(recus).size() >= 10, "tous aussi en retard : au hasard entre les autres emplacements")
	joueur.free()


func _tester_le_plus_en_retard() -> void:
	print("\n-- Le plus en retard d'abord --")
	var joueur := _joueur("epique", {"brassards": "legendaire", "bottes": "peu_commun", "cape": "rare"})
	_verifier(_sans_tendance(_fouilles(joueur, "brassards")) == {"bottes:rare:60": ESSAIS}, "bottes vertes, cape bleue, le reste épique : des bottes")
	joueur.free()


func _tester_une_place_vide() -> void:
	print("\n-- Une place vide avant tout --")
	var joueur := _joueur("epique", {"epee": "legendaire", "ceinturon": "", "bottes": "commun"})
	_verifier(_fouilles(joueur, "hache") == {"ceinturon:commun:60": ESSAIS}, "épée légendaire, rien à la ceinture : un ceinturon")
	joueur.free()
	joueur = _joueur("legendaire", {"anneau_esprit": ""})
	_verifier(_ids(_fouilles(joueur, "casque")) == ["anneau_esprit", "anneau_vie"], "un seul anneau sur deux : un anneau")
	joueur.free()


func _tester_un_objet_deja_utile() -> void:
	print("\n-- Un objet qui sert déjà n'est pas remplacé --")
	var joueur := _joueur("epique", {"brassards": "rare", "bottes": "commun"})
	_verifier(_sans_tendance(_fouilles(joueur, "brassards")) == {"brassards:epique:60": ESSAIS}, "brassards bleus portés : des brassards épiques, même si les bottes sont pires")
	joueur.free()


func _tester_les_armes() -> void:
	print("\n-- Les armes : du même style, pas toujours la même --")
	for cas in [["arc", ["arbalete", "arc"]], ["epee", ["baton", "dague", "epee", "epee_deux_mains", "hache", "lance", "marteau"]]]:
		var joueur := _joueur("legendaire", {cas[0]: "rare"}, cas[0])
		var recus := _fouilles(joueur, "casque")
		_verifier(_ids(recus) == cas[1], "%s en main, tout le reste légendaire : %s" % [cas[0], recus])
		_verifier(recus.keys().all(func(cle): return _ameliore(joueur, cle)), "et chacune est meilleure")
		_verifier(_ids(_fouilles(joueur, "hache")) == ["hache"], "une hache tirée au sort, meilleure, reste une hache")
		joueur.free()


func _tester_le_frein() -> void:
	print("\n-- Le frein sur les légendaires --")
	var joueur := _joueur("epique", {"brassards": "legendaire"})
	var chance := float(Catalogue.reglages_butin()["chance_de_monter_en_legendaire"])
	var legendaires := 0
	var brassards := 0
	var recus := {}
	for i in 4000:
		var cle := _trouver(joueur, "brassards", "commun", _rng)
		legendaires += int(cle.contains(":legendaire:"))
		brassards += int(cle.begins_with("brassards"))
		recus[cle] = recus.get(cle, 0) + 1
	_verifier(brassards == 0, "tout en épique : l'objet va là où un légendaire servirait")
	_verifier(absf(legendaires / 4000.0 - chance) < 0.02, "et devient légendaire dans %.1f %% des cas, réglage %.0f %%" % [
		legendaires / 40.0, chance * 100])
	# Question 87 : le reste devient de l'argent ou une potion, comme quand tout est légendaire.
	var equipements := recus.keys().filter(func(cle: String) -> bool: return Catalogue.obtenir_objet(cle)["emplacement"] != "")
	_verifier(equipements.all(func(cle: String) -> bool: return _ameliore(joueur, cle)),
		"tout en épique : plus aucun équipement inutile")
	var potions: int = recus.get("potion_vie", 0) + recus.get("potion_mana", 0)
	_verifier(absf(potions / float(4000 - legendaires) - 0.25) < 0.03 and recus.get(Butin.MONNAIE, 0) + potions + legendaires == 4000,
		"à la place : une potion une fois sur quatre (%d), sinon de l'argent (%d)" % [potions, recus.get(Butin.MONNAIE, 0)])
	_verifier(_fouilles(joueur, "brassards", "legendaire").keys().all(
		func(cle: String) -> bool: return cle.contains(":legendaire:") and _ameliore(joueur, cle)),
		"un légendaire tiré d'un coffre reste légendaire, à un emplacement où il sert")
	joueur.free()
	joueur = _joueur("epique", {"bottes": "rare"})
	_verifier(_sans_tendance(_fouilles(joueur, "casque")) == {"bottes:epique:60": ESSAIS}, "tant qu'un épique sert quelque part, il passe avant le légendaire")
	joueur.free()


func _tester_tout_au_maximum() -> void:
	print("\n-- Tout au maximum --")
	var joueur := _joueur("legendaire")
	var recus := _fouilles(joueur, "brassards", "peu_commun")
	_verifier(_ids(recus) == ["piece", "potion_mana", "potion_vie"], "de l'or et des potions, plus aucun objet %s" % [recus])
	_verifier(_ids(_fouilles(joueur, "epee", "legendaire")) == ["piece", "potion_mana", "potion_vie"],
		"la même chose à la place d'une épée légendaire")
	var or_seul := range(ESSAIS).map(func(_i): return Butin.trouvaille(joueur,
		{"id": "brassards", "rarete": "peu_commun", "quantite": 1}, _rng)).filter(func(t): return t["id"] == Butin.MONNAIE)
	var prevu: Array = Catalogue.reglages_butin()["tout_au_maximum"][0]["quantite"]
	_verifier(or_seul.all(func(t): return t["quantite"] >= prevu[0] and t["quantite"] <= prevu[1]),
		"la somme suit butin.json (de %d à %d cuivre)" % [prevu[0], prevu[1]])
	var potion := {"id": "potion_vie", "rarete": "commun", "quantite": 1}
	_verifier(Butin.trouvaille(joueur, potion, _rng) == potion, "une potion trouvée reste cette potion")
	joueur.free()
	joueur = _joueur("legendaire", {"bottes": "rare"})
	_verifier(_ids(_fouilles(joueur, "brassards", "peu_commun")) == ["bottes"], "un seul emplacement en rare : encore des objets, pour lui")
	joueur.free()
	# En épique, il ne lui faut plus qu'un légendaire : le reste ne servirait à rien (question 87).
	joueur = _joueur("legendaire", {"bottes": "epique"})
	recus = _fouilles(joueur, "brassards", "peu_commun")
	_verifier(_ids(recus) == ["bottes", "piece", "potion_mana", "potion_vie"] and recus.keys().all(func(cle: String) -> bool:
		return not cle.begins_with("bottes") or cle.contains(":legendaire:") and _ameliore(joueur, cle)),
		"un seul emplacement en épique : des bottes légendaires pour lui, sinon de l'or ou une potion %s" % [recus])
	joueur.free()
	joueur = _joueur("legendaire", {"brassards": ""})
	_verifier(_ids(_fouilles(joueur, "epee", "peu_commun")) == ["brassards"], "un seul emplacement vide : encore des objets, pour lui")
	joueur.free()


func _tester_le_coffre() -> void:
	print("\n-- Le coffre personnel compte --")
	var joueur := _joueur("rare")
	root.add_child(joueur)
	var coffre: Inventaire = root.get_node("Sauvegarde").coffre
	_verifier(_ids(_fouilles(joueur, "brassards")) == ["brassards"], "coffre vide : des brassards épiques")
	coffre.ajouter("brassards:legendaire:60:force")
	_verifier(not "brassards" in _ids(_fouilles(joueur, "brassards")), "brassards légendaires au coffre : plus de brassards")
	coffre.vider()
	joueur.free()


# Par butin_joueur.gd, comme en jeu : sac plein, puis place faite.
func _tester_la_fouille() -> void:
	print("\n-- Fouille d'un corps, sac plein puis vidé --")
	var joueur := _joueur("rare", {"brassards": "legendaire"})
	root.add_child(joueur)
	var fouille: Node = ButinJoueur.new()
	fouille._donnees = joueur
	fouille._joueur = Node3D.new()
	fouille._messages = VBoxContainer.new()
	fouille.add_child(fouille._joueur)
	fouille.add_child(fouille._messages)
	root.add_child(fouille)
	var corps := Corps.new()
	root.add_child(corps)
	var justes := 0
	for i in 40:
		corps.butin = {"id": "brassards", "rarete": "peu_commun", "quantite": 1}
		joueur.inventaire.ajouter("hache", int(Catalogue.reglages_butin()["cases_sac"]))
		for ligne in fouille._messages.get_children():
			ligne.free()  # un message répété garde sa ligne, avec « × 2 » : on ne lit que le neuf
		var refuse: bool = not fouille.fouiller(corps)
		var annonce: String = fouille._messages.get_child(-1).text
		joueur.inventaire.vider()
		if not refuse or not fouille.fouiller(corps):
			break
		var cle: String = joueur.inventaire.vers_dictionnaire().keys()[0]
		joueur.inventaire.vider()
		justes += int(_ameliore(joueur, cle) and annonce == "Sac plein : %s reste sur le corps" % Butin.nom(cle))
	_verifier(justes == 40, "40 corps à brassards verts : un objet meilleur, le même qu'annoncé sac plein (%d)" % justes)
	var comble := _joueur("legendaire")
	comble.inventaire.vider()
	fouille._donnees = comble
	var bourse: int = comble.inventaire.pieces
	for i in 40:
		corps.butin = {"id": "brassards", "rarete": "peu_commun", "quantite": 1}
		fouille.fouiller(corps)
	var sac: Array = comble.inventaire.vers_dictionnaire().keys()
	_verifier(comble.inventaire.pieces > bourse and not sac.is_empty() and sac.all(func(cle): return cle.begins_with("potion_")),
		"40 autres, tout au maximum : bourse + %s, au sac %s" % [Butin.texte_monnaie(comble.inventaire.pieces - bourse), sac])
	for noeud in [corps, fouille, joueur, comble]:
		noeud.free()


# --- Combien de légendaires, combien d'objets utiles ? --------------------------

func _compter() -> void:
	print("\n-- En moyenne, sur %d parties --" % PARTIES)
	var legendaires := [0, 0, 0, 0]
	var trouvailles := [0, 0, 0, 0]
	var utiles := [0, 0, 0, 0]
	var remplacees := [0, 0, 0, 0]  # de l'argent ou une potion à la place
	var gaches := 0  # pas mieux, alors qu'un épique l'aurait été quelque part
	var squelettes := Catalogue.filtrer_pnjs(func(p): return p["famille"] == "squelette")
	for partie in PARTIES:
		var rng := RandomNumberGenerator.new()
		rng.seed = 500 + partie
		var joueur: Node = Joueur.new()
		for n in range(1, ETAPES[-1] + 1):
			joueur.personnage.gagner_niveaux(1)
			var trouves := [Butin.butin_de(squelettes[rng.randi() % squelettes.size()], rng)]
			if n % 10 == 0:
				trouves.append(Butin.butin_de_coffre(rng))
			var etape: int = ETAPES.find_custom(func(e): return n <= e)
			for trouve in trouves:
				if str(Catalogue.obtenir_objet(trouve.get("id", "")).get("emplacement", "")) == "":
					continue
				var cle := _trouver(joueur, trouve["id"], trouve["rarete"], rng)
				if Catalogue.obtenir_objet(cle)["emplacement"] == "":
					remplacees[etape] += 1
					continue
				trouvailles[etape] += 1
				legendaires[etape] += int(Butin.objet_possede(cle)["rarete"] == Butin.LEGENDAIRE)
				if _ameliore(joueur, cle):
					utiles[etape] += 1
					joueur.inventaire.ajouter(cle)
					joueur.equiper(Catalogue.obtenir_objet(cle)["emplacement"], cle)
					joueur.inventaire.vider()
				elif Catalogue.lister_equipements().any(func(o): return _ameliore(joueur,
						Butin.au_niveau(joueur, o["id"], "epique"))):
					gaches += 1
		joueur.free()
	var cumul := 0
	var lignes := ["", ""]
	for i in ETAPES.size():
		cumul += legendaires[i]
		lignes[0] += " %.2f |" % (cumul / float(PARTIES))
		lignes[1] += " %.1f |" % (10.0 * utiles[i] / trouvailles[i])
	print("| | %s |" % " | ".join(ETAPES.map(func(e): return "%d ennemis" % e)))
	print("| Légendaires reçus depuis le début |%s" % lignes[0])
	print("| Trouvailles utiles sur dix, depuis l'étape d'avant |%s" % lignes[1])
	print("| Remplacées par de l'argent ou une potion | %s |" % " | ".join(remplacees.map(func(r): return "%.1f" % (r / float(PARTIES)))))
	_verifier(utiles == trouvailles, "aucun équipement trouvé n'est inutile, du premier au dernier ennemi")
	_verifier(gaches == 0, "aucune trouvaille perdue tant qu'un épique servait quelque part (%d)" % gaches)
	_verifier(utiles[2] == trouvailles[2], "du 31e au 60e ennemi : toutes utiles")
