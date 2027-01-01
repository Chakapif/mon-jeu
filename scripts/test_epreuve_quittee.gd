extends "res://scripts/test_offrandes.gd"
## =============================================================================
## test_epreuve_quittee.gd — Quitter, mourir ou recommencer, un coin ouvert
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_epreuve_quittee.gd
## La partie passe par le vrai fichier (test_offrandes.gd). Les squelettes de la carte vivent
## ici : ils ne doivent pas revenir au milieu du combat.

const Reveil := preload("res://scripts/reveil.gd")
const GardienDEpreuve := preload("res://scripts/gardien_d_epreuve.gd")

var _de_la_carte := 0  # le plus de squelettes de la carte vus au coin, depuis qu'on regarde


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_nettoyer()
	_auto.chemin_carnet = "user://test_offrandes_manches.cfg"
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	_auto.chemin = CHEMIN
	_auto.demarrer()
	await _ouvrir()
	physics_frame.connect(_regarder_le_coin)
	await _en_plein_combat()
	await _quittee_aussitot()
	await _en_pleine_vague()
	await _la_vague_l_attend()
	await _battu_puis_quittee()
	await _les_commandes()
	await _une_ancienne_partie()
	await _les_parties_neuves()
	_auto.actif = false
	_nettoyer()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------

func _regarder_le_coin() -> void:
	if current_scene == null or not is_instance_valid(_epreuves) or not _epreuves.is_inside_tree():
		return
	var milieu := Vector3(Epreuves.coin(1)["x"], 0.0, Epreuves.coin(1)["z"])
	_de_la_carte = maxi(_de_la_carte, get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return "id_pnj" in e and not e.has_meta("origine") and e.est_vivant() \
			and Bulle.distance_a_plat(e.global_position, milieu) < 35.0).size())


func _epreuve() -> Dictionary:
	return _joueur.assaut.epreuve


func _gardiens() -> int:
	return get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e is GardienDEpreuve and not e.is_queued_for_deletion()).size()


# Tout ce qu'un coin a posé, debout ou mort.
func _du_coin() -> int:
	return get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return str(e.get_meta("origine", "")).begins_with("coin") and not e.is_queued_for_deletion()).size()


func _foule() -> Array:
	return _epreuves.foule().vivants() if _epreuves.foule() != null else []


func _photo() -> Dictionary:
	var ogre: CharacterBody3D = _epreuves.gardien()
	return {"temps": _epreuves.temps_restant(), "pv": ogre.personnage.obtenir_pv(), "ou": ogre.global_position}


func _pareil(avant: Dictionary) -> bool:
	return _epreuves.gardien() != null and absf(_epreuves.temps_restant() - avant["temps"]) < 0.5 \
		and absi(_epreuves.gardien().personnage.obtenir_pv() - avant["pv"]) <= 1


# Le coin 1 ouvert, l'Ogre blessé et sorti de son centre, le héros dans le coin.
func _un_combat() -> void:
	Commandes.executer("/epreuve 1")
	await _secondes(0.5)
	_poser(_epreuves.centre(1) + Vector3(-14.0, 0.5, 6.0))
	_epreuves.gardien().personnage.definir_pv(roundi(_epreuves.gardien().pv_max * 0.61))
	await _secondes(4.0)


# --- Quitter ------------------------------------------------------------------------

func _en_plein_combat() -> void:
	print("\n-- Quitter en plein combat --")
	await _un_combat()
	_joueur.assaut.epreuve["temps_s"] = 40.0
	for ennemi in _foule().slice(0, 4):
		_tuer(ennemi)
	await _secondes(0.6)
	var avant := _photo()
	_verifier(Bulle.distance_a_plat(avant["ou"], _epreuves.centre(1)) > 3.0, "témoin : l'Ogre est à %.1f m de son centre" % Bulle.distance_a_plat(avant["ou"], _epreuves.centre(1)))
	_epreuves = null
	_de_la_carte = 0
	await _quitter_et_revenir()
	_verifier(_pareil(avant), "partie rouverte : même temps, mêmes blessures (%.1f s pour %.1f, %d pour %d)" % [
		_epreuves.temps_restant(), avant["temps"], _epreuves.gardien().personnage.obtenir_pv(), avant["pv"]])
	var ici: Vector3 = _epreuves.gardien().global_position
	var sol: Vector3 = _vagues._navigation.au_plus_pres(ici)
	_verifier(Bulle.distance_a_plat(ici, avant["ou"]) < 1.0 and Bulle.distance_a_plat(ici, sol) < 0.5 and _foule().size() == 10,
		"à sa place, sur un sol où l'on marche, avec dix squelettes (%.2f m, %d)" % [Bulle.distance_a_plat(ici, avant["ou"]), _foule().size()])
	var places := _foule().map(func(e: Node3D) -> Vector3: return e.global_position)
	await _secondes(1.5)
	_verifier(_pareil(avant) and _epreuves.gardien().global_position == ici and _foule().map(func(e: Node3D) -> Vector3: return e.global_position) == places,
		"ils attendent qu'il se repère, et le temps aussi")
	await _secondes(4.0)
	_verifier(_epreuves.gardien().global_position != ici and _foule().all(func(e: Node3D) -> bool: return e.is_physics_processing()) and _epreuves.temps_restant() < avant["temps"] - 1.0,
		"puis tout repart")
	await _secondes(10.0)
	_verifier(_de_la_carte == 0, "aucun squelette de la carte au milieu du combat (%d)" % _de_la_carte)


# La carte des chemins n'est pas encore là, et déjà il repart.
func _quittee_aussitot() -> void:
	print("\n-- Rouverte, et quittée aussitôt --")
	await _un_combat()
	var avant := _photo()
	_auto.conclure()
	var ecrite := _epreuve().duplicate()
	await _a_l_accueil()
	change_scene_to_file(Cartes.CARTES["jeanzantest"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.has_node("Vagues"):
			break
	for i in 5:
		await physics_frame
	_verifier(not current_scene.get_node("Vagues")._navigation.est_prete(), "témoin : la carte des chemins n'est pas prête")
	_verifier(_epreuve()["etat"] == ecrite["etat"] and ["temps_s", "x", "z", "vie"].all(func(cle: String) -> bool:
		return is_equal_approx(_epreuve()[cle], ecrite[cle])), "rien n'est réécrit avant qu'il soit là")
	await _quitter_et_revenir()
	_verifier(_pareil(avant) and Bulle.distance_a_plat(_epreuves.gardien().global_position, avant["ou"]) < 1.0, "l'Ogre est encore à sa place, avec ses blessures")


func _en_pleine_vague() -> void:
	print("\n-- Quitter pendant la vague 2 --")
	_joueur.assaut.prochaine = 2
	Commandes.executer("/epreuve alerte")
	await _secondes(9.0)
	_verifier(_vagues.numero == 2 and _epreuves.gardien() != null, "témoin : la vague 2 est partie, l'Ogre est au coin")
	var total: int = _vagues._total
	var temps: float = _epreuve()["temps_s"]
	await _quitter_et_revenir()
	await _secondes(1.0)
	_verifier(_vagues.numero == 2 and _vagues._total == total and _epreuves.gardien() != null and _foule().size() == 10, "la vague et l'Ogre reviennent, chacun de son côté")
	_verifier(absf(_epreuve()["temps_s"] - temps) < 0.5 and _epreuves.temps_restant() == 0.0, "l'alerte ne sonne pas une deuxième fois")


# Il la rejoint à son heure (test_gardien_en_marche.gd), et tombe avec elle.
func _la_vague_l_attend() -> void:
	print("\n-- La vague 2 abattue, l'Ogre encore au coin --")
	await _vider_la_vague(12.0)
	_verifier(_vagues.en_cours() and _vagues.restants() == 0 and _epreuve()["etat"] == Assaut.AU_COIN, "la vague 2 ne finit pas sans lui")
	await _vider_la_vague()
	_verifier(not _vagues.en_cours() and _joueur.assaut.prochaine == 3 and not _epreuves.ouverte() and _fiches_du_coin().size() == 1, "il la rejoint, et tombe avec elle")
	_joueur.assaut.offrandes = []


func _battu_puis_quittee() -> void:
	print("\n-- Battu, puis quittée --")
	await _abattre(1)
	await _secondes(1.0)
	var reste: float = _epreuves.temps_restant()
	await _quitter_et_revenir()
	_verifier(_epreuve()["etat"] == Assaut.VAINCU and _gardiens() == 0 and _foule().is_empty(), "l'Ogre reste battu")
	await _secondes(5.0)
	_verifier(_epreuves.temps_restant() < reste - 1.0 and _fiches_du_coin().size() == 1, "le temps continue, ses objets attendent")


# --- Les commandes ------------------------------------------------------------------

func _les_commandes() -> void:
	print("\n-- /vague --")
	await _un_combat()
	Commandes.executer("/epreuve alerte")
	await _secondes(7.0)
	Commandes.executer("/vague porte")
	await _secondes(0.2)
	_verifier(_epreuves.ouverte() and _gardiens() == 1, "/vague porte laisse l'Ogre dans son coin")
	Commandes.executer("/vague stop")
	_verifier(not _vagues.en_cours() and not _epreuves.ouverte() and _gardiens() == 0 and _du_coin() == 0, "/vague stop ferme le coin")
	await _un_combat()
	Commandes.executer("/vague stop")
	_verifier(not _epreuves.ouverte() and _gardiens() == 0, "même sans vague en cours")
	await _un_combat()
	_tuer(_foule()[0])
	Commandes.executer("/vague 3")
	_verifier(not _epreuves.ouverte() and _gardiens() == 0 and _du_coin() == 0, "/vague 3 ferme le coin, corps compris")
	await _secondes(1.0)
	_verifier(_vagues.numero == 3 and _gardiens() == 0, "et la vague 3 part")
	Commandes.executer("/vague stop")


func _une_ancienne_partie() -> void:
	print("\n-- Une partie d'avant les coins, déjà à la vague 5 --")
	_joueur.assaut.prochaine = 5
	await _secondes(0.5)
	await _quitter_et_revenir()
	await _secondes(1.0)
	_verifier(not _epreuves.ouverte() and _gardiens() == 0 and _joueur.assaut.prochaine == 5, "aucun coin n'est rattrapé")


# --- Une partie neuve ---------------------------------------------------------------

# Review Focus 5.
func _les_parties_neuves() -> void:
	print("\n-- Une partie neuve --")
	await _un_coin_plein()
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	_increvable = false
	_joueur.personnage.definir_pv(0)
	for i in 900:
		await physics_frame
		if _vagues._ecran != null and _vagues._ecran.est_ouvert():
			_vagues._ecran._fermer()
			break
	for i in 900:
		await physics_frame
		if _joueur.personnage.est_vivant() and not _corps.get_node("RetourAuSpawn").en_cours():
			break
	_increvable = true
	_verifier(_du_coin() == 0, "mort sur la même carte : ni debout, ni au sol")
	await _plus_rien("mort sur la même carte")

	await _un_coin_plein()
	_joueur.assaut.gagnee = true
	_vagues.recommencer()
	_verifier(not _epreuves.ouverte() and _gardiens() == 0 and _du_coin() == 0 and _vues_du_coin().is_empty(), "gagnée puis recommencée : tout s'en va dans l'image")
	await _plus_rien("gagnée puis recommencée")

	await _un_coin_plein()
	for i in 2:  # il demande confirmation
		current_scene.get_node("Essais/PanneauF1").tout_effacer()
	await _plus_rien("« Tout remettre à zéro » de F1")

	Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)
	await _un_coin_plein()
	var carte := current_scene.get_instance_id()
	for i in 2:  # elle demande confirmation
		Commandes.executer("/restart")
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.get_instance_id() != carte and current_scene.has_node("Vagues"):
			break
	await _suivre_la_carte()
	_epreuves = _vagues.get_node("Epreuves")
	_offrandes = current_scene.get_node("Offrandes")
	await _plus_rien("/restart")


# Un Ogre battu et ses objets au sol, un autre debout, des corps, deux cadeaux chez Luthien.
func _un_coin_plein() -> void:
	await _abattre(1)
	await _secondes(0.5)
	await _un_combat()
	_tuer(_foule()[0])
	_joueur.assaut.cadeaux_dus = 2
	_joueur.assaut.reveil = Assaut.FAIT
	_verifier(_gardiens() == 2 and _fiches_du_coin().size() >= 1, "témoin : un Ogre debout, un mort, et des objets au sol")


func _plus_rien(quand: String) -> void:
	await _secondes(1.0)
	_verifier(not _epreuves.ouverte() and _gardiens() == 0 and _foule().is_empty() and _vues_du_coin().is_empty() and _joueur.assaut.offrandes.is_empty()
		and get_nodes_in_group("epreuves_ouvertes").is_empty() and _joueur.assaut.cadeaux_dus == 0, "%s : plus rien du coin" % quand)
	_verifier(Reveil.a_faire(_joueur) and _offrandes.posees().size() == 1 and _offrandes.posees()[0]["cle"] == Reveil.CLE, "%s : les trois équipements blancs sont revenus" % quand)
