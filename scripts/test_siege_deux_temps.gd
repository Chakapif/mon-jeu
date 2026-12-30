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
		_siege.premier_temps_fini.connect(func() -> void: _fini += 1)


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
	_verifier(_siege.premier_temps() and _siege.vague() == 0, "une partie neuve : le siège attend sa première vague")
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
		if n == QUITTER_APRES:
			await _quitter_et_revenir(a_terre, n)
	_verifier(not _a_terre().is_empty(), "dix vagues : le château en garde les traces %s" % [_a_terre()])


func _quitter_et_revenir(a_terre: Array, n: int) -> void:
	print("\n-- Quitter et revenir --")
	await _quitter()
	await _ouvrir()
	_verifier(_siege.premier_temps() and _siege.vague() == n, "le siège reprend après la vague %d (%d)" % [n, _siege.vague()])
	_verifier(_a_terre() == a_terre, "ce qui était à terre l'est toujours %s" % [_a_terre()])
	_verifier(_horloge.rythmes.has("vagues") and not _seule.intentions_ecartees.is_empty(), "et le rythme du siège aussi")


func _apres() -> void:
	print("\n-- Après la dixième --")
	_verifier(not _siege.premier_temps() and _siege.etape() == Siege.REPLI and _fini == 1, "le premier temps est fini (%s)" % _siege.etape())
	_verifier(not _horloge.rythmes.has("vagues") and _seule.intentions_ecartees.is_empty(), "les vagues reprennent leur cours ordinaire")
	_verifier(_au_journal("la dixième vague est passée") and _au_journal("rythme ordinaire des vagues"), "le journal le dit")
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.SIGNES, 4000.0)
	_verifier(_siege.vague() == _siege.nombre_de_vagues(), "une vague de plus ne compte plus pour le siège")
	var lieux: Dictionary = root.get_node("Sauvegarde").lieux
	_verifier(lieux.get(Siege.SYSTEME, {}).get("etape") == Siege.REPLI, "et la partie le sait")
