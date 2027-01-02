extends SceneTree
## =============================================================================
## test_siege_deux_temps.gd — Dix vagues qui viennent seules, et ce qu'elles cassent reste
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_siege_deux_temps.gd
## Le héros reste loin : les vagues ne sont que des listes, qui frappent le château au
## même rythme. L'horloge avance à la main. N'écrit que dans un fichier à lui. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const Siege := preload("res://scripts/siege_deux_temps/siege_deux_temps.gd")
const CHEMIN := "user://test_siege_deux_temps.json"
const LOIN := Vector3(-90.0, 1.0, -20.0)  # hors de portée du château
const QUITTER_APRES := 5

var _echecs := 0
var _joueur: Node
var _corps: CharacterBody3D
var _horloge: Node
var _seule: Node
var _siege: Node
var _chateau: Node
var _etals: Node
var _fini := 0
var _journal: Array[String] = []  # les lignes « [siège] » du journal
var _parts: Array = []  # la vie des mercenaires avant de quitter


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _aller(scene: String) -> void:
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break


func _ouvrir() -> void:
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	root.get_node("Sauvegarde").chemin = CHEMIN
	root.get_node("Sauvegarde").demarrer()
	await _aller(Cartes.CARTES["essai"]["scene"])
	_joueur = root.get_node("Joueur")
	_joueur.personnage.immortel = true
	_corps = current_scene.get_node("Player")
	_horloge = get_first_node_in_group("horloge_du_monde")
	_seule = current_scene.get_node("Vagues/VagueSeule")
	_siege = get_first_node_in_group(Siege.GROUPE)
	_chateau = get_first_node_in_group("chateau_cassable")
	_etals = get_first_node_in_group("etals_pilles")
	for i in 20:
		await physics_frame
	for ennemi in get_nodes_in_group("ennemis"):
		if not ennemi.has_meta("origine"):
			ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_horloge.memoire["evenements"]["dragons"]["quand_s"] = 1000000.0  # pas eux, ici
	_corps.velocity = Vector3.ZERO
	_corps.global_position = LOIN
	_corps.reset_physics_interpolation()
	if _siege != null:
		_siege.porte_cedee.connect(func() -> void: _fini += 1)


func _quitter() -> void:
	root.get_node("Sauvegarde").conclure()
	await _aller("res://scenes/accueil.tscn")
	root.get_node("Sauvegarde").fermer_carte()


func _avancer_jusqu_a(quand: Callable, max_s: float) -> float:
	var passe := 0.0
	while passe < max_s and not quand.call():
		_horloge.avancer(0.5)
		passe += 0.5
	return passe


# Ce qui est à terre : les portes enfoncées, les pans percés, les étals pillés.
func _a_terre() -> Array:
	var liste: Array = []
	for nom: String in _chateau.portes:
		if _chateau.portes[nom].est_perce():
			liste.append(nom)
	for nom: String in _chateau.murs:
		if _chateau.murs[nom].etat() != [0, 0]:
			liste.append("%s %s" % [nom, _chateau.murs[nom].etat()])
	for nom: String in _etals.etals:
		if _etals.etals[nom].est_pille():
			liste.append(nom)
	return liste


func _toujours_la(avant: Array, apres: Array) -> bool:
	# Un pan peut prendre d'autres coups ; ce qui était à terre l'est toujours.
	return avant.all(func(chose: String) -> bool:
		return chose in apres or chose.contains(" ") and apres.any(func(a: String) -> bool:
			return a.get_slice(" ", 0) == chose.get_slice(" ", 0)))


func _noter(ligne: String) -> void:
	if ligne.begins_with("[siège] "):
		_journal.append(ligne.trim_prefix("[siège] "))


func _au_journal(debut: String) -> bool:
	return _journal.any(func(l: String) -> bool: return l.begins_with(debut))


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	root.get_node("Debug").ligne_notee.connect(_noter)
	Horloge.imposee = -1
	for carte in ["jeu", "jeanzantest", "grand_siege"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		_verifier(not Catalogue.systeme_actif(Siege.SYSTEME), "%s : pas de siège en deux temps" % carte)
	await _ouvrir()
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])
	_verifier(_siege != null, "carte d'essai : le siège est posé")
	if _siege == null:
		quit(1)
		return
	var reglages: Dictionary = _siege.reglages
	_verifier(_siege.etape() == Siege.ATTENTE and not _siege.premier_temps() and not _horloge.rythmes.has("vagues"),
		"une partie neuve : le siège attend la quête 10, les vagues sont ordinaires")
	_verifier(_siege.compagnie.texte_du_recruteur() == "" and not _siege.compagnie.recruter(), "personne ne recrute avant")
	_verifier(_siege.commencer("essai") and not _siege.commencer("essai"), "il commence une fois")
	_verifier(_au_journal("le siège commence (essai)"), "le journal le dit")
	_verifier(_siege.premier_temps() and _siege.vague() == 0, "le siège attend sa première vague")
	_verifier(_horloge.rythmes.get("vagues") == reglages["entre_s"], "l'horloge suit le rythme du siège %s" % [_horloge.rythmes])
	_verifier(_seule.intentions_ecartees == reglages["intentions_ecartees"], "aucune vague qui passe sans venir")
	_verifier(_au_journal("rythme du siège : "), "le journal le dit")
	await _dix_vagues(reglages)
	await _apres()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	Horloge.imposee = 0
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


func _dix_vagues(reglages: Dictionary) -> void:
	var numero_avant: int = _seule.numero()
	var venue_avant := -1.0
	var a_terre: Array = []
	var nombre: int = _siege.nombre_de_vagues()
	for n in range(1, nombre + 1):
		print("\n-- Vague %d --" % n)
		var attente := _avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.SIGNES, 4000.0)
		_verifier(_horloge.etat("vagues") == Horloge.SIGNES, "elle s'annonce d'elle-même, %.0f s après la fin de la précédente" % attente)
		_verifier(_siege.vague() == n, "c'est la vague %d du siège (%d)" % [n, _siege.vague()])
		_verifier(_seule.intention() == "porte" and _seule.restants() > 0, "elle vient pour de bon : « %s », %d ennemis" % [_seule.intention(), _seule.restants()])
		_verifier(_seule.numero() == numero_avant + 1, "plus forte que la précédente : vague n° %d des vagues" % _seule.numero())
		numero_avant = _seule.numero()
		if n == 2:
			_verifier(not _siege.entre_deux_vagues() and _siege.compagnie.texte_du_recruteur() == "" and not _siege.compagnie.recruter(),
				"pas de recrue pendant qu'une vague s'annonce")
		_verifier(_toujours_la(a_terre, _a_terre()), "rien n'a été réparé pour elle %s" % [_a_terre()])
		_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.LA, 400.0)
		var venue := float(_horloge.memoire["temps_s"])
		if venue_avant >= 0.0:
			var ecart := venue - venue_avant
			_verifier(ecart >= float(reglages["entre_s"][0]) - 1.0 and ecart <= float(reglages["entre_s"][1]) + 1.0,
				"d'une venue à la suivante : %.0f s" % ecart)
		venue_avant = venue
		_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.ATTENTE, 900.0)
		_verifier(_horloge.etat("vagues") == Horloge.ATTENTE, "elle a frappé, puis elle est repartie")
		var lignes := ["vague %d sur %d : elle s'annonce" % [n, nombre], "vague %d sur %d : elle est là" % [n, nombre],
			"à l'écran : « Vague %d sur %d »" % [n, nombre], "vague %d sur %d : finie" % [n, nombre]]
		_verifier(lignes.all(_au_journal), "le journal a son annonce, son arrivée, ce qui s'affiche et sa fin")
		a_terre = _a_terre()
		print("  à terre : %s" % [a_terre])
		if n == 1:
			_recruter()
		elif n < nombre:
			_verifier(_siege.compagnie.debout().size() == 5, "les cinq mercenaires sont toujours là")
		if n == QUITTER_APRES:
			_parts = _siege.compagnie.etat()
			await _quitter_et_revenir(a_terre, n)
	_verifier(not _a_terre().is_empty(), "dix vagues : le château en garde les traces %s" % [_a_terre()])


func _quitter_et_revenir(a_terre: Array, n: int) -> void:
	print("\n-- Quitter et revenir --")
	await _quitter()
	await _ouvrir()
	_verifier(_siege.premier_temps() and _siege.vague() == n, "le siège reprend après la vague %d (%d)" % [n, _siege.vague()])
	_verifier(_a_terre() == a_terre, "ce qui était à terre l'est toujours %s" % [_a_terre()])
	_verifier(_horloge.rythmes.has("vagues") and not _seule.intentions_ecartees.is_empty(), "et le rythme du siège aussi")
	_verifier(_siege.compagnie.debout().size() == 5 and _siege.compagnie.etat() == _parts, "et les mercenaires, avec leur vie %s" % [_siege.compagnie.etat()])


# Entre la première et la deuxième vague : sans or, rien ; avec, cinq mercenaires.
func _recruter() -> void:
	print("\n-- Recruter --")
	var compagnie: Node = _siege.compagnie
	var prix := int(_siege.reglages["mercenaires"]["prix"])
	var sac: Variant = _joueur.inventaire  # Inventaire, un RefCounted
	sac.payer(sac.pieces)
	_verifier(_siege.entre_deux_vagues() and compagnie.texte_du_recruteur().begins_with("recruter cinq mercenaires"),
		"entre deux vagues, le recruteur propose : « %s »" % compagnie.texte_du_recruteur())
	_verifier(not compagnie.recruter() and compagnie.debout().is_empty(), "sans or, personne")
	sac.gagner_pieces(prix + 7)
	_verifier(compagnie.cliquer_le_recruteur() and compagnie.debout().is_empty(), "un premier clic dit le prix")
	_verifier(compagnie.cliquer_le_recruteur() and compagnie.debout().size() == 5 and sac.pieces == 7,
		"le second paie : cinq mercenaires, %d pièces de cuivre restent" % sac.pieces)
	_verifier(compagnie.texte_du_recruteur() == "", "le groupe debout, le recruteur ne propose plus rien")
	_verifier(_au_journal("mercenaires : cinq mercenaires recrutés"), "le journal le dit")
	var porte: Node3D = _chateau.portes["GrandePorte"]
	_verifier(compagnie.debout().all(func(m: Node3D) -> bool: return m.global_position.distance_to(porte.global_position) < 15.0),
		"ils tiennent la grande porte")


func _apres() -> void:
	print("\n-- La dixième : la porte cède --")
	_verifier(_siege.etape() == Siege.REPLI and _fini == 1, "le repli commence (%s)" % _siege.etape())
	_verifier(_chateau.portes["GrandePorte"].est_perce(), "la grande porte a cédé")
	_verifier(not _horloge.rythmes.has("vagues") and _seule.intentions_ecartees.is_empty(), "les vagues reprennent leur cours ordinaire")
	_verifier(_au_journal("la dixième vague est là") and _au_journal("rythme ordinaire des vagues") and _au_journal("le feu du repli brûle"), "le journal le dit")
	var repli: Node3D = _siege.get_node_or_null("Repli")
	_verifier(repli != null and _siege._texte_du_repli() != "", "un feu au fond de la cour propose le repli")
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.SIGNES, 4000.0)
	_verifier(_siege.vague() == _siege.nombre_de_vagues(), "une vague de plus ne compte plus pour le siège")
	var lieux: Dictionary = root.get_node("Sauvegarde").lieux
	_verifier(lieux.get(Siege.SYSTEME, {}).get("etape") == Siege.REPLI, "et la partie le sait")
	await _vers_la_gorge()


func _vers_la_gorge() -> void:
	print("\n-- Le départ --")
	_siege.retenir_le_depart("essai", "pour voir")
	_verifier(_siege._texte_du_repli() == "" and not _siege.partir() and _siege.etape() == Siege.REPLI, "une quête peut retenir le départ")
	_siege.liberer_le_depart("essai")
	var attendu: Dictionary = _siege.emporte()
	print("  emporte : %s" % [attendu])
	_verifier(attendu["mercenaires"].size() == 5 and attendu["vague"] == 10 and attendu["pans"] == _chateau.murs.size(),
		"cinq mercenaires partent, et l'état du château est compté")
	var regle: Dictionary = load("res://scripts/siege_deux_temps/arrivee_gorge.gd").ce_que_ca_donne(attendu,
		JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/mondes/grand_siege/nuit.json")))
	_verifier(_siege.partir(), "le clic sur le feu fait partir")
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES["grand_siege"]["scene"]:
			break
	for i in 30:
		await physics_frame
	var nuit: Node = get_first_node_in_group(&"grand_siege")
	var arrivee: Node = get_first_node_in_group(&"arrivee_gorge")
	_verifier(nuit != null and arrivee != null, "on arrive dans la gorge")
	if nuit == null or arrivee == null:
		return
	_verifier(arrivee.regle == regle and regle["par_poste"] == 3, "ce qu'on emporte règle la nuit %s" % [arrivee.regle])
	_verifier(nuit.defenseurs.size() == nuit.postes.size() * int(regle["par_poste"]) * 2 + nuit.reglages["defenseurs"]["reserve"].size(), "%d défenseurs : lanciers, archers et réserve" % nuit.defenseurs.size())
	_verifier(nuit.porte.etais == int(regle["etais"]) and int(nuit.reglages["preparatifs"]["pierres"]["nombre"]) == int(regle["pierres"]),
		"%d étais déjà posés, %d pierres à monter" % [nuit.porte.etais, int(regle["pierres"])])
	_verifier(_au_journal("gorge : arrivée dans la gorge après la vague 10") and _au_journal("gorge : la nuit est réglée"), "le journal le dit")
	var part: Dictionary = Siege.vers_la_gorge(nuit)
	_verifier(part == attendu, "le voyage garde ce qui est parti")
	var defaut: Dictionary = load("res://scripts/siege_deux_temps/arrivee_gorge.gd").ce_que_ca_donne(
		{"mercenaires": [], "pans": 7, "pans_intacts": 0, "portes_debout": 0, "gorge": attendu["gorge"]}, nuit.reglages)
	_verifier(defaut == {"par_poste": 1, "pierres": int(attendu["gorge"]["pierres_au_moins"]), "etais": 0},
		"sans personne ni rien d'intact : un défenseur par poste, %d pierre, aucun étai" % int(attendu["gorge"]["pierres_au_moins"]))
	Siege.emporte_en_route = {}
	root.get_node("Sauvegarde").visite = {}
