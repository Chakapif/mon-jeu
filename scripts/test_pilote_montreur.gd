extends SceneTree
## =============================================================================
## test_pilote_montreur.gd — Le pilote de l'arène d'Aldric : toute sa liste, une ligne à la fois
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_pilote_montreur.gd
## Comme quelqu'un qui n'a aucun réglage chez lui : pas de galerie locale. Pour chaque ligne
## de la liste : elle apparaît en vraie 3D, à sa taille, posée au sol, chacun de ses gestes se
## joue ; puis le héros sort, et l'arène ne garde rien. Une ligne « PILOTE » par ligne de la
## liste, pour le tableau du journal.

const Arene := preload("res://scripts/galerie/arene.gd")
const Liaison := preload("res://scripts/galerie/liaison.gd")
const Mots := preload("res://scripts/mots_proches.gd")
const PAS := 1.0 / 60.0
const DEPART := Vector3(12.0, 0.1, -7.0)
const SURPRISES := ["soldat", "fusil", "epave", "avion"]
const BOUGE := 0.002          # part de sa taille, au moins, pour un geste joué

var _nb := 0
var _echecs := 0
var _monde: Node3D
var _heros: CharacterBody3D
var _arene: Node3D
var _expo: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Le pilote du montreur ===")
	root.size = Vector2i(1280, 720)
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	Liaison.port = 1  # personne n'écoute : aucune galerie locale
	Liaison.en_attente = "user://test_pilote_en_attente.json"
	_poser_le_monde()
	await _attendre(0.3)
	_arene.aller_ou_revenir()
	await _attendre(0.5)
	_arene.fenetre.ouvrir(_arene.montreur)
	await _jusqu_a(func() -> bool: return _expo.manque != "")
	var lignes := []
	for rubrique: Array in _arene.fenetre.rubriques():
		lignes.append_array(rubrique[1])
	_arene.fenetre.fermer()
	var titres := " ".join(lignes.map(func(s: Dictionary) -> String: return Mots.simple(s["titre"])))
	_verifier(not SURPRISES.any(func(mot: String) -> bool: return mot in titres), "pas de surprise dans la liste, sans réglage local")
	var rates := []
	for sujet: Dictionary in lignes:
		if not await _une_ligne(sujet):
			rates.append(sujet["id"])
	_verifier(lignes.size() > 40 and rates.is_empty(), "%d lignes passées, ratées : %s" % [lignes.size(), rates])
	await _sortir()
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


func _poser_le_monde() -> void:
	_monde = Node3D.new()
	root.add_child(_monde)
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(600.0, 2.0, 600.0)
	sol.add_child(forme)
	sol.position.y = -1.0
	_monde.add_child(sol)
	var soleil := DirectionalLight3D.new()
	soleil.name = "Sun"
	soleil.light_energy = 0.8
	_monde.add_child(soleil)
	_heros = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_heros)
	_heros.global_position = DEPART
	_arene = Arene.new()
	_monde.add_child(_arene)
	_expo = _arene.exposition


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _attendre(duree: float) -> void:
	for i in maxi(roundi(duree / PAS), 1):
		await physics_frame


func _jusqu_a(condition: Callable, limite_s := 30.0) -> bool:
	var fin := Time.get_ticks_msec() + int(limite_s * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < fin:
		await process_frame
	return condition.call()


# Rend vrai si tout va.
func _une_ligne(sujet: Dictionary) -> bool:
	_expo.montrer_sujet(sujet["id"])
	var venu := await _jusqu_a(func() -> bool:
		return _expo.rang >= 0 and _expo.sujets[_expo.rang]["id"] == sujet["id"] and _expo.examine >= 0, 60.0)
	var etals: Array = _expo.etals if venu else []
	var corps := etals.filter(func(e: Node3D) -> bool: return e.rempli() and not e.find_children("*", "MeshInstance3D", true, false).is_empty())
	var au_sol := corps.all(func(e: Node3D) -> bool: return _bas(e) > -0.4 and _bas(e) < 0.6 or e.candidat.get("jeu", "") == "vorndrak")
	var tailles := corps.map(func(e: Node3D) -> String: return "%.1f (bas %.2f)" % [e.taille, _bas(e)])
	var joues := 0
	var figes := []
	for etal: Node3D in corps:
		for geste: String in etal.gestes():
			etal.jouer(geste, true)
			if await _bouge(etal) >= BOUGE or etal.s_ouvre:
				joues += 1
			else:
				figes.append(geste.get_file())
	var ok: bool = venu and corps.size() == etals.size() and not corps.is_empty() and au_sol
	print("PILOTE | %s | %s | apparaît : %s | taille : %s m | gestes joués : %d, figés : %s" % [sujet["id"], sujet["titre"],
		"oui" if ok else "NON", ", ".join(tailles), joues, figes if not figes.is_empty() else "aucun"])
	_verifier(ok, "%s : en vraie 3D, posé au sol, tout entier" % sujet["id"])
	return ok


# Le plus bas de lui, depuis le sol de l'arène : ses os s'il en a (la boîte d'une maille
# animée est celle de sa pose de repos), sinon ses mailles.
func _bas(etal: Node3D) -> float:
	var bas := INF
	for point: Vector3 in _os(etal):
		bas = minf(bas, etal.to_local(point).y)
	if bas < INF:
		return bas
	for maille: MeshInstance3D in etal.find_children("*", "MeshInstance3D", true, false):
		if maille.is_visible_in_tree():
			for i in 8:
				bas = minf(bas, etal.to_local(maille.global_transform * maille.get_aabb().get_endpoint(i)).y)
	return bas


func _bouge(etal: Node3D) -> float:
	for i in 10:
		await process_frame
	var avant := _os(etal)
	var plus := 0.0
	for i in 16:
		await process_frame
		if i % 4 == 3:
			var ici := _os(etal)
			for k in mini(ici.size(), avant.size()):
				plus = maxf(plus, ici[k].distance_to(avant[k]) / maxf(etal.taille, 0.1))
	return plus


func _os(etal: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for squelette: Skeleton3D in etal.find_children("*", "Skeleton3D", true, false):
		for os in squelette.get_bone_count():
			points.append(squelette.global_transform * squelette.get_bone_global_pose(os).origin)
	return points


# Il sort, s'éloigne : rien ne reste, ni corps, ni lumière, ni ciel changé.
func _sortir() -> void:
	_expo.eclairer("torche")
	_heros.global_position = _arene.to_global(Vector3(0.0, 0.0, 70.0))
	await _attendre(0.6)
	var soleil: DirectionalLight3D = _monde.get_node("Sun")
	_verifier(not _expo.occupee() and _expo.find_children("*", "StaticBody3D", true, false).is_empty(), "loin : plus aucun corps dans l'arène")
	_verifier(_expo._feux.all(func(f: OmniLight3D) -> bool: return not f.visible) and is_equal_approx(soleil.light_energy, 0.8)
		and _expo._camera_du_heros().environment == null, "ni feux, ni soleil, ni ciel changés")
	_verifier(_expo.find_children("*", "AudioStreamPlayer3D", true, false).is_empty(), "aucun son qui reste")
