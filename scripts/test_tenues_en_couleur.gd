extends "res://scripts/test_coiffes.gd"
## =============================================================================
## test_tenues_en_couleur.gd — La couleur de la cape d'elfe et de la robe de magicien
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_tenues_en_couleur.gd
## Ce que chaque couleur donne, mesuré en jeu ; changer de couleur en route ; ce qu'on
## lit ; la course la plus rapide possible contre les murs ; et les deux autres cartes,
## où la couleur ne change rien à ces bonus. La base vient de test_coiffes.gd.

## Couleur : [pour cent, une flèche dorée sur, secondes entre deux boules instantanées].
const COULEURS := {"commun": [15, 5, 10.0], "peu_commun": [17, 5, 9.0], "rare": [19, 4, 8.0], "epique": [22, 4, 7.0], "legendaire": [25, 3, 6.0]}
const CAPE := "cape_elfe:legendaire"
const ROBE := "robe_magicien:legendaire"
const ANNEAU := "anneau_elfique:legendaire"
## Couleur de la robe : pour cent d'attente en moins, pour les trois sorts qu'elle donne.
const DE_SES_SORTS := {"commun": 0, "peu_commun": 4, "rare": 8, "epique": 11, "legendaire": 15}
const PREPARATION := {"rocher_de_feu": 3.0}  # les douze secondes partent quand il tombe
const SES_SORTS := {"teleportation": 6.0, "rocher_de_feu": 12.0, "bouclier_magique": 30.0}


func _lancer() -> void:
	await _ouvrir()
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})
	_donnees.personnage.definir_niveau(10)
	await _mettre("casque", "")
	await _mettre("bouclier", "")
	await _la_cape()
	await _la_robe()
	await _ses_trois_sorts()
	await _chronometrer_ses_sorts()
	await _changer_de_couleur()
	await _ce_qu_on_lit()
	await _au_plus_vite()
	await _les_autres_cartes()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


func _la_cape() -> void:
	print("\n-- La cape : la vitesse et la flèche dorée --")
	for couleur: String in COULEURS:
		await _style(Butin.cle("cape_elfe", couleur), "arc")
		var course := await _courir()
		_pouvoirs._fleches.clear()
		var rangs := range(1, 61).filter(func(_rang: int) -> bool: return _pouvoirs.compter_un_tir(Catalogue.obtenir_capacite("tir_puissant")))
		var une_sur: int = COULEURS[couleur][1]
		_verifier(absf(course - COURSE * (1.0 + COULEURS[couleur][0] / 100.0)) < 0.05 and Styles.valeur(_donnees, "nombre_sauts", 1.0) == 2.0
			and rangs == range(une_sur, 61, une_sur), "%s : %.2f m/s, double saut, une flèche dorée sur %d" % [couleur, course, une_sur])


func _la_robe() -> void:
	print("\n-- La robe : le mana, la préparation et la boule instantanée --")
	await _style("cape_elfe", "baton")
	var mana: int = _donnees.personnage.obtenir_mana_max()
	for couleur: String in COULEURS:
		await _mettre("torse", Butin.cle("robe_magicien", couleur))
		await _preparer()
		var part: float = COULEURS[couleur][0] / 100.0
		_joueur.get_node("Ciblage").choisir(await _poser(Vector3(0.0, 0.0, 10.0), 900000))
		_pouvoirs._instantanee_dans = 0.0
		_combat.lancer("boule_de_feu")
		var tout_de_suite: bool = not _combat.incante()
		var images := 0
		while not _pouvoirs.instantanee_prete() and images < 900:
			if images == 60:
				_combat._recharges.clear()
				_combat.lancer("boule_de_feu")
			await physics_frame
			images += 1
			if images == 61:
				part = part if _combat.incante() and is_equal_approx(_combat._incantation["incantation_s"], 0.4 * (1.0 - part)) else INF
		_verifier(tout_de_suite and part < INF and absf(images / 60.0 - COULEURS[couleur][2]) < 0.1 and _donnees.personnage.obtenir_mana_max() == roundi(mana * (1.0 + part)),
			"%s : %d de mana au lieu de %d, une boule instantanée après %.1f s, les autres préparées %d %% plus vite" % [couleur, _donnees.personnage.obtenir_mana_max(), mana, images / 60.0, COULEURS[couleur][0]])


func _recharge(id: String) -> float:
	return _pouvoirs.adapter(_donnees.capacite(id))["delai_recharge"]


func _ses_trois_sorts() -> void:
	print("\n-- La robe : ses trois sorts reviennent plus vite, ceux de l'arme non --")
	var fautes := []
	var vus := 0
	for arme in ["epee", "arc", "arbalete", "baton"]:
		for anneau in ["", ANNEAU]:
			await _style("robe_magicien", arme)
			await _mettre("bouclier", anneau)
			var barre: Array = _donnees.personnage.sorts.obtenir_barre()
			var blanche := barre.map(_recharge)
			for couleur: String in DE_SES_SORTS:
				await _mettre("torse", Butin.cle("robe_magicien", couleur))
				for i in barre.size():
					var voulu: float = blanche[i] * (1.0 - DE_SES_SORTS[couleur] / 100.0 if SES_SORTS.has(barre[i]) else 1.0)
					vus += 1
					if not is_equal_approx(_recharge(barre[i]), voulu) or SES_SORTS.has(barre[i]) and not is_equal_approx(blanche[i], SES_SORTS[barre[i]] * (0.75 if anneau != "" else 1.0)):
						fautes.append("%s, %s, %s : %.3f s au lieu de %.3f" % [arme, couleur, barre[i], _recharge(barre[i]), voulu])
	await _mettre("bouclier", "")
	_verifier(vus == 240 and fautes.is_empty(), "quatre armes, cinq couleurs, sans et avec l'anneau : les deux réductions se multiplient %s" % [fautes.slice(0, 5)])


# La touche tenue, les secondes entre deux départs.
func _chronometrer_ses_sorts() -> void:
	print("\n-- Chronométré en jeu, la touche tenue --")
	for cas in [["robe_magicien", "", 1.0], [ROBE, "", 0.85], ["robe_magicien", ANNEAU, 0.75], [ROBE, ANNEAU, 0.6375]]:
		await _style(cas[0], "baton")
		await _mettre("bouclier", cas[1])
		var lus := {}
		for id: String in SES_SORTS:
			await _preparer()
			var departs := []
			for image in 1860:
				if _combat.lancer(id):
					departs.append(image)
					_joueur.global_position = PLAINE
					if departs.size() == 2:
						break
				await physics_frame
			lus[id] = (departs[1] - departs[0]) / 60.0 if departs.size() == 2 else INF
		var justes := SES_SORTS.keys().all(func(id: String) -> bool: return absf(lus[id] - SES_SORTS[id] * cas[2] - PREPARATION.get(id, 0.0)) < 0.04)
		_verifier(justes, "robe %s, %s : %s" % ["orange" if cas[0] == ROBE else "blanche", "anneau orange" if cas[1] != "" else "sans anneau", ", ".join(lus.keys().map(func(id: String) -> String: return "%s %.2f s" % [id, lus[id]]))])
	await _mettre("bouclier", "")


func _changer_de_couleur() -> void:
	print("\n-- Changer de couleur en route --")
	await _style("cape_elfe", "arc")
	await _preparer()
	_pouvoirs._fleches = {"tir_puissant": 2}
	var allures := []
	Input.action_press("avancer")
	await _temps(0.3)
	for cape in ["cape_elfe", CAPE, "cape_elfe:rare", CAPE, "cape_elfe"]:
		await _mettre("torse", cape)
		await physics_frame
		await physics_frame
		allures.append(snappedf(Vector2(_joueur.velocity.x, _joueur.velocity.z).length(), 0.01))
	Input.action_release("avancer")
	_verifier(allures == [11.5, 12.5, 11.9, 12.5, 11.5], "la vitesse suit aussitôt, dans les deux sens %s" % [allures])
	await _mettre("torse", CAPE)
	_verifier(_pouvoirs._fleches == {"tir_puissant": 2} and _pouvoirs.compter_un_tir(Catalogue.obtenir_capacite("tir_puissant")), "les flèches déjà tirées comptent encore : la troisième est dorée")

	await _style("robe_magicien", "baton")
	_pouvoirs._instantanee_dans = 5.0
	_donnees.personnage.definir_mana(200)
	for i in 10:
		await _mettre("torse", ROBE if i % 2 == 0 else "robe_magicien")
	_verifier(absi(_donnees.personnage.obtenir_mana() - 200) <= 10, "dix changements ne donnent pas de mana (200, puis %d)" % _donnees.personnage.obtenir_mana())
	_verifier(_pouvoirs._instantanee_dans > 4.0 and _pouvoirs._instantanee_dans <= 5.0, "ni de boule instantanée (encore %.1f s)" % _pouvoirs._instantanee_dans)
	await _mettre("torse", ROBE)
	_combat._recharges = {"bouclier_magique": 17.0, "baiser_dragon": 100.0}
	_s_equiper_tout_de_suite("robe_magicien")
	var blanche := [_combat._recharges["bouclier_magique"], _combat._recharges["baiser_dragon"]]
	_s_equiper_tout_de_suite(ROBE)
	var orange := [_combat._recharges["bouclier_magique"], _combat._recharges["baiser_dragon"]]
	_verifier(is_equal_approx(blanche[0], 20.0) and is_equal_approx(orange[0], 17.0) and blanche[1] == 100.0 and orange[1] == 100.0,
		"en pleine recharge, la robe orange ne compte que pour le temps où elle est portée %s %s" % [blanche, orange])
	_combat._recharges.clear()


func _s_equiper_tout_de_suite(cle: String) -> void:
	_donnees.inventaire.ajouter(cle)
	_donnees.equiper("torse", cle)
	_donnees.actualiser_le_style()


func _ce_qu_on_lit() -> void:
	print("\n-- Ce que dit l'info-bulle, dans le sac et chez Gaspard --")
	await _style("cape_elfe", "arc")  # il porte une cape blanche : chaque objet dit ses nombres à lui
	var fournisseur: RefCounted = load("res://scripts/fournisseur_donnees_personnage_joueur.gd").new(_donnees)
	var fautes := []
	for couleur: String in COULEURS:
		var valeurs: Array = COULEURS[couleur]
		for cas in [["cape_elfe", "Elfe : +%d %% de vitesse, double saut. Une flèche ou une boule de feu sur %d est dorée et fait le double de dégâts, sauf l'explosion." % [valeurs[0], valeurs[1]]],
				["robe_magicien", "Magicien : une boule de feu instantanée toutes les %d s, les autres préparées %d %% plus vite, +%d %% de mana." % [valeurs[2], valeurs[0], valeurs[0]]
					+ ("" if couleur == "commun" else " Téléportation, Rocher de feu et bouclier magique : %d %% d'attente en moins." % DE_SES_SORTS[couleur])]]:
			var cle := Butin.cle(cas[0], couleur)
			_donnees.inventaire.ajouter(cle)
			var case: Array = fournisseur.obtenir_inventaire().filter(func(c: Dictionary) -> bool: return c.get("cle", "") == cle)
			var lu: String = fournisseur._effets(Catalogue.obtenir_objet(cle))[0]
			if lu != cas[1] or case.is_empty() or not cas[1] in case[0]["detail"]:
				fautes.append(lu)
			elif couleur in ["commun", "legendaire"]:
				print("    %s" % lu)
	_verifier(fautes.is_empty(), "les deux tenues, cinq couleurs %s" % [fautes])


func _au_plus_vite() -> void:
	print("\n-- Cape orange et couronne orange --")
	await _style(CAPE, "arc")
	await _mettre("casque", "couronne_elfe:legendaire")
	var course := await _courir()
	var arbre: Node = _joueur.get_node("ArbreAnimation")
	await _preparer()
	Input.action_press("avancer")
	await _temps(0.5)
	var melange := arbre.tree_root.get_node("course") as AnimationNodeBlendSpace2D
	var clip := String((melange.get_blend_point_node(melange.find_blend_point_by_name("avant")) as AnimationNodeAnimation).animation).get_file()
	var glisse: float = _joueur.vitesse / (float(arbre.get("parameters/foulee/scale")) * float(arbre._allures[clip]))
	Input.action_release("avancer")
	_verifier(absf(course - 14.375) < 0.05 and absf(glisse - 1.0) < 0.02, "%.2f m/s, au lieu de 13,2 avec la cape blanche, et les pieds suivent le sol (%.2f)" % [course, glisse])
	_donnees.ameliorations.charger_dictionnaire({"acquises": {"vitesse": 4}, "paliers_choisis": 2})
	await _temps(0.1)
	print("  avec les quatre cartes de vitesse en plus : %.2f m/s" % _joueur.vitesse)
	await _contre_les_murs(CAPE, ["", "esquive", "bond"])
	_donnees.ameliorations.charger_dictionnaire({"paliers_choisis": 2})


func _les_autres_cartes() -> void:
	print("\n-- Les deux autres cartes gardent leurs bonus --")
	for carte in ["essai", "jeu"]:
		var scene: String = Cartes.CARTES[carte]["scene"]
		change_scene_to_file(scene)
		for i in 900:
			await process_frame
			if current_scene != null and current_scene.scene_file_path == scene:
				break
		await _temps(0.5)
		var lus := []
		for couleur in ["commun", "legendaire"]:
			var valeurs := []
			for tenue in ["cape_elfe", "robe_magicien"]:
				await _mettre("torse", Butin.cle(tenue, couleur))
				await _temps(0.1)
				valeurs.append([current_scene.get_node("Player").vitesse, ["vitesse", "nombre_sauts", "mana_max", "incantation"].map(func(nom: String) -> float: return Styles.valeur(_donnees, nom, 1.0)),
					Catalogue.obtenir_objet(Butin.cle(tenue, couleur))["description"]])
			lus.append(valeurs)
		_verifier(not Styles.actif() and lus[0] == lus[1] and not "{" in str(lus), "%s : blanche ou orange, la même vitesse et les mêmes bonus %s" % [carte, lus[0]])
