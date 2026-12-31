extends SceneTree
## =============================================================================
## test_butin_caracteristiques.gd — Les tendances des objets trouvés, et la référence
## =============================================================================
##   godot --headless --path . -s res://scripts/test_butin_caracteristiques.gd
## Système « caracteristiques », que le test allume. Le mélange du butin et des
## boutiques, un emplacement jamais bloqué par la mauvaise tendance, la récompense de
## Maëlle, puis le héros pour lequel les ennemis et l'examen du boss final sont réglés.

const Butin := preload("res://scripts/butin.gd")
const ButinJoueur := preload("res://scripts/butin_joueur.gd")
const Joueur := preload("res://scripts/joueur.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const Regle := preload("res://scripts/regle_degats.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")

const SEIZE := ["epee", "bouclier_rond", "casque", "collier", "epaulieres", "cape", "cuirasse", "brassards",
	"gantelets", "ceinturon", "jambieres", "bottes", "anneau_vie", "anneau_esprit", "gemme", "grimoire"]
const TIRAGES := 3000
const NIVEAUX := [1, 25, 60]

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


## Garde les lignes du journal au lieu de les écrire.
class JournalEssai extends Node:
	var lignes := PackedStringArray()

	func info(categorie: String, message: String) -> void:
		lignes.append("[%s] %s" % [categorie, message])


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	_rng.seed = 12
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("caracteristiques", false)
	var avant := _tester_eteint()
	Catalogue.forcer_systeme("caracteristiques", true)
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])
	_tester_le_melange()
	_tester_la_qualite()
	_tester_un_emplacement_bloque()
	_tester_la_boutique()
	_tester_maelle()
	_tester_la_reference(avant)
	_tester_le_journal()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


## Un joueur qui porte tout en [param rarete], de la tendance [param tendance], sauf
## [param sauf] ({objet: clé}, "" : rien).
func _joueur(rarete: String, niveau := 60, tendance := "force", arme := "epee", sauf := {}) -> Joueur:
	var joueur := Joueur.new()
	joueur.personnage.definir_niveau(niveau)
	joueur.inventaire.vider()
	for place: String in Equipement.emplacements():
		joueur.personnage.equipement.retirer_objet(place)
	for id: String in SEIZE:
		var vraie := arme if id == "epee" else id
		var cle: String = sauf.get(id, Butin.cle(vraie, rarete, niveau, tendance) if rarete != "" else "")
		if cle != "":
			joueur.inventaire.ajouter(cle)
			joueur.equiper(Catalogue.obtenir_objet(vraie)["emplacement"], cle)
	return joueur


func _tendance(cle: String) -> String:
	return Butin.objet_possede(cle).get("tendance", "")


# Ce que donnent [param combien] objets créés : {tendance: combien}.
func _tendances(joueur: Joueur, id: String, rarete: String, combien := TIRAGES) -> Dictionary:
	var comptes := {}
	for i in combien:
		var tendance := _tendance(Butin.creer_objet(joueur, id, rarete, _rng))
		comptes[tendance] = comptes.get(tendance, 0) + 1
	return comptes


func _tester_eteint() -> Dictionary:
	print("\n-- Éteint --")
	var joueur := _joueur("rare", 25, "")
	_verifier(_tendances(joueur, "casque", "epique", 50) == {"": 50} and Butin.au_niveau(joueur, "casque", "epique") == "casque:epique:25",
		"éteint : aucune tendance")
	var tirage := RandomNumberGenerator.new()
	tirage.seed = 5
	var temoin := RandomNumberGenerator.new()
	temoin.seed = 5
	Butin.creer_objet(joueur, "casque", "epique", tirage)
	_verifier(tirage.randi() == temoin.randi(), "éteint : pas un tirage de plus")
	joueur.free()
	var avant := {}
	for rarete: Dictionary in Catalogue.lister_raretes():
		for niveau: int in NIVEAUX:
			avant["%s:%d" % [rarete["id"], niveau]] = Regle.vie(4.0, niveau, rarete["id"])
	avant["cethiel"] = _boss()
	avant["examen"] = _examen()
	return avant


func _tester_le_melange() -> void:
	print("\n-- Un mélange --")
	for cas: Array in [["epee", "force"], ["arc", "agilite"], ["baton", "intelligence"]]:
		var joueur := _joueur("commun", 10, "", cas[0])
		var comptes := _tendances(joueur, "casque", "rare")
		var part := float(comptes.get(cas[1], 0)) / TIRAGES
		_verifier(comptes.size() == 6 and absf(part - (0.75 + 0.25 / 6.0)) < 0.03,
			"%s en main : %s pour %.0f %% des casques, les cinq autres se partagent le reste" % [cas[0], cas[1], part * 100.0])
		joueur.free()
	var joueur := _joueur("commun", 10, "", "arc")
	var armes := _tendances(joueur, "hache", "rare")
	_verifier(armes.keys().all(func(t: String) -> bool: return t in ["force", "critique", "hate"]) and armes.size() == 3
		and absf(float(armes["force"]) / TIRAGES - (0.75 + 0.25 / 3.0)) < 0.03, "une hache, arc en main : la force, sinon critique ou hâte %s" % armes)
	_verifier(_tendances(_garder(joueur), "bottes", "commun", 50).has(""), "un objet commun n'en a pas")
	_verifier(Butin.creer_objet(joueur, "potion_vie") == "potion_vie" and Butin.creer_objet(joueur, "hache_bucheron") == "hache_bucheron",
		"ni une potion, ni un outil")
	joueur.free()


# Rien aux pieds : un objet commun lui sert tel quel.
func _garder(joueur: Joueur) -> Joueur:
	joueur.personnage.equipement.retirer_objet("pieds")
	return joueur


func _tester_la_qualite() -> void:
	print("\n-- La mauvaise tendance ne coûte pas une qualité --")
	var joueur := _joueur("epique", 60, "force", "epee", {"casque": "casque:epique:60:intelligence"})
	var recus := {}
	for i in 400:
		recus[Butin.creer_objet(joueur, "casque", "rare", _rng)] = true
	_verifier(recus.keys() == ["casque:epique:60:force"], "casque épique d'intelligence porté : un épique de force, jamais un légendaire pour rien %s" % [recus.keys()])
	joueur.free()
	joueur = _joueur("rare", 60)
	_verifier(range(400).all(func(_i: int) -> bool:
		var cle := Butin.creer_objet(joueur, "casque", "commun", _rng)
		return cle.begins_with("casque:epique:60:") and Butin.cote(joueur, cle) > joueur.meilleure_force("casque")),
		"rare porté, commun trouvé : toujours un épique, meilleur que le sien")
	joueur.free()


func _tester_un_emplacement_bloque() -> void:
	print("\n-- Au maximum : légendaire, niveau 60 et la bonne tendance --")
	var joueur := _joueur("legendaire", 60, "force", "epee", {"brassards": "brassards:legendaire:60:intelligence"})
	var trouve := {"id": "casque", "rarete": "legendaire", "quantite": 1}
	var recus := {}
	for i in 200:
		var utile := Butin.trouvaille(joueur, trouve, _rng)
		recus[Butin.creer_objet(joueur, utile["id"], utile["rarete"], _rng)] = true
	_verifier(recus.keys() == ["brassards:legendaire:60:force"], "brassards d'intelligence à l'épée : on trouve encore ceux de force %s" % [recus.keys()])
	joueur.inventaire.ajouter("brassards:legendaire:60:force")
	joueur.equiper("poignets", "brassards:legendaire:60:force")
	_verifier(range(100).all(func(_i: int) -> bool: return Butin.trouvaille(joueur, trouve, _rng)["id"] in ["piece", "potion_vie", "potion_mana"]),
		"tout au maximum : de l'or et des potions")
	joueur.inventaire.ajouter("arc:legendaire:60:agilite")
	joueur.equiper("arme", "arc:legendaire:60:agilite")
	_verifier(range(100).all(func(_i: int) -> bool: return Butin.trouvaille(joueur, trouve, _rng)["id"] in SEIZE),
		"il passe à l'arc : ses pièces de force peuvent être remplacées")
	joueur.free()


func _tester_la_boutique() -> void:
	print("\n-- La boutique --")
	# Le marchand tiré au sort (celui des cartes sans le butin sans hasard) ; le stock fixe de
	# la carte d'essai, avec sa tendance utile : test_marchand_sans_hasard.gd.
	var sans_hasard: Dictionary = Catalogue.reglages_butin().get("sans_hasard", {})
	Catalogue.reglages_butin()["sans_hasard"] = {}
	var quetes := GestionnaireQuetes.new()
	var comptes := {}
	var sans := 0
	var tire: Dictionary = {}
	for i in 4000:  # environ 3500 objets : le hasard seul ne s'écarte pas de 2,5 points
		var etal := Marchand.new()
		etal.renouveler_si_besoin(quetes, _rng, 20, "arc:rare:20:agilite")
		tire = etal.stock.duplicate()
		for cle: String in etal.stock:
			var objet := Catalogue.obtenir_objet(cle)
			if objet["emplacement"] in ["", "arme"] or objet["rarete"] == "commun":
				continue
			sans += int(_tendance(cle) == "")
			comptes[_tendance(cle)] = comptes.get(_tendance(cle), 0) + int(etal.stock[cle])
		etal.renouveler_si_besoin(quetes, _rng, 21, "epee")
		if i == 0:
			_verifier(etal.stock.keys() == tire.keys().map(func(cle: String) -> String: return cle.replace(":20", ":21")),
				"un niveau de plus, une autre arme : les mêmes articles, à son niveau")
	var total: int = comptes.values().reduce(func(a: int, b: int) -> int: return a + b)
	_verifier(sans == 0 and comptes.size() == 6 and absf(float(comptes["agilite"]) / total - 0.792) < 0.025,
		"arc en main : l'étal penche vers l'agilité (%.1f %%), les autres y sont aussi %s" % [100.0 * comptes["agilite"] / total, comptes])
	_verifier(Marchand.prix_achat("casque:rare:20:hate") == Marchand.prix_achat("casque:rare:20"), "la tendance ne change pas le prix")
	Catalogue.reglages_butin()["sans_hasard"] = sans_hasard


func _tester_maelle() -> void:
	print("\n-- La récompense de Maëlle --")
	var joueur := _joueur("commun", 12, "", "baton")
	joueur.quetes.accepter("quete_squelettes")
	for i in 200:
		joueur.quetes.noter_mort("squelette")
	var au_choix: Array[String] = joueur.quetes.objets_au_choix("quete_squelettes")
	var montres := au_choix.map(func(cle: String) -> String:
		var objet := Butin.objet_possede(cle)
		return Butin.au_niveau(joueur, objet["id"], objet["rarete"]))
	_verifier(montres.size() >= 16 and montres.all(func(cle: String) -> bool:
		var est_une_arme: bool = Catalogue.obtenir_objet(cle)["emplacement"] == "arme"
		return _tendance(cle) == (Caracteristiques.de_l_arme(cle) if est_une_arme else "intelligence")),
		"bâton en main : tout est d'intelligence, chaque arme garde la sienne")
	_verifier(joueur.quetes.rendre("quete_squelettes", joueur.personnage, joueur.inventaire, "casque:legendaire:12:intelligence")
		and joueur.inventaire.possede("casque:legendaire:12:intelligence"), "l'objet choisi est donné, avec sa tendance")
	joueur.free()


func _boss() -> int:
	root.get_node("Joueur").personnage.definir_niveau(60)
	return VieSelonNiveau.vie_pour(root.get_node("Joueur"), VieSelonNiveau.reglage("cethiel_duree_s"), "rare")


func _examen() -> float:
	root.get_node("Joueur").personnage.definir_niveau(60)
	return ExamenDegats.degats_parfaits(root.get_node("Joueur").personnage, 10.0, ReglagesBossFinal.SORCIER)


func _tester_la_reference(avant: Dictionary) -> void:
	print("\n-- Le héros de référence : seize pièces --")
	for rarete: Dictionary in Catalogue.lister_raretes():
		var ecarts: Array = []
		var juste := true
		for niveau: int in NIVEAUX:
			var heros := _joueur(rarete["id"], niveau)
			var reference := Regle.facteur_du_niveau(niveau) + Regle.arme_de_reference(rarete["id"], niveau) / Regle.reglage("budget_par_seconde")
			juste = juste and is_equal_approx(reference, heros.personnage.bilan()["arme"])
			heros.free()
			ecarts.append(Regle.vie(4.0, niveau, rarete["id"]) / avant["%s:%d" % [rarete["id"], niveau]] - 1.0)
		_verifier(juste, "%s : la référence est un vrai équipement complet" % rarete["id"])
		_verifier(ecarts.all(func(e: float) -> bool: return absf(e) < 0.03), "%s : la vie d'un ennemi réglé pour lui bouge à peine %s" % [
			rarete["id"], ecarts.map(func(e: float) -> String: return "%+.1f %%" % (e * 100.0))])
	var cethiel := _boss()
	var examen := _examen()
	_verifier(cethiel > 10000 and absf(float(cethiel) / avant["cethiel"] - 1.0) < 0.15, "Cethiel au niveau 60 : %d de vie, %d avant" % [cethiel, avant["cethiel"]])
	_verifier(absf(examen / avant["examen"] - 1.0) < 0.15, "l'examen du dernier combat : %d en 10 s, %d avant" % [examen, avant["examen"]])
	var debut := Time.get_ticks_usec()
	for i in 100:
		Regle.vie(4.0, 60, "peu_commun")
	print("        la vie d'un ennemi se calcule en %.2f ms" % ((Time.get_ticks_usec() - debut) / 100000.0))


# Par butin_joueur.gd, comme en jeu.
func _tester_le_journal() -> void:
	print("\n-- Le journal de partie --")
	var joueur := _joueur("commun", 10, "")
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
	var debug := root.get_node("Debug")
	var vrai: Node = debug.module("log")
	var journal := JournalEssai.new()
	debug._modules["log"] = journal
	for i in 60:
		corps.butin = {"id": "casque", "rarete": "rare", "quantite": 1}
		fouille.fouiller(corps)
		joueur.inventaire.vider()
	joueur.inventaire.ajouter("casque:rare:10:critique")
	joueur.equiper("casque", "casque:rare:10:critique")
	debug._modules["log"] = vrai
	var trouves := Array(journal.lignes).filter(func(l: String) -> bool: return l.begins_with("[butin] ramassé"))
	_verifier(trouves.any(func(l: String) -> bool: return l.ends_with("tendance : force (arme en main)"))
		and trouves.any(func(l: String) -> bool: return l.ends_with("(au hasard)") and not l.contains("tendance : force")), "« %s »" % trouves[0])
	var stats := Array(journal.lignes).filter(func(l: String) -> bool: return l.begins_with("[stats] "))
	_verifier(stats.size() == 1 and stats[0].begins_with("[stats] force 1900, agilité 1900") and stats[0].contains("critique 0,"), "« %s »" % [stats])
	for noeud: Node in [corps, fouille, joueur, journal]:
		noeud.free()
