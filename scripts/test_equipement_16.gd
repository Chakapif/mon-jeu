extends SceneTree
## =============================================================================
## test_equipement_16.gd — Les 16 emplacements d'équipement (carte d'essai)
## =============================================================================
##   godot --headless --path . -s res://scripts/test_equipement_16.gd
## Système "equipement_16" : data/emplacements.json et objets.json.

const Butin := preload("res://scripts/butin.gd")
const Joueur := preload("res://scripts/joueur.gd")
const AutoAttaque := preload("res://scripts/auto_attaque.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const Marchand := preload("res://scripts/marchand.gd")

const PLACES := ["casque", "cou", "epaules", "cape", "torse", "poignets", "mains", "ceinture",
	"jambes", "pieds", "anneau_1", "anneau_2", "bijou_1", "bijou_2", "arme", "bouclier"]
const DU_JEU := ["arme", "bouclier", "casque", "torse"]
const PARTIES := 60
const COMBATS_MAX := 60  # moyenne à ne pas dépasser pour remplir les 16

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n := 3) -> void:
	for i in n:
		await process_frame


func _lancer() -> void:
	root.size = Vector2i(1280, 720)
	await _tester_carte_de_jeu()
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	_tester_donnees()
	_tester_places_doubles()
	_tester_butin()
	_tester_sauvegarde()
	_tester_mort()
	await _tester_en_jeu()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _trie(liste: Array) -> Array:
	var copie := liste.duplicate()
	copie.sort()
	return copie


# Un objet commun par emplacement, arme et bouclier compris.
func _une_piece_par_place() -> Dictionary:
	var pieces := {}
	for emplacement in Catalogue.lister_emplacements():
		for objet in Catalogue.lister_objets():
			if objet["emplacement"] == emplacement["accepte"] and not objet["id"] in pieces.values():
				pieces[emplacement["id"]] = objet["id"]
				break
	return pieces


# --- Carte de jeu : rien ne change ---------------------------------------------

func _tester_carte_de_jeu() -> void:
	print("\n-- Carte de jeu --")
	_verifier(_trie(Equipement.emplacements()) == _trie(DU_JEU), "quatre emplacements : %s" % [Equipement.emplacements()])
	var nouveaux := Catalogue.filtrer_objets(func(o: Dictionary) -> bool: return o["systeme"] == "equipement_16")
	var ids := nouveaux.map(func(o: Dictionary) -> String: return o["id"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 16
	var vus := {}
	for i in 3000:
		for trouve in [Butin.butin_de(Catalogue.obtenir_pnj("squelette_guerrier"), rng), Butin.butin_de_coffre(rng)]:
			vus[trouve.get("id", "")] = true
	_verifier(not vus.keys().any(func(id: String) -> bool: return id in ids),
		"6000 tirages : aucun des %d nouveaux objets" % ids.size())

	var joueur: Node = root.get_node("Joueur")
	joueur.inventaire.ajouter("anneau_vie")
	_verifier(not joueur.equiper("anneau", "anneau_vie") and joueur.inventaire.possede("anneau_vie"),
		"un anneau ne s'équipe pas et reste dans le sac")
	joueur.inventaire.retirer("anneau_vie")
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _images()
	var hud: CanvasLayer = scene.get_node("Hud")
	for objet in [["arme", "epee"], ["bouclier", "ecu"], ["casque", "casque"], ["torse", "cuirasse"]]:
		joueur.personnage.equipement.equiper_objet(objet[0], objet[1])
	hud.bouton_profil.pressed.emit()
	await _images()
	var lignes: Array = hud.liste_equipement_profil.get_children().map(
		func(l: Node) -> String: return l.get_child(1).text.get_slice("\n", 0))
	_verifier(hud.liste_equipement_profil.is_visible_in_tree()
		and lignes == ["Arme : Épée", "Bouclier : Écu", "Casque : Casque", "Torse : Cuirasse"],
		"profil : les quatre lignes d'avant (%s)" % ", ".join(lignes))
	_verifier(hud.panneau_profil.size == Vector2(480, 440), "profil : même taille (%s)" % hud.panneau_profil.size)
	_verifier(joueur.personnage.armure_portee() == 18 and is_equal_approx(joueur.personnage.reduction_armure(), 0.36),
		"armure inchangée : 18, soit 36 %")
	var chevalier: Node = scene.get_node("Player/Knight")
	joueur.personnage.equipement.retirer_objet("casque")
	await _images()
	_verifier(["Knight_Helmet", "Knight_HelmetVisor", "Knight_Cape"].all(
		func(nom: String) -> bool: return chevalier.find_child(nom, true, false).visible),
		"le chevalier garde son casque et sa cape, portés ou non")
	scene.free()
	await _images()


# --- Données ---------------------------------------------------------------------

func _tester_donnees() -> void:
	print("\n-- Les 16 emplacements --")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	_verifier(Equipement.emplacements() == PLACES, "16 emplacements (%d)" % Equipement.emplacements().size())
	var pieces := _une_piece_par_place()
	_verifier(pieces.size() == 16, "au moins un objet pour chacun (%d)" % pieces.size())
	# Butin.force compare les objets d'un emplacement : ils doivent se mesurer pareil.
	# Un outil qui se tient (la longue-vue) n'a pas d'effet et ne se compare pas.
	var melanges := {}
	for objet in Catalogue.lister_objets():
		if objet["emplacement"] != "" and objet["type"] != "outil" and Butin._existe({"objet": objet["id"]}):
			var mesure: String = "degats" if objet["degats"] > 0 else "armure" if objet["armure"] > 0 else "pv_ou_mana"
			melanges.get_or_add(objet["emplacement"], {})[mesure] = true
	_verifier(melanges.values().all(func(m: Dictionary) -> bool: return m.size() == 1),
		"un emplacement ne mélange pas armure et points de vie")

	var joueur: Node = Joueur.new()
	for place in pieces:
		joueur.inventaire.ajouter(pieces[place])
		joueur.equiper(place, pieces[place])
	var p: Personnage = joueur.personnage
	_verifier(p.equipement.vers_dictionnaire().size() == 16 and joueur.inventaire.places_prises() == 0,
		"tout s'équipe en même temps")
	print("        tout commun, niveau 1 : armure %d (−%d %%), PV %d, mana %d" % [
		p.armure_portee(), roundi(p.reduction_armure() * 100), p.obtenir_pv_max(), p.obtenir_mana_max()])
	_verifier(absf(p.reduction_armure() - 0.36) < 0.005,
		"armure complète commune : la même protection que les 3 pièces d'avant (%d %%)" % roundi(p.reduction_armure() * 100))
	for rarete in Catalogue.lister_raretes():
		for place in pieces:
			p.equipement.equiper_objet(place, Butin.cle(pieces[place], rarete["id"]))
		print("        tout %s : −%d %%, PV %d, mana %d" % [String(rarete["nom"]).to_lower(),
			roundi(p.reduction_armure() * 100), p.obtenir_pv_max(), p.obtenir_mana_max()])
		if rarete["id"] == "rare":
			_verifier(p.reduction_armure() > 0.5 and p.reduction_armure() < 0.7, "tout en rare : −%d %%, sous le plafond de 70 %%" % roundi(p.reduction_armure() * 100))
	for place in pieces:
		_verifier(joueur.desequiper(place) and p.equipement.obtenir(place) == "", "%s : s'enlève" % place)
	_verifier(joueur.inventaire.places_prises() == 16 and p.obtenir_pv_max() == 1000 and p.armure_portee() == 0,
		"tout est revenu dans le sac, plus aucun effet")
	joueur.free()


func _tester_places_doubles() -> void:
	print("\n-- Deux anneaux, deux bijoux --")
	var joueur: Node = Joueur.new()
	var equipement: Equipement = joueur.personnage.equipement
	for cas in [["anneau", "anneau_vie", "anneau_esprit"], ["bijou", "gemme", "grimoire"]]:
		var places := [cas[0] + "_1", cas[0] + "_2"]
		for cle in [cas[1], cas[2] + ":rare", cas[1] + ":epique", cas[1]]:
			joueur.inventaire.ajouter(cle)
		joueur.equiper(cas[0], cas[1])
		joueur.equiper(cas[0], cas[2] + ":rare")
		_verifier(places.map(equipement.obtenir) == [cas[1], cas[2] + ":rare"], "%s : les deux places se remplissent" % cas[0])
		joueur.equiper(cas[0], cas[1] + ":epique")
		_verifier(places.map(equipement.obtenir) == [cas[1] + ":epique", cas[2] + ":rare"]
			and joueur.inventaire.compter(cas[1]) == 2, "%s : le troisième remplace le moins bon, rendu au sac" % cas[0])
		joueur.desequiper(places[1])
		joueur.equiper(cas[0], cas[1])
		joueur.desequiper(places[0])
		joueur.equiper(cas[0], cas[1])
		_verifier(places.map(equipement.obtenir) == [cas[1], cas[1]], "%s : deux fois le même, c'est permis" % cas[0])
	joueur.free()


# --- Butin -----------------------------------------------------------------------

# Des parties neuves : combien de squelettes pour remplir les 16 emplacements ?
func _tester_butin() -> void:
	print("\n-- Butin : %d parties --" % PARTIES)
	var squelettes := Catalogue.filtrer_pnjs(func(p: Dictionary) -> bool:
		return p["famille"] == "squelette" and p["attitude"] == "hostile" and not p["essai"] and p["rang"] == "")
	var combats: Array = []
	var plafonds: Array = []  # réduction atteinte une fois les 16 remplis
	var pires := 0
	for partie in PARTIES:
		var rng := RandomNumberGenerator.new()
		rng.seed = 1000 + partie
		var joueur: Node = Joueur.new()
		var p: Personnage = joueur.personnage
		var n := 0
		while p.equipement.vers_dictionnaire().size() < 16 and n < 1000:
			n += 1
			p.gagner_niveaux(1 if n <= 10 else 0)
			var trouve := Butin.butin_de(squelettes[rng.randi() % squelettes.size()], rng)
			if trouve.is_empty() or Catalogue.obtenir_objet(trouve["id"])["emplacement"] == "":
				continue
			var cle := Butin.creer_objet(joueur, _donner(joueur, trouve["id"], rng), trouve["rarete"])
			var sorte: String = Catalogue.obtenir_objet(cle)["emplacement"]
			var avant: float = joueur.meilleure_force(sorte)
			joueur.inventaire.ajouter(cle)
			joueur.equiper(sorte, cle)
			# Pas mieux n'est permis que si seul un légendaire le serait (voir butin.gd).
			var epique := Butin.au_niveau(joueur, Butin.objet_possede(cle)["id"], "epique")
			var cote := Butin.cote(joueur, cle)
			if cote <= avant and Butin.cote(joueur, epique) > avant or cote > avant and joueur.inventaire.possede(cle):
				pires += 1
		combats.append(n)
		plafonds.append(p.reduction_armure())
		joueur.free()
	combats.sort()
	plafonds.sort()
	var moyenne: float = combats.reduce(func(a, b): return a + b) / float(PARTIES)
	print("        combats : %.0f en moyenne, de %d à %d, la moitié en %d ou moins" % [
		moyenne, combats[0], combats[-1], combats[PARTIES / 2]])
	print("        armure alors : −%d %% en médiane, −%d %% au plus" % [
		roundi(plafonds[PARTIES / 2] * 100), roundi(plafonds[-1] * 100)])
	_verifier(moyenne <= COMBATS_MAX, "16 emplacements remplis en %.0f combats en moyenne" % moyenne)
	_verifier(pires == 0, "chaque trouvaille est meilleure que ce qu'elle remplace, sauf si seul un légendaire le peut")
	_verifier(plafonds[0] > 0.0 and plafonds[PARTIES / 2] < 0.7, "le plafond d'armure n'est pas atteint d'emblée")

	# Les coffres aussi.
	var tirage := RandomNumberGenerator.new()
	tirage.seed = 7
	var sortes := {}
	for i in 3000:
		var trouve := Butin.butin_de_coffre(tirage)
		sortes[Catalogue.obtenir_objet(trouve.get("id", "")).get("emplacement", "")] = true
	var attendues := {}
	for emplacement in Catalogue.lister_emplacements():
		attendues[emplacement["accepte"]] = true
	sortes.erase("")
	_verifier(_trie(sortes.keys()) == _trie(attendues.keys()), "coffres : des objets pour chaque emplacement")

	# Une place vide passe d'abord.
	var neuf: Node = Joueur.new()
	for cle in ["casque", "cuirasse", "anneau_vie"]:
		neuf.inventaire.ajouter(cle)
	var places := {}
	for i in 200:
		places[Catalogue.obtenir_objet(_donner(neuf, "casque", tirage))["emplacement"]] = true
	_verifier(not places.has("casque") and not places.has("torse") and places.has("anneau"),
		"casque trouvé quand on en a un : il va à une place vide, la seconde main d'anneau comprise")
	neuf.free()


# Ce que fait la fouille (butin_joueur.gd) avant de créer l'objet.
func _donner(joueur: Node, id: String, rng: RandomNumberGenerator) -> String:
	return Butin.piece_pour(joueur, id, rng)


# --- Sauvegarde et mort ------------------------------------------------------------

func _tester_sauvegarde() -> void:
	print("\n-- Sauvegarde --")
	var joueur: Node = _joueur_complet()
	var p: Personnage = joueur.personnage
	p.gagner_niveaux(4)
	p.restaurer_tout()
	var lu = JSON.parse_string(JSON.stringify(joueur.vers_dictionnaire()))
	var relu: Node = Joueur.new()
	relu.charger_dictionnaire(lu)
	relu.charger_dictionnaire(relu.vers_dictionnaire())
	var q: Personnage = relu.personnage
	_verifier(q.equipement.vers_dictionnaire() == p.equipement.vers_dictionnaire(), "les 16 objets sont relus")
	_verifier([q.obtenir_pv(), q.obtenir_pv_max(), q.obtenir_mana(), q.obtenir_mana_max()]
		== [p.obtenir_pv(), p.obtenir_pv_max(), p.obtenir_mana(), p.obtenir_mana_max()] and q.obtenir_pv() > 1400,
		"PV et mana relus deux fois, bonus compris : %d / %d" % [q.obtenir_pv(), q.obtenir_pv_max()])

	# Une partie d'avant ce changement : quatre emplacements.
	var ancienne: Dictionary = lu.duplicate(true)
	ancienne["personnage"]["equipement"] = {"arme": "epee:rare", "bouclier": "ecu:epique:7",
		"casque": "casque", "torse": "cuirasse:peu_commun"}
	ancienne["personnage"]["points_de_vie"] = 900.0
	relu.charger_dictionnaire(ancienne)
	_verifier(q.equipement.vers_dictionnaire() == ancienne["personnage"]["equipement"] and q.obtenir_pv() == 900,
		"partie d'avant : les quatre objets et les PV sont gardés")

	# Système éteint (F1) : les pièces en trop attendent, sans effet ni perte.
	relu.charger_dictionnaire(lu)
	Catalogue.forcer_systeme("equipement_16", false)
	relu.relire_donnees()
	_verifier(Equipement.emplacements().size() == 4 and q.obtenir_pv_max() == 1400, "système éteint : plus d'effet")
	Catalogue.forcer_systeme("equipement_16", true)
	relu.relire_donnees()
	_verifier(q.equipement.vers_dictionnaire() == p.equipement.vers_dictionnaire()
		and q.obtenir_pv_max() == p.obtenir_pv_max(), "rallumé : tout est revenu")
	joueur.free()
	relu.free()


func _tester_mort() -> void:
	print("\n-- Mort --")
	var joueur: Node = _joueur_complet()
	joueur.inventaire.ajouter("anneau_vie:rare")
	joueur.inventaire.ajouter("potion_vie", 3)
	joueur.perdre_l_equipement()
	joueur.personnage.perdre_les_niveaux()
	joueur.personnage.restaurer_tout()
	_verifier(joueur.personnage.equipement.vers_dictionnaire().is_empty()
		and joueur.inventaire.vers_dictionnaire() == {"potion_vie": 3},
		"les 16 emplacements et le sac d'équipement sont vides, les potions restent")
	_verifier(joueur.personnage.obtenir_pv() == 1000 and joueur.personnage.obtenir_pv_max() == 1000
		and joueur.personnage.obtenir_mana_max() == 1000, "PV et mana d'un joueur neuf")
	joueur.free()


func _joueur_complet() -> Node:
	var joueur: Node = Joueur.new()
	var pieces := _une_piece_par_place()
	for place in pieces:
		joueur.personnage.equipement.equiper_objet(place, Butin.cle(pieces[place], "rare"))
	return joueur


# --- En jeu ------------------------------------------------------------------------

func _tester_en_jeu() -> void:
	print("\n-- En jeu --")
	var joueur: Node = root.get_node("Joueur")
	var p: Personnage = joueur.personnage
	joueur.reinitialiser()
	var scene: Node = load("res://scenes/essai.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await _images(5)
	var hud: CanvasLayer = scene.get_node("Hud")
	var butin: Node = scene.get_node("ButinJoueur")
	for cle in joueur.inventaire.vers_dictionnaire():
		joueur.inventaire.retirer(cle, joueur.inventaire.compter(cle))
	hud.bouton_profil.pressed.emit()
	await _images()
	var panneau: Control = hud.panneau_equipement
	var vides: Array = PLACES.map(func(place: String) -> String: return _nom_montre(panneau, place))
	_verifier(vides == ["Tête", "Cou", "Épaules", "Cape", "Torse", "Poignets", "Mains", "Ceinture", "Jambes",
		"Pieds", "Anneau", "Anneau", "Bijou", "Bijou", "Arme", "Bouclier"], "cases vides : %s" % ", ".join(vides))

	var chevalier: Node = scene.get_node("Player/Knight")
	var casque: Node3D = chevalier.find_child("Knight_Helmet", true, false)
	var cape: Node3D = chevalier.find_child("Knight_Cape", true, false)
	_verifier(not casque.visible and not cape.visible, "sans casque ni cape : on ne les voit pas")

	# Clic droit dans le sac, puis clic droit sur la case du profil.
	var pieces := _une_piece_par_place()
	for place in pieces:
		var cle := Butin.avec_tendance(Butin.cle(pieces[place], "epique", 25), "force")
		joueur.inventaire.ajouter(cle)
		hud.objet_utilise.emit(cle)
		pieces[place] = cle
	await _images()
	_verifier(p.equipement.vers_dictionnaire() == pieces and joueur.inventaire.vers_dictionnaire().is_empty(),
		"clic droit dans le sac : les 16 emplacements sont remplis")
	_verifier(casque.visible and cape.visible, "casque et cape portés : on les voit")
	_verifier_la_place(hud)
	_verifier_les_stats(scene, hud, p)
	await _verifier_les_pv(scene, hud, joueur)
	for place in pieces:
		await _clic_droit(_case(panneau, place))
		if p.equipement.obtenir(place) != "" or not joueur.inventaire.possede(pieces[place]):
			_verifier(false, "%s : clic droit dans le profil" % place)
	await _images()
	_verifier(p.equipement.vers_dictionnaire().is_empty() and not casque.visible,
		"clic droit dans le profil : les 16 objets sont revenus dans le sac")

	# Sac plein : l'objet reste porté.
	hud.objet_utilise.emit(pieces["casque"])
	joueur.inventaire.ajouter("dague", joueur.inventaire.nombre_de_cases() - joueur.inventaire.places_prises())
	await _images()
	await _clic_droit(_case(panneau, "casque"))
	_verifier(p.equipement.obtenir("casque") == pieces["casque"], "sac plein : le casque reste sur la tête")

	await _tester_marchand(scene, joueur)
	for i in 5:
		await _images()
	scene.free()


func _case(panneau: Node, place: String) -> Control:
	return panneau.find_child(place, true, false).get_children().filter(
		func(n: Node) -> bool: return n is TextureRect)[0]


func _nom_montre(panneau: Node, place: String) -> String:
	return panneau.find_child(place, true, false).get_children().filter(func(n: Node) -> bool: return n is Label)[0].text


func _clic_droit(case: Control) -> void:
	var point := root.get_final_transform() * case.get_global_rect().get_center()  # l'appui refait la case
	for appuye in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_RIGHT
		clic.pressed = appuye
		clic.position = point
		Input.parse_input_event(clic)
		await process_frame
	await _images(2)


# Avec les noms les plus longs : rien ne déborde ni ne couvre les barres.
func _verifier_la_place(hud: CanvasLayer) -> void:
	var cadre: Rect2 = hud.panneau_profil.get_global_rect()
	var dedans: Array = [hud.panneau_equipement, hud.etiquette_stats_profil, hud.etiquette_identite_profil]
	dedans.append_array(PLACES.map(func(place: String) -> Control: return _case(hud.panneau_equipement, place)))
	_verifier(dedans.all(func(c: Control) -> bool: return cadre.encloses(c.get_global_rect())),
		"profil : tout tient dans le cadre %s" % cadre)
	_verifier(Rect2(0, 0, 1280, 720).encloses(cadre)
		and not cadre.intersects(hud._barre_objets.get_global_rect())
		and not cadre.intersects(hud.barre_sorts.get_global_rect())
		and not cadre.intersects(hud.barre_actions.get_global_rect())
		and not cadre.intersects(hud.barre_pv.get_global_rect()),
		"profil : dans l'écran, sans couvrir les barres ni les boutons")
	var textes: Rect2 = hud.etiquette_stats_profil.get_global_rect()
	_verifier(not textes.intersects(_case(hud.panneau_equipement, "arme").get_global_rect()),
		"profil : les textes ne couvrent pas l'arme")
	var case := _case(hud.panneau_equipement, "casque")
	_verifier(case.self_modulate.is_equal_approx(Color(Catalogue.obtenir_rarete("epique")["couleur"]))
		and case.tooltip_text.contains("Épique") and case.tooltip_text.contains("Armure"),
		"icône à la couleur de la rareté, détail au survol : %s" % case.tooltip_text.replace("\n", " / "))


# Ce que dit le profil est ce que fait le combat.
func _verifier_les_stats(scene: Node, hud: CanvasLayer, p: Personnage) -> void:
	var texte: String = hud.etiquette_stats_profil.text
	# Les caractéristiques ont leurs lignes, sous la vie et la mana (test_caracteristiques.gd).
	var lignes := {}
	for i in hud._caracteristiques.get_child_count() / 2:
		lignes[hud._caracteristiques.get_child(i * 2).text] = hud._caracteristiques.get_child(i * 2 + 1).text
	var lu := RegEx.create_from_string("−(\\d+) %").search(lignes.get("Armure", ""))
	_verifier(lu != null and texte.contains("PV : %d / %d" % [p.obtenir_pv(), p.obtenir_pv_max()])
		and texte.contains("Mana : %d / %d" % [p.obtenir_mana(), p.obtenir_mana_max()]),
		"profil : « %s »" % texte.replace("\n", " / "))
	var combat: Node = scene.get_node("Player/CombatJoueur")
	p.restaurer_tout()
	combat.recevoir_degats(100)
	var perdus := p.obtenir_pv_max() - p.obtenir_pv()
	_verifier(lu != null and perdus == 100 - lu.get_string(1).to_int(), "100 dégâts reçus : %d perdus, comme annoncé" % perdus)
	combat._en_cours = Catalogue.obtenir_capacite("coup_puissant")
	var coup: int = combat._degats("degats")
	combat._en_cours = {}
	# À l'épée, la Force du profil : 1000 points valent un niveau 1, l'arme s'y ajoute (regle_degats.gd),
	# et la compensation multiplie le tout (caracteristiques.gd).
	var base := int(Catalogue.obtenir_capacite("coup_puissant")["degats"])
	var facteur: float = lignes.get("Force", "0").to_float() / 1000.0 + p.bonus_de_degats() / RegleDegats.reglage("budget_par_seconde")
	facteur *= p.compensation("force")
	_verifier(p.bonus_de_degats() > 0 and lignes.get("Force", "0").to_int() > 1000 and absf(coup - base * facteur) <= 1.0,
		"coup puissant : %d dégâts, comme annoncé, arme comprise" % coup)


# Le bonus de vie se gagne, se perd, et sert vraiment.
func _verifier_les_pv(scene: Node, hud: CanvasLayer, joueur: Node) -> void:
	var p: Personnage = joueur.personnage
	# Sa vie, et son Endurance : 1 point, 1 point de vie.
	var collier := Catalogue.obtenir_objet(p.equipement.obtenir("cou"))
	var bonus: int = collier["pv_max"] + roundi(collier["caracteristiques"].get("endurance", 0.0))
	p.restaurer_tout()
	var plein := p.obtenir_pv_max()
	var regeneration: Node = scene.get_node("Player/Regeneration")
	regeneration._temps_calme = 60.0
	var cris: Dictionary = root.get_node("Sons")._dernier
	var cri: int = cris.get("joueur_blesse", -1)
	joueur.desequiper("cou")
	_verifier(bonus > 0 and p.obtenir_pv_max() == plein - bonus and p.obtenir_pv() == p.obtenir_pv_max(),
		"collier enlevé : %d -> %d PV au maximum, barre toujours pleine" % [plein, p.obtenir_pv_max()])
	_verifier(regeneration._temps_calme >= 60.0 and cris.get("joueur_blesse", -1) == cri, "l'enlever n'est pas une blessure")
	await _images()
	_verifier(hud.barre_pv.max_value == p.obtenir_pv_max(), "la barre de vie suit")
	joueur.equiper("cou", joueur.inventaire.vers_dictionnaire().keys()[0])
	p.definir_pv(p.obtenir_pv_max() / 2)
	var moitie := p.obtenir_pv()
	joueur.desequiper("cou")
	joueur.equiper("cou", joueur.inventaire.vers_dictionnaire().keys()[0])
	_verifier(p.obtenir_pv_max() == plein and absi(p.obtenir_pv() - moitie) <= 1, "enlever et remettre ne soigne pas (%d, %d)" % [moitie, p.obtenir_pv()])

	# Le petit coup des gros monstres : une part de la vie, sans celle des bijoux.
	p.restaurer_tout()
	var coup := AutoAttaque.frapper(scene.get_node("Player"), "rare", 0.1)
	_verifier(coup == roundi(p.pv_max_sans_equipement() * RegleDegats.avant_armure(0.1, "rare")) and p.pv_max_sans_equipement() == 1000,
		"coup de 10 %% : %d dégâts pour %d PV, le bonus fait tenir plus longtemps" % [coup, plein])


func _tester_marchand(scene: Node, joueur: Node) -> void:
	print("\n-- Chez Gaspard --")
	var boutique: CanvasLayer = scene.get_node("Boutique")
	var gaspard: Node3D = get_nodes_in_group("pnj").filter(func(n: Node) -> bool: return n.get("id_pnj") == "pnj_marchand")[0]
	joueur.inventaire.charger_dictionnaire({"anneau_vie:rare:5": 1, "cape": 1})
	scene.get_node("Player").global_position = gaspard.global_position + Vector3(1.5, 0, 0)
	boutique.ouvrir(gaspard)
	await _images()
	var pieces: int = joueur.inventaire.pieces
	boutique._vendre("anneau_vie:rare:5")
	boutique._vendre("cape")
	_verifier(joueur.inventaire.vers_dictionnaire().is_empty()
		and joueur.inventaire.pieces == pieces + Marchand.prix_rachat("anneau_vie:rare:5") + Marchand.prix_rachat("cape"),
		"un anneau et une cape se vendent")
	await _images()
	boutique._reprendre("anneau_vie:rare:5", 1)
	_verifier(joueur.inventaire.possede("anneau_vie:rare:5"), "l'anneau se rachète, le même")
	boutique.fermer()
	await _images()
