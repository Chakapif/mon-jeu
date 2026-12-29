extends SceneTree
# Jeanzantest : ce que laisse un squelette ou un gardien, et ce que vend Gaspard, se partage
# en trois, chevalier, elfe et magicien.
# Godot --headless --path . -s res://scripts/test_butin_trois_parts.gd

const Butin := preload("res://scripts/butin.gd")
const Assaut := preload("res://scripts/assaut.gd")
const Tenues := preload("res://scripts/tenues.gd")
const TIRAGES := 30000
const ETALS := 6000
const CLASSES := {
	"epee": "chevalier", "hache": "chevalier", "dague": "chevalier", "casque": "chevalier", "ecu": "chevalier", "bouclier_rond": "chevalier",
	"cuirasse": "chevalier", "cape_elfe": "elfe", "robe_magicien": "mage",
	"arc": "elfe", "arbalete": "elfe", "couronne_elfe": "elfe", "anneau_elfique": "elfe",
	"baton": "mage", "chapeau_magicien": "mage", "livre_magicien": "mage",
}

var _echecs := 0


func _initialize() -> void:
	_tester.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print("  [%s] %s" % ["OK" if condition else "ECHEC", texte])
	_echecs += 0 if condition else 1


func _tester() -> void:
	Catalogue.choisir_reglages("essai+jeanzantest")
	var sur_la_carte := {}
	for renfort in JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/jeanzantest/renforts_ennemis.json"))["renforts"]:
		sur_la_carte[renfort["pnj"]] = int(sur_la_carte.get(renfort["pnj"], 0)) + 1
	_controler("la carte", sur_la_carte)
	for numero in [1, 5, 9]:
		var vague := {}
		for groupe in Assaut.composition(numero, 5):
			for id in groupe["ennemis"]:
				vague[id] = int(vague.get(id, 0)) + int(groupe["ennemis"][id])
		_controler("la vague %d" % numero, vague)
	await _sur_de_vrais_corps(root.get_node("Joueur"))
	_les_coffres(root.get_node("Joueur"))
	await _les_gardiens(root.get_node("Joueur"))
	_gaspard(root.get_node("Joueur"))
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _controler(ou: String, foule: Dictionary) -> void:
	print("\n-- %s : %s --" % [ou, foule])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var tous := []
	for id in foule:
		for i in foule[id]:
			tous.append(Catalogue.obtenir_pnj(id))
	var objets := {}
	for i in TIRAGES:
		var id := str(Butin.butin_de(tous[rng.randi() % tous.size()], rng).get("id", "rien"))
		objets[id] = int(objets.get(id, 0)) + 1
	var parts := {"chevalier": 0, "elfe": 0, "mage": 0}
	for id in objets:
		if CLASSES.has(id):
			parts[CLASSES[id]] += objets[id]
	var equipements := float(parts.values().reduce(func(somme: int, n: int) -> int: return somme + n, 0))
	var detail := {}
	for id in objets:
		detail[id] = snappedf(objets[id] * 100.0 / (equipements if CLASSES.has(id) else float(TIRAGES)), 0.1)
	for classe in parts:
		parts[classe] = snappedf(parts[classe] * 100.0 / equipements, 0.1)
	_verifier(parts.values().all(func(p: float) -> bool: return absf(p - 100.0 / 3.0) < 1.5), "un tiers pour chaque classe %s" % [parts])
	_verifier(absf(equipements / TIRAGES - 65.0 / 105.0) < 0.01 and absf(float(objets.get("piece", 0)) / TIRAGES - 33.0 / 105.0) < 0.01,
		"autant d'équipement, de pièces et de potions qu'avant (%.1f %% d'équipement)" % (equipements * 100.0 / TIRAGES))
	print("    détail en %% : %s" % [detail])


# Tout ce que laisse un corps, tenue et arme offerte avec elle comprises, quoi que porte le
# héros. part : celle des vagues, où chacun rapporte moins.
func _sur_de_vrais_corps(joueur: Node) -> void:
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	root.add_child(ennemi)
	ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	ennemi.tirage.seed = 9
	await process_frame
	var par_corps := {}
	for cas in [[2, 1.0], [7, 1.0], [15, 1.0], [15, 0.26]]:
		print("\n-- De vrais corps, niveau %d, %d %% de récompense --" % [cas[0], roundi(cas[1] * 100)])
		joueur.personnage.definir_niveau(cas[0])
		joueur.tenue_trouvee = cas[0] >= 4
		ennemi.part_de_recompense = cas[1]
		for tenue in ["", "cuirasse", "cape_elfe", "robe_magicien"]:
			joueur.desequiper("torse")
			if tenue != "":
				joueur.personnage.equipement.equiper_objet("torse", tenue)
			var trouves := []
			for i in int(5000 / cas[1]):
				ennemi.butin = {}
				ennemi._laisser_butin()
				if not ennemi.butin.is_empty():
					trouves.append_array([ennemi.butin["id"]] + ennemi.butin.get("avec", []))
			var parts := _parts(trouves)
			var equipements := trouves.filter(func(id: String) -> bool: return CLASSES.has(id)).size()
			par_corps["%d, %s, %s" % [cas[0], cas[1], tenue]] = float(equipements) / int(5000 / cas[1])
			_verifier(parts.values().all(func(p: float) -> bool: return absf(p - 100.0 / 3.0) < 3.0),
				"%s : un tiers pour chaque classe %s, %.2f équipement par corps" % ["sans tenue" if tenue == "" else tenue, parts, float(equipements) / int(5000 / cas[1])])
	_verifier(absf(par_corps["15, 0.26, cuirasse"] / par_corps["15, 1.0, cuirasse"] - 0.26) < 0.02,
		"en vague, les tenues aussi se partagent : %.2f équipement par corps contre %.2f" % [par_corps["15, 0.26, cuirasse"], par_corps["15, 1.0, cuirasse"]])
	joueur.personnage.definir_niveau(4)
	joueur.tenue_trouvee = false
	ennemi.part_de_recompense = 0.16
	ennemi.butin = {}
	ennemi._laisser_butin()
	_verifier(ennemi.butin.has("avec"), "au niveau 4, la première tenue reste sûre, même en vague")
	joueur.desequiper("torse")
	joueur.personnage.definir_niveau(1)
	ennemi.free()


func _les_coffres(joueur: Node) -> void:
	print("\n-- Les coffres --")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	joueur.personnage.definir_niveau(15)
	joueur.tenue_trouvee = true
	joueur.personnage.equipement.equiper_objet("torse", "cuirasse")
	var trouves := []
	var legendaires := []
	for i in 30000:
		var butin := Tenues.ailleurs(joueur, rng, "coffre")
		if butin.is_empty():
			butin = Butin.butin_de_coffre(rng)
			if butin["rarete"] == Butin.LEGENDAIRE:
				legendaires.append(butin["id"])
		trouves.append_array([butin["id"]] + butin.get("avec", []))
	for cas in [["tout l'équipement", trouves, 2.0], ["les légendaires", legendaires, 6.0]]:
		var parts := _parts(cas[1])
		_verifier(parts.values().all(func(p: float) -> bool: return absf(p - 100.0 / 3.0) < cas[2]), "%s : un tiers pour chaque classe %s" % [cas[0], parts])
	var de_maelle := {}
	for i in 2000:
		de_maelle[Tenues.ailleurs(joueur, rng, "maelle").get("id", "")] = true
	_verifier(de_maelle.size() == 3 and not de_maelle.has("cuirasse"), "Maëlle offre toujours une autre tenue que la sienne %s" % [de_maelle.keys()])
	joueur.desequiper("torse")
	joueur.tenue_trouvee = false
	joueur.personnage.definir_niveau(1)


# De vrais gardiens des îles : la même chose qu'un squelette, à la même quantité.
func _les_gardiens(joueur: Node) -> void:
	print("\n-- Les gardiens des îles --")
	var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/gardiens_iles.json"))
	joueur.personnage.definir_niveau(15)
	joueur.tenue_trouvee = true
	for id: String in reglages["monstres"]:
		var gardien: Node3D = load("res://scenes/ennemi.tscn").instantiate()
		gardien.set_script(load("res://scripts/gardien.gd"))
		gardien.id_pnj = id
		gardien.reglage = reglages["monstres"][id]
		gardien.gains = reglages["butin"]
		root.add_child(gardien)
		gardien.process_mode = Node.PROCESS_MODE_DISABLED
		gardien.tirage.seed = hash(id)
		await process_frame
		var trouves := []
		for i in 6000:
			gardien.butin = {}
			gardien._laisser_butin()
			if not gardien.butin.is_empty():
				trouves.append_array([gardien.butin["id"]] + gardien.butin.get("avec", []))
		var parts := _parts(trouves)
		_verifier(parts.values().all(func(p: float) -> bool: return absf(p - 100.0 / 3.0) < 3.0), "%s : un tiers pour chaque classe %s" % [id, parts])
		gardien.free()
	joueur.tenue_trouvee = false
	joueur.personnage.definir_niveau(1)


# Tout ce qui s'équipe sur son étal, main gauche comprise. Avec les tenues, il propose
# toujours celle d'un autre style : le tiers se compte sur les trois classes réunies.
func _gaspard(joueur: Node) -> void:
	print("\n-- L'étal de Gaspard, %d fois --" % ETALS)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var marchand := Marchand.new()
	for niveau: int in [1, 10]:
		joueur.personnage.definir_niveau(niveau)
		var tous := []
		for tenue: String in ["cuirasse", "cape_elfe", "robe_magicien"]:
			joueur.personnage.equipement.equiper_objet("torse", tenue)
			var vus := []
			var potions := 0
			for i in ETALS / 3:
				marchand.cycle = -1
				marchand.renouveler_si_besoin(joueur.quetes, rng)
				marchand.proposer_une_tenue(joueur, rng)
				for cle: String in marchand.stock:
					vus.append(Butin.objet_possede(cle)["id"])
				potions += int(marchand.stock.get("potion_vie", 0)) + int(marchand.stock.get("potion_mana", 0))
			tous.append_array(vus)
			var equipements := vus.filter(func(id: String) -> bool: return CLASSES.has(id)).size() * 3.0 / ETALS
			print("    niveau %d, %s : %s" % [niveau, tenue, _parts(vus)])
			_verifier(absf(equipements - (2.5 if niveau == 1 else 3.5)) < 0.06 and absf(potions * 3.0 / ETALS - 7.0) < 0.4,
				"niveau %d, %s : autant d'objets et de potions qu'avant (%.2f et %.1f)" % [niveau, tenue, equipements, potions * 3.0 / ETALS])
		var parts := _parts(tous)
		_verifier(parts.values().all(func(p: float) -> bool: return absf(p - 100.0 / 3.0) < 1.5), "niveau %d : un tiers pour chaque classe %s" % [niveau, parts])
		var detail := {}
		for id: String in tous:
			if CLASSES.has(id):
				detail[id] = float(detail.get(id, 0.0)) + 100.0 / ETALS
		for id: String in detail:
			detail[id] = snappedf(detail[id], 0.1)
		print("    sur 100 étals, au niveau %d : %s" % [niveau, detail])
	joueur.desequiper("torse")
	joueur.personnage.definir_niveau(1)


# La part de chaque classe, en pour cent. Ce qui ne s'équipe pas ne compte pas.
func _parts(trouves: Array) -> Dictionary:
	var parts := {"chevalier": 0, "elfe": 0, "mage": 0}
	for id in trouves:
		if CLASSES.has(id):
			parts[CLASSES[id]] += 1
	var total := float(maxi(parts["chevalier"] + parts["elfe"] + parts["mage"], 1))
	for classe in parts:
		parts[classe] = snappedf(parts[classe] * 100.0 / total, 0.1)
	return parts
