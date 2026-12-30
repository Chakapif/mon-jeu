extends SceneTree
## =============================================================================
## test_historique_mobs.gd — Une fiche par ennemi, avec toute son histoire
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_historique_mobs.gd
## Voir debug_historique.gd.

const Cartes := preload("res://scripts/cartes.gd")

## Compte les liaisons que Godot refuse de faire deux fois.
class Doubles extends Logger:
	var vues := 0

	func _log_error(_fonction: String, _fichier: String, _ligne: int, code: String, raison: String,
			_notifier: bool, _sorte: int, _piles: Array[ScriptBacktrace]) -> void:
		vues += int("already connected" in code + raison)


var _nb := 0
var _echecs := 0
var _debug: Node
var _journal: Node
var _fiches: Node
var _joueur: CharacterBody3D
var _ici: Vector3
var _eteints: Array = []  # apparus réglage éteint : sans fiche


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_debug = root.get_node("Debug")
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	_debug._modules["log"] = _journal
	for nom in ["historique", "ennemis", "deplacements"]:
		var module: Node = load("res://scripts/debug_%s.gd" % nom).new()
		root.add_child(module)
		_debug._modules[nom] = module
	_fiches = _debug._modules["historique"]
	await _ouvrir("jeu")
	await _tester_un_combat()
	await _tester_la_bulle()
	await _tester_un_retour()
	await _ouvrir("essai")
	_tester_la_fermeture("jeu")
	await _tester_un_combat()
	await _tester_un_tir()
	await _tester_les_boss()
	await _tester_le_plafond()
	await _tester_eteint()
	await _mesurer()
	change_scene_to_file("res://scenes/accueil.tscn")
	await _attendre(0.5)
	_tester_la_fermeture("essai")
	var fichiers: Array = [_journal._chemin_fichier, _fiches.chemin, _debug._modules["deplacements"].chemin]
	for nom in ["deplacements", "ennemis", "historique", "log"]:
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


func _ouvrir(carte: String) -> void:
	print("\n-- Carte : %s --" % carte)
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10:
			break
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = current_scene.get_node("Player")
	_joueur.set_physics_process(false)
	_ici = _joueur.global_position
	await _attendre(0.5)


func _attendre(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		await physics_frame


func _attendre_que(condition: Callable, secondes := 10.0) -> bool:
	for i in roundi(secondes * 60.0):
		if condition.call():
			return true
		await physics_frame
	return false


func _faire_venir(id: String, ecart: Vector3, origine := "") -> CharacterBody3D:
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = id
	ennemi.set_meta("poste_bulle", true)
	if origine != "":
		ennemi.set_meta("origine", origine)
	current_scene.add_child(ennemi)
	ennemi.global_position = _joueur.global_position + ecart
	ennemi.poste = ennemi.global_position
	return ennemi


## Les fiches écrites, dans l'ordre.
func _ecrites() -> Array:
	if _fiches.chemin == "":
		return []
	return Array(FileAccess.get_file_as_string(_fiches.chemin).split("\n", false)).map(
		func(l: String) -> Dictionary: return JSON.parse_string(l))


func _de(id: String) -> Array:
	return _ecrites().filter(func(f: Dictionary) -> bool: return f["id"] == id)


func _quoi(etapes: Array) -> Array:
	return etapes.map(func(e: Dictionary) -> String: return e["quoi"])


func _derniere(ennemi: Node) -> Dictionary:
	var fiche = _fiches._fiche(ennemi)
	if fiche == null:
		return {}
	var liste: Array = fiche.donnees["histoire"] if fiche.dernieres.is_empty() else fiche.dernieres
	return liste[-1] if not liste.is_empty() else {}


# Il arrive, touche, manque, est paré, encaisse, meurt, est fouillé, disparaît.
func _tester_un_combat() -> void:
	var personnage: Personnage = root.get_node("Joueur").personnage
	personnage.restaurer_tout()
	var combat: Node = _joueur.get_node("CombatJoueur")
	var ennemi := _faire_venir("squelette_guerrier", Vector3(4.0, 0.0, 0.0), "vague 7")
	await _attendre(0.1)
	var id: String = _debug.id_de(ennemi)
	var vie: int = ennemi.pv_max  # chaque carte a la sienne
	var a_attaque := func(resultat: String) -> bool:
		var e := _derniere(ennemi)
		return e.get("quoi") == "attaque" and e["joueur"] == resultat
	var pv: int = personnage.obtenir_pv()
	_verifier(await _attendre_que(a_attaque.bind("touché")), "il touche le joueur")
	_verifier(_derniere(ennemi).get("degats") == pv - personnage.obtenir_pv(),
		"dégâts reçus : %s" % [_derniere(ennemi).get("degats")])
	await _attendre_que(func() -> bool: return ennemi._impact_dans > 0.0)
	_joueur.global_position += Vector3(-8.0, 0.0, 0.0)
	_verifier(await _attendre_que(a_attaque.bind("manqué"), 3.0), "le joueur s'écarte : manqué")
	_joueur.global_position = _ici
	combat._blocage = {"id": "", "animation": ""}
	combat._bouclier = 60.0
	_verifier(await _attendre_que(a_attaque.bind("paré")), "bouclier levé : paré")
	combat._bouclier = 0.0
	ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	combat._en_cours = Catalogue.obtenir_capacite("coup_rapide")
	combat._frapper(ennemi)
	var touche := _derniere(ennemi)
	_verifier(touche["quoi"] == "touché" and touche["par"] == "coup_rapide" and touche.get("etourdi") == true
		and touche["vie"] == ennemi.personnage.obtenir_pv() and touche["degats"] == ennemi.pv_max - touche["vie"],
		"touché : %s" % [touche])
	ennemi.personnage.definir_pv(1)
	combat._frapper(ennemi)
	combat._en_cours = {}
	ennemi.butin = {"id": "potion_vie", "rarete": "commun", "quantite": 2}
	_verifier(_de(id).is_empty(), "tant que le corps est là, rien n'est écrit")
	_joueur.global_position = ennemi.global_position
	current_scene.get_node("ButinJoueur").fouiller(ennemi)
	var lieu: Array = _fiches._quand_et_ou(ennemi.global_position)["ou"]
	ennemi.reparent(root)  # comme le corps d'un boss que l'évènement laisse là
	await process_frame
	_verifier(_de(id).is_empty(), "changé de parent : il est toujours là")
	ennemi.free()
	_joueur.global_position = _ici
	await process_frame
	var vues := _de(id)
	_verifier(vues.size() == 1, "une fiche et une seule pour %s" % id)
	if vues.is_empty():
		return
	var fiche: Dictionary = vues[0]
	print("        ", JSON.stringify(fiche))
	_verifier(fiche["sorte"] == "squelette_guerrier" and fiche["origine"] == "vague 7"
		and fiche["carte"] == root.get_node("Sauvegarde").carte and fiche["vie"] == vie
		and fiche["partie"] in _journal._chemin_fichier, "sorte, origine, carte, vie, partie")
	var etapes: Array = _quoi(fiche["histoire"])
	_verifier(etapes[0] == "repère le joueur" and etapes[-1] == "fouillé" and etapes[-2] == "touché",
		"dans l'ordre : %s" % [etapes])
	_verifier(fiche["histoire"].all(func(e: Dictionary) -> bool:
		return e["ou"].size() == 3 and e["heure"].length() == 8 and e["temps"] >= fiche["apparu"]["temps"]),
		"chaque étape a son heure et sa position")
	# Le lieu est au décimètre ; le fichier garde quatorze chiffres d'un 1,4 qui en a plus.
	var au_lieu: bool = range(3).all(func(i: int) -> bool: return absf(fiche["mort"]["ou"][i] - lieu[i]) < 0.001)
	_verifier(fiche["mort"]["par"] == "coup_rapide" and au_lieu, "mort : %s, corps en %s" % [fiche["mort"], lieu])
	_verifier(fiche["butin"] == {"objet": "potion_vie", "quantite": 2.0, "pris_par": "joueur"}
		and fiche["fin"] == "disparu, fouillé", "%s ; %s" % [fiche["butin"], fiche["fin"]])

	var laisse := _faire_venir("squelette_hache", Vector3(4.0, 0.0, 0.0))
	laisse.process_mode = Node.PROCESS_MODE_DISABLED
	await _attendre(0.1)
	id = _debug.id_de(laisse)
	laisse.subir_degats(1000)
	laisse.butin = {"id": "epee", "rarete": "rare", "quantite": 1}
	laisse.free()
	await process_frame
	fiche = _de(id)[0]
	_verifier(fiche["butin"] == {"objet": "epee:rare", "quantite": 1.0, "pris_par": null}
		and fiche["fin"] == "disparu, sans être fouillé", "%s ; %s" % [fiche["butin"], fiche["fin"]])


# Sorti de la bulle et revenu : la même fiche. Mort et réapparu : une autre.
func _tester_la_bulle() -> void:
	var bulle := get_first_node_in_group("postes_ennemis")
	var poste = bulle._postes.filter(func(p) -> bool: return p.vivant and p.noeud == null)[0]
	bulle._creer(poste)
	await _attendre(0.1)
	var premier: String = _debug.id_de(poste.noeud)
	bulle._retirer(poste)
	_verifier(_de(premier).is_empty(), "sorti de la bulle : il peut revenir, rien n'est écrit")
	bulle._creer(poste)
	await _attendre(0.1)
	poste.noeud.subir_degats(1000000)
	poste.noeud.free()
	await process_frame
	var vues := _de(premier)
	_verifier(vues.size() == 1 and _quoi(vues[0]["histoire"]) == ["retiré, loin du joueur", "revient", "touché"],
		"une seule fiche pour %s : %s" % [premier, [] if vues.is_empty() else _quoi(vues[0]["histoire"])])
	poste.retour_dans = 0.0
	bulle._attendre_le_retour(poste, 0.0, poste.transforme.origin + Vector3(1000.0, 0.0, 0.0))
	bulle._creer(poste)
	await _attendre(0.1)
	poste.noeud.process_mode = Node.PROCESS_MODE_DISABLED
	_verifier(_debug.id_de(poste.noeud) != premier and _fiches._fiche(poste.noeud) != null,
		"réapparu : une nouvelle fiche, %s" % _debug.id_de(poste.noeud))


# Sorti de la carte puis remis, sans être recréé : ses liaisons ne se font pas deux fois.
func _tester_un_retour() -> void:
	var oreille := Doubles.new()
	var ennemi := _faire_venir("squelette_guerrier", Vector3(4.0, 0.0, 0.0))
	await _attendre(0.2)
	OS.add_logger(oreille)
	current_scene.remove_child(ennemi)
	await _attendre(0.2)
	current_scene.add_child(ennemi)
	await _attendre(0.2)
	OS.remove_logger(oreille)
	_verifier(oreille.vues == 0, "un ennemi remis sur la carte : aucune liaison faite deux fois (%d)" % oreille.vues)
	_verifier(ennemi.etat_change.get_connections().filter(
		func(l: Dictionary) -> bool: return l["callable"].get_object() == _fiches).size() == 1, "et sa fiche le suit une seule fois")
	ennemi.free()


## La carte s'est fermée : tous ceux qui y sont apparus ont leur fiche, une fois.
func _tester_la_fermeture(carte: String) -> void:
	var apparus := {}
	for ligne in FileAccess.get_file_as_string(_journal._chemin_fichier).split("\n", false):
		if "[ennemi] apparu : " in ligne:
			apparus[ligne.get_slice("apparu : ", 1).get_slice(",", 0)] = true
	var de_la_carte := _ecrites().filter(func(f: Dictionary) -> bool: return f["carte"] == carte)
	var comptes := {}
	for fiche: Dictionary in _ecrites():
		comptes[fiche["id"]] = comptes.get(fiche["id"], 0) + 1
	for id in _eteints:
		apparus.erase(id)
	_verifier(comptes.values().all(func(n: int) -> bool: return n == 1), "aucune fiche en double")
	var manquent := apparus.keys().filter(func(id: String) -> bool: return not comptes.has(id) and not _fiches._fiches.has(id))
	_verifier(manquent.is_empty(), "chaque ennemi apparu a la sienne (%d) %s" % [apparus.size(), manquent])
	var en_vie := de_la_carte.filter(func(f: Dictionary) -> bool: return f["fin"] == "en vie à la fermeture")
	_verifier(not en_vie.is_empty() and en_vie.all(func(f: Dictionary) -> bool: return f["mort"] == null),
		"carte « %s » fermée : %d étaient en vie" % [carte, en_vie.size()])


# Le carreau touche plus tard que le geste : c'est lui qui dit le résultat.
func _tester_un_tir() -> void:
	root.get_node("Joueur").personnage.restaurer_tout()
	var ennemi := _faire_venir("squelette_arbaletrier", Vector3(5.0, 0.0, 0.0))
	await _attendre(0.1)
	var tir := func(resultat: String) -> bool:
		var e := _derniere(ennemi)
		return e.get("nom") == "tir" and e["joueur"] == resultat
	_verifier(await _attendre_que(tir.bind("touché"), 15.0), "un tir qui touche : %s" % [_derniere(ennemi)])
	await _attendre_que(func() -> bool: return not get_nodes_in_group("projectiles_ennemis").is_empty())
	_joueur.global_position += Vector3(0.0, 0.0, 12.0)
	_verifier(await _attendre_que(tir.bind("manqué"), 5.0), "un tir esquivé : %s" % [_derniere(ennemi)])
	_joueur.global_position = _ici
	ennemi.free()


# Le feu frappe à chaque image : une étape, pas trente.
func _tester_les_flammes(dragon: Node) -> void:
	var personnage: Personnage = root.get_node("Joueur").personnage
	personnage.restaurer_tout()
	var etapes := func() -> int:
		var fiche = _fiches._fiche(dragon.cible)
		return fiche.donnees["histoire"].size() + fiche.dernieres.size()
	var avant: int = etapes.call()
	for i in 30:
		dragon.annoncer_attaque("flammes")
		if i % 2 == 0:
			personnage.definir_pv(personnage.obtenir_pv() - 1)
		else:
			_debug.noter_parade()
		await physics_frame
	var feu := _derniere(dragon.cible)
	_verifier(etapes.call() == avant + 1 and feu.get("coups") == 30 and feu.get("degats") == 15
		and feu["joueur"] == "touché", "trente images dans les flammes, une étape : %s" % [feu])
	await _attendre(0.5)
	dragon.annoncer_attaque("flammes")
	_verifier(etapes.call() == avant + 2 and not _derniere(dragon.cible).has("coups"), "une demi-seconde après : une autre attaque")


func _tester_les_boss() -> void:
	# Ils attendent en coulisses : leur fiche s'ouvre quand ils entrent.
	var boss: Node3D = get_first_node_in_group("boss")
	_verifier(_fiches._fiche(boss) == null, "Cethiel en coulisses : pas de fiche")
	_debug.noter_entree(boss, "évènement")
	boss._noter_attaque("souffle", true)
	_verifier(str(_derniere(boss).get("quoi")).begins_with("souffle, joueur touché"), "%s" % [_derniere(boss)])
	var dragon: Node = get_first_node_in_group("dragon_combat")
	_debug.noter_entree(dragon.cible, "évènement")
	dragon._raconter_l_annonce("pique")
	_verifier(_derniere(dragon.cible).get("quoi") == "annonce : pique", "%s : %s" % [
		_debug.id_de(dragon.cible), _derniere(dragon.cible)])
	await _tester_les_flammes(dragon)
	var iles: Node3D = load("res://scenes/essais/iles_volantes.tscn").instantiate()
	iles.au_chargement = true
	current_scene.add_child(iles)
	await _attendre_que(func() -> bool: return iles.presentes)
	var gardiens: Node3D = iles.get_node("Gardiens")
	gardiens.veiller(true)
	gardiens.commencer(0, iles.to_global(iles.centre(0)))
	await _attendre_que(func() -> bool: return gardiens.gardien != null and gardiens.gardien.actif)
	var gardien: Node3D = gardiens.gardien
	await _attendre(0.1)
	_joueur.global_position = _ici
	gardien.coup_donne.emit()
	_verifier(_derniere(gardien).get("joueur") == "manqué", "%s : %s" % [_debug.id_de(gardien), _derniere(gardien)])
	var id: String = _debug.id_de(gardien)
	gardiens.veiller(false)
	iles.queue_free()
	await _attendre(0.1)
	_verifier(_de(id).size() == 1 and _de(id)[0]["mort"]["par"] == "la fin de l'évènement", "%s parti avec ses îles" % id)


func _tester_le_plafond() -> void:
	var ennemi := _faire_venir("squelette_hache", Vector3(30.0, 0.0, 0.0))
	ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	await _attendre(0.1)
	var debut := Time.get_ticks_usec()
	for i in 1000:
		_debug.raconter(ennemi, "essai", {"n": i})
	print("        une étape : %.1f µs" % ((Time.get_ticks_usec() - debut) / 1000.0))
	var id: String = _debug.id_de(ennemi)
	ennemi.subir_degats(1000)
	ennemi.free()
	await process_frame
	var fiche: Dictionary = _de(id)[0]
	var histoire: Array = fiche["histoire"]
	_verifier(histoire.size() == 200 and fiche["etapes_coupees"] == 801, "200 étapes au plus, %d coupées" % fiche["etapes_coupees"])
	_verifier(histoire[0]["n"] == 0 and histoire[19]["n"] == 19 and histoire[20]["n"] == 821
		and histoire[-1]["quoi"] == "touché", "les 20 premières et les dernières")


func _tester_eteint() -> void:
	var reglages: Dictionary = Catalogue._reglages
	reglages["historique_ennemis"] = 0.0
	var ennemi := _faire_venir("squelette_hache", Vector3(30.0, 0.0, 0.0))
	ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	await _attendre(0.1)
	ennemi.subir_degats(5)
	_verifier(_fiches._fiche(ennemi) == null, "réglage à 0 : pas de fiche")
	_eteints.append(_debug.id_de(ennemi))
	ennemi.free()
	reglages["historique_ennemis"] = 1.0


# Une vague de 20 au contact, pendant 20 s de jeu.
func _mesurer() -> void:
	var personnage: Personnage = root.get_node("Joueur").personnage
	personnage.invulnerable = true
	var ennemis: Array = []
	for i in 20:
		ennemis.append(_faire_venir("squelette_hache", Vector3(6.0, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 20.0), "vague 1"))
	await _attendre(0.1)
	var compter := func() -> int:
		var n := 0
		for ennemi in ennemis:
			var fiche = _fiches._fiche(ennemi)
			n += fiche.donnees["histoire"].size() + fiche.dernieres.size() + fiche.donnees["etapes_coupees"]
		return n
	var avant: int = compter.call()
	await _attendre(20.0)
	var etapes: int = compter.call() - avant
	var octets := FileAccess.get_file_as_string(_fiches.chemin).length()
	var duree := 0
	for ennemi in ennemis:
		var id: String = _debug.id_de(ennemi)
		ennemi.subir_degats(1000)
		ennemi.free()
		var debut := Time.get_ticks_usec()
		_fiches._apres_la_sortie(id)  # sans attendre la fin de l'image, pour mesurer
		duree += Time.get_ticks_usec() - debut
	print("        20 ennemis, 20 s : %.1f étapes par seconde ; écriture d'une fiche : %.2f ms ; %.1f Ko par fiche" % [
		etapes / 20.0, duree / 20.0 / 1000.0,
		(FileAccess.get_file_as_string(_fiches.chemin).length() - octets) / 20.0 / 1024.0])
	_verifier(etapes > 20, "ils se battent : %d étapes" % etapes)
	personnage.invulnerable = false
