extends SceneTree
## =============================================================================
## test_marchand_essai.gd — Les marchands de la carte d'essai : tout, selon la réputation
## =============================================================================
##   godot --headless --path . -s res://scripts/test_marchand_essai.gd

const Joueur := preload("res://scripts/joueur.gd")
const Butin := preload("res://scripts/butin.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const QUETE := "quete_squelettes"
## Un stock tiré avant les nouvelles pièces, comme dans une partie déjà commencée.
const ANCIEN := {"epee": 1, "casque:peu_commun": 2, "potion_vie": 4}
const VISITES := 100
const NIVEAU := 60

var _nb := 0
var _echecs := 0
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _lancer() -> void:
	print("=== Marchand de la carte d'essai ===")
	_rng.seed = 11
	_tester_carte_de_jeu()
	Catalogue.choisir_reglages("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	_sans_le_butin_fixe()
	_tester_reputation()
	_verifier(not Catalogue.systeme_actif("deux_qualites"), "Isaure a de nouveaux types d'armes, plus deux qualités de chacune")
	Catalogue.forcer_systeme("deux_qualites", true)  # éteint, mais gardé
	_sans_le_butin_fixe()  # les réglages viennent d'être relus
	_tester_deux_qualites()
	Catalogue.forcer_systeme("deux_qualites", false)
	_tester_carte_heritiere()
	_sans_le_butin_fixe()
	_tester_ancien_stock()
	_tester_niveau()
	_tester_prix()
	_tester_piece_ajoutee()
	await _tester_en_jeu()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# --- Outils -------------------------------------------------------------------

## Le marchand tiré au sort selon la réputation reste celui des cartes qui reprennent ces
## réglages sans le butin sans hasard (Jeanzantest) : on le vérifie ici tel quel. Celui de la
## carte d'essai, au stock fixe : test_marchand_sans_hasard.gd.
func _sans_le_butin_fixe() -> void:
	Catalogue.reglages_butin()["sans_hasard"] = {}


## Tout ce qui se vend : ni outil (la longue-vue), ni objet d'un système éteint.
## Tout ce qui s'équipe, sauf les armes du Néant : elles ne sortent que du coffre de Sauron.
func _equipements() -> Array:
	return Catalogue.filtrer_objets(func(o: Dictionary) -> bool:
		# « a_part » : jamais à vendre (Catalogue.lister_equipements).
		return str(o["emplacement"]) != "" and o["type"] != "outil" and not "neant" in o["tags"] and not "a_part" in o["tags"] \
			and Butin._existe({"objet": o["id"]})
		).map(func(o: Dictionary) -> String: return o["id"])


## Les clés de [param stock] qui s'équipent, outils à part (la longue-vue du marchand).
func _pieces(stock: Dictionary) -> Array:
	return stock.keys().filter(Butin.a_un_niveau)


## Celles qui ne sont tirées qu'en une seule qualité ("qualites_par_piece").
func _en_une_qualite(cles: Array) -> Array:
	return cles.filter(func(cle: String) -> bool:
		return not _qualites_par_piece().has(Catalogue.obtenir_objet(cle)["emplacement"]))


## Une seule de chaque quand le système est éteint, comme aujourd'hui.
func _qualites_par_piece() -> Dictionary:
	return Catalogue.reglages_marchand()["qualites_par_piece"] if Catalogue.systeme_actif("deux_qualites") else {}


## Combien de lignes le stock doit avoir pour tout l'équipement.
func _lignes_voulues() -> int:
	var par_piece: Dictionary = _qualites_par_piece()
	return _equipements().reduce(func(somme: int, id: String) -> int:
		return somme + int(par_piece.get(Catalogue.obtenir_objet(id)["emplacement"], 1)), 0)


func _sans_doublon(liste: Array) -> Array:
	var vus := {}
	for element in liste:
		vus[element] = true
	return _tries(vus.keys())


func _ids(cles: Array) -> Array:
	return cles.map(func(cle: String) -> String: return Butin.objet_possede(cle)["id"])


func _tries(liste: Array) -> Array:
	var copie := liste.duplicate()
	copie.sort()
	return copie


# Une partie enregistrée avant ce changement : le marchand n'a que ces deux champs.
func _ancienne_partie(rendues := 0) -> Joueur:
	var joueur := Joueur.new()
	_rendre(joueur, rendues)
	var donnees: Dictionary = joueur.vers_dictionnaire()
	donnees["marchand"] = {"cycle": rendues, "stock": ANCIEN.duplicate()}
	joueur.charger_dictionnaire(JSON.parse_string(JSON.stringify(donnees)))
	return joueur


# Comme le bouton « Réputation » de F1.
func _rendre(joueur: Node, fois: int) -> void:
	if fois <= 0:
		return
	var quete: EtatQuete = joueur.quetes.obtenir_quete(QUETE)
	if quete == null:
		quete = joueur.quetes.enregistrer_quete(QUETE, 10)
	quete.fois_rendue += fois


func _visiter(joueur: Node) -> Dictionary:
	joueur.marchand.renouveler_si_besoin(joueur.quetes, _rng, joueur.personnage.obtenir_niveau())
	return joueur.marchand.stock


# --- Les étapes ---------------------------------------------------------------

func _tester_carte_de_jeu() -> void:
	print("-- Carte de jeu --")
	var joueur := _ancienne_partie()
	joueur.personnage.definir_niveau(NIVEAU)
	_verifier(_visiter(joueur) == ANCIEN, "le stock enregistré reste le même")
	var nouvelles := 0
	var niveaux := 0
	for i in VISITES * 3:
		joueur.marchand.cycle = -1
		for cle: String in _visiter(joueur):
			var objet := Catalogue.obtenir_objet(cle)
			nouvelles += int(objet["systeme"] == Butin.SYSTEME_16)
			niveaux += int(int(objet.get("niveau", 1)) > 1)
	_verifier(nouvelles == 0 and niveaux == 0, "aucune des nouvelles pièces, tout au niveau 1")
	_verifier(Marchand.prix_achat("epee:rare:60") == Butin.prix("epee:rare"), "le niveau ne change pas les prix")
	joueur.free()


func _tester_reputation() -> void:
	print("-- Réputation --")
	var rangs: Array = Catalogue.lister_raretes().map(func(r: Dictionary) -> String: return r["id"])
	var paliers: Array = Catalogue.reglages_marchand()["raretes_par_reputation"]
	_verifier(paliers.size() == Catalogue.paliers_reputation().size()
		and paliers.all(func(p: Dictionary) -> bool: return p.keys().all(func(r: String) -> bool: return r in rangs)),
		"une ligne de raretés connues par palier (%d)" % paliers.size())
	var moyennes: Array = []
	var legendaires_avant := 0
	var completes := true
	for reputation in paliers.size():
		var joueur := Joueur.new()
		_rendre(joueur, reputation)
		var comptes := {}
		var total := 0.0
		var nombre := 0
		for i in VISITES:
			joueur.marchand.cycle = -1
			var stock := _visiter(joueur)
			var pieces := _pieces(stock)
			completes = completes and _sans_doublon(_ids(pieces)) == _tries(_equipements()) \
				and pieces.size() == _lignes_voulues() and stock.get("potion_vie", 0) > 0 and stock.get("potion_mana", 0) > 0
			for cle: String in _en_une_qualite(pieces):
				var rarete: String = Butin.objet_possede(cle)["rarete"]
				comptes[rarete] = int(comptes.get(rarete, 0)) + 1
				total += rangs.find(rarete)
				nombre += 1
		moyennes.append(total / nombre)
		if reputation < paliers.size() - 1:
			legendaires_avant += int(comptes.get("legendaire", 0))
		print("        %d / 10 : %s" % [reputation, ", ".join(comptes.keys().map(func(r: String) -> String:
			return "%s %d %%" % [r, roundi(100.0 * comptes[r] / nombre)]))])
		if reputation == 0:
			_verifier(comptes.get("commun", 0) > nombre * 0.9, "0 / 10 : presque tout commun")
		if reputation == paliers.size() - 1:
			_verifier(comptes.keys() == ["legendaire"], "10 / 10 : tout légendaire")
		joueur.free()
	_verifier(completes, "à chaque visite : chaque pièce (%d), en %d lignes, et les deux potions" % [_equipements().size(), _lignes_voulues()])
	_verifier(legendaires_avant == 0, "aucun légendaire avant 10 / 10")
	_verifier(range(1, moyennes.size()).all(func(i: int) -> bool: return moyennes[i] > moyennes[i - 1]),
		"chaque palier vend mieux que le précédent")


## Les raretés en vente de [param id], de la plus basse à la plus haute.
## Dans l'ordre de l'étal.
func _qualites(stock: Dictionary, id: String) -> Array:
	var rangs: Array = Catalogue.lister_raretes().map(func(r: Dictionary) -> String: return r["id"])
	return stock.keys().filter(func(cle: String) -> bool: return Butin.objet_possede(cle)["id"] == id) \
		.map(func(cle: String) -> int: return rangs.find(Butin.objet_possede(cle)["rarete"]))


## Chaque arme et chaque bouclier en deux qualités voisines, à toute réputation.
func _tester_deux_qualites() -> void:
	print("-- Deux qualités par arme et par bouclier --")
	var rangs: Array = Catalogue.lister_raretes().map(func(r: Dictionary) -> String: return r["id"])
	var paliers: Array = Catalogue.reglages_marchand()["raretes_par_reputation"]
	var doubles: Array = _equipements().filter(func(id: String) -> bool:
		return Catalogue.obtenir_objet(id)["emplacement"] in ["arme", "bouclier"])
	var fautes := []
	for reputation in paliers.size():
		var joueur := Joueur.new()
		_rendre(joueur, reputation)
		var plafond: int = paliers[reputation].keys().map(func(r: String) -> int: return rangs.find(r)).max()
		for i in VISITES:
			joueur.marchand.cycle = -1
			var stock := _visiter(joueur)
			for id: String in doubles:
				var q := _qualites(stock, id)
				if q.size() != 2 or q[1] != q[0] + 1 or q[1] > plafond:
					fautes.append("%d / 10, %s : %s" % [reputation, id, q])
		if reputation in [0, paliers.size() - 1]:
			print("        %d / 10, épée : %s" % [reputation, _qualites(joueur.marchand.stock, "epee").map(
				func(r: int) -> String: return rangs[r])])
		joueur.free()
	_verifier(doubles.size() >= 8 and fautes.is_empty(),
		"%d pièces, toujours deux qualités qui se suivent, jamais mieux que la réputation : %s" % [doubles.size(), fautes.slice(0, 5)])
	# Un nombre dans les données, rien d'autre à changer.
	var par_piece: Dictionary = Catalogue.reglages_marchand()["qualites_par_piece"]
	var joueur := Joueur.new()
	for nombre in [1, 3]:
		par_piece["arme"] = nombre
		joueur.marchand.cycle = -1
		var vues := _qualites(_visiter(joueur), "epee").size()
		_verifier(vues == mini(nombre, 2), "réglage à %d : %d qualité(s) d'épée au début (il n'y en a que deux de permises)" % [nombre, vues])
	joueur.free()
	Catalogue.recharger()


func _tester_carte_heritiere() -> void:
	print("-- Une carte qui reprend les réglages de la carte d'essai --")
	CarteHeritiere.preparer()
	var joueur := Joueur.new()
	_rendre(joueur, 10)
	var pieces := _pieces(_visiter(joueur))
	var ids_vus := {}
	var couleurs_vues := {}
	for cle: String in pieces:
		var objet := Butin.objet_possede(cle)
		ids_vus[objet["id"]] = true
		couleurs_vues["%s %s" % [objet["id"], objet["rarete"]]] = true
	# Sans hasard, une couleur ouverte reste en vente : plusieurs lignes par pièce, jamais deux de la même couleur.
	_verifier((pieces.size() == _equipements().size() or GainsFixes.actif()) and _tries(ids_vus.keys()) == _tries(_equipements())
		and pieces.size() == couleurs_vues.size(), "chaque pièce est en vente, une seule fois par couleur : %d lignes pour %d pièces" % [pieces.size(), ids_vus.size()])
	joueur.free()
	CarteHeritiere.ranger()


func _tester_ancien_stock() -> void:
	print("-- Partie déjà commencée --")
	# Le cas vu en jeu : 15 quêtes rendues, niveau 60, stock d'avant.
	var joueur := _ancienne_partie(15)
	joueur.personnage.definir_niveau(NIVEAU)
	var nouveau: Dictionary = _visiter(joueur).duplicate()
	_verifier(_pieces(nouveau).size() == _lignes_voulues() and _en_une_qualite(_pieces(nouveau)).all(func(cle: String) -> bool:
		return cle.contains(":legendaire:%d:" % NIVEAU)), "réputation 10 / 10, niveau 60 : tout est refait, légendaire et au niveau 60")
	joueur.marchand.stock[_pieces(nouveau)[0]] = 0  # acheté
	nouveau = joueur.marchand.stock.duplicate()
	_verifier(_visiter(joueur) == nouveau, "une seule fois : la visite d'après garde le stock, ce qui est acheté reste épuisé")
	var relu := Joueur.new()
	relu.charger_dictionnaire(JSON.parse_string(JSON.stringify(joueur.vers_dictionnaire())))
	_verifier(_visiter(relu) == nouveau, "partie rechargée : le même stock aussi")
	joueur.free()
	relu.free()
	# Chaque palier gagné refait le stock, sans rien d'autre à faire.
	joueur = _ancienne_partie(3)
	var avant: Dictionary = _visiter(joueur).duplicate()
	_rendre(joueur, 1)
	_verifier(_visiter(joueur) != avant, "un palier gagné : le stock change")
	joueur.free()


func _tester_niveau() -> void:
	print("-- Niveau --")
	var joueur := _ancienne_partie(4)
	joueur.personnage.definir_niveau(12)
	var avant: Array = _pieces(_visiter(joueur)).duplicate()
	joueur.personnage.definir_niveau(20)
	var apres: Array = _pieces(_visiter(joueur))
	_verifier(avant.all(func(cle: String) -> bool: return Catalogue.obtenir_objet(cle)["niveau"] == 12)
		and apres == avant.map(func(cle: String) -> String: return cle.replace(":12", ":20")),
		"niveau 12 puis 20 sans rendre de quête : les mêmes pièces, à son niveau")
	joueur.free()


func _tester_prix() -> void:
	print("-- Prix --")
	var fautes := []
	for id: String in _equipements():
		var precedent := 0
		for rarete in Catalogue.lister_raretes():
			var cle := Butin.cle(id, rarete["id"], NIVEAU)
			var prix := Marchand.prix_achat(cle)
			if prix <= precedent or prix <= Marchand.prix_achat(Butin.cle(id, rarete["id"], 30)) \
					or Marchand.prix_rachat(cle) >= prix:
				fautes.append(cle)
			precedent = prix
	_verifier(fautes.is_empty(), "plus cher si plus rare ou de plus haut niveau, jamais revendu avec un gain : %s" % [fautes])
	_verifier(Marchand.prix_achat("epee") == Butin.prix("epee"), "au niveau 1, le prix d'avant")


## Une pièce de plus dans objets.json : ni la liste des marchands ni celle de Maëlle
## ne sont à changer.
func _tester_piece_ajoutee() -> void:
	print("-- Une pièce ajoutée plus tard --")
	var objets: Array = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/objets.json"))
	var diademe: Dictionary = objets.filter(func(o: Dictionary) -> bool: return o["id"] == "casque")[0].duplicate(true)
	diademe["id"] = "diademe"
	var chemin := "user://objets.json"
	FileAccess.open(chemin, FileAccess.WRITE).store_string(JSON.stringify(objets + [diademe]))
	Catalogue.chemin_objets = chemin
	Catalogue.recharger()
	var joueur := Joueur.new()
	_verifier("diademe" in _ids(_visiter(joueur).keys()), "un marchand la vend")
	_verifier("diademe:legendaire" in joueur.quetes.objets_au_choix(QUETE), "Maëlle la propose")
	var dans_un_coffre := false
	for i in 1000:
		dans_un_coffre = dans_un_coffre or Butin.butin_de_coffre(_rng)["id"] == "diademe"
	_verifier(dans_un_coffre, "les coffres en donnent")
	joueur.free()
	Catalogue.chemin_objets = Catalogue.CHEMIN_OBJETS
	Catalogue.recharger()
	DirAccess.remove_absolute(chemin)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _tester_en_jeu() -> void:
	print("-- En jeu --")
	root.size = Vector2i(1280, 720)
	var scene: Node = load("res://scenes/essai.tscn").instantiate()
	root.add_child(scene)
	await _images(20)
	var donnees := root.get_node("Joueur")
	var boutique: CanvasLayer = scene.get_node("Boutique")
	_rendre(donnees, 15)
	donnees.personnage.definir_niveau(NIVEAU)
	donnees.marchand.charger_dictionnaire({"cycle": donnees.quetes.total_rendues(), "stock": ANCIEN})
	# Le stock est partagé entre les trois marchands (test_trois_marchands.gd).
	var textes := {}
	for id_pnj: String in ["pnj_marchand", "pnj_marchand_armures", "pnj_marchande_armes"]:
		var pnj: Node3D = get_nodes_in_group("pnj_amicaux").filter(
			func(n: Node) -> bool: return n.id_pnj == id_pnj)[0]
		scene.get_node("Player").global_position = pnj.global_position + (
			Vector3(-2.5, 0.5, 0.0) if id_pnj == "pnj_marchand" else Vector3(0.0, 0.5, 2.6))
		await _images(10)
		boutique.ouvrir(pnj)
		await _images(3)
		var lignes: Array = boutique.rayon.boutons
		print("        ", lignes.slice(0, 3).map(func(l: Button) -> String: return l.text))
		_verifier(not lignes.is_empty() and root.get_visible_rect().encloses(boutique.panneau.get_global_rect()),
			"%s : la fenêtre tient dans l'écran" % id_pnj)
		for ligne: Button in lignes:
			textes[ligne.get_meta("cle")] = ligne.text
	# En jeu, la carte d'essai relue : sans hasard, à 10 / 10 tout est violet, ou bleu là où cela se gagne, et rien
	# n'est légendaire (test_marchand_sans_hasard.gd).
	var couleurs := [":rare:60:", ":epique:60:", ":peu_commun:60:"] if GainsFixes.actif() else [":legendaire:60:"]
	var par_couleur := couleurs.map(func(couleur: String) -> int:
		return textes.keys().filter(func(cle: String) -> bool: return cle.contains(couleur)).size())
	var total: int = par_couleur.reduce(func(somme: int, n: int) -> int: return somme + n, 0)
	# Sans hasard, chaque pièce est en vente en bleu, avec le vert d'avant, et le violet là où il ne se gagne pas.
	_verifier((par_couleur[0] if GainsFixes.actif() else total) == _equipements().size() and not 0 in par_couleur and "potion_vie" in textes
		and not (GainsFixes.actif() and textes.keys().any(func(cle: String) -> bool: return cle.contains(":legendaire:"))),
		"à eux trois : %d pièces %s %s, et les potions" % [_equipements().size(), couleurs, par_couleur])

	var fautes := []
	var mots := {"degats": "Dégâts +%d", "armure": "Armure %d", "pv_max": "PV maximum +%d", "mana_max": "Mana maximum +%d"}
	for cle: String in textes:
		var objet := Catalogue.obtenir_objet(cle)
		for champ in mots:
			var valeur := int(objet.get(champ, 0))
			if textes[cle].contains(mots[champ] % valeur) != (valeur > 0):
				fautes.append("%s, %s" % [cle, champ])
	_verifier(fautes.is_empty(), "chaque ligne dit ce que la pièce apporte, et rien d'autre : %s" % [fautes])
	var potion: String = textes["potion_vie"]
	_verifier(potion.contains("Rend "), "potion : « %s »" % potion)
	scene.free()
