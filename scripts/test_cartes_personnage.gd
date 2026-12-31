extends SceneTree
## =============================================================================
## test_cartes_personnage.gd — Les huit cartes qui changent le héros lui-même
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_cartes_personnage.gd
## Soif de sang, Régénération, Chanceux, Poches pleines, Premier de la classe, Épines,
## Grande gueule et Seconde chance, sur Jeanzantest. Code de sortie 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Butin := preload("res://scripts/butin.gd")
const Marche := preload("res://scripts/marche_foule.gd")
const CHUTE := "chute du château"

var _echecs := 0
var _joueur: Node
var _cartes: Ameliorations
var _corps: CharacterBody3D
var _combat: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _aller(carte: String) -> void:
	var scene: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _images(20)
	for noeud: String in ["BulleEnnemis", "Vagues"]:
		if current_scene.has_node(noeud):
			current_scene.get_node(noeud).process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
		ennemi.remove_from_group("ennemis")
	_corps = current_scene.get_node("Player")
	_combat = _corps.get_node("CombatJoueur")


# Partie neuve au niveau voulu, à pied sur la plaine, avec ces cartes.
func _neuf(niveau := 1, prises: Array = []) -> void:
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.free()
	_joueur.reinitialiser()
	_joueur.personnage.definir_niveau(niveau)
	_joueur.inventaire.ajouter("epee")
	_joueur.equiper("arme", "epee")
	for prise: String in prises:
		_cartes.donner(prise.get_slice(":", 0), prise.get_slice(":", 1))
	_joueur.actualiser_le_style()
	_joueur.personnage.restaurer_tout()
	_corps.global_position = Vector3(-110.0, 0.5, 40.0)
	_corps.velocity = Vector3.ZERO
	await _images(20)


func _ennemi(ecart: Vector3, id := "squelette_guerrier", vivant := true) -> Node3D:
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = id
	ennemi.set_meta("poste_bulle", true)
	ennemi.position = _corps.global_position + ecart
	current_scene.add_child(ennemi)
	await _images(2)
	if not vivant:
		ennemi.subir_degats(999999)
		await _images(2)
	return ennemi


func _pv() -> int:
	return _joueur.personnage.obtenir_pv()


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	_cartes = _joueur.ameliorations
	await _aller("jeanzantest")
	if Catalogue.obtenir_amelioration("soif_de_sang").is_empty():
		_verifier(false, "les cartes existent")
		quit(1)
		return
	await _soif_de_sang()
	await _regeneration()
	await _chanceux()
	await _poches_pleines()
	await _premier_de_la_classe()
	await _epines()
	await _grande_gueule()
	await _seconde_chance()
	await _la_carte_d_essai()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _soif_de_sang() -> void:
	print("\n-- Soif de sang --")
	await _neuf(1, ["soif_de_sang:commun"])
	_joueur.personnage.definir_part_experience(0.0)  # rester au niveau 1
	_joueur.personnage.definir_pv(500)
	for i in 10:
		await _ennemi(Vector3(3, 0, 3), "squelette_guerrier", false)
	_verifier(_pv() == 560, "dix morts à 1000 de vie : +60 (%d)" % (_pv() - 500))
	_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max() - 2)
	await _ennemi(Vector3(3, 0, 3), "squelette_guerrier", false)
	_verifier(_pv() == _joueur.personnage.obtenir_pv_max(), "jamais au-dessus du maximum")


# La vie rendue en une seconde après [param attente] secondes de calme.
func _rendu(attente: float) -> float:
	var regen: Node = _corps.find_children("*", "Regeneration", true, false).front()
	regen.process_mode = Node.PROCESS_MODE_DISABLED
	_joueur.personnage.definir_pv(100)
	regen.signaler_combat()
	regen.avancer_temps(attente)
	var avant := _pv()
	regen.avancer_temps(1.0)
	return _pv() - avant


func _regeneration() -> void:
	print("\n-- Régénération --")
	await _neuf(10)
	_verifier(await _rendu(5.0) == 30.0 and await _rendu(3.0) == 0.0, "sans la carte : 30 par seconde, après 5 s")
	await _neuf(10, ["regeneration:commun"])
	_verifier(await _rendu(3.6) == 42.0 and await _rendu(2.5) == 0.0, "blanche : 42 par seconde, après 3,6 s")
	await _neuf(10, ["regeneration:legendaire"])
	_verifier(await _rendu(2.3) == 66.0 and await _rendu(1.2) == 0.0, "orange : 66 par seconde, après 2,3 s")
	var regen: Node = _corps.find_children("*", "Regeneration", true, false).front()
	regen.signaler_combat()
	regen.avancer_temps(4.0)
	_verifier(regen.en_combat(), "le combat, lui, dure toujours 5 s")
	regen.process_mode = Node.PROCESS_MODE_INHERIT


func _part_de_bleu(combien: int) -> float:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 5
	var bleus := 0
	for i in combien:
		bleus += int(Butin.tirer_rarete(hasard) in ["rare", "epique", "legendaire"])
	return bleus * 100.0 / combien


func _chanceux() -> void:
	print("\n-- Chanceux --")
	for cas: Array in [[[], 12.0], [["chanceux:commun"], 15.1], [["chanceux:legendaire"], 20.6]]:
		await _neuf(1, cas[0])
		var part := _part_de_bleu(30000)
		_verifier(absf(part - cas[1]) < 0.75, "%s : bleu ou mieux dans %.1f %% pour %.1f" % [cas[0], part, cas[1]])
	_verifier(is_equal_approx(_cartes.chances(1)["legendaire"], 100.0 * 15.0 * 1.9 / (50.0 + 50.0 * 1.9)), "les cartes aussi : orange à %.1f %%" % _cartes.chances(1)["legendaire"])
	_verifier(is_equal_approx(_cartes.chances(1).values().reduce(func(a: float, b: float) -> float: return a + b), 100.0), "total toujours à 100")
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 5
	var parts := Marchand.parts_de_rarete(0)
	var bleus := 0
	for i in 20000:
		bleus += int(Butin.tirer_rarete(hasard, parts.duplicate()) in ["rare", "epique", "legendaire"])
	_verifier(absf(bleus / 200.0 - 12.0) < 0.9, "pas chez Gaspard : %.1f %%" % (bleus / 200.0))
	await _neuf()
	var ecrit := _cartes.texte_effet_pour_lui(Ameliorations.a_la_rarete(Catalogue.obtenir_amelioration("chanceux"), "commun"))
	_verifier(ecrit == "Bleu ou mieux : 15 % des objets au lieu de 12, 57 % des cartes au lieu de 50", "« %s »" % ecrit)
	var orange := []
	for prises: Array in [[], ["chanceux:legendaire"]]:
		await _neuf(1, prises)
		hasard.seed = 5
		var vues := 0
		for i in 20000:
			vues += int(Butin.butin_de_coffre(hasard).get("rarete", "") == "legendaire")
		orange.append(vues / 200.0)
	_verifier(absf(orange[0] - 2.0) < 0.35 and absf(orange[1] - 3.7) < 0.5, "orange dans les coffres : %.1f %%, puis %.1f %% avec la carte orange" % orange)
	var en_vague := []
	for prises: Array in [[], ["chanceux:legendaire"]]:
		await _neuf(1, prises)
		en_vague.append(await _bleus_en_vague())
	_verifier(absf(en_vague[0] - 50.0) < 7.0 and absf(en_vague[1] - 65.5) < 7.0, "sur les morts d'une vague : bleu %.0f %%, puis %.0f %% avec la carte orange" % en_vague)
	await _neuf()
	_verifier(absf(_part_de_bleu(20000) - 12.0) < 0.9, "la carte perdue, la chance aussi")


# La part de bleu sur les corps d'une vague qui en donne une fois sur deux.
func _bleus_en_vague() -> float:
	var ennemi := await _ennemi(Vector3(0, 0, 40))
	ennemi.tirage.seed = 5
	ennemi.raretes_du_butin = {"commun": 50.0, "rare": 50.0}
	var vus := []
	for i in 900:
		ennemi.butin = {}
		ennemi._laisser_butin()
		var id: String = ennemi.butin.get("id", "")
		if Catalogue.obtenir_objet(id).get("emplacement", "") != "" and Styles.style_de_la_tenue(id) == "":
			vus.append(ennemi.butin["rarete"])
	ennemi.free()
	return vus.count("rare") * 100.0 / maxi(vus.size(), 1)


func _poches_pleines() -> void:
	print("\n-- Poches pleines --")
	await _neuf(1, ["poches_pleines:commun"])
	var butin: Node = current_scene.get_node("ButinJoueur")
	for cas: Array in [[Butin.MONNAIE, 100, 130], [Butin.LINGOT, 240, 312]]:
		_joueur.inventaire.pieces = 0
		var mort := await _ennemi(Vector3(0, 0, 1), "squelette_guerrier", false)
		mort.butin = {"id": cas[0], "rarete": "commun", "quantite": cas[1]}
		butin.fouiller(mort)
		_verifier(_joueur.inventaire.pieces == cas[2], "%d cuivre sur un corps, %d dans la bourse" % [cas[1], _joueur.inventaire.pieces])
	var lignes: Array = butin._messages.get_children().map(func(l: Label) -> String: return l.text)
	_verifier("+ 1 argent 30 cuivre" in lignes, "le message dit la somme reçue %s" % [lignes.slice(-2)])
	_joueur.inventaire.pieces = 0
	_joueur.inventaire.ajouter("hache")
	_joueur.marchand.vendre("hache", _joueur.inventaire)
	_verifier(_joueur.inventaire.pieces == Marchand.prix_rachat("hache"), "une vente rapporte son prix, pas plus")


func _premier_de_la_classe() -> void:
	print("\n-- Premier de la classe --")
	await _neuf(5, ["premier_de_la_classe:commun"])
	_verifier(_joueur.personnage.experience_rapportee(100) == 115, "100 d'expérience en rapportent 115")
	_joueur.inventaire.ajouter("livre_magicien")
	_joueur.equiper("bouclier", "livre_magicien")
	_joueur.actualiser_le_style()
	_verifier(_joueur.personnage.experience_rapportee(100) == 130, "avec le livre blanc : 130 (%d)" % _joueur.personnage.experience_rapportee(100))


# Les coups que ce squelette donne en [param secondes], et ce qu'il y perd.
func _se_faire_frapper(secondes: float) -> Array:
	var squelette := await _ennemi(Vector3(0, 0, 1.2))
	squelette.personnage.definir_pv_max(100000)
	squelette.personnage.restaurer_tout()
	var coups := [0]
	squelette.coup_donne.connect(func() -> void: coups[0] += 1)
	var avant: int = squelette.personnage.obtenir_pv()
	for i in int(secondes * 60.0):
		_joueur.personnage.restaurer_tout()
		await physics_frame
	return [coups[0], avant - squelette.personnage.obtenir_pv()]


func _epines() -> void:
	print("\n-- Épines --")
	await _neuf(10)
	var sans := await _se_faire_frapper(10.0)
	await _neuf(10, ["epines:commun"])
	var avec := await _se_faire_frapper(10.0)
	_verifier(sans[0] >= 4 and avec[0] == sans[0], "il frappe autant de fois : %d et %d en 10 s" % [sans[0], avec[0]])
	_verifier(sans[1] == 0 and avec[1] == 38 * avec[0], "38 à chaque coup, %d en tout" % avec[1])
	var ecrit := _cartes.texte_effet_pour_lui(Ameliorations.a_la_rarete(Catalogue.obtenir_amelioration("epines"), "commun"))
	_verifier(ecrit.begins_with("38 ") and "\n%s\n" % ecrit in _cartes.resume("epines"), "la carte et son info-bulle disent pareil : « %s »" % ecrit)
	_combat.pouvoirs._lever_la_bulle(30.0)
	avec = await _se_faire_frapper(5.0)
	_verifier(avec[0] > 0 and avec[1] == 38 * avec[0], "sous la bulle aussi (%d coups, %d)" % avec)
	_combat.pouvoirs._baisser_la_bulle()
	_combat.pouvoirs._fiche_esquive = Catalogue.obtenir_capacite("esquive")
	_combat.pouvoirs._esquive = 30.0
	_combat.pouvoirs.set_process(false)
	_combat.pouvoirs.set_physics_process(false)
	avec = await _se_faire_frapper(4.0)
	_combat.pouvoirs.set_process(true)
	_combat.pouvoirs.set_physics_process(true)
	_combat.pouvoirs._esquive = 0.0
	_verifier(avec[1] == 0, "en esquivant, le coup traverse : rien (%d)" % avec[1])
	await _neuf(10, ["epines:legendaire"])
	var fragile := await _ennemi(Vector3(0, 0, 1.2))
	fragile.personnage.definir_pv(50)
	for i in 300:
		_joueur.personnage.restaurer_tout()
		await physics_frame
		if not is_instance_valid(fragile) or not fragile.est_vivant():
			break
	_verifier(not is_instance_valid(fragile) or not fragile.est_vivant(), "il peut en mourir, sans erreur")


func _grande_gueule() -> void:
	print("\n-- Grande gueule --")
	for cas: Array in [[[], false], [["grande_gueule:commun"], true]]:
		await _neuf(1, cas[0])
		var squelette := await _ennemi(Vector3(0, 0, 19))
		await _images(30)
		_verifier((squelette.etat == squelette.Etat.POURSUITE) == cas[1], "%s : un squelette à 19 m %s" % [cas[0], "vient" if cas[1] else "ne voit rien"])
	var route := PackedVector3Array([_corps.global_position + Vector3(0, 0, 60), _corps.global_position + Vector3(60, 0, 60)])
	for cas: Array in [[[], false, 28.0, false, false], [["grande_gueule:commun"], false, 28.0, true, false],
			[["grande_gueule:legendaire"], true, 5.0, true, true], [[], true, 5.0, false, true]]:
		await _neuf(1, cas[0])
		var marcheur := await _ennemi(Vector3(0, 0, cas[2]))
		var marche := Marche.new(marcheur, route, 1, cas[1], 0.0)
		_verifier(marche.doit_marcher(_corps, 0.1) != cas[3], "%s, %s à %d m : %s" % [cas[0], "têtu" if cas[1] else "marcheur", cas[2], "il quitte la route" if cas[3] else "il continue"])
	await _neuf(1, ["grande_gueule:legendaire"])
	var loin := await _ennemi(Vector3(0, 0, 45))
	var suit := Marche.new(loin, route, 1, false, 0.0)
	var changements := 0
	var avant := suit.doit_marcher(_corps, 0.1)
	for i in 100:
		loin.global_position = _corps.global_position + Vector3(0, 0, 45.0 + 9.0 * sin(i * 0.3))
		changements += int(suit.doit_marcher(_corps, 0.1) != avant)
	_verifier(not avant and changements == 0, "entre 36 et 54 m, il ne lâche plus")


func _seconde_chance() -> void:
	print("\n-- Seconde chance --")
	await _neuf(1, ["seconde_chance:rare"])
	var autour: Array = []
	for i in 6:
		autour.append(await _ennemi(Vector3(2.0, 0, 0).rotated(Vector3.UP, i * TAU / 6.0)))
	_combat.recevoir_degats(5000, false, "Squelette")
	_combat.recevoir_degats(5000, false, "Squelette")
	_verifier(_pv() == 480 and _cartes.nombre("seconde_chance") == 0, "relevé à 48 %%, même frappé deux fois dans la même image (%d)" % _pv())
	await _images(14)
	_verifier(autour.all(func(e: Node3D) -> bool: return e.global_position.distance_to(_corps.global_position) > 4.0), "la foule est repoussée")
	_combat.tuer(true, "mur de feu")
	_verifier(_pv() == 480, "deux secondes de répit, mur de feu compris")
	for ennemi in autour:
		ennemi.free()
	await _images(150)
	_verifier(_cartes.possibles().any(func(a: Dictionary) -> bool: return a["id"] == "seconde_chance"), "usée une fois, elle peut revenir")
	_cartes.donner("seconde_chance", "legendaire")
	_combat.tuer(true, "mur de feu")
	_verifier(_pv() == 900, "une seconde, orange, contre une attaque imparable (%d)" % _pv())
	var ecrit: Dictionary = JSON.parse_string(JSON.stringify(_joueur.vers_dictionnaire()))
	_joueur.reinitialiser()
	_joueur.charger_dictionnaire(ecrit)
	_verifier(not _cartes.possibles().any(func(a: Dictionary) -> bool: return a["id"] == "seconde_chance") and not _cartes.donner("seconde_chance"),
		"deux fois par partie, et c'est tout, même après une partie relue")

	await _neuf(1, ["seconde_chance:legendaire", "soif_de_sang:legendaire"])
	_combat.pouvoirs.tout_arreter()
	_combat.tuer(true, CHUTE)
	_verifier(_pv() == 0, "le château tombé, elle ne sauve pas")
	await _ennemi(Vector3(3, 0, 3), "squelette_guerrier", false)
	_verifier(_pv() == 0, "et la soif de sang ne ranime pas un mort")
	await _images(5)
	_joueur.reinitialiser()
	_verifier(_cartes.possibles().any(func(a: Dictionary) -> bool: return a["id"] == "seconde_chance"), "nouvelle partie : elle peut de nouveau sortir")


func _la_carte_d_essai() -> void:
	print("\n-- Carte d'essai --")
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	_joueur.reinitialiser()
	await _aller("essai")
	for id: String in ["epines", "seconde_chance", "poches_pleines", "chanceux", "regeneration", "grande_gueule"]:
		_cartes.donner(id, "legendaire")
	_verifier(absf(_part_de_bleu(10000) - 12.0) < 1.2 and Styles.vue_des_ennemis() == 1.0 and not _corps.find_children("EffetsPersonnage", "", true, false).size() > 0,
		"aucun de ces effets")
	_joueur.reinitialiser()
