extends "res://scripts/test_dragons_a_leur_quete.gd"
## =============================================================================
## test_arrivee_des_deux_dragons.gd — Quinze secondes au plus entre Vorndrak et Cethiel
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_arrivee_des_deux_dragons.gd
## Quête 13, étape « cethiel », le héros au lac : l'histoire appelle les dragons, la scène du
## sorcier se joue à son allure vraie. On mesure, en secondes de jeu, de l'entrée de Vorndrak
## (visible et vivant sur la carte) à celle de Cethiel (en place, son combat commence).
##   - à deux (système « duel_dragons », carte d'essai) : quinze secondes au plus, et la scène
##     comme la voix gardent leurs secondes : c'est Vorndrak qui entre plus tard ;
##   - le héros loin du lac, ou qui s'en éloigne avant la scène : Vorndrak vient sans attendre ;
##   - sans le combat à deux (carte de jeu, Jeanzantest) : rien ne change, Vorndrak d'abord.
## Mêmes outils que test_dragons_a_leur_quete.gd. Code 1 si échec.

const ECART_MAX_S := 15.0
const VERIFIEES := 31  # moins : le test s'est arrêté en route
const DUEL := "res://scripts/bdd/data/duel_dragons.json"
const EVENEMENTS := "res://scripts/bdd/data/evenements_manche.json"
## La voix enregistrée : où commence chaque phrase dans la scène, et dans le son (test_voix_coupee.gd).
const PHRASES := [["portail_sorcier", 2.0, 2.0], ["sortie_sorcier", 8.0, 8.0], ["portail_boss", 14.5, 23.0], ["sortie_boss", 20.5, 29.0]]

var _sans_duel := false
var _images := {}  # section -> ce que coûtent les images de l'arrivée (_mesurer)


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	_dragons_a_leur_heure = false
	_la_voix_reste_juste()
	await _a_deux_comme_avant()
	await _a_deux_au_lac()
	_le_poids_des_images()
	await _la_scene_passee()
	await _le_heros_loin()
	await _le_heros_s_eloigne()
	await _sans_le_combat_a_deux()
	await _les_autres_cartes_sans_duel()
	_verifier(_nb >= VERIFIEES, "tout a été vérifié : %d sur %d au moins" % [_nb, VERIFIEES])
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


# Comme le jeu (cartes.gd) : la carte quittée est rendue tout de suite, et ce qui y attendait
# l'image suivante (le préchauffage de l'évènement, parti avec les dragons) tombe avec elle.
func _aller(scene: String) -> void:
	unload_current_scene()
	await super(scene)


func _rouvrir() -> void:
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	if _sans_duel:
		Catalogue.forcer_systeme("duel_dragons", false)
	root.get_node("Sauvegarde").chemin = CHEMIN
	root.get_node("Sauvegarde").demarrer()
	await _ouvrir()


func _fiche() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(EVENEMENTS))["evenements"]["manche_10"]


# Aucune seconde de la scène ni de la voix n'a bougé : chaque phrase part encore à son repère.
func _la_voix_reste_juste() -> void:
	print("\n-- La voix reste calée sur la scène --")
	var fiche := _fiche()
	var coupe: Dictionary = fiche["voix_coupe"]
	for i in PHRASES.size():
		var debut := float(fiche["phrases_s"][i][0])
		var dans_le_son: float = debut + (float(coupe["saut_s"]) if debut > float(coupe["a_s"]) else 0.0)
		_verifier(is_equal_approx(debut, PHRASES[i][1]) and is_equal_approx(float(fiche["reperes_s"][PHRASES[i][0]]), debut)
				and is_equal_approx(dans_le_son, PHRASES[i][2]),
			"phrase %d : elle part à %.1f s, avec « %s », et se lit à %.1f s du son" % [i + 1, debut, PHRASES[i][0], dans_le_son])


func _la(acteur: Node3D) -> bool:
	return acteur != null and acteur.visible and acteur.process_mode != Node.PROCESS_MODE_DISABLED


func _dos_au_lac() -> void:
	var vers := Vector3(100.0 - _corps.global_position.x, 0.0, -105.0 - _corps.global_position.z).normalized()
	var rig: Node3D = _corps.camera_rig
	rig.tourner(angle_difference(rig.rotation.y, atan2(vers.x, vers.z)), 0.0, true)


## L'histoire à l'étape « cethiel », les dragons appelés et là. Le héros est à [param ou].
func _appeles(ou: Vector3) -> void:
	await _neuve(13, "cethiel")
	_verifier(await _au_lac(), "le héros au lac : l'histoire les appelle")
	_placer(ou)
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("dragons") == Horloge.LA, 400.0)


## Les instants (secondes de jeu depuis leur venue) : « vorndrak » entre, la « scene » commence,
## Cethiel « sort » du portail, elle est en place (« cethiel »). [param fini] : on s'arrête là.
## « images » : [secondes de jeu, millisecondes vraies] de chaque image, pour _le_poids_des_images().
func _mesurer(fini: Callable, max_s := 60.0) -> Dictionary:
	var ev := _evenement()
	var vus := {"images": []}
	var t := 0.0
	while t < max_s:
		var debut := Time.get_ticks_usec()
		for vu: Array in [["vorndrak", _la(ev._acteur("dragon_volant"))], ["scene", ev.scene_a_passer() != ""],
				["sort", ev._acteur("boss") != null and ev._acteur("boss").visible], ["cethiel", _la(ev._acteur("boss"))]]:
			if vu[1] and not vus.has(vu[0]):
				vus[vu[0]] = t
		if fini.call(vus):
			break
		await physics_frame
		vus["images"].append([t, (Time.get_ticks_usec() - debut) / 1000.0])
		t += 1.0 / 60.0
	return vus


func _sans_les_images(vus: Dictionary) -> Dictionary:
	var sans := vus.duplicate()
	sans.erase("images")
	return sans


# L'arrivée ne doit pas peser plus lourd : les mêmes images, avant (Vorndrak d'abord) et après (il
# entre dans la scène). Sans fenêtre, seul le calcul se mesure, pas le dessin ; la machine est
# partagée : on montre les nombres, on ne rougit que si une image de l'arrivée à deux dépasse de loin
# la pire d'avant.
func _le_poids_des_images() -> void:
	print("\n-- Ce que coûtent les images de l'arrivée (calcul seul, sans dessin) --")
	var pires := {}
	for section: String in _images:
		var vus: Dictionary = _images[section]
		var images: Array = vus["images"].filter(func(i: Array) -> bool: return i[0] >= vus.get("scene", 0.0))
		var durees: Array = images.map(func(i: Array) -> float: return i[1])
		durees.sort()
		var pire: Array = images.reduce(func(a: Array, b: Array) -> Array: return a if a[1] >= b[1] else b)
		var autour: Array = images.filter(func(i: Array) -> bool: return absf(i[0] - vus["vorndrak"]) <= 1.0 or absf(i[0] - vus.get("sort", -10.0)) <= 1.0)
		pires[section] = pire[1]
		print("  %s : %d images de la scène, médiane %.1f ms, 99 sur 100 sous %.1f ms, la pire %.1f ms à %.1f s de la scène ; à une seconde de l'entrée de Vorndrak ou de la sortie de Cethiel : %.1f ms au pire ; %d nœuds à la fin" % [
			section, images.size(), durees[durees.size() / 2], durees[int(durees.size() * 0.99)], pire[1], pire[0] - vus.get("scene", 0.0),
			autour.map(func(i: Array) -> float: return i[1]).max() if not autour.is_empty() else 0.0, vus.get("noeuds", 0)])
	_verifier(pires.size() == 2 and pires["ensemble"] < maxf(pires["comme avant"] * 2.0, pires["comme avant"] + 50.0),
		"la pire image de l'arrivée à deux ne dépasse pas de loin celle d'avant (%s)" % pires)


func _les_deux(vus: Dictionary) -> bool:
	return vus.has("vorndrak") and vus.has("cethiel")


func _dit(motif: String) -> bool:
	return _evenement().journal.any(func(ligne: String) -> bool: return motif in ligne)


# Le même combat à deux, le réglage « arrivee » ôté : l'arrivée d'avant, pour comparer ses images.
func _a_deux_comme_avant() -> void:
	print("\n-- À deux, sans le réglage « arrivee » : l'arrivée d'avant --")
	await _appeles(LAC)
	var duel := get_first_node_in_group("duel_dragons")
	_verifier(duel != null and duel.reglages.has("arrivee"), "le réglage est dans les données du combat à deux")
	if duel != null:
		duel.reglages.erase("arrivee")
	var vus := await _mesurer(_les_deux)
	vus["noeuds"] = get_node_count()
	_images["comme avant"] = vus
	print("  mesure : %s" % _sans_les_images(vus))
	_verifier(_les_deux(vus) and vus["cethiel"] - vus["vorndrak"] > 30.0 and not _dit("attend la scène"),
		"Vorndrak d'abord, Cethiel plus de trente secondes après")


func _a_deux_au_lac() -> void:
	print("\n-- À deux, le héros au lac --")
	await _appeles(LAC)
	_verifier(get_first_node_in_group("duel_dragons") != null, "le combat à deux est sur la carte d'essai")
	var vus := await _mesurer(_les_deux)
	vus["noeuds"] = get_node_count()
	_images["ensemble"] = vus
	print("  mesure : %s" % _sans_les_images(vus))
	_verifier(_les_deux(vus), "Vorndrak et Cethiel sont là tous les deux")
	if not _les_deux(vus):
		return
	var ecart: float = vus["cethiel"] - vus["vorndrak"]
	_verifier(ecart <= ECART_MAX_S and ecart >= 0.0, "de Vorndrak à Cethiel : %.1f s (%.0f au plus)" % [ecart, ECART_MAX_S])
	_verifier(vus["vorndrak"] <= vus.get("sort", -1.0), "Vorndrak est dans le ciel avant qu'elle sorte du portail (%.1f s, %.1f s)" % [vus["vorndrak"], vus.get("sort", -1.0)])
	var scene: float = vus["cethiel"] - vus.get("scene", 0.0)
	_verifier(scene > 28.5 and scene < 31.5, "la scène garde sa durée : %.1f s du sorcier à Cethiel en place" % scene)
	var arrivee: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DUEL)).get("arrivee", {})
	_verifier(arrivee.has("vorndrak_a_s") and absf(vus["vorndrak"] - vus.get("scene", 0.0) - float(arrivee.get("vorndrak_a_s", -100.0))) < 0.5,
		"il entre au repère des données : %s s après le début de la scène" % arrivee.get("vorndrak_a_s", "?"))
	_verifier(_dit("attend la scène") and _dit("entre, à son repère"), "journal : il attend la scène, puis entre à son repère")
	_verifier(_dit("en place %.1f s après" % ecart) or _dit("s après Vorndrak"), "journal : l'écart entre les deux arrivées")
	await _secondes(2.0)
	var attaques := get_first_node_in_group("dragon_attaques")
	_verifier(attaques != null and not attaques.suspendu, "la scène finie, ses attaques reprennent")
	_verifier(_evenement()._cycle_ouvert(), "le combat est ouvert")


# Le joueur passe la scène (Espace tenue une seconde) pendant que Vorndrak attend encore son repère :
# il doit être là ensuite, en vol, et se battre. Retenu caché et arrêté, il ne doit pas le rester.
func _la_scene_passee() -> void:
	print("\n-- La scène passée pendant que Vorndrak attend --")
	await _appeles(LAC)
	var ev := _evenement()
	var passeur := root.get_node_or_null("PasserLaScene")
	_verifier(passeur != null, "la carte d'essai laisse passer les scènes")
	if passeur == null:
		return
	Input.action_release("sauter")
	var commencee := false
	for i in 600:
		commencee = ev.scene_a_passer() != ""
		if commencee:
			break
		await physics_frame
	for i in 120:  # deux secondes de scène : il attend encore, loin de son repère
		await physics_frame
	_verifier(commencee and _dit("attend la scène") and not _la(ev._acteur("dragon_volant")), "la scène est commencée, Vorndrak attend encore")
	Input.action_press("sauter")
	for i in 600:
		if passeur.passe:
			break
		await process_frame
	_verifier(passeur.passe, "Espace tenue : la scène passe")
	for i in 1200:
		if not passeur.passe and ev.scene_a_passer() == "":
			break
		await process_frame
	Input.action_release("sauter")
	_verifier(not passeur.passe and ev.scene_a_passer() == "" and Engine.time_scale == 1.0, "elle est finie, le jeu a son allure")
	var dragon: Node3D = ev._acteur("dragon_volant")
	var avant: Vector3 = dragon.corps().global_position
	await _secondes(3.0)
	_verifier(_la(dragon) and dragon.can_process(), "Vorndrak est là et vivant : visible, pas arrêté")
	_verifier(dragon.corps().global_position.distance_to(avant) > 1.0, "il vole : %.1f m en trois secondes" % dragon.corps().global_position.distance_to(avant))
	var attaques := get_first_node_in_group("dragon_attaques")
	_verifier(attaques != null and attaques.can_process() and not attaques.suspendu, "ses attaques reprennent")
	_verifier(_la(ev._acteur("boss")) and ev._cycle_ouvert(), "Cethiel est en place, le combat est ouvert")
	_verifier(_dit("entre, la scène est passée"), "journal : il entre parce que la scène est passée")
	_verifier(not _dit("arrivée à deux"), "journal : pas d'écart annoncé pour une scène passée")


func _le_heros_loin() -> void:
	print("\n-- Le héros loin du lac quand ils viennent --")
	await _appeles(LOIN)
	var vus := await _mesurer(func(v: Dictionary) -> bool: return v.has("vorndrak"), 8.0)
	_verifier(vus.get("vorndrak", 100.0) < 3.0 and not vus.has("scene"), "Vorndrak vient tout de suite, sans scène (%s)" % _sans_les_images(vus))
	_verifier(not _dit("attend la scène"), "journal : il n'attend pas")


func _le_heros_s_eloigne() -> void:
	print("\n-- Le héros s'éloigne avant la scène --")
	await _neuve(13, "cethiel")
	_verifier(await _au_lac(), "le héros au lac : l'histoire les appelle")
	_dos_au_lac()  # la scène attend alors deux secondes : le temps de partir
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("dragons") == Horloge.LA, 400.0)
	for i in 120:
		if _dit("attend la scène") or _la(_evenement()._acteur("dragon_volant")):
			break
		await physics_frame
	var retenu := _dit("attend la scène")
	_placer(LOIN)
	var vus := await _mesurer(func(v: Dictionary) -> bool: return v.has("vorndrak"), 8.0)
	_verifier(retenu and vus.get("vorndrak", 100.0) < 1.0 and not vus.has("scene"), "retenu pour la scène, il entre dès que le héros s'en va (%s)" % _sans_les_images(vus))
	_verifier(_dit("le héros s'éloigne"), "journal : pourquoi il entre")


func _sans_le_combat_a_deux() -> void:
	print("\n-- Sans le combat à deux : comme avant --")
	_sans_duel = true
	await _appeles(LAC)
	_verifier(get_first_node_in_group("duel_dragons") == null, "le combat à deux est éteint")
	var vus := await _mesurer(_les_deux)
	print("  mesure : %s" % _sans_les_images(vus))
	_sans_duel = false
	_verifier(_les_deux(vus) and vus["vorndrak"] < vus.get("scene", -1.0), "Vorndrak entre avant la scène (%s)" % _sans_les_images(vus))
	if _les_deux(vus):
		var ecart: float = vus["cethiel"] - vus["vorndrak"]
		_verifier(ecart > 30.0 and ecart < 35.0, "de Vorndrak à Cethiel : %.1f s, comme avant (de 31 à 33)" % ecart)
	_verifier(not _dit("attend la scène"), "journal : il n'attend pas")
	await _quitter()


func _les_autres_cartes_sans_duel() -> void:
	print("\n-- Jeanzantest et la carte de jeu : pas de combat à deux, rien ne change --")
	for carte in ["jeanzantest", "jeu"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		await _ouvrir(carte)
		var ev := _evenement()
		_verifier(not Catalogue.systeme_actif("duel_dragons") and get_first_node_in_group("duel_dragons") == null
				and (ev == null or ev._arrivee_a_deux().is_empty()),
			"%s : pas de combat à deux, %s" % [carte, "et pas d'évènement du lac" if ev == null else "Vorndrak y entre comme avant"])
	_verifier(Cartes.CARTES["jeanzantest"]["scene"] != Cartes.CARTES["essai"]["scene"] and _evenement() == null, "la carte de jeu n'a pas cette scène du tout")
	await _aller("res://scenes/accueil.tscn")
	root.get_node("Sauvegarde").fermer_carte()
