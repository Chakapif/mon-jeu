extends SceneTree
## =============================================================================
## test_journal_complet.gd — Combats de boss, mort expliquée, réglages, erreurs, place
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_journal_complet.gd
## Voir debug_boss.gd, debug_evenements.gd, debug_combat.gd et debug_log.gd. Les coups et
## les sorts eux-mêmes : test_journal_combat.gd et test_journal_sorts.gd.

const Cartes := preload("res://scripts/cartes.gd")
const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const DOSSIER := "user://essai_journaux"

var _nb := 0
var _echecs := 0
var _debug: Node
var _journal: Node
var _joueur: CharacterBody3D
var _heros: Personnage
var _lues := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_debug = root.get_node("Debug")
	_heros = root.get_node("Joueur").personnage
	_tester_la_place()
	_journal = _nouveau_journal(DOSSIER, 0)
	_debug._modules["log"] = _journal
	for nom in ["combat", "sorts", "boss", "evenements", "ennemis"]:
		var chemin := "res://scripts/debug_%s.gd" % nom
		if not ResourceLoader.exists(chemin):
			_verifier(false, "le module %s existe" % nom)
			continue
		var module: Node = load(chemin).new()
		root.add_child(module)
		_debug._modules[nom] = module
	await _ouvrir()
	await _tester_les_erreurs()
	await _tester_les_etats()
	await _tester_quetes_et_cartes()
	await _tester_un_boss()
	await _tester_le_dragon()
	await _tester_un_gardien()
	await _tester_l_abandon()
	await _tester_la_mort()
	await _tester_les_attaques_annoncees()
	await _tester_le_combat_final()
	_mesurer()
	for nom in ["ennemis", "evenements", "boss", "sorts", "combat", "log"]:
		if _debug.module(nom) != null:
			_debug._modules[nom].free()
			_debug._modules.erase(nom)
	_vider(DOSSIER)
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _attendre(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		await physics_frame
	await process_frame


func _nouveau_journal(dossier: String, gardes: int, par_fichier := 10485760) -> Node:
	var journal: Node = load("res://scripts/debug_log.gd").new()
	journal.nb_logs_a_conserver = gardes
	journal.taille_max_octets_par_fichier = par_fichier
	journal.verbosite = "minimal"
	journal.intervalle_instantane = 0.1
	if "dossier" in journal:
		journal.dossier = dossier
	root.add_child(journal)
	return journal


func _vider(dossier: String) -> void:
	for nom in DirAccess.get_files_at(dossier):
		DirAccess.remove_absolute(dossier + "/" + nom)
	DirAccess.remove_absolute(dossier)


## Les lignes de ces catégories écrites depuis le dernier appel, sans l'heure.
func _nouvelles(debuts: Array) -> Array:
	var toutes := FileAccess.get_file_as_string(_journal._chemin_fichier).split("\n", false)
	var neuves := Array(toutes.slice(_lues)).map(func(l: String) -> String:
		return l.split("] ", true, 2)[-1])
	_lues = toutes.size()
	return neuves.filter(func(l: String) -> bool:
		return debuts.any(func(d: String) -> bool: return d in l))


func _ouvrir() -> void:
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
	_joueur.set_physics_process(false)
	_joueur.get_node("Regeneration").set_physics_process(false)
	await _attendre(0.6)


func _revivre() -> void:
	while not _heros.est_vivant() or _joueur.get_node("RetourAuSpawn").en_cours():
		await physics_frame
	_joueur.set_physics_process(false)
	_heros.restaurer_tout()
	await _attendre(0.5)


# --- La place sur le disque -----------------------------------------------------------

func _tester_la_place() -> void:
	print("\n-- La place des journaux --")
	var ailleurs := DOSSIER + "_place"
	DirAccess.make_dir_recursive_absolute(ailleurs)
	_verifier(Catalogue.reglage("journaux_max_mo") >= 100.0, "la limite est dans les données : %d Mo" % Catalogue.reglage("journaux_max_mo"))
	# Trois vieilles parties d'un peu moins d'un Mo ; la deuxième en deux fichiers.
	var morceau := "x".repeat(200000)
	for nom: String in ["partie_20260101_100000.log", "combat_20260101_100000.jsonl", "partie_20260102_100000.log",
			"partie_20260102_100000_2.log", "mobs_20260102_100000.jsonl", "partie_20260103_100000.log",
			"deplacements_20260103_100000.csv", "notes.txt"]:
		var fichier := FileAccess.open(ailleurs + "/" + nom, FileAccess.WRITE)
		for i in 2:
			fichier.store_string(morceau)
	var avant: float = Catalogue.reglage("journaux_max_mo")
	Catalogue._reglages["journaux_max_mo"] = 1.5
	var journal := _nouveau_journal(ailleurs, -1, 400000)
	var restent := Array(DirAccess.get_files_at(ailleurs))
	_verifier(not restent.any(func(n: String) -> bool: return "20260101" in n), "la plus ancienne partie s'efface, avec tous ses fichiers : %s" % [restent])
	_verifier("notes.txt" in restent and "partie_20260103_100000.log" in restent
		and "deplacements_20260103_100000.csv" in restent, "la plus récente reste entière, et ce qui n'est pas un journal aussi")
	_verifier(restent.filter(func(n: String) -> bool: return "20260102" in n).size() in [0, 3], "jamais une partie à moitié")
	var premier: String = journal._chemin_fichier
	journal._basculer_fichier()
	_verifier(journal._chemin_fichier == premier.get_basename() + "_2.log", "la suite d'une longue partie garde sa date : %s"
		% journal._chemin_fichier.get_file())
	Catalogue._reglages["journaux_max_mo"] = 0.1
	journal._basculer_fichier()
	_verifier(FileAccess.file_exists(premier) and journal._chemin_fichier.ends_with("_3.log"),
		"même sans place, la partie en cours n'est jamais effacée")
	var debut := FileAccess.get_file_as_string(premier)
	var suite := FileAccess.get_file_as_string(journal._chemin_fichier)
	_verifier("anciennes parties effacées" in debut and "20260101_100000 (0.8 Mo)" in debut and "20260102_100000" in debut
		and not "20260103" in debut and "20260103_100000" in suite, "ce qui est effacé est écrit, au moment où ça l'est")
	Catalogue._reglages["journaux_max_mo"] = avant
	journal.free()
	_vider(ailleurs)


# --- Les erreurs ------------------------------------------------------------------------

func _tester_les_erreurs() -> void:
	print("\n-- Les erreurs du jeu --")
	_nouvelles([])
	for i in 30:
		push_error("essai du journal")
	push_warning("essai d'avertissement")
	var fin := Time.get_ticks_msec() + 400  # le journal suit l'horloge, pas --fixed-fps
	while Time.get_ticks_msec() < fin:
		await process_frame
	var lignes := _nouvelles(["[MOTEUR]"]).filter(func(l: String) -> bool: return "essai d" in l)
	_verifier(lignes.size() == 2, "trente fois la même erreur : une ligne ; et l'avertissement %s" % [lignes])
	_verifier(lignes.size() == 2 and "[ERREUR]" in lignes[0] and "×30" in lignes[0]
		and "test_journal_complet.gd" in lignes[0] and "[ATTENTION]" in lignes[1], "avec l'endroit du script et le nombre")


# --- Ce qui change ------------------------------------------------------------------------

func _tester_les_etats() -> void:
	print("\n-- Pause et réglages --")
	_nouvelles([])
	paused = true
	await _attendre(0.5)
	paused = false
	await _attendre(0.5)
	_joueur.get_node("StatsVitales").invincible = true
	await _attendre(0.5)
	_joueur.get_node("StatsVitales").invincible = false
	await _attendre(0.5)
	root.scaling_3d_scale = 0.75
	await _attendre(0.5)
	root.scaling_3d_scale = 1.0
	await _attendre(0.5)
	var lignes := _nouvelles(["[etat]"]).map(func(l: String) -> String: return l.get_slice("[etat] ", 1))
	_verifier(lignes == ["pause : oui (avant : non)", "pause : non (avant : oui)",
		"invincible : oui (avant : non)", "invincible : non (avant : oui)",
		"échelle 3D : 0.75 (avant : 1.00)", "échelle 3D : 1.00 (avant : 0.75)"], "une ligne par changement %s" % [lignes])


func _tester_quetes_et_cartes() -> void:
	print("\n-- Quêtes et cartes --")
	var donnees := root.get_node("Joueur")
	var quete: Dictionary = Catalogue.lister_quetes().filter(func(q: Dictionary) -> bool:
		return q["objectif"]["type"] == "tuer" and donnees.quetes.situation(q["id"]) == "a_donner")[0]
	_nouvelles([])
	donnees.quetes.accepter(quete["id"])
	while donnees.quetes.situation(quete["id"]) == "en_cours":
		donnees.quetes.avancer(quete["id"])
	var lignes := _nouvelles(["[quete]"])
	_verifier(lignes.size() == 1 and lignes[0].ends_with("à rendre : " + quete["titre"]), "objectif atteint %s" % [lignes])
	donnees.quetes.abandonner(quete["id"])
	# Le système est réservé à Jeanzantest : ici, la carte est posée directement.
	var carte: String = Catalogue.lister_ameliorations()[0]["id"]
	donnees.ameliorations.charger_dictionnaire({"acquises": {carte: 1}})
	donnees.ameliorations.reinitialiser()
	lignes = _nouvelles(["[amelioration]"])
	_verifier(lignes.size() == 2 and lignes[0].ends_with("carte prise : %s, 1 en tout" % carte)
		and lignes[1].ends_with("toutes les cartes sont perdues (1)"), "carte prise, puis perdue %s" % [lignes])


# --- Les boss --------------------------------------------------------------------------------

func _tester_un_boss() -> void:
	print("\n-- Un combat de boss, du début à la fin --")
	var boss: Node3D = get_first_node_in_group("boss")
	boss.process_mode = Node.PROCESS_MODE_INHERIT
	boss.set_physics_process(false)
	var id: String = _debug.id_de(boss)
	_heros.restaurer_tout()
	_nouvelles([])
	_debug.annoncer_coup("foudre")
	boss.subir_degats(10)
	await _attendre(2.0)
	for i in 2:
		_debug.annoncer_attaque(boss, "souffle")
		_joueur.get_node("CombatJoueur").stats.blesser(20)
		await _attendre(0.5)
	_debug.annoncer_soin(_heros, "potion_vie")
	_heros.modifier_pv(5)
	await _attendre(0.1)
	boss.retenir_mort = false
	_debug.annoncer_coup("foudre")
	boss.subir_degats(boss.personnage.obtenir_pv())
	await _attendre(0.6)
	var lignes := _nouvelles(["[boss]"])
	_verifier(lignes.size() == 2 and "[boss] début : %s, vie " % id in lignes[0] and "joueur niveau" in lignes[0]
		and ", arme " in lignes[0], "début %s" % [lignes.slice(0, 1)])
	_verifier(lignes.size() == 2 and "[boss] fin : %s, vaincu en 3 s ; infligé %d en 2 coups ; reçu 40 en 2 coups ; 0 parés" % [
		id, boss.pv_max] in lignes[1] and "; 1 potions ; vie du joueur" in lignes[1], "fin %s" % [lignes.slice(1)])


func _tester_le_dragon() -> void:
	print("\n-- Le dragon volant --")
	var dragon: Node = get_first_node_in_group("dragon_combat")
	var id: String = _debug.id_de(dragon.cible)
	_nouvelles([])
	for i in 3:
		dragon.geste_commence.emit("morsure")
		await _attendre(0.5)
	var lignes := _nouvelles(["[boss]"])
	_verifier(lignes.size() == 1 and "début : %s, vie " % id in lignes[0], "trois gestes, un seul début %s" % [lignes])
	_debug.module("boss")._finir(id, "quitté")
	await _attendre(0.5)
	_nouvelles([])


func _tester_un_gardien() -> void:
	print("\n-- Un gardien d'île --")
	var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/gardiens_iles.json"))
	var sorte: String = reglages["monstres"].keys()[0]
	var gardien: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	gardien.set_script(load("res://scripts/gardien.gd"))
	gardien.id_pnj = sorte
	gardien.reglage = reglages["monstres"][sorte]
	gardien.gains = reglages["butin"]
	gardien.centre_ile = _joueur.global_position + Vector3(200.0, 0.0, 0.0)
	current_scene.add_child(gardien)
	await _attendre(0.5)
	_verifier(_nouvelles(["[boss]"]).is_empty(), "pendant son arrivée, rien")
	gardien.actif = true
	await _attendre(0.5)
	_debug.annoncer_coup("foudre")
	gardien.subir_degats(1000000)
	await _attendre(0.6)
	var lignes := _nouvelles(["[boss]"])
	_verifier(lignes.size() == 2 and "début : " + sorte in lignes[0] and ", vaincu en " in lignes[1], "%s" % [lignes])
	gardien.queue_free()


func _faire_venir_un_boss() -> Node3D:
	var boss: Node3D = load("res://scenes/boss.tscn").instantiate()
	current_scene.add_child(boss)
	boss.global_position = _joueur.global_position + Vector3(60.0, 0.0, 0.0)
	boss.set_physics_process(false)
	await _attendre(0.3)
	return boss


func _tester_l_abandon() -> void:
	print("\n-- Il fuit, ou le boss est renvoyé --")
	var boss := await _faire_venir_un_boss()
	_nouvelles([])
	boss.subir_degats(10)
	await _attendre(1.0)
	boss.oublier_joueur()
	await _attendre(0.6)
	var lignes := _nouvelles(["[boss] fin"])
	_verifier(lignes.size() == 1 and ", abandonné en 1 s" in lignes[0], "abandonné %s" % [lignes])
	boss.subir_degats(10)
	await _attendre(0.5)
	boss.queue_free()
	await _attendre(0.6)
	lignes = _nouvelles(["[boss] fin"])
	_verifier(lignes.size() == 1 and ", quitté en " in lignes[0], "retiré de la carte %s" % [lignes])


func _tester_la_mort() -> void:
	print("\n-- La mort, expliquée --")
	var boss := await _faire_venir_un_boss()
	var id: String = _debug.id_de(boss)
	_heros.restaurer_tout()
	boss.subir_degats(10)
	await _attendre(0.3)
	_nouvelles([])
	_debug.module("combat")._derniers.clear()  # l'heure du journal est la vraie, plus lente que ce test
	_debug.annoncer_attaque("squelette_hache#999", "coup")
	_joueur.get_node("CombatJoueur").stats.blesser(30)
	await _attendre(1.0)
	var reste := _heros.obtenir_pv()
	_debug.annoncer_attaque(boss, "charge")
	_joueur.get_node("CombatJoueur").tuer(true)
	await _attendre(0.6)
	var lignes := _nouvelles(["[combat] tué par", "[boss] fin"])
	_verifier(lignes.size() == 2 and "tué par %s, charge : %d points ; en (" % [id, reste] in lignes[0]
		and "en 10 s : %d points, %s charge %d, squelette_hache#999 coup 30" % [reste + 30, id, reste] in lignes[0],
		"ce qui l'a tué, et les coups d'avant %s" % [lignes.slice(0, 1)])
	_verifier(lignes.size() == 2 and "fin : %s, perdu en " % id in lignes[1], "et le combat est perdu %s" % [lignes.slice(1)])
	await _revivre()
	boss.queue_free()
	await _attendre(0.3)


func _tester_les_attaques_annoncees() -> void:
	print("\n-- Une attaque annoncée par Debug.noter_attaque --")
	if not _debug.has_method("noter_attaque"):
		_verifier(false, "Debug.noter_attaque existe")
		return
	var boss := await _faire_venir_un_boss()
	var id: String = _debug.id_de(boss)
	var vues: Array = []
	var ecouter := func(ligne: Dictionary) -> void:
		if ligne["quoi"] == "attaque" and ligne["de"] == id:
			vues.append("%s %s" % [ligne["avec"], ligne["etat"]])
	var suivi := Ecoute.new()
	suivi.rappel = ecouter
	var vrai: Node = _debug._modules["boss"]
	_debug._modules["boss"] = suivi
	_debug.noter_attaque(boss, "serres", 1.0)
	_debug.noter_attaque(boss, "rafale", 1.0)
	await _attendre(0.3)
	_debug.annoncer_attaque(boss, "serres")
	_joueur.get_node("CombatJoueur").stats.blesser(5)
	await _attendre(1.2)
	_debug.module("combat").tout_ecrire()
	_debug._modules["boss"] = vrai
	suivi.free()
	_verifier(vues == ["serres lancée", "rafale lancée", "serres touchée", "rafale évitée"], "deux à la fois %s" % [vues])
	boss.queue_free()


class Ecoute extends Node:
	var rappel: Callable

	func compter(ligne: Dictionary) -> void:
		rappel.call(ligne)

	func suivre(_ennemi: Node) -> void:
		pass


func _tester_le_combat_final() -> void:
	print("\n-- Le combat final --")
	var final: Node = get_first_node_in_group("boss_final")
	if final != null:
		final.free()
		await _attendre(0.5)
	final = CombatFinal.new()
	final.mannequins = true  # les vraies plateformes ont leurs propres tests
	current_scene.add_child(final)
	await _attendre(0.5)
	_heros.restaurer_tout()
	_nouvelles([])
	final.entrer()
	final.sorcier.set_physics_process(false)
	await _attendre(2.0)
	final.sorcier.subir_degats(9999999)
	await _attendre(1.0)
	final._aller_a_la_plateforme()
	await _attendre(1.0)
	final.plateforme.mannequin.subir_degats(9999999)
	await _attendre(0.6)
	var lignes := _nouvelles(["[boss]"])
	_verifier(lignes.size() == 5 and "début : combat final ; joueur niveau" in lignes[0]
		and "étape finie : combat final, DUEL, 2 s" in lignes[1] and "étape finie : combat final, BARRIERE, 1 s" in lignes[2]
		and "début : miniboss air ; joueur" in lignes[3] and "fin : miniboss air, vaincu en 1 s" in lignes[4],
		"\n          ".join(["du duel au miniboss"] + lignes))
	Punitions.annoncer("neant", "chute mortelle")
	_joueur.get_node("CombatJoueur").tuer(true)
	await _attendre(0.6)
	lignes = _nouvelles(["[boss] fin", "tué par"])
	_verifier(lignes.size() == 2 and "tué par neant, chute mortelle" in lignes[0]
		and "fin : combat final, perdu en " in lignes[1], "mort dans le Néant %s" % [lignes])
	await _revivre()
	_verifier(_nouvelles(["[boss] début", "[boss] fin"]).is_empty(), "de retour, rien ne recommence")


# --- Le prix ----------------------------------------------------------------------------------------

func _mesurer() -> void:
	for nom in ["boss", "evenements"]:
		var module: Node = _debug.module(nom)
		if module == null:
			continue
		var debut := Time.get_ticks_usec()
		for i in 1000:
			if nom == "boss":
				module._physics_process(1.0)
			else:
				module.regarder()
		print("        module %s : %.1f µs par regard, quatre regards par seconde" % [nom, (Time.get_ticks_usec() - debut) / 1000.0])
