extends "res://scripts/test_siege.gd"
## =============================================================================
## test_mercenaires.gd — Recruter les cinq, les voir se battre, et tomber à la fin
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mercenaires.gd
## Carte d'essai, « chateau_cassable » et « siege » forcés. Code 1 si échec.

const Mission := preload("res://scripts/mission.gd")
const MortDuChef := preload("res://scripts/mort_du_chef.gd")

var _compagnie: Node3D
var _sac: Inventaire


func _tout_tester() -> void:
	_sauvegarde = root.get_node("Sauvegarde")
	_sauvegarde.actif = false
	_personnage = root.get_node("Joueur").personnage
	_sac = root.get_node("Joueur").inventaire
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("chateau_cassable", true)
	Catalogue.forcer_systeme("siege", true)
	await _ouvrir_l_essai()
	_compagnie = _siege.compagnie
	await _tester_recruter()
	await _tester_ils_se_battent()
	await _tester_le_bouclier_attire()
	await _tester_le_soigneur()
	await _tester_la_gardienne()
	await _tester_suivre()
	await _tester_seuls_ils_perdent()
	await _tester_mourir_avec_le_chef()
	await _tester_mourir_avec_le_coffre()
	_verifier(_lignes.any(func(l: String) -> bool: return l.contains("cinq mercenaires recrutés"))
		and _lignes.any(func(l: String) -> bool: return l.contains("est tombé"))
		and _lignes.any(func(l: String) -> bool: return l.contains("tous morts à la vague")), "le journal dit le recrutement, les morts et leur bilan")
	_verifier(_lignes.any(func(l: String) -> bool: return l.contains("se jettent entre le chef et le héros")), "et leur dernière défense")


func _zone() -> Node3D:
	return _compagnie.get_node("Recruteur/ZoneACliquer")


func _payer_le_groupe() -> void:
	_sac.pieces = int(_compagnie.reglages["prix"])
	_compagnie.recruter()


func _tester_recruter() -> void:
	print("-- Recruter --")
	var place: Vector3 = _compagnie.get_node("Recruteur").global_position
	_verifier(Navigation.pour(_joueur).au_plus_pres(place).distance_to(place) < 1.5, "le recruteur est dans la cour, sur du libre")
	_joueur.global_position = place + Vector3(1.5, 0.2, 0)
	await _images(3)
	_sac.pieces = 3999
	_verifier(_zone().a_portee() and _zone().invite() == "Clic droit : recruter cinq mercenaires (40 argent)", _zone().invite())
	_verifier(_zone().clic_droit() and _compagnie.membres.is_empty() and _sac.pieces == 3999, "le premier clic dit ce qui les attend")
	_verifier(_zone().invite() == "Clic droit : payer 40 argent", _zone().invite())
	_verifier(not _zone().clic_droit() and _sac.pieces == 3999, "trop pauvre : rien")
	_sac.pieces = 5000
	_zone().clic_droit()
	_verifier(_zone().clic_droit() and _sac.pieces == 1000, "payé une fois pour les cinq")
	_verifier(_compagnie.debout().size() == 5, "un bouclier, une épée, une hache, un arc, une soigneuse")
	_verifier(_zone().texte.call() == "recruter la gardienne du grimoire (15 argent)", "un seul groupe à la fois, puis elle : %s" % _zone().texte.call())
	_verifier(not _zone().clic_droit() and _compagnie.membres.size() == 5 and _sac.pieces == 1000, "trop pauvre pour elle : rien")
	_sac.pieces = 1500
	_verifier(_zone().clic_droit() and _compagnie.debout().size() == 6 and _sac.pieces == 0, "payée à part, elle rejoint les cinq")
	_verifier(_zone().texte.call() == "", "elle ne se recrute qu'une fois")
	await _images(60)
	var loin: Array = _compagnie.debout().filter(func(m: Node3D) -> bool: return m.global_position.distance_to(_compagnie.place_de(m)) > 2.5)
	_verifier(loin.is_empty(), "chacun à sa place, derrière la porte")
	_verifier(_compagnie.debout().all(func(m: Node3D) -> bool: return m.lecteur.is_playing() and not m.is_in_group("ennemis")), "animés, et jamais des ennemis")
	_verifier(get_nodes_in_group("mercenaires").size() == 6, "la porte qu'ils gardent est défendue (siege.json, « defenseurs »)")


func _tester_ils_se_battent() -> void:
	print("-- Se battre --")
	_presser(false)
	_mettre_a_l_abri()
	_siege.commencer(1)
	for porte: Node in _siege.chateau.portes.values():
		if not porte.ouverte:
			porte.basculer()
	var tue := await _attendre(func() -> bool: return _siege._tues > 0, 60.0)
	_verifier(tue >= 0.0, "ils tuent un squelette sans le héros, en %.0f s" % tue)
	_verifier(_siege.ennemis_vivants().all(func(e: Node) -> bool: return e.marche == null or not e.marche.en_poursuite()), "leurs coups n'attirent personne sur le héros")
	_siege.commande(["stop"])
	await _images(3)
	_verifier(_compagnie.membres.is_empty(), "siège arrêté : ils s'en vont")


# Un ennemi en mission, posé à [param ecart] m du bouclier.
func _un_ennemi(pres_de: Node3D, ecart: float) -> CharacterBody3D:
	var ennemi := Apparition.creer("squelette_guerrier")
	ennemi.set_meta("poste_bulle", true)
	ennemi.set_meta("chef", "")
	ennemi.position = Navigation.pour(_joueur).au_plus_pres(pres_de.global_position + Vector3(ecart, 0, 0)) + Vector3.UP * 0.1
	_siege.add_child(ennemi)
	Mission.donner(ennemi, _siege.cible()).suivante = _siege._retour_au_coffre
	_siege._vivants.append(ennemi)
	return ennemi


func _tester_le_bouclier_attire() -> void:
	print("-- Le bouclier attire --")
	_presser()
	_siege.commencer(1)
	_siege.etat = _siege.Etat.VAGUE
	_payer_le_groupe()
	await _images(30)
	var bouclier: Node3D = _compagnie.membres[0]
	for autre: Node3D in _compagnie.membres.slice(1):
		autre.process_mode = Node.PROCESS_MODE_DISABLED
	var ennemi := _un_ennemi(bouclier, 5.0)
	ennemi.process_mode = Node.PROCESS_MODE_INHERIT
	_verifier(await _attendre(func() -> bool: return ennemi.marche.cible == bouclier.cible, 3.0) >= 0.0, "un ennemi en route s'arrête pour lui")
	var pv: int = bouclier.cible.pv
	_verifier(await _attendre(func() -> bool: return bouclier.cible.pv < pv, 8.0) >= 0.0, "et le frappe")
	bouclier.cible.recevoir(1000000, ennemi)
	_verifier(not bouclier.est_vivant() and _compagnie._souvenirs.get_child_count() >= 1, "tombé : son épée reste plantée")
	_verifier(await _attendre(func() -> bool: return ennemi.marche.cible == _siege.cible(), 2.0) >= 0.0, "l'ennemi reprend le chemin du coffre")
	_siege.commande(["stop"])
	await _images(3)


func _tester_le_soigneur() -> void:
	print("-- Le soigneur --")
	_presser()
	_siege.commencer(1)
	_payer_le_groupe()
	await _images(30)
	var epee: Node3D = _compagnie.membres[1]
	epee.cible.recevoir(epee.cible.pv_max / 2, null)
	var pv: int = epee.cible.pv
	_verifier(await _attendre(func() -> bool: return epee.cible.pv > pv, 8.0) >= 0.0, "il soigne le plus blessé")
	epee.cible.pv = epee.cible.pv_max
	_joueur.global_position = _compagnie.membres[4].global_position + Vector3(2, 0.1, 0)
	_personnage.definir_pv(_personnage.obtenir_pv_max() / 3)
	var vie: int = _personnage.obtenir_pv()
	_verifier(await _attendre(func() -> bool: return _personnage.obtenir_pv() >= vie + roundi(_personnage.obtenir_pv_max() * 0.03), 8.0) >= 0.0, "et le héros, un peu")
	_mettre_a_l_abri()


func _intact(ennemi: Node3D) -> bool:
	return ennemi.personnage.obtenir_pv() == ennemi.personnage.obtenir_pv_max()


func _tester_la_gardienne() -> void:
	print("-- La gardienne du grimoire et son sceau --")
	_presser()
	_mettre_a_l_abri()
	_siege.commencer(1)
	_siege._attente = 1000.0  # aucune vague : elle garderait une autre porte, loin de ces trois-là
	_payer_le_groupe()
	_sac.pieces = int(_compagnie.en_plus()["prix"])
	_compagnie.recruter_en_plus()
	var elle: Node3D = _compagnie.membres[5]
	for autre: Node3D in _compagnie.membres.slice(0, 5):
		autre.process_mode = Node.PROCESS_MODE_DISABLED  # elle seule
	var pris: Array[Node3D] = [_un_ennemi(elle, 9.0), _un_ennemi(elle, 10.0)]
	var dehors: Node3D = _un_ennemi(elle, 14.5)
	for ennemi in pris + [dehors]:
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_verifier(await _attendre(func() -> bool: return is_instance_valid(elle._sceau), 10.0) >= 0.0, "elle trace un sceau")
	var sceau: Node3D = elle._sceau
	_verifier(sceau.global_position.distance_to(pris[0].global_position) < 1.5, "là où ils sont le plus nombreux")
	await _images(60)
	_verifier(sceau.allumees() > 2 and sceau.allumees() < 8, "les runes s'allument une à une : %d" % sceau.allumees())
	elle.cible.recevoir(10, null)
	_verifier(not is_instance_valid(elle._sceau), "frappée, elle le perd")
	await _images(60)
	_verifier(_intact(pris[0]) and not is_instance_valid(sceau), "brisé : personne n'est blessé, il s'efface")
	_verifier(await _attendre(func() -> bool: return not _intact(pris[0]), 12.0) >= 0.0, "laissée tranquille, elle le ferme")
	_verifier(pris.all(func(e: Node3D) -> bool: return not _intact(e) and e.etat == e.Etat.TOUCHE), "ceux qui sont dedans sont blessés et tenus")
	_verifier(_intact(dehors) and dehors.etat != dehors.Etat.TOUCHE, "celui d'à côté, non")
	_siege.commande(["stop"])
	await _images(3)


func _tester_suivre() -> void:
	print("-- « Suivez-moi » --")
	_presser()
	_mettre_a_l_abri()
	_siege.commencer(1)
	_siege._attente = 1000.0
	_payer_le_groupe()
	await _images(3)
	var bouclier: Node3D = _compagnie.membres[0]
	var zone: Node3D = bouclier.get_node("ZoneACliquer")
	_verifier(zone.texte.call().contains("Suivez-moi") and zone.clic_droit(), "clic droit sur le bouclier")
	var venus := await _attendre(func() -> bool: return _compagnie.debout().all(func(m: Node3D) -> bool:
		return m.global_position.distance_to(_joueur.global_position) < 7.0), 20.0)
	_verifier(venus >= 0.0, "les cinq rejoignent le héros en %.0f s" % venus)
	_verifier(zone.texte.call().contains("Tenez"), "puis on peut les renvoyer à la porte")
	_siege.commande(["stop"])
	await _images(3)


# Ils aident sans gagner à la place du héros.
func _tester_seuls_ils_perdent() -> void:
	print("-- Sans le héros --")
	_presser(false)
	_mettre_a_l_abri()
	_remplir_le_coffre()
	_siege.commencer(1)
	_payer_le_groupe()
	var fin := [null]
	_siege.fini.connect(func(g: bool) -> void: fin[0] = g, CONNECT_ONE_SHOT)
	var duree := await _attendre(func() -> bool: return fin[0] != null, 900.0)
	print("MESURE sans le héros : %s à la vague %d, en %.0f s" % [fin[0], _siege.numero, duree])
	_verifier(fin[0] == false, "le siège est perdu")
	for ennemi: Node in get_nodes_in_group("ennemis"):
		if ennemi.get_parent() == _siege:
			ennemi.free()
	await _images(3)


func _tester_mourir_avec_le_chef() -> void:
	print("-- Le chef meurt --")
	_presser()
	_siege.commencer(10)
	_payer_le_groupe()
	var chef := func() -> Node3D:
		for e: Node3D in _siege.ennemis_vivants():
			if e.get_meta("chef") != "" and (not e.has_method("est_sorti") or e.est_sorti()):  # sous terre, rien ne le blesse
				return e
		return null
	await _attendre(func() -> bool: return chef.call() != null, 15.0)
	_verifier(_compagnie.debout().size() == 5, "les cinq sont là")
	chef.call().subir_degats(10000000)
	_verifier(await _attendre(func() -> bool: return _compagnie.debout().is_empty(), 3.0) >= 0.0, "ils se jettent devant le héros, et tombent")
	_verifier(_compagnie._souvenirs.get_child_count() >= 5, "quatre armes plantées, et les runes de la soigneuse")
	await _images(30)
	for ennemi: Node in _siege.ennemis_vivants():
		ennemi.subir_degats(10000000)
	_verifier(await _attendre(func() -> bool: return not _siege.en_cours(), 30.0) >= 0.0, "gagné")
	_verifier(_compagnie._texte_du_recruteur().contains("recruter"), "au siège suivant, il faut repayer")
	await _tester_l_armure_se_vide()


# Le seigneur draugr : la fumée d'abord, l'armure ensuite.
func _tester_l_armure_se_vide() -> void:
	var draugr: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	draugr.id_pnj = "squelette_hache"
	draugr.position = _joueur.global_position + Vector3(4, 0, 0)
	current_scene.add_child(draugr)
	draugr.process_mode = Node.PROCESS_MODE_DISABLED
	MortDuChef.jouer(current_scene, draugr, "armure")
	await _images(5)
	var scene: Node = current_scene.get_node("MortDuChef")
	_verifier(scene.get_node("Fumee").emitting and draugr.modele_racine.visible, "la fumée bleue sort, l'armure tient encore debout")
	_verifier(await _attendre(func() -> bool: return not draugr.modele_racine.visible, 2.0) > 0.4, "puis elle se vide")
	_verifier(await _attendre(func() -> bool: return not is_instance_valid(scene), 10.0) >= 0.0, "et il n'en reste rien")
	draugr.queue_free()


func _tester_mourir_avec_le_coffre() -> void:
	print("-- Le coffre détruit --")
	_presser()
	_mettre_a_l_abri()
	_siege.commencer(1)
	_payer_le_groupe()
	await _images(5)
	_siege.cible().recevoir(10000000, null)
	_verifier(_compagnie.debout().is_empty(), "ils meurent aussi")
