extends "res://scripts/test_vagues_chateau.gd"
## =============================================================================
## test_geants_par_nom.gd — L'infernal et l'éléphant appelés par leur nom
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_geants_par_nom.gd
## Toute carte peut les faire venir depuis ses données, sans allumer aucun système :
## apparition.gd les crée comme un squelette. Ici, dans un paquet de l'attaque du
## château (Jeanzantest), dont la vague 1 est changée en mémoire. Code 1 si échec.

const Apparition := preload("res://scripts/apparition.gd")
const NOMS := ["infernal", "elephant_guerre"]
const SYSTEMES := ["meteorites", "elephants_guerre", "vagues_solides"]


func _lancer() -> void:
	print("=== Les géants par leur nom ===")
	for carte: String in ["jeu", "jeanzantest"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		_verifier(SYSTEMES.all(func(s: String) -> bool: return not Catalogue.systeme_actif(s)), "%s : leurs systèmes sont éteints" % carte)
		for id: String in NOMS:
			var geant := Apparition.creer(id)
			_verifier(geant.scene_file_path == Catalogue.obtenir_pnj(id)["scene"], "%s : « %s » se crée quand même" % [carte, id])
			geant.free()
	await _ouvrir_la_carte()
	_verifier(get_nodes_in_group("ennemis").all(func(e: Node) -> bool: return e.get("id_pnj") not in NOMS)
		and get_first_node_in_group("meteorites") == null, "Jeanzantest : aucun n'y vient tout seul")
	for id: String in NOMS:
		await _dans_un_paquet(id)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# La seule chose à écrire : son nom dans un paquet d'assauts.json.
func _dans_un_paquet(id: String) -> void:
	print("-- \"ennemis\": {\"squelette_guerrier\": 2, \"%s\": 1} --" % id)
	Assaut.reglages()["vagues"]["1"] = [{"route": "ouest", "apres_s": 0, "ennemis": {"squelette_guerrier": 2, id: 1}}]
	_poser(LOIN)
	await _lancer_la(1)
	var geant: CharacterBody3D = null
	for i in 80:
		await _secondes(0.25)
		for ennemi in _vagues.ennemis_vivants():
			if ennemi.id_pnj == id:
				geant = ennemi
		if geant != null:  # tout de suite : il est déjà en route, et la distance se mesure du départ
			break
	_verifier(geant != null, "il vient avec leur vague")
	if geant == null:
		_vagues.commande(PackedStringArray(["stop"]))
		return
	var loin := geant.global_position.distance_to(LOIN)
	var sauts := 0
	var avant := geant.global_position
	var secondes := 0.0
	while secondes < 90.0 and geant.global_position.distance_to(LOIN) > loin * 0.5:
		_joueur.assaut.vie = 1.0
		await _secondes(0.25)
		secondes += 0.25
		if geant.global_position.distance_to(avant) > 4.0:
			sauts += 1
			print("  dégagé par la vague : de %s à %s" % [avant.round(), geant.global_position.round()])
		avant = geant.global_position
	_verifier(secondes < 90.0, "il cherche le héros dehors : à %.0f m, puis %.0f, en %.0f s, %d saut(s)" % [
		loin, geant.global_position.distance_to(LOIN), secondes, sauts])
	_poser(geant.global_position + Vector3(-9.0, 0.5, 0.0))
	geant.subir_degats(1)
	await _secondes(1.0)
	_verifier(geant.etat != geant.Etat.MARCHE, "frappé, il se bat contre le héros")
	_poser(LOIN)
	_joueur.assaut.vie = 1.0
	if "equipage" in geant:
		await _ses_archers_continuent(geant)
	await _vider_la_vague()
	_verifier(not _vagues.en_cours(), "lui mort, la vague est repoussée")
	await _secondes(1.0)


# Leur éléphant mort, ses archers sont de la vague : même route, même compte, et gardés
# avec les autres si le joueur quitte la partie.
func _ses_archers_continuent(elephant: CharacterBody3D) -> void:
	var archers: Array = elephant.equipage.duplicate()
	var total: int = _vagues._total
	_tuer(elephant)
	await _secondes(1.5)
	_verifier(archers.size() == 2 and archers.all(func(a: Node) -> bool: return a.est_vivant() and a.marche != null and a in _vagues.ennemis_vivants()),
		"lui mort, ses %d archers sont à pied, avec une route" % archers.size())
	_verifier(_vagues._total == total + archers.size() and "Squelettes abattus %d/%d" % [_vagues._abattus, _vagues._total] in _suivi(),
		"le suivi les compte : %d sur %d" % [_vagues._abattus, _vagues._total])
	_verifier(_joueur.assaut.foule["vivants"].filter(func(v: Array) -> bool: return v[0] == archers[0].id_pnj).size() == archers.size(),
		"la partie gardée aussi")
	# Sa mort les a retournés contre le héros : ils le cherchent d'abord, puis le lâchent, il est loin.
	await _secondes(float(Assaut.reglages()["marche"]["rancune_s"]))
	_verifier(archers.all(func(a: Node) -> bool: return not a.marche.en_poursuite()), "le héros loin, ils le lâchent")
	var loin: Array = archers.map(func(a: Node) -> float: return a.marche.restant())
	var secondes := 0.0
	while secondes < 12.0 and not range(archers.size()).all(func(i: int) -> bool: return archers[i].marche.restant() < loin[i] - 3.0):
		_joueur.assaut.vie = 1.0
		await _secondes(0.25)
		secondes += 0.25
	_verifier(secondes < 12.0, "ils continuent vers le château (%.0f s) : de %s à %s m" % [secondes,
		loin.map(func(m: float) -> int: return roundi(m)), archers.map(func(a: Node) -> int: return roundi(a.marche.restant()))])
