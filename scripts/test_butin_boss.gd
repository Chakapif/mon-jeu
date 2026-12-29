extends SceneTree
## =============================================================================
## test_butin_boss.gd — Ce que laissent Cethiel et le dragon vert sur Jeanzantest
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_butin_boss.gd
## Un tiers chevalier, un tiers elfe, un tiers magicien, et un objet orange une fois sur
## dix, sur de vrais corps. Toujours un seul objet, et les autres cartes ne changent pas.

const Butin := preload("res://scripts/butin.gd")
const Cartes := preload("res://scripts/cartes.gd")
const REGLAGES_DU_DRAGON := "res://scripts/bdd/data/dragon_combat.json"
const CLASSES := {
	"epee": "chevalier", "hache": "chevalier", "dague": "chevalier", "casque": "chevalier", "ecu": "chevalier", "bouclier_rond": "chevalier", "cuirasse": "chevalier",
	"arc": "elfe", "arbalete": "elfe", "couronne_elfe": "elfe", "anneau_elfique": "elfe", "cape_elfe": "elfe",
	"baton": "mage", "chapeau_magicien": "mage", "livre_magicien": "mage", "robe_magicien": "mage",
}

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print("  [%s] %s" % ["OK" if condition else "ECHEC", texte])
	_echecs += 0 if condition else 1


func _lancer() -> void:
	_les_autres_cartes()
	var carte: Node = load(Cartes.CARTES["jeanzantest"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	for i in 30:
		await process_frame
	root.get_node("Sauvegarde").actif = false  # des milliers de victoires, rien à garder
	_controler("Cethiel", await _de_cethiel(carte.get_node("Essais/BossDragon/BossDragon"), 3000), 3.0)
	var dragon: Node = load("res://scenes/essais/dragon_volant.tscn").instantiate()
	carte.add_child(dragon)
	for i in 3:
		await process_frame
	_controler("Le dragon vert", await _du_dragon(dragon.get_node("Combat"), 1500), 4.0)
	_les_oranges()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Au même hasard, chacun laisse exactement ce que disent ses propres données.
func _les_autres_cartes() -> void:
	print("\n-- La carte du jeu et la carte d'essai --")
	for couches: String in ["", "essai"]:
		Catalogue.choisir_reglages(couches)
		var differents := 0
		for gains: Dictionary in [Catalogue.obtenir_pnj("dragon_boss")["boss"]["butin"], _reglages_du_dragon()["butin"]]:
			var un := RandomNumberGenerator.new()
			var autre := RandomNumberGenerator.new()
			un.seed = 4
			autre.seed = 4
			for i in 500:
				differents += int(Butin.du_boss(gains, un) != Butin.tirer(gains["objets"], autre, gains["raretes"].duplicate()))
		_verifier(differents == 0, "réglages « %s » : le même butin qu'avant (%d différents sur 1000)" % [couches, differents])


func _reglages_du_dragon() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(REGLAGES_DU_DRAGON))


func _de_cethiel(boss: Node, fois: int) -> Array:
	var trouves := []
	boss.tirage.seed = 6
	for i in fois:
		boss._laisser_butin()
		trouves.append(boss.butin.duplicate())
		boss.prendre_butin()
		if i % 50 == 49:
			await process_frame
	return trouves


func _du_dragon(combat: Node, fois: int) -> Array:
	var trouves := []
	combat.set_physics_process(false)
	combat.tirage.seed = 8
	for i in fois:
		combat._s_ecraser()
		trouves.append(combat.cible.butin.duplicate())
		combat.cible.butin_pris.disconnect(combat._sur_fouille)
		combat.cible.prendre_butin()
		if i % 25 == 24:
			await process_frame
	return trouves


func _controler(nom: String, trouves: Array, marge: float) -> void:
	print("\n-- %s, %d corps --" % [nom, trouves.size()])
	_verifier(trouves.all(func(b: Dictionary) -> bool: return int(b.get("quantite", 0)) == 1 and CLASSES.has(b["id"]) and not b.has("avec")),
		"toujours un seul objet, et il s'équipe")
	var classes := _parts(trouves.map(func(b: Dictionary) -> String: return CLASSES.get(b.get("id", ""), "rien")))
	_verifier(classes.size() == 3 and classes.values().all(func(p: float) -> bool: return absf(p - 100.0 / 3.0) < marge), "un tiers pour chaque classe %s" % [classes])
	var couleurs := _parts(trouves.map(func(b: Dictionary) -> String: return b.get("rarete", "")))
	_verifier(couleurs.size() == 3 and absf(couleurs.get("rare", 0.0) - 67.5) < marge and absf(couleurs.get("epique", 0.0) - 22.5) < marge
		and absf(couleurs.get("legendaire", 0.0) - 10.0) < 2.5, "orange une fois sur dix, et trois bleus pour un violet %s" % [couleurs])
	var places := _parts(trouves.map(func(b: Dictionary) -> String: return str(Catalogue.obtenir_objet(b.get("id", "")).get("emplacement", ""))))
	_verifier(absf(places.get("arme", 0.0) - 400.0 / 7.0) < marge and ["torse", "casque", "bouclier"].all(func(p: String) -> bool: return absf(places.get(p, 0.0) - 100.0 / 7.0) < marge),
		"autant d'armes, de tenues, de coiffes et de mains gauches qu'avant %s" % [places])
	print("    détail en %% : %s" % [_parts(trouves.map(func(b: Dictionary) -> String: return b.get("id", "")))])


func _les_oranges() -> void:
	print("\n-- Les objets orange --")
	var possibles := Butin.lignes("boss").map(func(l: Dictionary) -> String: return l["objet"])
	_verifier(possibles.size() == 14, "%d objets possibles" % possibles.size())
	# La cape et la robe donnent leur bonus quelle que soit leur couleur : c'est la règle.
	var sans_effet := []
	var pas_mieux := []
	for id: String in possibles:
		var orange := _ce_que_donne(Butin.cle(id, Butin.LEGENDAIRE))
		if orange == 0.0:
			sans_effet.append(id)
		if orange <= _ce_que_donne(id):
			pas_mieux.append(id)
	_verifier(sans_effet.is_empty(), "chacun existe en orange avec son bonus %s" % [sans_effet])
	pas_mieux.sort()
	_verifier(pas_mieux == ["cape_elfe", "robe_magicien"], "et donne plus qu'en blanc, sauf les deux tenues au bonus fixe %s" % [pas_mieux])


# Dégâts, protection et bonus réunis : un nombre qui ne sert qu'à comparer deux couleurs.
func _ce_que_donne(cle: String) -> float:
	var objet := Catalogue.obtenir_objet(cle)
	if objet.is_empty():
		return 0.0
	var total := float(objet["degats"]) + Styles.armure_de(cle)
	for effet: Array in Styles.bonus_de(cle).values():
		total += absf(float(effet[0]) - 1.0) + float(effet[1])
	return total


# La part de chaque nom, en pour cent.
func _parts(noms: Array) -> Dictionary:
	var parts := {}
	for nom: String in noms:
		parts[nom] = float(parts.get(nom, 0.0)) + 100.0 / noms.size()
	for nom: String in parts:
		parts[nom] = snappedf(parts[nom], 0.1)
	return parts
