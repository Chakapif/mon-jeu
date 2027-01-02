extends SceneTree
## =============================================================================
## test_etapes_obligatoires_en_jeu.gd — Ce qui manque à une étape se retrouve, sur la vraie carte
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_etapes_obligatoires_en_jeu.gd
## Essai ciblé, sans jouer les combats : l'histoire est amenée à chaque étape (/histoire N étape), le héros
## posé sur place. Quête 2 : plus un seul mort devant la porte, un corps y est, ses os se ramassent ; des os déjà dans le sac, elle est faite. Quête 7 : la
## bête disparue revient. Quête 12 : du bois et de la pierre à récolter, atteints à pied depuis la grande
## porte. Quêtes 15 et 16 : l'œuf oublié au lac se reprend, couve, éclot, grandit, se monte ; le sorcier
## revient sur la route. Aucune étape ne se dit impossible. Code 1 si échec.

const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Arbres := preload("res://scripts/arbres.gd")
const PORTE := Vector3(48.0, 0.0, -10.0)
const LES_OS := ["os_long", "os_calcine", "os_foudroye", "crane_intact", "moelle_noire"]

var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _jusqu_a(quoi: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return quoi.call()


func _heros() -> CharacterBody3D:
	return get_first_node_in_group("joueur")


func _d():
	return root.get_node("Histoire").deroulement


func _etape() -> String:
	return str(_d().etape_en_cours().get("id", ""))


func _poser(ou: Vector3) -> void:
	var y: Variant = PlaceDeCombat.terrain(current_scene, Vector3(ou.x, 40.0, ou.z))
	_heros().velocity = Vector3.ZERO
	_heros().global_position = Vector3(ou.x, (float(y) if y != null else ou.y) + 0.2, ou.z)
	_heros().reset_physics_interpolation()


func _aller_a(numero: String, etape: String) -> void:
	root.get_node("Histoire")._commande({"numero": numero, "etape": etape})
	_verifier(_etape() == etape, "quête %s, à « %s » (%s)" % [numero, etape, _etape()])


func _repere() -> Vector3:
	var r: Variant = _d().etape_en_cours().get("repere")
	return Vector3(r[0], r[1], r[2]) if r is Array else Vector3.INF


func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _lancer() -> void:
	print("=== Ce qui manque se retrouve ===")
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	root.get_node("Debug").ligne_notee.connect(_lignes.append)
	change_scene_to_file("res://scenes/essai.tscn")
	await _jusqu_a(func() -> bool: return root.get_node_or_null("Histoire") != null and get_first_node_in_group("joueur") != null, 20.0)
	await _secondes(4.0)
	root.get_node("Joueur").personnage.immortel = true
	_heros().get_node("CombatJoueur").intouchable = true
	await _les_os()
	await _la_bete()
	await _le_bois_et_la_pierre()
	await _l_oeuf()
	await _le_sorcier()
	await _le_dragon()
	var impossibles := _lignes.filter(func(l: String) -> bool: return ": impossible" in l)
	_verifier(impossibles.is_empty(), "aucune étape ne s'est dite impossible %s" % [impossibles])
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _les_os() -> void:
	print("\n-- quête 2, os_des_morts : la vague partie, ses morts aussi --")
	var sac: Inventaire = root.get_node("Joueur").inventaire
	for id: String in LES_OS:
		sac.retirer(id, sac.compter(id))
	await _aller_a("2", "os_des_morts")
	for e: Node in get_nodes_in_group("ennemis"):
		if e is Node3D and e.has_method("est_vivant") and not e.est_vivant():
			e.free()
	var personnage: Personnage = root.get_node("Joueur").personnage
	var avant := [personnage.obtenir_niveau(), personnage.vers_dictionnaire()["experience"]]
	_poser(PORTE)
	_verifier(await _jusqu_a(func() -> bool: return _repere() != Vector3.INF, 15.0), "un corps est là, le repère est dessus (%s)" % _repere())
	var apres := [personnage.obtenir_niveau(), personnage.vers_dictionnaire()["experience"]]
	_verifier(apres == avant, "posé déjà mort, il ne donne ni niveau ni expérience (%s puis %s)" % [avant, apres])
	var corps := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e is Node3D and e.has_method("est_vivant") and not e.est_vivant() and _a_plat(e.global_position, _repere()) < 3.0)
	_verifier(corps.size() == 1, "un seul (%d)" % corps.size())
	if corps.is_empty():
		return
	var sol: Variant = PlaceDeCombat.terrain(current_scene, corps[0].global_position + Vector3.UP * 3.0)
	_verifier(corps[0].global_position.y < 3.0 and sol != null, "au sol, pas sur un toit (%s)" % corps[0].global_position.snappedf(0.1))
	var equarrisseur: Node = root.find_child("Equarrisseur", true, false)
	_verifier(await _jusqu_a(func() -> bool: return equarrisseur.os_a_prendre(corps[0]), 3.0), "ses os sont dans son butin")
	_verifier(not equarrisseur.a_depecer(corps[0]) and not corps[0].has_node("SigneDepecage") and corps[0].has_node("SigneButin"),
		"il ne se dépèce pas : le losange du butin, aucun autre signe (%s)" % equarrisseur.pourquoi_pas(corps[0]))
	_poser(corps[0].global_position + Vector3(1.2, 0.0, 0.0))
	await _secondes(0.5)
	_verifier(root.find_child("ButinJoueur", true, false).fouiller(corps[0]), "il se fouille")
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "mur", 5.0), "ses os ramassés : l'étape est faite (%s)" % _etape())
	_verifier(sac.compter("os_long") == 4 and not corps[0].has_node("SigneButin"), "quatre os longs dans le sac (%d), plus de losange" % sac.compter("os_long"))
	# Une partie d'avant, arrêtée au milieu de l'étape, des os déjà dans le sac : rien ne bloque.
	var deja := _lignes.size()
	await _aller_a("2", "os_des_morts")
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "mur", 8.0), "revenu à l'étape avec des os dans le sac : elle est faite (%s)" % _etape())
	_verifier(_lignes.slice(deja).any(func(l: String) -> bool: return "étape os_des_morts : déjà (des os dans le sac)" in l), "le journal le dit")


func _betes() -> Array:
	return get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.get("donnees") is Dictionary and str(e.donnees.get("id", "")) == "elephant_guerre" and e.est_vivant())


func _la_bete() -> void:
	print("\n-- quête 7, elephant : disparue, elle revient --")
	await _aller_a("7", "elephant")
	for bete: Node in _betes():
		bete.free()
	_poser(Vector3(160.0, 0.0, 40.0))
	_verifier(await _jusqu_a(func() -> bool: return _betes().size() == 1, 15.0), "aucune bête : elle est de nouveau à son poste (%d)" % _betes().size())
	if _betes().is_empty():
		return
	await _secondes(1.0)
	_verifier(_a_plat(_repere(), _betes()[0].global_position) < 6.0, "le repère est sur elle")
	_betes()[0].subir_degats(100000000)
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "nuage", 5.0), "abattue : l'étape est faite (%s)" % _etape())


func _le_bois_et_la_pierre() -> void:
	print("\n-- quêtes 10 et 12 : du bois et de la pierre, à pied --")
	_poser(PORTE)
	var carte: Node = Navigation.pour(_heros())
	_verifier(await _jusqu_a(func() -> bool: return carte.est_prete(), 40.0), "la carte des chemins est prête")
	for quoi: Array in [[Arbres.ARBRE, "arbres"], [Arbres.ROCHER, "rochers"]]:
		var pres := current_scene.find_children(str(quoi[0]) + "*", "StaticBody3D", true, false).filter(func(n: Node3D) -> bool:
			return Arbres.est_debout(n) and Arbres.est_dessine(n) and _a_plat(n.global_position, PORTE) < 150.0)
		pres.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _a_plat(a.global_position, PORTE) < _a_plat(b.global_position, PORTE))
		var atteints := pres.slice(0, 40).filter(func(n: Node3D) -> bool:
			var vers := (PORTE - n.global_position).slide(Vector3.UP).normalized()
			return carte.mene_a(_heros().global_position, carte.point_praticable(n.global_position + vers * (Arbres.rayon_tronc(n) + 1.0))))
		_verifier(atteints.size() >= 5, "%s : %d à moins de 150 m de la grande porte, %d atteints à pied parmi les plus proches, le premier à %d m" % [quoi[1],
			pres.size(), atteints.size(), roundi(_a_plat(atteints[0].global_position, PORTE)) if not atteints.is_empty() else -1])


func _gardien() -> Node:
	return get_first_node_in_group("oeuf_de_la_carte")


func _prendre_l_oeuf(objectif: String) -> void:
	_poser(Vector3(55.0, 0.0, -90.0))
	_verifier(await _jusqu_a(func() -> bool: return is_instance_valid(_gardien().oeuf), 10.0), "l'œuf est au lac")
	var la: Vector3 = _gardien().oeuf.global_position
	_verifier(_a_plat(la, _repere()) < 2.5 and "lac" in str(_d().etape_en_cours()["journal"]), "l'objectif et le repère y mènent (« %s », %s)" % [_d().etape_en_cours()["journal"], la])
	var sol: Variant = PlaceDeCombat.terrain(current_scene, la + Vector3.UP * 5.0)
	_verifier(sol != null and absf(float(sol) - la.y) < 1.0 and float(sol) > PlaceDeCombat.NIVEAU_EAU, "il est au sec, au sol (%s)" % sol)
	_gardien()._prendre()
	await _secondes(1.0)
	_verifier(_etape() == objectif and _a_plat(_repere(), _gardien()._feu_le_plus_proche().global_position) < 2.5, "pris : le repère est au feu (« %s »)" % _d().etape_en_cours()["journal"])
	_poser(_gardien()._feu_le_plus_proche().global_position + Vector3(2.0, 0.0, 2.0))
	_gardien()._poser_devant(_gardien()._feu_le_plus_proche())


func _l_oeuf() -> void:
	print("\n-- quête 15, oeuf : oublié au lac --")
	root.get_node("Joueur").dragon = {}
	await _aller_a("15", "oeuf")
	await _prendre_l_oeuf("oeuf")
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "sorcier", 30.0), "devant le feu, il éclot : l'étape est faite (%s)" % _etape())


func _le_sorcier() -> void:
	print("\n-- quête 15, sorcier : il revient sur la route --")
	_poser(Vector3(-8.0, 0.0, 85.0))
	await _secondes(2.0)
	_verifier(_etape() == "sorcier", "il faut le voir : elle attend")
	var debut := Time.get_ticks_msec()
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "tour", 60.0), "il est passé, vu : l'étape est faite (%s, %d s)" % [_etape(), (Time.get_ticks_msec() - debut) / 1000])
	var lieu: Node3D = load("res://scripts/lieux/lieu_vivant.gd").trouver(self, "sorcier")
	_verifier(not lieu._ouvert and lieu.etape in ["ferme", "absent"], "et sa porte s'est refermée (%s)" % lieu.etape)


func _le_dragon() -> void:
	print("\n-- quête 16, dragon : ni œuf ni dragon --")
	root.get_node("Joueur").dragon = {}
	if is_instance_valid(_gardien().oeuf):  # celui de la 15, devant le feu
		_gardien().oeuf.free()
	await _secondes(1.0)
	await _aller_a("16", "dragon")
	await _prendre_l_oeuf("dragon")
	await _secondes(1.5)
	_verifier("chauffe" in str(_d().etape_en_cours()["journal"]), "il couve : « %s »" % _d().etape_en_cours()["journal"])
	root.get_node("Joueur").dragon["reste_s"] = 0.0
	await _secondes(1.5)
	_verifier("grandit" in str(_d().etape_en_cours()["journal"]), "il est petit : « %s »" % _d().etape_en_cours()["journal"])
	root.get_node("Joueur").dragon["reste_s"] = 0.0
	await _secondes(3.0)
	_verifier("Monte" in str(_d().etape_en_cours()["journal"]) and _etape() == "dragon", "grand : « %s »" % _d().etape_en_cours()["journal"])
	var dragon: Node3D = _gardien().dragon
	_poser(Vector3(20.0, 0.0, 60.0))
	await _secondes(6.0)
	for essai in 20:  # il se tient à quelques mètres : on va à lui, comme un joueur
		_poser(dragon.global_position + Vector3(0.0, 0.0, 1.5))
		await _secondes(0.4)
		if dragon.clic_droit():
			break
	_verifier(await _jusqu_a(func() -> bool: return _etape() == "portail", 5.0), "en selle : l'étape est faite (%s, %s)" % [_etape(), "monté" if dragon.en_selle else dragon.raison_du_refus()])
