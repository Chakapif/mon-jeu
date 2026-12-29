extends SceneTree
## =============================================================================
## test_regle_degats.gd — Toutes les attaques suivent la même règle de dégâts
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_regle_degats.gd
## Recalcule le tableau complet et l'affiche. Une attaque ajoutée ou changée qui
## sort de la règle (data/regle_degats.json) fait échouer le test, avec le nombre
## attendu à côté du sien.

const Regle := preload("res://scripts/regle_degats.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const AutoAttaque := preload("res://scripts/auto_attaque.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Butin := preload("res://scripts/butin.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const DONNEES := "res://scripts/bdd/data/"
const NIVEAUX := [1, 10, 30, 60]
## Combien de temps un squelette tient, en secondes : [au moins, au plus].
const TIENT_S := [2.0, 5.0]
## Un gros, qui remplace dans une vague au moins GROS_POIDS petits (« poids_vague »,
## pnjs.json), tient plus longtemps : c'est voulu, mais jamais plus que ça.
const GROS_POIDS := 4
const GROS_TIENT_S := [5.0, 8.0]

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
	await process_frame


func _json(fichier: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DONNEES + fichier))


func _base(id: String) -> int:
	return int(Catalogue.obtenir_capacite(id)["degats"])


func _lancer() -> void:
	Catalogue.choisir_reglages("")
	await _carte_de_jeu()
	Catalogue.choisir_reglages("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])
	_heros()
	_demandes()
	_enchainements()
	_ennemis()
	_vie_des_ennemis()
	_morts_annoncees()
	await _en_vrai()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Sans la règle -------------------------------------------------------------

func _carte_de_jeu() -> void:
	print("\n-- Carte de jeu : rien ne change --")
	var p := Personnage.depuis_classe("Essai", Personnage.CLASSE_PAR_DEFAUT)
	_verifier(not Regle.active() and not Regle.vie_active() and p.degats_de(50, 7) == 57 and p.degats_subis(6) == 6,
		"règle éteinte : 50 + 7 = %d ; un coup de 6 en retire %d" % [p.degats_de(50, 7), p.degats_subis(6)])


# --- Le héros ------------------------------------------------------------------

func _heros() -> void:
	print("\n-- Chaque attaque du joueur suit la règle (base, par cible) --")
	_verifier(Regle.active() and Regle.vie_active(), "règle et vie en secondes allumées sur la carte d'essai")
	for a in Regle.attaques():
		_verifier(Regle.dans_la_regle(a), "%s : %d (la règle donne %.0f)%s" % [a["nom"], a["degats"], Regle.attendu(a),
			", explosion %d" % a["degats_explosion"] if Regle.en_zone(a) else ""])
	var fausse := Catalogue.obtenir_capacite("foudre").duplicate()
	fausse["degats"] = 150
	_verifier(not Regle.dans_la_regle(fausse), "une foudre à 150 serait refusée")
	_l_exception()
	print("\n-- L'arme compte autant pour toutes --")
	for niveau: int in NIVEAUX:
		var parts := Regle.attaques().map(func(a) -> float:
			return Regle.facteur(Regle.facteur_du_niveau(niveau), Regle.arme_du_niveau(niveau)) \
				/ Regle.facteur(Regle.facteur_du_niveau(niveau), 0))
		_verifier(parts.max() - parts.min() < 0.001 and absf(parts[0] - 4.0 / 3.0) < 0.01,
			"niveau %d : une arme commune à niveau donne +%.0f %% à toutes" % [niveau, (parts[0] - 1.0) * 100.0])
	var avant := 0.0
	var pas := []
	for niveau in range(1, Catalogue.niveau_max() + 1):
		var ici := Regle.facteur(Regle.facteur_du_niveau(niveau), Regle.arme_du_niveau(niveau))
		if niveau > 1:
			pas.append(ici - avant)
		avant = ici
	_verifier(pas.min() > 0.05 and pas.max() < 0.2, "du niveau 1 au 60 : chaque niveau ajoute de %.0f à %.0f %% de la base, sans saut" % [
		pas.min() * 100.0, pas.max() * 100.0])


# La touche 1 en zone, à dégâts pleins : un outil de test, déclaré par son nom.
func _l_exception() -> void:
	_verifier(_json("regle_degats.json")["exceptions"] == [Regle.TOUCHE_1], "une seule exception déclarée : %s" % Regle.TOUCHE_1)
	for id in ["coup_puissant", "tir_puissant", "foudre"]:
		var fiche := Catalogue.obtenir_capacite(id)
		var en_zone := Regle.touche_1(fiche)
		_verifier(Regle.en_zone(en_zone) and Regle.dans_la_regle(en_zone) and Regle.attendu(en_zone) == Regle.attendu(fiche),
			"%s en zone par la touche 1 : acceptée" % fiche["nom"])
		var non_declaree := fiche.merged({"rayon_explosion": 5.0, "degats_explosion": fiche["degats"]})
		_verifier(not Regle.dans_la_regle(non_declaree), "%s avec la même zone, sans l'exception : refusée" % fiche["nom"])


# Les nombres donnés par l'utilisateur, et l'ordre voulu entre les attaques.
func _demandes() -> void:
	print("\n-- Ce qui a été demandé --")
	var boule := _base("boule_de_feu")
	var foudre := _base("foudre")
	_verifier(boule == 135 and 5 * boule == 675 and foudre == 225, "boule de feu : %d par cible, %d sur cinq ; foudre : %d" % [
		boule, 5 * boule, foudre])
	_verifier(boule < foudre and 2 * boule > foudre, "une cible : foudre ; dès deux : boule de feu (%d)" % (2 * boule))
	var par_s := func(id: String) -> float: return _base(id) / Regle.cycle(Catalogue.obtenir_capacite(id))
	_verifier(par_s.call("foudre") >= 1.45 * par_s.call("tir_puissant"), "incanter : %.0f par seconde contre %.0f" % [
		par_s.call("foudre"), par_s.call("tir_puissant")])
	_verifier(_base("tir_puissant") > _base("lancer_poignards")
		and par_s.call("tir_puissant") <= par_s.call("lancer_poignards"),
		"tir puissant : un plus gros coup que les poignards, pas plus par seconde")
	_verifier(_base("coup_puissant") > _base("tir_puissant"), "au contact, le coup puissant fait plus que le tir (%d, %d)" % [
		_base("coup_puissant"), _base("tir_puissant")])


# Le meilleur enchaînement d'une minute, coup automatique compris.
func _enchainements() -> void:
	print("\n-- Incanter rapporte, dans un vrai enchaînement (60 s, une cible) --")
	for style in [["épée", "coup_puissant", ""], ["arc", "tir_puissant", "_distance"]]:
		var gestes := [Catalogue.obtenir_capacite(style[1]), Catalogue.obtenir_capacite("lancer_poignards")]
		var sorts := [Catalogue.obtenir_capacite("boule_de_feu"), Catalogue.obtenir_capacite("foudre")]
		var auto := int(Catalogue.reglage("auto_attaque_degats" + style[2]))
		var intervalle := Catalogue.reglage("auto_attaque_intervalle%s_s" % style[2])
		var par_s := []
		for fiches: Array in [gestes, gestes + sorts]:
			var compte := {}
			var barre := VieSelonNiveau.enchainer(fiches, 60.0, compte, auto / intervalle)
			par_s.append((barre + VieSelonNiveau.auto_attaques(auto, intervalle,
				60.0 - compte.get("incantation_s", 0.0))) / 60.0)
		_verifier(par_s[1] >= par_s[0] * 1.15, "%s : %.0f par seconde sans incanter, %.0f avec les sorts (%+.0f %%)" % [
			style[0], par_s[0], par_s[1], (par_s[1] / par_s[0] - 1.0) * 100.0])


# --- Les ennemis ---------------------------------------------------------------

func _ennemis() -> void:
	print("\n-- Les coups des ennemis, en part de la vie du héros --")
	var vie := float(Catalogue.obtenir_classe(Personnage.CLASSE_PAR_DEFAUT)["points_de_vie"])
	for pnj in Catalogue.lister_pnjs():
		if pnj["attitude"] == "hostile" and int(pnj["degats"]) > 0:
			var voulu := vie * Regle.part_reguliere(pnj["cadence_attaque"])
			_verifier(absf(int(pnj["degats"]) - voulu) <= maxf(voulu * Regle.reglage("marge"), 0.5),
				"%s : %d sur %d, toutes les %.1f s (la règle donne %.0f)" % [
					pnj["nom"], pnj["degats"], vie, pnj["cadence_attaque"], voulu])
		var geste: Dictionary = pnj.get("geste_annonce", {})
		if not geste.is_empty():
			_proche("%s, gros coup annoncé %.1f s" % [pnj["nom"], geste["annonce_s"]],
				geste["degats_part"], Regle.part_annoncee(geste["annonce_s"]))
	_proche("griffe de Cethiel, morsure et crachat du dragon", AutoAttaque.part(), Regle.part_reguliere(AutoAttaque.intervalle()))
	for id: String in _json("gardiens_iles.json")["monstres"]:
		var fiche: Dictionary = _json("gardiens_iles.json")["monstres"][id]
		_proche("%s, annoncé %.1f s" % [Catalogue.obtenir_pnj(id)["nom"], fiche["annonce_s"]],
			fiche["degats_part"], Regle.part_annoncee(fiche["annonce_s"]))


func _proche(nom: String, part: float, voulue: float) -> void:
	_verifier(absf(part - voulue) <= voulue * Regle.reglage("marge"),
		"%s : %.1f %% (la règle donne %.1f %%)" % [nom, part * 100.0, voulue * 100.0])


# Deux budgets, l'arme de référence à niveau : c'est la vie retirée par seconde.
func _vie_des_ennemis() -> void:
	print("\n-- Combien de temps ils tiennent --")
	# Avec les caractéristiques, sa force vient de tout ce qu'il porte, plus de l'arme seule :
	# 9,6 % de plus en peu commun, 19,2 % en rare. Il frappe donc à 1 % près comme avant.
	_verifier(Caracteristiques.actif() and is_equal_approx(Regle.vie(1.0, 1, "peu_commun"), 85.76)
		and is_equal_approx(Regle.vie(1.0, 1, "rare"), 91.52),
		"par seconde voulue, au niveau 1 : 85,76 de vie pour un équipement peu commun, 91,52 pour un rare (%.2f, %.2f)" % [
			Regle.vie(1.0, 1, "peu_commun"), Regle.vie(1.0, 1, "rare")])
	Catalogue.forcer_systeme(Caracteristiques.SYSTEME, false)
	_verifier(is_equal_approx(Regle.vie(1.0, 1, "peu_commun"), 85.0) and is_equal_approx(Regle.vie(1.0, 1, "rare"), 92.0),
		"caractéristiques éteintes : 85 de vie avec une arme peu commune, 92 avec une rare")
	Catalogue.forcer_systeme(Caracteristiques.SYSTEME, true)
	for pnj in Catalogue.lister_pnjs():
		if pnj["famille"] == "squelette" and pnj["attitude"] == "hostile" and not pnj["essai"]:
			var vies := NIVEAUX.map(func(n) -> String:
				return str(roundi(Regle.vie(pnj["tient_s"], n, Regle.rarete_de_reference(pnj["id"], pnj["famille"])))))
			var bornes: Array = GROS_TIENT_S if pnj["poids_vague"] >= GROS_POIDS else TIENT_S
			_verifier(pnj["tient_s"] >= bornes[0] and pnj["tient_s"] <= bornes[1],
				"%s : %.0f s (de %.0f à %.0f), soit %s PV aux niveaux 1, 10, 30, 60" % [
					pnj["nom"], pnj["tient_s"], bornes[0], bornes[1], ", ".join(PackedStringArray(vies))])


func _morts_annoncees() -> void:
	print("\n-- Aucune mort en un coup sans une longue annonce --")
	var boss: Dictionary = Catalogue.obtenir_pnj("dragon_boss")["boss"]
	var dragon := _json("dragon_attaques.json")
	for coup in [["souffle de Cethiel", boss["souffle"]["annonce"]], ["charge de Cethiel", boss["charge"]["annonce"]],
			["météorites de Cethiel", _json("boss_meteores.json")["annonce"]], ["piqué du dragon", dragon["pique"]["annonce_s"]],
			["mur de feu", dragon["mur"]["annonce_s"]], ["mur de feu, contre Cethiel", dragon["mur_boss"]["annonce_s"]],
			["mur de feu, en chasse", dragon["mur_chasse"]["annonce_s"]]]:
		_verifier(coup[1] >= Regle.reglage("mortel_annonce_min_s"), "%s : annoncé %.1f s" % coup)


# --- Sur la carte d'essai -------------------------------------------------------

func _en_vrai() -> void:
	print("\n-- Sur la carte d'essai --")
	var scene: Node = load("res://scenes/essai.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await _images(20)
	var joueur: CharacterBody3D = scene.get_node("Player")
	var p: Personnage = root.get_node("Joueur").personnage
	_verifier(Commandes.executer("/degats").contains("Foudre") and not Commandes.executer("/degats 30").contains("HORS")
		and Commandes.executer("/degats zut").begins_with("Usage"), "la commande /degats affiche le tableau")
	print(Commandes.executer("/degats 30").indent("       "))
	for niveau: int in [1, 30]:
		p.perdre_les_niveaux()
		p.gagner_niveaux(niveau - 1)
		p.equipement.equiper_objet("arme", Butin.cle("epee", "commun", niveau))
		await _images(2)
		await _un_squelette(scene, joueur, p, niveau)
		_info_bulle(scene, p, niveau)
		await _duree_d_un_combat(scene, joueur, p, niveau)
	_a_equipement_egal(p)
	await _la_vie_suit(scene, p)
	await _la_part_ne_bouge_pas(scene, p)
	await _tableau(joueur, p)
	scene.free()


# Un vrai coup et une vraie flèche retirent la même part de vie à tout niveau.
func _un_squelette(scene: Node, joueur: CharacterBody3D, p: Personnage, niveau: int) -> void:
	for id in ["squelette_guerrier", "squelette_arbaletrier"]:
		var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
		ennemi.id_pnj = id
		scene.add_child(ennemi)
		ennemi.set_physics_process(false)
		ennemi.global_position = joueur.global_position + Vector3(1.0, 0.0, 0.0)
		ennemi._joueur = joueur
		await _images(1)
		p.restaurer_tout()
		if ennemi.attaque.is_empty():
			ennemi._impact_dans = 0.0
			ennemi._attaquer(0.1, Vector3.LEFT, true)
		else:
			ennemi._tirer()
			for tir in get_nodes_in_group("projectiles_ennemis"):
				tir._frapper(joueur, joueur.global_position)
		var part := float(p.obtenir_pv_max() - p.obtenir_pv()) / p.obtenir_pv_max()
		var voulue := Regle.avant_armure(Regle.part_reguliere(ennemi.cadence_attaque), "peu_commun")
		_verifier(absf(part - voulue) < 0.002, "niveau %d, %s : sans armure, un coup retire %.1f %% de la vie (règle %.1f %%)" % [
			niveau, ennemi.donnees["nom"], part * 100.0, voulue * 100.0])
		ennemi.free()


# Le héros porte ce que porte celui pour qui les ennemis sont réglés ; "" : plus rien.
func _porter(p: Personnage, rarete: String, niveau := 1, arme := "epee") -> void:
	for emplacement in Catalogue.lister_emplacements():
		p.equipement.retirer_objet(emplacement["id"])
	var portes := Regle.objets_de_reference(rarete, niveau, arme) if rarete != "" else {}
	for place: String in portes:
		p.equipement.equiper_objet(place, portes[place])


# Avec un équipement complet, un ennemi ne tient jamais plus longtemps que ses secondes
# voulues, quelle que soit l'arme. Critiques et hâte sont comptés en moyenne.
func _a_equipement_egal(p: Personnage) -> void:
	for rarete: String in ["peu_commun", "rare", "epique"]:
		var pire := 0.0
		var ici := ""
		for niveau: int in NIVEAUX:
			p.perdre_les_niveaux()
			p.gagner_niveaux(niveau - 1)
			for arme: String in ["epee", "arc", "baton"]:
				_porter(p, rarete, niveau, arme)
				var coup := p.degats_de(100000, p.bonus_de_degats(), Caracteristiques.de_l_arme(arme)) / 100000.0
				coup *= (1.0 + p.caracteristique(Caracteristiques.CRITIQUE)
					* (float(Caracteristiques.reglage("critique_multiplie")) - 1.0)) * (1.0 + p.hate())
				var tient := Regle.vie(1.0, niveau, rarete) \
					/ (coup * Regle.reglage("budget_par_seconde") * Regle.reglage("ennemi_budgets"))
				if tient > pire:
					pire = tient
					ici = "%s, niveau %d" % [arme, niveau]
		_verifier(pire > 0.9 and pire < 1.001, "équipement complet %s : une seconde voulue en dure au plus %.3f (%s)" % [
			Catalogue.obtenir_rarete(rarete)["nom"], pire, ici])
	_porter(p, "")


# La touche 1 dès qu'elle est prête, l'arme qui frappe seule, un squelette immobile.
func _duree_d_un_combat(scene: Node, joueur: CharacterBody3D, p: Personnage, niveau: int) -> void:
	var combat: Node = joueur.get_node("CombatJoueur")
	joueur.global_position = Vector3(30.0, 1.0, -20.0)
	await _images(60)
	for arme in ["epee", "arc"]:
		_porter(p, "peu_commun", niveau, arme)
		for id in ["squelette_bretteur", "squelette_hache"]:
			var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
			ennemi.id_pnj = id
			ennemi.set_meta("poste_bulle", true)
			scene.add_child(ennemi)
			ennemi.set_physics_process(false)
			ennemi.niveaux_donnes = 0
			ennemi.global_position = joueur.global_position + joueur.devant() * 1.6
			await _images(150)  # les recharges sont finies
			p.restaurer_tout()
			joueur.get_node("Ciblage").attaquer(ennemi)
			var images := 0
			while ennemi.est_vivant() and images < 900:
				combat.lancer("coup_puissant")
				await physics_frame
				images += 1
			var tient: float = ennemi.donnees["tient_s"]
			_verifier(images / 60.0 >= tient - 1.9 and images / 60.0 <= tient + 1.0, "niveau %d, %s : %s (%d PV) tombe en %.1f s (voulu %.0f s)" % [
				niveau, arme, ennemi.donnees["nom"], ennemi.pv_max, images / 60.0, tient])
			ennemi.free()
	_porter(p, "")


# Le héros change de niveau : la vie suit, la part restante ne bouge pas, et ce
# n'est pas un coup. Sans la vie en secondes, la fiche ; une vague ajoute sa hausse.
func _la_vie_suit(scene: Node, p: Personnage) -> void:
	p.perdre_les_niveaux()
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	scene.add_child(ennemi)
	ennemi.set_physics_process(false)
	await _images(1)
	var depart: int = ennemi.pv_max
	ennemi.subir_degats(roundi(depart / 4.0))
	p.gagner_niveaux(9)
	# À 1 % près : les niveaux passent un par un, et la vie est arrondie à chacun.
	var reste: float = float(ennemi.personnage.obtenir_pv()) / ennemi.pv_max
	_verifier(depart == 343 and ennemi.pv_max == 652 and absf(reste - 0.75) <= 0.01,
		"niveau 1 puis 10 : %d puis %d PV, il en reste toujours les trois quarts (%d)" % [
			depart, ennemi.pv_max, ennemi.personnage.obtenir_pv()])
	ennemi.renfort_vie = 1.5
	ennemi.accorder_sa_vie()
	_verifier(ennemi.pv_max == 978, "hausse d'une vague de 50 %% : %d PV" % ennemi.pv_max)
	# Deux interrupteurs. Sans la règle des dégâts, les caractéristiques s'éteignent aussi :
	# le héros de référence redevient celui d'avant (646 PV, et non 652).
	Catalogue.forcer_systeme("regle_degats", false)
	ennemi.accorder_sa_vie()
	_verifier(ennemi.pv_max == 969 and p.degats_de(50, 7) == p.degats_au_niveau(50) + 7 and p.degats_subis(6) == 6,
		"règle des dégâts éteinte seule : les dégâts d'avant, la vie en secondes reste (%d PV)" % ennemi.pv_max)
	Catalogue.forcer_systeme("regle_degats", true)
	Catalogue.forcer_systeme("vie_en_secondes", false)
	ennemi.accorder_sa_vie()
	_verifier(ennemi.pv_max == roundi(75 * 1.5) and p.degats_subis(6) > 6,
		"vie en secondes éteinte seule : la vie de sa fiche (%d PV), la règle des dégâts reste" % ennemi.pv_max)
	var neuf: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	neuf.id_pnj = "squelette_guerrier"
	scene.add_child(neuf)
	_verifier(neuf.pv_max == 75 and not p.niveau_change.get_connections().any(func(c) -> bool:
		return c["callable"].get_object() == neuf), "éteinte à l'arrivée : sa vie ne suit plus le niveau")
	neuf.free()
	Catalogue.forcer_systeme("vie_en_secondes", true)
	# Sa mort donne un niveau, qui rappelle la même fonction : une seule annonce.
	var annonces := []
	ennemi.personnage.pv_change.connect(func(pv: int, _m: int) -> void: annonces.append(pv))
	var niveau := p.obtenir_niveau()
	ennemi.subir_degats(100000)
	_verifier(annonces == [0] and p.obtenir_niveau() == niveau + 1, "sa mort s'annonce une fois, et donne un niveau")
	ennemi.free()


# Blessé à 40 %, chaque ennemi de la table garde sa part à chaque niveau du héros (à
# l'arrondi d'un point de vie près), qu'une vague l'ait renforcé ou non.
func _la_part_ne_bouge_pas(scene: Node, p: Personnage) -> void:
	for fiche: Dictionary in Catalogue.filtrer_pnjs(func(f: Dictionary) -> bool: return f.get("tient_s", 0.0) > 0.0):
		for vague: float in [1.0, 1.5]:
			p.perdre_les_niveaux()
			var ennemi := Apparition.creer(fiche["id"])
			scene.add_child(ennemi)
			ennemi.set_physics_process(false)
			ennemi.renforcer(vague, 1.0)
			await _images(1)
			var vie: Personnage = ennemi.personnage
			var au_depart := vie.obtenir_pv_max()
			vie.definir_pv(roundi(au_depart * 0.4))
			var ecart := 0.0  # au pire, en points de vie
			for niveau in Catalogue.niveau_max() - 1:
				var part := float(vie.obtenir_pv()) / vie.obtenir_pv_max()
				p.gagner_niveaux(1)
				ecart = maxf(ecart, absf(vie.obtenir_pv() - part * vie.obtenir_pv_max()))
			_verifier(vie.obtenir_pv_max() > au_depart and ecart <= 0.51,
				"%s, vague × %.1f : de %d à %d PV en %d niveaux, sa part passe de 40 à %.1f %%" % [fiche["nom"], vague,
					au_depart, vie.obtenir_pv_max(), Catalogue.niveau_max() - 1, 100.0 * vie.obtenir_pv() / vie.obtenir_pv_max()])
			ennemi.free()


# L'info-bulle et le profil annoncent ce que le combat inflige.
func _info_bulle(scene: Node, p: Personnage, niveau: int) -> void:
	var combat: Node = scene.get_node("Player/CombatJoueur")
	var donnees = scene.get_node("Hud").fournisseur_donnees
	combat._en_cours = Catalogue.obtenir_capacite("boule_de_feu")
	var coup: int = combat._degats("degats")
	combat._en_cours = {}
	var bulle: String = donnees._detail_du_sort("boule_de_feu")
	_verifier(coup == roundi(135 * Regle.facteur(p.facteur_de_degats(), p.bonus_de_degats()))
		and bulle.contains("Dégâts : %d" % coup), "niveau %d : boule de feu %d par cible, info-bulle « %s »" % [
			niveau, coup, bulle.replace("\n", " / ")])


# Le tableau complet : une arme commune à niveau, un squelette guerrier et Cethiel.
func _tableau(joueur: CharacterBody3D, p: Personnage) -> void:
	for niveau: int in NIVEAUX:
		p.perdre_les_niveaux()
		p.gagner_niveaux(niveau - 1)
		p.equipement.equiper_objet("arme", Butin.cle("epee", "commun", niveau))
		await _images(2)
		var cethiel := VieSelonNiveau.vie_pour(joueur, VieSelonNiveau.reglage("cethiel_duree_s"), "rare")
		var squelette := roundi(Regle.vie(Catalogue.obtenir_pnj("squelette_guerrier")["tient_s"], niveau, "peu_commun"))
		var facteur := Regle.facteur(p.facteur_de_degats(), p.bonus_de_degats())
		print("\nNiveau %d, arme +%d, squelette %d PV, Cethiel %d PV" % [niveau, p.bonus_de_degats(), squelette, cethiel])
		print("| Attaque | Base | Par lancement | Par s | Par mana | Guerrier | Cethiel | 1, 2, 3 et 5 cibles |\n|---|---|---|---|---|---|---|---|")
		for a in Regle.attaques():
			var coup := roundi(int(a["degats"]) * facteur)
			var totaux := [1, 2, 3, 5].map(func(n) -> int: return coup * (n if Regle.en_zone(a) else 1))
			print("| %s | %d | %d | %.0f | %s | %.0f %% | %.1f %% | %s |" % [a["nom"], a["degats"], coup, coup / Regle.cycle(a),
				"-" if a["cout_mana"] == 0 else "%.1f" % (coup / float(a["cout_mana"])),
				100.0 * coup / squelette, 100.0 * coup / cethiel,
				", ".join(PackedStringArray(totaux.map(str)))])
