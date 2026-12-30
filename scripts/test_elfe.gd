extends "res://scripts/test_six_sorts.gd"
## =============================================================================
## test_elfe.gd — L'elfe au milieu de la foule, avant son coup ultime
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_elfe.gd
## La flèche qui traverse les premiers de la file, la flèche explosive, le piqué sur la foule, et
## le premier sort plus rapide en plein bond. Allumées : test_quatre_coups_elfe.gd. La base vient
## de test_six_sorts.gd.

const Projectile := preload("res://scripts/projectile.gd")
const Calques := preload("res://scripts/calques.gd")
const Explosion := preload("res://scripts/explosion.gd")
const TIRS := {"arc": "tir_puissant", "arbalete": "tir_rapide"}
const EXPLOSIVE := "fleche_explosive"


func _lancer() -> void:
	await _ouvrir()
	await _au_niveau(10)
	await _la_fleche_traverse()
	await _elle_compte_un_seul_tir()
	await _elle_fait_revenir_la_fleche_explosive()
	await _la_fleche_explosive()
	await _le_pique()
	await _ses_gros_coups_dans_la_foule()
	await _le_premier_sort_en_plein_bond()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


# Un mur en travers, devant le héros.
func _dresser_un_mur(devant: float) -> StaticBody3D:
	var mur := StaticBody3D.new()
	mur.collision_layer = Calques.DECOR
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(12.0, 8.0, 0.5)
	mur.add_child(forme)
	current_scene.add_child(mur)
	mur.global_position = _joueur.global_position + Vector3(0.0, 2.0, devant)
	return mur


func _faire_silence() -> void:
	for lecteur: AudioStreamPlayer3D in root.get_node("Sons")._lecteurs_3d:
		lecteur.stop()


# Vrai si le son [param evenement] est en train de sonner.
func _sonne(evenement: String) -> bool:
	var sons: Node = root.get_node("Sons")
	return sons._lecteurs_3d.any(func(l: AudioStreamPlayer3D) -> bool:
		return l.playing and l.stream.resource_path in sons.evenements[evenement]["fichiers"])


# Tire le premier sort de l'arme et attend que la flèche soit au bout.
func _tirer_le_premier_sort() -> void:
	_combat.lancer_case(0)
	await _temps(2.0)


# Combien d'ennemis perce d'un tir le premier sort de cette arme.
const PERCES := {"arc": 4, "arbalete": 3}


func _la_fleche_traverse() -> void:
	print("\n-- La flèche du premier sort traverse les premiers de la file --")
	for arme: String in TIRS:
		_s_equiper({"arme": arme, "torse": "cape_elfe", "bouclier": "", "casque": ""})
		await _preparer()
		var fiche := Catalogue.obtenir_capacite(TIRS[arme])
		_verifier(_barre()[0] == TIRS[arme] and int(fiche.get("touches_max", 0)) == PERCES[arme], "%s : le premier sort est %s, %d ennemis au plus" % [arme, _barre()[0], PERCES[arme]])
		# Le deuxième et le cinquième sont mal alignés, à 1 m de la ligne.
		var file := []
		for place: Vector2 in [Vector2(0.0, 5.0), Vector2(1.0, 6.0), Vector2(0.0, 7.0), Vector2(0.0, 9.0), Vector2(-1.0, 10.0), Vector2(0.0, 11.0)]:
			file.append(await _poser(Vector3(place.x, 0.0, place.y)))
		var dans_le_dos := await _poser(Vector3(0.0, 0.0, -1.3))
		var a_cote := await _poser(Vector3(4.0, 0.0, 6.0))
		await _temps(0.1)
		await _tirer_le_premier_sort()
		var pris := file.map(_perdu)
		var force: int = _pouvoirs.degats(int(fiche["degats"]), fiche)
		_verifier(pris.slice(0, PERCES[arme]).all(func(p: int) -> bool: return p == force) and pris.slice(PERCES[arme]).max() == 0,
			"%s : les %d premiers, une fois chacun et à pleine force, puis plus personne %s" % [arme, PERCES[arme], pris])
		_verifier(_perdu(a_cote) == 0 and _perdu(dans_le_dos) == 0, "%s : ni celui d'à côté, ni celui dans le dos" % arme)
		_verifier(get_nodes_in_group("projectiles_joueur").is_empty(), "%s : il ne reste aucune flèche" % arme)
		await _un_mur_dans_la_file(arme)
		await _il_vise_le_dernier(arme)


func _un_mur_dans_la_file(arme: String) -> void:
	await _preparer()
	var devant := await _poser(Vector3(0.0, 0.0, 5.0))
	var neutre := await _poser(Vector3(0.0, 0.0, 7.0))
	neutre.donnees = neutre.donnees.merged({"attitude": "neutre"}, true)
	var abrite := await _poser(Vector3(0.0, 0.0, 12.0))
	var mur := _dresser_un_mur(9.0)
	await _temps(0.1)
	await _tirer_le_premier_sort()
	_verifier(_perdu(devant) > 0 and neutre.est_neutre() and _perdu(neutre) == 0, "%s : une créature neutre n'est pas dérangée" % arme)
	_verifier(_perdu(abrite) == 0, "%s : le mur arrête la flèche" % arme)
	mur.free()


# Celui qu'il a désigné garde sa place : la foule devant lui ne le protège pas.
func _il_vise_le_dernier(arme: String) -> void:
	await _preparer()
	var file := []
	for i in 7:
		file.append(await _poser(Vector3(0.0, 0.0, 5.0 + 1.5 * i)))
	_joueur.get_node("Ciblage").choisir(file[6])
	await _temps(0.1)
	await _tirer_le_premier_sort()
	var touches := file.map(func(e: Node3D) -> bool: return _perdu(e) > 0)
	_verifier(touches == range(7).map(func(i: int) -> bool: return i < PERCES[arme] - 1 or i == 6),
		"%s : en visant le dernier de sept, lui et les %d premiers %s" % [arme, PERCES[arme] - 1, file.map(_perdu)])


func _elle_compte_un_seul_tir() -> void:
	print("\n-- Trois ennemis traversés, un seul tir compté pour la flèche dorée --")
	var toutes_les := Styles.fleche_doree_toutes_les("cape_elfe")
	for arme: String in TIRS:
		_s_equiper({"arme": arme, "torse": "cape_elfe", "bouclier": "", "casque": ""})
		var comptes := {}
		var pris := {}
		for avant: int in [0, toutes_les - 1]:
			await _preparer()
			var file := []
			for ecart: float in [5.0, 7.0, 9.0]:
				file.append(await _poser(Vector3(0.0, 0.0, ecart)))
			await _temps(0.1)
			_pouvoirs._fleches = {TIRS[arme]: avant}
			await _tirer_le_premier_sort()
			comptes[avant] = _pouvoirs._fleches[TIRS[arme]]
			pris[avant] = file.map(_perdu)
		_verifier(pris[0].min() > 0 and comptes[0] == 1, "%s : un seul tir compté (%d) pour trois touchés %s" % [arme, comptes[0], pris[0]])
		var fiche := Catalogue.obtenir_capacite(TIRS[arme])
		var doree := roundi(_pouvoirs.degats(int(fiche["degats"]), fiche) * float(Styles.reglages()["fleche_doree"]["facteur"]))
		_verifier(comptes[toutes_les - 1] == 0 and pris[toutes_les - 1] == [doree, doree, doree],
			"%s : la dorée l'est pour toute la file %s, puis le compte repart (%d)" % [arme, pris[toutes_les - 1], comptes[toutes_les - 1]])


# La règle d'avant les quatre coups, que garde une carte qui prend ces fiches sans ce système.
func _elle_fait_revenir_la_fleche_explosive() -> void:
	print("\n-- Sans les quatre coups, chaque tir qui touche rapproche la flèche explosive --")
	Catalogue.forcer_systeme("quatre_coups", false)
	var case: Node = current_scene.get_node("Hud").emplacements_sorts[1]
	for arme: String in TIRS:
		_s_equiper({"arme": arme, "torse": "cape_elfe", "bouclier": "", "casque": ""})
		await _preparer()
		for ecart: float in [5.0, 7.0, 9.0]:
			await _poser(Vector3(0.0, 0.0, ecart))
		await _temps(0.1)
		_combat._recharges[EXPLOSIVE] = 8.0
		_combat._recharges["bond"] = 8.0
		var a_brille := false
		_combat.lancer_case(0)
		for i in 60:
			await physics_frame
			a_brille = a_brille or case._motifs.has("avance") and case.get_node("Lisere").visible
		var gagne: float = _combat.recharge_restante("bond") - _combat.recharge_restante(EXPLOSIVE)
		_verifier(_ennemis.map(_perdu).min() > 0 and is_equal_approx(gagne, Catalogue.obtenir_capacite(TIRS[arme])["rapproche_s"]), "%s : trois traversés d'un tir, %.2f s de moins pour la flèche explosive" % [arme, gagne])
		_verifier(is_equal_approx(case.sort_actuel["temps_recharge_restant"], _combat.recharge_restante(EXPLOSIVE))
			and case.etiquette_recharge.text == "%ds" % ceili(_combat.recharge_restante(EXPLOSIVE)), "%s : sa case affiche %s" % [arme, case.etiquette_recharge.text])
		_verifier(a_brille and not case._motifs.has("avance"), "%s : la case brille un instant (reste %s)" % [arme, case._motifs.keys()])
		await _preparer()
		_combat._recharges[EXPLOSIVE] = 8.0
		_combat._recharges["bond"] = 8.0
		await _tirer_le_premier_sort()
		_verifier(is_equal_approx(_combat.recharge_restante("bond"), _combat.recharge_restante(EXPLOSIVE)), "%s : un tir dans le vide ne rapproche rien" % arme)
	# Jamais en dessous de zéro, et la flèche explosive ne se rapproche pas elle-même.
	await _preparer()
	for ecart: float in [5.0, 7.0, 9.0]:
		await _poser(Vector3(0.0, 0.0, ecart))
	await _temps(0.1)
	_combat._recharges[EXPLOSIVE] = 0.6
	_combat.lancer_case(0)
	await _temps(1.0)
	_verifier(_combat.recharge_restante(EXPLOSIVE) == 0.0, "la flèche explosive est prête, sans dette")
	_combat._recharges["bond"] = 15.0
	var partie: bool = _combat.lancer_case(1)
	await _temps(4.5)
	_verifier(partie and _ennemis.map(_perdu).min() > 0 and is_equal_approx(_combat.recharge_restante("bond"), _combat.recharge_restante(EXPLOSIVE)),
		"son explosion ne la fait pas revenir (%.2f s)" % _combat.recharge_restante(EXPLOSIVE))
	Catalogue.forcer_systeme("quatre_coups", true)


# Tire la touche 2 et attend que la flèche soit plantée ; null si elle ne l'est jamais.
func _planter() -> Node3D:
	_combat.lancer_case(1)
	for i in 120:
		await physics_frame
		for tir in get_nodes_in_group("projectiles_joueur"):
			if tir.has_method("est_plantee") and tir.est_plantee():
				return tir
	return null


func _la_fleche_explosive() -> void:
	print("\n-- Touche 2 : la flèche explosive --")
	for arme: String in TIRS:
		_s_equiper({"arme": arme, "torse": "cape_elfe", "bouclier": "", "casque": ""})
		await _preparer()
		var fiche: Dictionary = _pouvoirs.adapter(Catalogue.obtenir_capacite(EXPLOSIVE))
		_verifier(_barre()[1] == EXPLOSIVE and [fiche.get("degats_explosion"), fiche.get("rayon_explosion"), fiche.get("delai_recharge"), fiche.get("cout_mana"), fiche.get("touches_max")].map(func(n: Variant) -> float: return float(n if n != null else -1))
			== [200.0, 4.0, 15.0, 0.0, 50.0], "%s : %s sur la touche 2, 200 de dégâts, 4 m, toutes les 15 s, 50 ennemis au plus" % [arme, _barre()[1]])
		if _barre()[1] != EXPLOSIVE:
			continue
		await _cinquante_au_plus(arme, fiche)
		await _elle_saute_seule(arme)
	await _un_mur_et_un_dormeur()
	await _ce_que_la_touche_2_dit()


func _cinquante_au_plus(arme: String, fiche: Dictionary) -> void:
	var centre := Vector3(0.0, 0.0, 12.0)
	var foule := [await _poser(centre)]
	for i in 64:
		foule.append(await _poser(centre + Vector3(0.7 + i * 0.045, 0.0, 0.0).rotated(Vector3.UP, i * 2.4)))
	var loin := await _poser(centre + Vector3(9.0, 0.0, 0.0))
	_joueur.get_node("Ciblage").choisir(foule[0])
	await _temps(0.1)
	var fleche := await _planter()
	_verifier(fleche != null and foule.map(_perdu).max() == 0, "%s : plantée, elle ne blesse encore personne" % arme)
	if fleche == null:
		return
	var point := fleche.global_position
	var eloignes := func(ennemi: Node3D) -> float: return Explosion.distance_au_corps(point, ennemi)
	foule.sort_custom(func(a: Node3D, b: Node3D) -> bool: return eloignes.call(a) < eloignes.call(b))
	# Trois morts au plus près : ils ne prennent la place de personne.
	for mort: Node3D in foule.slice(1, 4):
		mort.subir_degats(1000000)
	await physics_frame  # leurs bruits à eux ont pris toute la place de cette image
	var vivants := foule.filter(func(e: Node3D) -> bool: return e.est_vivant())
	var attente: float = _combat.recharge_restante(EXPLOSIVE)
	_faire_silence()
	var sautee: bool = _combat.lancer_case(1)
	var entendue := _sonne("bombe_feu_impact")
	await physics_frame
	var touches := vivants.filter(func(e: Node3D) -> bool: return _perdu(e) > 0)
	var epargnes := vivants.filter(func(e: Node3D) -> bool: return _perdu(e) == 0)
	_verifier(sautee and touches.size() == 50 and epargnes.size() == 12, "%s : la touche 2 la fait sauter, 50 vivants touchés sur %d (%d)" % [arme, vivants.size(), touches.size()])
	_verifier(entendue, "%s : son explosion s'entend au milieu d'eux" % arme)
	_verifier(touches.map(eloignes).max() <= epargnes.map(eloignes).min() + 0.01, "%s : les plus proches d'abord (%.1f m au plus, les autres à %.1f m au moins)" % [arme, touches.map(eloignes).max(), epargnes.map(eloignes).min()])
	var force: int = _pouvoirs.degats(int(fiche["degats_explosion"]), fiche)
	_verifier(touches.all(func(e: Node3D) -> bool: return _perdu(e) == force) and _perdu(loin) == 0, "%s : %d de dégâts chacun, personne à 9 m" % [arme, force])
	_verifier(attente > 13.0 and _combat.recharge_restante(EXPLOSIVE) > 13.0 and not _combat.lancer_case(1), "%s : une seule fois, et l'attente continue (%.1f s)" % [arme, _combat.recharge_restante(EXPLOSIVE)])


func _elle_saute_seule(arme: String) -> void:
	await _preparer()
	var porteur := await _poser(Vector3(0.0, 0.0, 10.0))
	await _temps(0.1)
	var plantee := await _planter() != null
	await _temps(2.8)
	var avant := _perdu(porteur)
	await _temps(0.4)
	_verifier(plantee and avant == 0 and _perdu(porteur) > 0, "%s : sans rappuyer, elle saute au bout de 3 s (%d)" % [arme, _perdu(porteur)])
	_verifier(Styles.un_tir_dore_sur(_donnees, Catalogue.obtenir_capacite(EXPLOSIVE)) == 0 and not _pouvoirs._fleches.has(EXPLOSIVE), "%s : elle ne compte pas pour la flèche dorée" % arme)


func _un_mur_et_un_dormeur() -> void:
	await _preparer()
	var porteur := await _poser(Vector3(0.0, 0.0, 10.0))
	var abrite := await _poser(Vector3(0.0, 0.0, 13.0))
	var dormeur := await _poser(Vector3(2.0, 0.0, 10.0))
	dormeur.donnees = dormeur.donnees.merged({"attitude": "neutre"}, true)
	var mur := _dresser_un_mur(11.5)
	_joueur.get_node("Ciblage").choisir(porteur)
	await _temps(0.1)
	await _planter()
	_combat.lancer_case(1)
	await _temps(0.2)
	_verifier(_perdu(porteur) > 0 and _perdu(abrite) == 0, "un mur protège de l'explosion")
	_verifier(dormeur.est_neutre() and _perdu(dormeur) == 0, "une créature neutre n'est pas dérangée")
	mur.free()


func _ce_que_la_touche_2_dit() -> void:
	var case: Node = current_scene.get_node("Hud").emplacements_sorts[1]
	var lignes: PackedStringArray = case._get_tooltip(Vector2.ZERO).split("\n")
	_verifier(lignes[0] == "Flèche explosive" and "50 ennemis au plus" in lignes[1] and "4 m" in lignes[1] and "3 s" in lignes[1] and not "repousse" in lignes[1] and not "renverse" in lignes[1]
		and lignes.slice(2) == PackedStringArray(["Explosion : %d" % _pouvoirs.degats(200, Catalogue.obtenir_capacite(EXPLOSIVE)), "Coût : gratuit", "Recharge : 15 s",
			"Allumée (4 coups de la touche 1 qui touchent) : 3 flèches en éventail, deux fois plus fort. Un ennemi pris dans plusieurs explosions n'en subit qu'une seule."]), "son info-bulle %s" % [lignes])
	_donnees.ameliorations.charger_dictionnaire({"acquises": {"cadence_arc": 2}, "paliers_choisis": 2})
	var tir: String = _barre()[0]
	var presse := Styles.recharge(_donnees, Catalogue.obtenir_capacite(tir))
	_verifier(is_equal_approx(Styles.recharge(_donnees, Catalogue.obtenir_capacite(EXPLOSIVE)), 15.0) and presse < float(Catalogue.obtenir_capacite(tir)["delai_recharge"]),
		"la carte « Doigts agiles » presse le tir (%.2f s), pas elle" % presse)
	await _au_niveau(10)


# Soixante ennemis serrés : ce que fait un seul lancer de chacun, tous ennemis réunis.
func _ses_gros_coups_dans_la_foule() -> void:
	print("\n-- Dans la foule, l'explosion et le piqué sont ses gros coups --")
	for arme: String in TIRS:
		_s_equiper({"arme": arme, "torse": "cape_elfe", "bouclier": "", "casque": ""})
		var total := {}
		for touche in ["tir", "explosion", "pique"]:
			await _preparer()
			var centre := Vector3(0.0, 0.0, 1.8 if touche == "pique" else 12.0)
			for i in 60:
				await _poser(centre + Vector3(0.7 + i * 0.045, 0.0, 0.0).rotated(Vector3.UP, i * 2.4))
			await _temps(0.1)
			match touche:
				"tir":
					await _tirer_le_premier_sort()
				"explosion":
					_joueur.get_node("Ciblage").choisir(_ennemis[0])
					await _temps(0.1)
					await _planter()
					_combat.lancer_case(1)
					await _temps(0.2)
				"pique":
					await _piquer("bond")
			total[touche] = _ennemis.map(_perdu).reduce(func(somme: int, p: int) -> int: return somme + p, 0)
		_verifier(total["explosion"] >= total["tir"] * 20, "%s : une explosion vaut vingt tirs ou plus (%d contre %d)" % [arme, total["explosion"], total["tir"]])
		_verifier(total["pique"] >= total["tir"] * 10, "%s : un piqué du haut du bond en vaut dix ou plus (%d contre %d)" % [arme, total["pique"], total["tir"]])
		_verifier(total["explosion"] > total["pique"], "%s : l'explosion, plus rare, frappe plus que le piqué" % arme)


# Un rebond qui part à cette image ne soulève pas le héros du contrôle suivant.
func _preparer() -> void:
	_joueur.s_elancer(0.0)
	await super()


# Lance le piqué depuis le sol, au sommet d'un bond, ou d'un bond et d'un double saut, puis
# attend qu'il se plante : il rebondit aussitôt (test_rebond_du_pique.gd). Ce qu'on en a vu : « force », « trajet » à plat, « haut » (le plus
# haut au-dessus du départ), « protege » s'il l'était, « secondes » depuis la touche,
# « entendu » si le bruit du choc est parti.
func _piquer(depuis := "sol") -> Dictionary:
	if depuis != "sol":
		_combat.lancer("bond")
		await _temps(0.1)
		await _au_sommet()
	if depuis == "double saut":
		Input.action_press("sauter")
		await _temps(0.05)
		Input.action_release("sauter")
		await _au_sommet()
	var vu := {"force": -1.0, "protege": false, "haut": 0.0, "secondes": 0.0, "entendu": false}
	var noter := func(_point: Vector3, force: float) -> void:
		vu["force"] = force
		vu["entendu"] = _sonne("choc")
	_faire_silence()
	_pouvoirs.pique.choc.connect(noter)
	var depart := _joueur.global_position
	vu["parti"] = _combat.lancer_case(3)
	while _pouvoirs.pique.en_cours() and vu["secondes"] < 5.0:
		await physics_frame
		vu["secondes"] += 1.0 / 60.0
		vu["haut"] = maxf(vu["haut"], _joueur.global_position.y - depart.y)
		vu["protege"] = vu["protege"] or _pouvoirs.protege() or _pouvoirs.part_recue() < 1.0
	_pouvoirs.pique.choc.disconnect(noter)
	vu["trajet"] = (_joueur.global_position - depart) * Vector3(1.0, 0.0, 1.0)
	return vu


# Jusqu'au bout de son rebond.
func _retomber() -> void:
	for i in 240:
		await physics_frame
		if i > 5 and _joueur.is_on_floor():
			break


func _au_sommet() -> void:
	for i in 120:
		if _joueur.velocity.y <= 0.0:
			break
		await physics_frame


func _le_pique() -> void:
	print("\n-- Touche 4 : le piqué --")
	var fiche := Catalogue.obtenir_capacite("pique")
	_s_equiper({"arme": "arc", "torse": "cape_elfe", "bouclier": "", "casque": ""})
	_verifier(_barre()[3] == "pique" and not fiche.is_empty(), "il est sur la touche 4 : %s" % _barre()[3])
	if fiche.is_empty():
		return
	await _de_plus_en_plus_haut(fiche)
	await _la_meme_force_pour_toutes_les_armes(fiche)
	await _il_va_ou_on_veut()
	await _au_milieu_de_la_foule()
	await _un_mur_protege_du_pique()
	await _rien_ne_le_garde_en_l_air()
	await _ce_que_la_touche_4_dit(fiche)
	await _puis_l_arc_tire_a_bout_portant()
	await _cethiel_l_arrete()


func _de_plus_en_plus_haut(fiche: Dictionary) -> void:
	var vus := {}
	var pertes := {}
	for depuis in ["sol", "bond", "double saut"]:
		await _preparer()
		var pres := await _poser(Vector3(0.0, 0.0, 1.8))
		var plus_loin := await _poser(Vector3(-3.9, 0.0, 0.8))
		var dehors := await _poser(Vector3(8.0, 0.0, 0.0))
		await _temps(0.1)
		vus[depuis] = await _piquer(depuis)
		pertes[depuis] = [_perdu(pres), _perdu(plus_loin), _perdu(dehors)]
		_verifier(vus[depuis]["parti"] and _joueur.is_on_floor() and _joueur.is_physics_processing(), "%s : parti, puis planté au sol en %.2f s" % [depuis, vus[depuis]["secondes"]])
		_verifier(not vus[depuis]["protege"], "%s : aucune protection pendant" % depuis)
	var au_moins: int = _pouvoirs.degats(int(fiche["degats"]), fiche)
	var au_plus: int = _pouvoirs.degats(int(fiche["degats_max"]), fiche)
	_verifier(vus["sol"]["haut"] > 2.0 and vus["sol"]["haut"] < 3.2 and absi(pertes["sol"][0] - au_moins) <= au_moins / 10, "depuis le sol, un petit élan de %.1f m, et %d de dégâts" % [vus["sol"]["haut"], pertes["sol"][0]])
	_verifier(pertes["bond"][0] > pertes["sol"][0] * 1.6 and pertes["double saut"][0] > pertes["bond"][0] and pertes["double saut"][0] <= au_plus,
		"du bond, puis du bond et du double saut, il frappe plus fort : %d, %d (au plus %d)" % [pertes["bond"][0], pertes["double saut"][0], au_plus])
	_verifier(pertes["sol"][1] == 0 and pertes["bond"][1] == pertes["bond"][0], "et plus loin : à 4 m, rien depuis le sol, %d depuis le bond" % pertes["bond"][1])
	_verifier(pertes.values().all(func(p: Array) -> bool: return p[2] == 0), "personne à 8 m")
	_verifier(is_equal_approx(_pouvoirs.adapter(fiche)["delai_recharge"], 8.0) and _combat.recharge_restante("pique") > 6.0, "8 s d'attente")


# Même geste, mêmes dégâts, même attente : seule la couleur change quelque chose.
func _la_meme_force_pour_toutes_les_armes(fiche: Dictionary) -> void:
	var forces := {}
	for arme in ["arc", "arbalete", "epee", "hache", "dague", "dague_rouillee", "baton"]:
		_s_equiper({"arme": arme, "torse": "cape_elfe", "bouclier": "", "casque": ""})
		await _preparer()
		var cible := await _poser(Vector3(0.0, 0.0, 1.5))
		await _temps(0.1)
		await _piquer()
		forces[arme] = [_perdu(cible), _pouvoirs.adapter(fiche)["delai_recharge"]]
	_verifier(forces["arc"][0] > 0 and forces.values().all(func(f: Array) -> bool: return absi(f[0] - forces["arc"][0]) <= 2 and is_equal_approx(f[1], 8.0)), "toutes les armes blanches se valent %s" % [forces])
	var couleurs := []
	for couleur in ["commun", "peu_commun", "rare", "epique", "legendaire"]:
		_s_equiper({"arme": Butin.cle("hache", couleur)})
		couleurs.append(_pouvoirs.degats(int(fiche["degats"]), fiche))
	var blanc: float = couleurs[0]
	_verifier(couleurs.map(func(f: int) -> float: return snappedf(f / blanc, 0.05)) == [1.0, 1.25, 1.6, 2.2, 3.0], "une plus belle couleur frappe plus fort %s" % [couleurs])
	_s_equiper({"arme": "arc", "torse": "cape_elfe", "bouclier": "", "casque": ""})


func _il_va_ou_on_veut() -> void:
	# Sans rien tenir : sur l'ennemi le plus proche, même dans son dos.
	await _preparer()
	var derriere := await _poser(Vector3(0.0, 0.0, -5.0))
	await _temps(0.1)
	var vu := await _piquer("bond")
	_verifier(vu["trajet"].z < -3.0 and absf(vu["trajet"].x) < 0.5 and _perdu(derriere) > 0, "sans courir, il tombe sur le plus proche %s" % vu["trajet"])
	# En courant, là où il court ; personne en vue, là où regarde la caméra.
	await _preparer()
	_joueur.cap = PI / 2.0
	await _poser(Vector3(0.0, 0.0, -5.0))
	Input.action_press("avancer")
	await _temps(0.1)
	vu = await _piquer()
	Input.action_release("avancer")
	_verifier(vu["trajet"].normalized().x > 0.98 and vu["trajet"].length() > 2.5, "en courant, il pique là où il court %s" % vu["trajet"])
	await _preparer()
	_joueur.cap = PI / 2.0
	vu = await _piquer()
	_verifier(vu["trajet"].normalized().z > 0.98 and vu["force"] >= 0.0, "seul, là où regarde la caméra %s" % vu["trajet"])


# Il traverse la foule en tombant, se plante au milieu, et elle redevient solide.
func _au_milieu_de_la_foule() -> void:
	await _preparer()
	var foule := []
	for i in 44:
		foule.append(await _poser(Vector3(1.0 + 0.055 * i, 0.0, 0.0).rotated(Vector3.UP, i * 2.4)))
	var dormeur := await _poser(Vector3(0.0, 0.0, 2.6))
	dormeur.donnees = dormeur.donnees.merged({"attitude": "neutre"}, true)
	await _temps(0.1)
	var vu := await _piquer("bond")
	var touches := foule.filter(func(e: Node3D) -> bool: return _perdu(e) > 0)
	var loin := func(e: Node3D) -> float: return e.distance_bord(_joueur.global_position)
	var epargnes := foule.filter(func(e: Node3D) -> bool: return _perdu(e) == 0)
	_verifier(touches.size() == 40 and touches.map(_perdu).min() == touches.map(_perdu).max() and epargnes.map(loin).min() >= touches.map(loin).max() - 0.05,
		"40 touchés sur 44, les plus proches de lui, une seule fois chacun (%d)" % touches.size())
	_verifier(vu["entendu"], "le bruit du choc s'entend au milieu d'eux")
	_verifier(dormeur.est_neutre() and _perdu(dormeur) == 0, "sauf la créature neutre")
	await _retomber()
	await _temps(0.1)
	_verifier(_pouvoirs._hauteur_sous_les_pieds() < 0.6 and _pouvoirs._traverses.is_empty() and vu["secondes"] < 1.0, "retombé de son rebond, les pieds au sol, au milieu d'elle, et elle est solide")
	var avant := _pv()
	_combat.recevoir_degats(100)
	_verifier(_pv() < avant, "puis rien ne le protège (%d de vie perdue)" % (avant - _pv()))


func _un_mur_protege_du_pique() -> void:
	await _preparer()
	var devant := await _poser(Vector3(0.0, 0.0, 1.5))
	var abrite := await _poser(Vector3(0.0, 0.0, 3.4))
	var mur := _dresser_un_mur(2.5)
	await _temps(0.1)
	await _piquer("bond")
	_verifier(_perdu(devant) > 0 and _perdu(abrite) == 0 and _joueur.global_position.z < PLAINE.z + 2.5, "un mur l'arrête, et protège celui de derrière")
	mur.free()


# Coupé en plein vol, il retombe comme tout le monde ; un bond peut le reprendre.
func _rien_ne_le_garde_en_l_air() -> void:
	var fautes := []
	for coupure in [["étourdi", func() -> void: Etourdissement.appliquer(_joueur, 0.5)], ["tenue changée", func() -> void: _s_equiper({"torse": "cuirasse"})],
			["bond", func() -> void: _combat.lancer("bond")], ["tremplin", func() -> void: _joueur.get_node("VolPlane").decoller()]]:
		_s_equiper({"arme": "arc", "torse": "cape_elfe", "bouclier": "", "casque": ""})
		await _preparer()
		_combat.lancer_case(3)
		await _temps(0.15)
		var en_l_air: bool = _pouvoirs.pique.en_cours() and _joueur.global_position.y > PLAINE.y + 0.5
		coupure[1].call()
		await _temps(0.1)
		if not en_l_air or _pouvoirs.pique.en_cours() or not _joueur.is_physics_processing():
			fautes.append("%s (en l'air %s, encore en cours %s)" % [coupure[0], en_l_air, _pouvoirs.pique.en_cours()])
		if coupure[0] == "bond" and not _pouvoirs.en_bond():
			fautes.append("le bond n'est pas parti")
		_joueur.get_node("VolPlane").arreter()
		for i in 900:
			await physics_frame
			if _joueur.is_on_floor():
				break
	_verifier(fautes.is_empty(), "étourdi, tenue changée, bond ou tremplin : il s'arrête là %s" % [fautes])
	_s_equiper({"arme": "arc", "torse": "cape_elfe", "bouclier": "", "casque": ""})


# Planté tout contre lui : la flèche le perce avec la file, dès sa première image.
func _puis_l_arc_tire_a_bout_portant() -> void:
	await _preparer()
	var avant: int = _oreille.erreurs
	var cible := await _poser(Vector3(0.0, 0.0, 6.0))
	var fleche := Projectile.new()
	fleche.cible = cible
	fleche.traverse = 1.2
	fleche.atteignables = _pouvoirs.ennemis_atteignables
	fleche.vitesse = 30.0
	fleche.portee = 20.0
	fleche.degats = 10
	fleche.position = cible.global_position + Vector3(0.0, 1.0, -0.3)
	current_scene.add_child(fleche)
	await _temps(1.0)
	_verifier(_perdu(cible) > 0 and _oreille.erreurs == avant, "puis une flèche à bout portant touche (%d), sans erreur (%d)" % [_perdu(cible), _oreille.erreurs - avant])


func _ce_que_la_touche_4_dit(fiche: Dictionary) -> void:
	var case: Node = current_scene.get_node("Hud").emplacements_sorts[3]
	var lignes: PackedStringArray = case._get_tooltip(Vector2.ZERO).split("\n")
	_verifier(lignes[0] == "Piqué" and not "{" in lignes[1] and lignes.slice(2) == PackedStringArray(["Dégâts : %d à %d" % [_pouvoirs.degats(int(fiche["degats"]), fiche), _pouvoirs.degats(int(fiche["degats_max"]), fiche)],
		"Coût : gratuit", "Recharge : 8 s", "Allumée (4 coups de la touche 1 qui touchent) : frappe comme du haut du bond de géant, même depuis le sol, et deux fois plus fort."]), "son info-bulle %s" % [lignes])
	_verifier(ResourceLoader.exists(fiche["icone"]) and load(fiche["icone"]) is Texture2D, "son icône existe")


# Elle est trop grosse pour être traversée : il se plante contre elle, pas dedans.
func _cethiel_l_arrete() -> void:
	await get_first_node_in_group("evenement_manche")._presenter("boss", true)
	await _temps(1.0)
	_donnees.personnage.invulnerable = true
	await _preparer()
	var boss: Node3D = get_first_node_in_group("boss")
	for quoi in ["set_physics_process", "set_process"]:
		boss.propagate_call(quoi, [false])
	_joueur.global_position = boss.global_position + Vector3(0.0, 0.5, -7.5)
	_joueur.get_node("Ciblage").choisir(boss)
	await _temps(0.3)
	for depuis in ["sol", "bond"]:
		_combat._recharges.clear()
		var avant: int = boss.personnage.obtenir_pv()
		await _piquer(depuis)
		await _retomber()
		await _temps(0.1)
		var ecart: float = boss.distance_bord(_joueur.global_position)
		_verifier(boss.personnage.obtenir_pv() < avant and ecart > 0.2 and _joueur.is_physics_processing(), "%s : Cethiel est blessée (%d), il n'est pas dans son corps (à %.1f m de son flanc)" % [depuis, avant - boss.personnage.obtenir_pv(), ecart])
	boss.personnage.definir_pv(boss.pv_max)
	_donnees.personnage.invulnerable = false


# Secondes de recharge que perdent en une demi-seconde le premier sort et l'esquive.
func _regagne() -> Array:
	var premier: String = _barre()[0]
	for id: String in [premier, "esquive"]:
		_combat._recharges[id] = 2.0
	await _temps(0.5)
	return [2.0 - _combat.recharge_restante(premier), 2.0 - _combat.recharge_restante("esquive")]


# Secondes entre deux départs du premier sort, la touche martelée.
func _entre_deux_departs() -> float:
	var departs := []
	var noter := func(capacite: Dictionary) -> void:
		if capacite["id"] == _barre()[0]:
			departs.append(Engine.get_physics_frames())
	_combat.capacite_lancee.connect(noter)
	for i in 200:
		_combat.lancer_case(0)
		if departs.size() == 2:
			break
		await physics_frame
	_combat.capacite_lancee.disconnect(noter)
	return (departs[1] - departs[0]) / 60.0 if departs.size() == 2 else INF


func _le_premier_sort_en_plein_bond() -> void:
	print("\n-- En plein bond, le premier sort revient deux fois plus vite --")
	for arme in ["arc", "arbalete", "epee", "baton"]:
		_s_equiper({"arme": arme, "torse": "cape_elfe", "bouclier": "", "casque": ""})
		await _preparer()
		await _poser(Vector3(0.0, 0.0, 9.0), 90000)
		var au_sol := await _regagne()
		_combat._recharges.clear()
		var lent := await _entre_deux_departs()
		await _temps(1.0)
		_combat._recharges.clear()
		_combat.lancer_case(2)
		await _temps(0.3)
		var en_l_air := await _regagne()
		_verifier(is_equal_approx(au_sol[0], 0.5) and is_equal_approx(en_l_air[0], 1.0) and is_equal_approx(en_l_air[1], 0.5),
			"%s : %s revient deux fois plus vite, pas l'esquive (sol %s, bond %s)" % [arme, _barre()[0], au_sol, en_l_air])
		if arme != "baton":  # deux boules de feu ne tiennent pas dans un bond
			_combat._recharges.erase(_barre()[0])
			var vite := await _entre_deux_departs()
			_verifier(_pouvoirs.en_bond() and vite < lent * 0.7, "%s : pour de vrai, %.2f s entre deux coups au lieu de %.2f" % [arme, vite, lent])
		for i in 400:
			if not _pouvoirs.en_bond():
				break
			await physics_frame
		await physics_frame
		var avant := _pv()
		_combat.recevoir_degats(100)
		_verifier(_joueur.is_on_floor() and not _pouvoirs.protege() and _pouvoirs.part_recue() == 1.0 and _pv() < avant,
			"%s : aucune protection en retombant (%d de vie perdue)" % [arme, avant - _pv()])
		_verifier(is_equal_approx((await _regagne())[0], 0.5), "%s : au sol, l'attente redevient ordinaire" % arme)
