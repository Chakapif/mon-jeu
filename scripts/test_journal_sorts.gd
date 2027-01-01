extends SceneTree
## =============================================================================
## test_journal_sorts.gd — Lancé, prêt, refusé, coupé : chaque sort laisse sa ligne
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_journal_sorts.gd
## Voir debug_sorts.gd. Sur la carte d'essai : elle a les incantations et le coup
## automatique.

const BancTalents := preload("res://scripts/banc_talents.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const BancCombat := preload("res://scripts/banc_combat.gd")

var _nb := 0
var _echecs := 0
var _debug: Node
var _module: Node
var _sorts: Node
var _joueur: CharacterBody3D
var _heros: Personnage
var _combat: Node
var _lues := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_debug = root.get_node("Debug")
	_heros = root.get_node("Joueur").personnage
	var journal: Node = load("res://scripts/debug_log.gd").new()
	journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	journal.verbosite = "minimal"
	root.add_child(journal)
	_debug._modules["log"] = journal
	for nom in ["combat", "sorts", "ennemis"]:
		var module: Node = load("res://scripts/debug_%s.gd" % nom).new()
		root.add_child(module)
		_debug._modules[nom] = module
	_module = _debug._modules["combat"]
	_sorts = _debug._modules["sorts"]
	await _ouvrir()
	await _tester_lance_et_pret()
	await _tester_les_refus()
	await _tester_l_incantation()
	await _tester_les_effets()
	await _tester_le_coup_automatique()
	await _tester_les_boss()
	_mesurer()
	var fichiers: Array = [journal._chemin_fichier, _module.chemin]
	for nom in ["ennemis", "sorts", "combat", "log"]:
		_debug._modules[nom].free()
		_debug._modules.erase(nom)
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _ouvrir() -> void:
	BancCombat.rythme_d_avant(root)  # le nouveau : test_combats_dynamiques.gd
	BancTalents.savoir(root.get_node("Joueur"))
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10:
			break
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste, après une mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = current_scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_joueur.set_physics_process(false)
	await _attendre(0.5)
	var barre := _nouvelles("barre")
	var voulue: Array = _heros.sorts.obtenir_barre().filter(func(id: String) -> bool: return id != "")
	_verifier(barre.size() == 1 and barre[0]["cases"] == voulue, "la barre de départ : %s" % [barre])


func _attendre(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		await physics_frame


func _faire_venir(ecart: Vector3) -> CharacterBody3D:
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	ennemi.set_meta("poste_bulle", true)
	current_scene.add_child(ennemi)
	ennemi.global_position = _joueur.global_position + ecart
	ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	ennemi.personnage.definir_pv_max(100000)
	ennemi.personnage.definir_pv(100000)
	return ennemi


## Les lignes de cette sorte écrites depuis le dernier appel ; les autres sont lues.
func _nouvelles(quoi: String) -> Array:
	_module._ecrire()
	_module._fichier.flush()
	var lignes := Array(FileAccess.get_file_as_string(_module.chemin).split("\n", false)).slice(_lues)
	_lues += lignes.size()
	return lignes.map(func(l: String) -> Dictionary: return JSON.parse_string(l)).filter(
		func(l: Dictionary) -> bool: return l["quoi"] == quoi)


func _est(ligne: Dictionary, voulu: Dictionary) -> bool:
	return voulu.keys().all(func(c: String) -> bool: return ligne.get(c) == voulu[c])


# Au dixième : la recharge se lit image par image.
func _pres(valeur, voulue: float) -> bool:
	return valeur != null and absf(valeur - voulue) < 0.06


func _tester_lance_et_pret() -> void:
	print("\n-- Lancé, puis prêt --")
	_heros.restaurer_tout()
	var fiche := Catalogue.obtenir_capacite("dash")
	var mana := _heros.obtenir_mana()
	_nouvelles("")
	_verifier(_combat.lancer("dash"), "le dash part")
	var lignes := _nouvelles("sort")
	_verifier(lignes.size() == 1 and _est(lignes[0], {"sort": "dash", "case": "dash", "etat": "utilisé", "cible": null,
		"mana_avant": float(mana), "mana": float(mana - int(fiche["cout_mana"])),
		"recharge_s": float(fiche["delai_recharge"])}), "lancé : %s" % [lignes])
	await _attendre(fiche["delai_recharge"] + 0.2)
	lignes = _nouvelles("sort")
	_verifier(lignes.size() == 1 and _est(lignes[0], {"sort": "dash", "etat": "prêt"})
		and _pres(lignes[0]["apres_s"], fiche["delai_recharge"]) and not lignes[0].has("gagne_s"),
		"prêt, après sa recharge : %s" % [lignes])
	_combat.lancer("dash")
	await _attendre(0.5)
	_combat._recharges["dash"] -= 0.5
	await _attendre(0.1)
	lignes = _nouvelles("sort")
	_verifier(lignes.size() == 2 and lignes[1]["etat"] == "raccourci" and _pres(lignes[1]["gagne_s"], 0.5),
		"une recharge raccourcie : %s" % [lignes])
	_combat._recharges["dash"] = 0.0
	await _attendre(0.1)
	lignes = _nouvelles("sort")
	_verifier(lignes.size() == 1 and lignes[0]["etat"] == "prêt" and lignes[0].get("gagne_s", 0.0) > 0.5,
		"une recharge remise à zéro : %s" % [lignes])


func _tester_les_refus() -> void:
	print("\n-- Refusés --")
	await _attendre(1.0)
	_combat.lancer("dash")
	await _attendre(0.6)  # le geste est fini, pas la recharge
	_nouvelles("")
	var reste: float = _combat.recharge_restante("dash")
	for i in 12:
		_combat.lancer("dash")
		await _attendre(0.1)
	await _attendre(1.2)
	var lignes := _nouvelles("refus")
	_verifier(lignes.size() == 1 and _est(lignes[0], {"sort": "dash", "pourquoi": "recharge", "appuis": 12.0})
		and _pres(lignes[0]["reste_s"], reste) and _pres(lignes[0]["pendant_s"], 1.1),
		"douze appuis, une ligne : %s" % [lignes])
	await _attendre(2.0)
	_joueur.get_node("Ciblage").perdre()
	_combat.lancer("coup_puissant")
	var ennemi := _faire_venir(Vector3(30.0, 0.0, 0.0))
	_joueur.get_node("Ciblage").choisir(ennemi)
	_combat.lancer("coup_puissant")
	_joueur.get_node("Ciblage").perdre()
	ennemi.free()
	_heros.definir_mana(3)
	_combat.lancer("lancer_poignards")
	_heros.restaurer_tout()
	await _attendre(1.2)
	lignes = _nouvelles("refus")
	_verifier(lignes.map(func(l: Dictionary) -> String: return l["pourquoi"]) == ["pas de cible", "trop loin", "mana"],
		"pas de cible, trop loin, pas assez de mana : %s" % [lignes])


func _tester_l_incantation() -> void:
	print("\n-- L'incantation --")
	var ennemi := _faire_venir(_joueur.devant() * 8.0)
	for i in 8:  # le décor autour du départ peut le cacher
		ennemi.global_position = _joueur.global_position + (_joueur.devant() * 8.0).rotated(Vector3.UP, i * PI / 4.0)
		await _attendre(0.1)
		if _combat._en_vue(ennemi):
			break
	_joueur.get_node("Ciblage").choisir(ennemi)
	var fiche := Catalogue.obtenir_capacite("foudre")
	_nouvelles("")
	_verifier(_combat.lancer("foudre"), "la foudre se prépare %s" % [_sorts._refus])
	await _attendre(0.5)
	Input.action_press("avancer")
	await _attendre(0.1)
	Input.action_release("avancer")
	var lignes := _nouvelles("incantation")
	_verifier(lignes.size() == 2 and _est(lignes[0], {"sort": "foudre", "etat": "début",
		"duree_s": float(fiche["incantation_s"]), "cible": _debug.id_de(ennemi)})
		and _est(lignes[1], {"etat": "interrompue", "pourquoi": "mouvement"}) and _pres(lignes[1]["apres_s"], 0.5),
		"coupée en bougeant : %s" % [lignes])
	_combat.lancer("foudre")
	await _attendre(0.3)
	Etourdissement.appliquer(_joueur, 0.5)
	await _attendre(0.1)
	lignes = _nouvelles("incantation")
	_verifier(lignes.size() == 2 and _est(lignes[1], {"etat": "interrompue", "pourquoi": "étourdi"}),
		"coupée par un étourdissement : %s" % [lignes])
	await _attendre(1.0)
	_combat.lancer("foudre")
	await _attendre(fiche["incantation_s"] + 0.2)
	_module._ecrire()
	var debut := _lues
	lignes = _nouvelles("incantation")
	_verifier(lignes.size() == 2 and lignes[1]["etat"] == "finie" and _pres(lignes[1]["apres_s"], fiche["incantation_s"]),
		"menée au bout : %s" % [lignes])
	_lues = debut
	lignes = _nouvelles("sort").filter(func(l: Dictionary) -> bool: return l["sort"] == "foudre")
	_verifier(lignes.size() == 1 and lignes[0]["cible"] == _debug.id_de(ennemi)
		and lignes[0]["recharge_s"] == float(fiche["delai_recharge"]), "puis lancée : %s" % [lignes])
	_joueur.get_node("Ciblage").perdre()
	ennemi.free()


func _tester_les_effets() -> void:
	print("\n-- Les effets --")
	await _attendre(1.0)
	_nouvelles("")
	Etourdissement.appliquer(_joueur, 1.0)
	await _attendre(1.3)
	var lignes := _nouvelles("effet")
	_verifier(lignes.size() == 2 and _est(lignes[0], {"a": "joueur", "nom": "étourdi", "etat": "début"})
		and lignes[1]["etat"] == "fin" and _pres(lignes[1]["duree_s"], 1.0), "étourdi une seconde : %s" % [lignes])
	var fiche := Catalogue.obtenir_capacite("blocage")
	_verifier(_combat.lancer("blocage"), "le bouclier se lève")
	await _attendre(fiche["duree_blocage"] + 0.2)
	lignes = _nouvelles("effet")
	_verifier(lignes.size() == 2 and lignes[0]["nom"] == "blocage" and _pres(lignes[1]["duree_s"], fiche["duree_blocage"]),
		"le bouclier levé, puis baissé : %s" % [lignes])
	await _attendre(fiche["delai_recharge"])
	lignes = _nouvelles("sort").filter(func(l: Dictionary) -> bool: return l["sort"] == "blocage")
	_verifier(lignes.size() == 1 and lignes[0]["etat"] == "prêt"
		and _pres(lignes[0]["apres_s"], fiche["duree_blocage"] + fiche["delai_recharge"]),
		"prêt, une fois baissé puis rechargé : %s" % [lignes])
	_debug.noter_effet("joueur", "ralenti", true)
	_debug.noter_effet("joueur", "ralenti", true)
	_debug.noter_effet("joueur", "ralenti", false)
	_verifier(_nouvelles("effet").size() == 2, "un autre effet, annoncé par son script : début et fin")


func _tester_le_coup_automatique() -> void:
	print("\n-- Le coup automatique --")
	var ennemi := _faire_venir(_joueur.devant() * 1.5)
	await _attendre(0.1)
	_nouvelles("")
	_joueur.get_node("Ciblage").attaquer(ennemi)
	await _attendre(2.5)
	_joueur.get_node("Ciblage").perdre()
	var lignes := _nouvelles("sort")
	var lances := lignes.filter(func(l: Dictionary) -> bool: return l["etat"] == "utilisé")
	_verifier(lances.size() == 3 and lances.all(_est.bind({"sort": "auto_attaque", "cible": _debug.id_de(ennemi)})),
		"un coup par seconde : %s" % [lignes])
	ennemi.free()


func _tester_les_boss() -> void:
	print("\n-- Les attaques des boss --")
	var boss: Node3D = get_first_node_in_group("boss")
	var id: String = _debug.id_de(boss)
	boss._joueur = _joueur
	boss.etat = boss.Etat.ATTAQUE
	_nouvelles("")
	for phase in ["RECUL", "SOUFFLE", "PAUSE", "BALANCE", "CHARGE"]:
		boss.phase = boss.Phase[phase]
		await _attendre(0.1)
	boss._tuer_le_joueur()  # remet le boss au calme
	await _attendre(0.1)
	var lignes := _nouvelles("attaque")
	_verifier(lignes.map(func(l: Dictionary) -> String: return l["avec"] + " " + l["etat"]) == [
		"souffle lancée", "souffle évitée", "charge lancée", "charge touchée"]
		and lignes.all(func(l: Dictionary) -> bool: return l["de"] == id), "Cethiel : %s" % [lignes])
	while not _heros.est_vivant() or _joueur.get_node("RetourAuSpawn").en_cours():
		await physics_frame
	_joueur.set_physics_process(false)

	var dragon: Node = get_first_node_in_group("dragon_combat")
	_nouvelles("")
	dragon.geste_commence.emit("morsure")
	dragon._blesser("morsure", {})
	dragon.geste_commence.emit("crachat")
	await _attendre(3.2)
	lignes = _nouvelles("attaque")
	_verifier(lignes.map(func(l: Dictionary) -> String: return l["avec"] + " " + l["etat"]) == [
		"morsure lancée", "morsure touchée", "crachat lancée", "crachat évitée"], "le dragon volant : %s" % [lignes])


func _mesurer() -> void:
	var debut := Time.get_ticks_usec()
	for i in 2000:
		_sorts._physics_process(0.0)
	print("\n        une image, sans rien de neuf : %.1f µs" % ((Time.get_ticks_usec() - debut) / 2000.0))
