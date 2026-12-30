extends SceneTree
## =============================================================================
## test_critique_et_hate.gd — Le coup critique et la hâte, dans de vrais combats
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_critique_et_hate.gd
## Système « caracteristiques », que le test allume. Le héros reçoit son critique et
## sa hâte par Caracteristiques.ajouter(), comme le ferait un talent.

const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const EffetObjet := preload("res://scripts/effet_objet.gd")
const Fournisseur := preload("res://scripts/fournisseur_donnees_personnage_joueur.gd")
const PV := 10000000
const TIRAGES := 4000

var _nb := 0
var _echecs := 0
var _recus: Array = []  # [sort, voulu, pris, critique]
var _heros: Personnage
var _joueur: CharacterBody3D
var _combat: Node
var _cible: Node3D
var _recharge := 0.0  # celle du dernier sort, juste après son départ


## Garde les lignes du journal au lieu de les écrire.
class JournalEssai extends Node:
	var lignes := PackedStringArray()

	func info(categorie: String, message: String) -> void:
		lignes.append("[%s] %s" % [categorie, message])

	func temps() -> float:
		return 0.0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	seed(7)
	root.get_node("Joueur").coup_donne.connect(
		func(_c: Node3D, sort: String, voulu: int, pris: int, _evite: String, critique: bool) -> void:
			_recus.append([sort, voulu, pris, critique]))
	change_scene_to_file("res://scenes/essai.tscn")
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10:
			break
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_heros = root.get_node("Joueur").personnage
	_joueur = get_first_node_in_group("joueur")
	_combat = _joueur.get_node("CombatJoueur")
	_joueur.set_physics_process(false)
	_joueur.global_position = Vector3(-60.0, 1.0, 40.0)
	_cible = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.est_vivant() and str(e.get("id_pnj")).begins_with("squelette_"))[0]
	_cible.global_position = _joueur.global_position + _joueur.devant() * 1.6
	_cible.personnage.definir_pv_max(PV)
	_cible.personnage.definir_pv(PV)
	await physics_frame
	await _tester_eteint()
	Catalogue.forcer_systeme("caracteristiques", true)
	_tester_les_limites()
	_tester_les_tirages()
	_tester_les_durees()
	await _tester_en_combat()
	await _tester_l_arme_seule()
	_tester_la_mana()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _donner(critique: float, hate: float) -> void:
	_heros.caracteristiques.ajouter("essai", {}, {"critique": critique, "hate": hate})


## Le sort tel que le héros le lance, avant sa hâte et son critique.
func _fiche(id: String) -> Dictionary:
	return root.get_node("Joueur").capacite(id)


func _tester_eteint() -> void:
	Catalogue.forcer_systeme("mana_a_niveau", false)  # les prix ont leur test
	Catalogue.forcer_systeme("caracteristiques", false)
	_donner(1.0, 1.0)
	var fiche := _fiche("coup_puissant")
	_verifier(_heros.hate() == 0.0 and _heros.presser(fiche) == fiche
		and range(200).all(func(_i: int) -> bool: return not _heros.reussit_un_critique()), "éteint : ni hâte ni critique")
	var degats := await _lancer_et_attendre("coup_puissant")
	_verifier(degats[1] == _attendu("coup_puissant") and not degats[3]
		and absf(_recharge - fiche["delai_recharge"]) < 0.05, "éteint : le coup et la recharge d'avant (%s, %.2f s)" % [degats, _recharge])
	_donner(0.0, 0.0)


func _tester_les_limites() -> void:
	_donner(5.0, 5.0)
	_verifier(_heros.caracteristique("critique") == 0.35 and _heros.hate() == 0.25, "35 % de critique et 25 % de hâte au plus")


func _tester_les_tirages() -> void:
	for part: float in [0.0, 0.1, 0.35]:
		_donner(part, 0.0)
		var reussis := range(TIRAGES).filter(func(_i: int) -> bool: return _heros.reussit_un_critique()).size()
		_verifier(absf(float(reussis) / TIRAGES - part) < 0.025, "%d %% de critique : %d sur %d" % [roundi(part * 100.0), reussis, TIRAGES])
	_recus.clear()
	_donner(0.35, 0.0)
	var debug := root.get_node("Debug")
	var vrai: Node = debug.module("log")
	var journal := JournalEssai.new()
	debug._modules["log"] = journal
	debug.annoncer_coup("essai")
	var renvoyes := range(200).map(func(_i: int) -> int: return CoupDonne.porter(_cible, 100))
	_verifier(renvoyes.count(100) + renvoyes.count(200) == 200 and renvoyes.count(200) > 40
		and range(200).all(func(i: int) -> bool: return _recus[i][1] == renvoyes[i] and _recus[i][2] == renvoyes[i] and _recus[i][3] == (renvoyes[i] == 200)),
		"un critique fait double dégât : %d sur 200, annoncés comme tels" % renvoyes.count(200))
	debug._modules["log"] = vrai
	_verifier(journal.lignes.size() == renvoyes.count(200) and journal.lignes[0].begins_with("[combat] critique : essai, 200 sur "),
		"au journal : « %s »" % journal.lignes[0])
	journal.free()
	_tester_le_journal_de_combat()
	_tester_une_bombe()
	_verifier(range(200).all(func(_i: int) -> bool: return CoupDonne.porter(_cible, 100, false) == 100), "une brûlure n'est jamais critique")


# Le vrai module, sans fichier : il garde ses lignes.
func _tester_le_journal_de_combat() -> void:
	var module: Node = load("res://scripts/debug_combat.gd").new()
	var horloge := JournalEssai.new()
	root.add_child(module)
	module._journal = horloge
	module._suivre_le_joueur()
	module._brancher(_cible, _cible.personnage)
	_recus.clear()
	for i in 60:
		CoupDonne.porter(_cible, 100)
	var lignes: Array = module._attente
	var critiques := lignes.filter(func(l: Dictionary) -> bool: return l.get("critique", false))
	_verifier(lignes.size() == 60 and not critiques.is_empty() and critiques.size() < 60 and range(60).all(func(i: int) -> bool:
		return lignes[i]["brut"] == _recus[i][1] and lignes[i].has("critique") == _recus[i][3]),
		"journal de combat : %d critiques sur 60 lignes" % critiques.size())
	_verifier(critiques.all(func(l: Dictionary) -> bool: return " 200 critique, pris 200, vie " in module._en_clair(l)),
		"en clair : « %s »" % (module._en_clair(critiques[0]) if not critiques.is_empty() else ""))
	module.free()
	horloge.free()


# Ce que la bombe renvoie va au journal : la force du coup, critique compris.
func _tester_une_bombe() -> void:
	var bombe: Dictionary = Catalogue.obtenir_objet("bombe_feu")["lancer"]
	var forces: Array = []
	var pareils := true
	for i in 20:
		_recus.clear()
		var touches := EffetObjet.appliquer(current_scene, bombe, 100, _cible.global_position + Vector3.UP, _joueur.global_position)
		pareils = pareils and not touches.is_empty() and touches.map(func(t: Array) -> int: return t[1]) == _recus.map(func(r: Array) -> int: return r[1])
		forces.append_array(touches.map(func(t: Array) -> int: return t[1]))
	_verifier(pareils and forces.has(100) and forces.has(200) and forces.count(100) + forces.count(200) == forces.size(),
		"une bombe peut faire un critique, et son journal le dit : %d sur %d" % [forces.count(200), forces.size()])


func _tester_les_durees() -> void:
	_donner(0.0, 0.25)
	var coup := _fiche("coup_puissant")
	var presse := _heros.presser(coup)
	_verifier(is_equal_approx(presse["delai_recharge"], coup["delai_recharge"] / 1.25) and is_equal_approx(presse["duree_action"], coup["duree_action"] / 1.25)
		and is_equal_approx(presse["allure"], 1.25) and presse["degats"] == coup["degats"] and presse["cout_mana"] == coup["cout_mana"],
		"25 %% de hâte : recharge de %.2f à %.2f s, le geste avec ; ni les dégâts ni la mana" % [coup["delai_recharge"], presse["delai_recharge"]])
	_verifier(_fiche("coup_puissant") == coup, "la fiche du catalogue ne bouge pas")
	for id: String in ["dash", "blocage"]:
		_verifier(_heros.presser(_fiche(id)) == _fiche(id), "%s : inchangé" % id)
	var lues := [2.0, 1.1, 1.0, 0.6].map(func(s: float) -> float: return snappedf(_heros.presser({"incantation_s": s})["incantation_s"], 0.01))
	_verifier(lues == [1.6, 1.0, 1.0, 0.6], "une incantation ne descend pas sous 1 s : %s" % [lues])
	_verifier(_heros.presser({}).is_empty(), "une capacité inconnue reste vide")
	var sorts := Fournisseur.new(root.get_node("Joueur")).obtenir_sorts()
	var lu := sorts.filter(func(s: Dictionary) -> bool: return s.get("id") == "coup_puissant")
	_verifier(not lu.is_empty() and is_equal_approx(lu[0]["temps_recharge"], presse["delai_recharge"]), "la barre de sorts montre la même recharge")


func _attendu(id: String) -> int:
	var fiche := _fiche(id)
	return _heros.degats_de(int(fiche["degats"]), _combat.bonus_degats, _heros.caracteristique_de(fiche))


# Lance [param id] et rend le premier coup reçu qui porte ce nom, [] sinon.
func _lancer_et_attendre(id: String) -> Array:
	_joueur.get_node("Ciblage").choisir(_cible)
	_heros.restaurer_tout()
	_combat._recharges.clear()
	while _combat.en_action():
		await physics_frame
	_cible.personnage.definir_pv(PV)
	_recus.clear()
	if not _combat.lancer(id):
		return []
	while _combat.incante():  # la recharge part avec le sort
		await physics_frame
	_recharge = _combat.recharge_restante(id)
	for i in 300:
		await physics_frame
		for recu: Array in _recus:
			if recu[0] == id:
				return recu
	return []


func _tester_en_combat() -> void:
	_donner(0.35, 0.25)
	for id: String in ["coup_puissant", "lancer_poignards", "boule_de_feu", "foudre"]:
		var fiche := _fiche(id)
		var attendu := _attendu(id)
		var normal := false
		var critique := false
		var juste := true
		for essai in 40:
			var recu := await _lancer_et_attendre(id)
			juste = juste and not recu.is_empty() and recu[1] == (attendu * 2 if recu[3] else attendu)
			if not juste:
				print("        ", recu, " pour ", attendu)
				break
			normal = normal or not recu[3]
			critique = critique or recu[3]
			if normal and critique:
				break
		_verifier(juste and normal and critique, "%s : %d, ou %d critique" % [id, attendu, attendu * 2])
		_verifier(absf(_recharge - fiche["delai_recharge"] / 1.25) < 0.05, "%s : la recharge suit la hâte (%.2f s)" % [id, _recharge])
	# Le temps d'incantation, mesuré.
	var fiche := _fiche("foudre")
	_combat._recharges.clear()
	while _combat.en_action():
		await physics_frame
	_heros.restaurer_tout()
	var parti: bool = _combat.lancer("foudre")
	var images := 0
	while _combat.incante() and images < 600:
		await physics_frame
		images += 1
	_verifier(parti and absf(images / 60.0 - _heros.presser(fiche)["incantation_s"]) < 0.1,
		"foudre : %.2f s d'incantation au lieu de %.2f" % [images / 60.0, fiche["incantation_s"]])


func _tester_l_arme_seule() -> void:
	var comptes: Array = []
	for hate: float in [0.0, 0.25]:
		_donner(0.0, hate)
		while _combat.en_action():
			await physics_frame
		_cible.personnage.definir_pv(PV)
		_joueur.get_node("Ciblage").choisir(_cible)
		var seule: Node = _combat.get_children().filter(func(n: Node) -> bool: return n.get("engagee") != null)[0]
		seule.engagee = true
		seule._attente = 0.0
		_recus.clear()
		for i in 1200:
			await physics_frame
		seule.engagee = false
		comptes.append(_recus.filter(func(r: Array) -> bool: return r[0] == "auto_attaque").size())
	_verifier(comptes[0] > 10 and absf(float(comptes[1]) / comptes[0] - 1.25) < 0.08, "l'arme seule, en 20 s : %d coups, %d avec 25 %% de hâte" % comptes)


func _tester_la_mana() -> void:
	var remontee: Node = _joueur.get_node("Regeneration")
	var vitesses: Array = []
	for hate: float in [0.0, 0.2]:
		_donner(0.0, hate)
		vitesses.append(remontee._vitesse_mana("_en_combat"))
	_verifier(is_equal_approx(vitesses[1], vitesses[0] * 1.2), "la mana remonte d'autant plus vite : %.1f puis %.1f par seconde" % vitesses)
