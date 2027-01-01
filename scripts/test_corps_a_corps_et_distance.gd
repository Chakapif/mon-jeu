extends SceneTree
## =============================================================================
## test_corps_a_corps_et_distance.gd — Une arme trouvée sur deux est au corps à corps
## =============================================================================
##   godot --headless --path . -s res://scripts/test_corps_a_corps_et_distance.gd
## Sur chaque carte qui a les styles. Au corps à corps : épée, hache et dague. À distance :
## arc, arbalète et bâton. Autant d'épées que de haches, autant d'arcs que d'arbalètes, autant
## de bâtons que des deux. Chaque classe garde son tiers (test_butin_trois_parts.gd) : les
## coiffes et les mains gauches compensent. Les listes d'abord, puis de vrais tirages.

const Butin := preload("res://scripts/butin.gd")
const Tenues := preload("res://scripts/tenues.gd")
const Cartes := preload("res://scripts/cartes.gd")
const TIRAGES := 20000
const ECART_MAX := 2.0  # en points, sur de vrais tirages
const CORPS_A_CORPS := ["epee", "hache", "dague"]
const A_DISTANCE := ["arc", "arbalete", "baton"]
const CLASSES := {
	"chevalier": ["epee", "hache", "dague", "casque", "ecu", "bouclier_rond", "cuirasse"],
	"elfe": ["arc", "arbalete", "couronne_elfe", "anneau_elfique", "cape_elfe"],
	"magicien": ["baton", "chapeau_magicien", "livre_magicien", "robe_magicien"],
}

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print("  [%s] %s" % ["OK" if condition else "ECHEC", texte])
	_echecs += 0 if condition else 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	var essayees := []
	for carte: String in Cartes.CARTES:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		if not Styles.actif():
			_verifier(Butin.lignes("legendaires").is_empty() and Butin.lignes("boss").is_empty(), "%s : rien ne change" % carte)
			continue
		essayees.append(carte)
		print("\n-- %s : les listes --" % carte)
		_les_listes()
		print("\n-- %s : %d tirages de chaque sorte --" % [carte, TIRAGES])
		await _les_tirages()
	_verifier("jeanzantest" in essayees, "cartes essayées : %s" % [essayees])
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# --- Les listes de la carte ---

func _les_listes() -> void:
	_controler_les_poids("les ennemis", _poids(Butin.lignes("armures")))
	_controler_les_poids("les boss", _poids(Butin.lignes("boss")))
	_controler_les_poids("Gaspard", _poids(Catalogue.reglages_marchand()["stock"]))
	_controler_les_poids("une tenue et ce qui vient avec", _poids_des_tenues())
	if Catalogue.systeme_actif("coffres"):
		_controler_les_poids("l'orange des coffres", _poids(Butin.lignes(Catalogue.reglages_coffres()["liste_legendaire"])))
	var de_luthien: Array = Styles.reglages()["maelle"]["armes"]
	_verifier(_compter(de_luthien, CORPS_A_CORPS) * 2 == de_luthien.size() and _compter(de_luthien, A_DISTANCE) * 2 == de_luthien.size(),
		"l'arme offerte après une vague : une sur deux au corps à corps %s" % [de_luthien])


func _controler_les_poids(nom: String, poids: Dictionary) -> void:
	var de := func(ids: Array) -> float: return ids.reduce(func(total: float, id: String) -> float: return total + poids.get(id, 0.0), 0.0)
	var pareil := func(un: Array, autre: Array) -> bool: return is_equal_approx(de.call(un), de.call(autre))
	_verifier(de.call(CORPS_A_CORPS) > 0.0 and pareil.call(CORPS_A_CORPS, A_DISTANCE),
		"%s : %s au corps à corps, %s à distance" % [nom, de.call(CORPS_A_CORPS), de.call(A_DISTANCE)])
	_verifier(pareil.call(["epee"], ["hache"]) and (not poids.has("dague") or pareil.call(["epee"], ["dague"])), "%s : autant d'épées que de haches" % nom)
	_verifier(pareil.call(["arc"], ["arbalete"]) and pareil.call(["baton"], ["arc", "arbalete"]), "%s : autant d'arcs que d'arbalètes, autant de bâtons que des deux" % nom)
	_verifier(pareil.call(CLASSES["chevalier"], CLASSES["elfe"]) and pareil.call(CLASSES["elfe"], CLASSES["magicien"]),
		"%s : un tiers par classe (%s, %s, %s)" % ([nom] + CLASSES.values().map(de)))


func _poids(lignes: Array) -> Dictionary:
	var poids := {}
	for ligne: Dictionary in lignes:
		poids[ligne["objet"]] = float(poids.get(ligne["objet"], 0.0)) + float(ligne["poids"])
	return poids


# Trois tenues à chances égales, et un seul objet avec chacune.
func _poids_des_tenues() -> Dictionary:
	var poids := {}
	for tenue: String in Styles.reglages()["tenues"]:
		poids[tenue] = 1.0
		var avec := _poids(Styles.reglages().get("avec_la_tenue", {}).get(Styles.style_de_la_tenue(tenue), []))
		for id: String in avec:
			poids[id] = avec[id] / avec.values().reduce(func(total: float, un: float) -> float: return total + un, 0.0)
	return poids


# --- De vrais tirages ---

func _les_tirages() -> void:
	var joueur := root.get_node("Joueur")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for niveau: int in [7, 15]:
		_controler("les corps, au niveau %d" % niveau, await _sur_des_corps(joueur, niveau))
	var trouves := []
	for i in TIRAGES:
		trouves.append(Butin.du_boss({}, rng)["id"])
	_controler("les boss", trouves)
	if Catalogue.systeme_actif("coffres"):
		_controler("les coffres", _dans_les_coffres(joueur, rng))
	trouves = []
	var gaspard := Marchand.new()
	for i in TIRAGES:
		gaspard.cycle = -1
		gaspard.renouveler_si_besoin(joueur.quetes, rng)
		trouves.append_array(gaspard.stock.keys().map(func(cle: String) -> String: return Butin.objet_possede(cle)["id"]))
	_controler("Gaspard", trouves)
	joueur.personnage.definir_niveau(1)
	joueur.tenue_trouvee = false


# Tout ce que laisse un ennemi, tenue comprise.
func _sur_des_corps(joueur: Node, niveau: int) -> Array:
	joueur.personnage.definir_niveau(niveau)
	joueur.tenue_trouvee = true
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	root.add_child(ennemi)
	ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	ennemi.tirage.seed = niveau
	await process_frame
	var trouves := []
	for i in TIRAGES:
		ennemi.butin = {}
		ennemi._laisser_butin()
		if not ennemi.butin.is_empty():
			trouves.append_array([ennemi.butin["id"]] + ennemi.butin.get("avec", []))
	ennemi.free()
	return trouves


func _dans_les_coffres(joueur: Node, rng: RandomNumberGenerator) -> Array:
	var trouves := []
	for i in TIRAGES * 3:
		var butin := Tenues.ailleurs(joueur, rng, "coffre")
		if butin.is_empty():
			butin = Butin.butin_de_coffre(rng)
		trouves.append_array([butin["id"]] + butin.get("avec", []))
	return trouves


func _controler(nom: String, trouves: Array) -> void:
	var proches := _compter(trouves, CORPS_A_CORPS)
	var armes := proches + _compter(trouves, A_DISTANCE)
	var part := proches * 100.0 / maxi(armes, 1)
	_verifier(armes > 0 and absf(part - 50.0) <= ECART_MAX, "%s : %.1f %% au corps à corps, %.1f %% à distance, sur %d armes" % [nom, part, 100.0 - part, armes])


func _compter(ids: Array, parmi: Array) -> int:
	return ids.filter(func(id: String) -> bool: return id in parmi).size()
