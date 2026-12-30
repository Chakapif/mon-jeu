extends SceneTree
## =============================================================================
## test_valeurs_en_direct.gd — /ennemi et /lumiere : bornes, retour, rien de gardé
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_valeurs_en_direct.gd

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const FICHIER := "user://test_valeurs.json"

var _echecs := 0
var _auto: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_valeurs"):
			DirAccess.remove_absolute("user://" + fichier)


func _ouvrir(carte := "essai") -> void:
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _images(60)


func _valeurs() -> Node:
	return get_first_node_in_group("valeurs_en_direct")


func _choisir(ennemi: Node3D) -> void:
	get_first_node_in_group("ciblage").choisir(ennemi)


func _appeler(id: String) -> Node3D:
	var ennemi: Node3D = get_first_node_in_group("panneau_f1").appeler(id, randf_range(-6.0, 6.0))
	await _images(4)
	return ennemi


func _dire(commande: String) -> String:
	return Commandes.executer(commande)


func _trois(e: Node) -> Array:
	return [e.pv_max, e.personnage.obtenir_pv_max(), snappedf(e.vitesse, 0.001), e.degats, snappedf(e.force, 0.001), snappedf(e.renfort_vie, 0.001)]


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_nettoyer()
	_auto.chemin_carnet = "user://test_valeurs_manches.cfg"
	_auto._automatique = true
	_auto._autre_chemin = FICHIER
	await _ouvrir()
	_verifier(_valeurs() != null, "le système est là")
	await _celui_qu_on_vise()
	await _une_sorte()
	await _les_particuliers()
	_les_refus()
	_la_lumiere()
	await _rien_ne_reste()
	_auto.actif = false
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _celui_qu_on_vise() -> void:
	print("\n-- Celui qu'on a choisi --")
	var un := await _appeler("squelette_guerrier")
	var autre := await _appeler("squelette_guerrier")
	var avant := _trois(un)
	var temoin := _trois(autre)
	get_first_node_in_group("ciblage").perdre()
	_verifier("Lequel" in _dire("/ennemi vie 2"), "personne de choisi : le chat demande lequel")
	_choisir(un)
	un.personnage.definir_pv(roundi(un.pv_max / 2.0))
	var dit := _dire("/ennemi vie 2")
	_verifier(absi(un.pv_max - avant[0] * 2) <= 1 and un.personnage.obtenir_pv_max() == un.pv_max, "%s" % dit)
	_verifier(absf(float(un.personnage.obtenir_pv()) / un.pv_max - 0.5) < 0.02, "blessé, il garde la même part de vie")
	dit = _dire("/ennemi vitesse 0,5")
	_verifier(absf(un.vitesse - avant[2] / 2.0) < 0.01, "%s" % dit)
	var coup: int = un._degats_du_coup()
	dit = _dire("/ennemi x3 degats")
	_verifier(absi(un._degats_du_coup() - coup * 3) <= 3, "%s Un coup : %d, puis %d" % [dit, coup, un._degats_du_coup()])
	_verifier(_trois(autre) == temoin, "son voisin n'a pas changé")
	_verifier("× 2" in _dire("/ennemi"), "/ennemi : %s" % _dire("/ennemi"))
	# Deux fois de suite : toujours à partir de l'origine, jamais de la valeur changée.
	_dire("/ennemi vie 2")
	_dire("/ennemi vie 0.1")
	_verifier(absi(un.pv_max - roundi(avant[0] * 0.1)) <= 1, "vie × 0.1 part de l'origine : %d" % un.pv_max)
	# Son niveau change : la valeur tient.
	var heros: Personnage = root.get_node("Joueur").personnage
	var niveau := heros.obtenir_niveau()
	_dire("/ennemi vie 2")
	heros.definir_niveau(niveau + 5)
	await _images(2)
	_verifier(absi(un.pv_max - autre.pv_max * 2) <= 2, "le héros change de niveau : toujours le double du voisin (%d, %d)" % [un.pv_max, autre.pv_max])
	heros.definir_niveau(niveau)
	await _images(2)
	dit = _dire("/ennemi normal")
	_verifier(_trois(un) == avant, "%s %s, avant %s" % [dit, _trois(un), avant])
	# Ralenti par un sort au moment où on le change.
	const Controles := preload("res://scripts/controles_ennemi.gd")
	var controles := Controles.de(un)
	if controles != null:
		controles._freiner(0.3, 0.5)
		_dire("/ennemi vitesse 2")
		await _images(60)
		_verifier(absf(un.vitesse - avant[2] * 2.0) < 0.01, "changé pendant un ralentissement : %.1f m/s, il ne reste pas lent" % un.vitesse)
		_dire("/ennemi normal")
		_verifier(absf(un.vitesse - avant[2]) < 0.01, "et il retrouve la sienne : %.1f m/s" % un.vitesse)
	else:
		print("        (pas de ralentissement sur cet ennemi)")


func _une_sorte() -> void:
	print("\n-- Toute une sorte --")
	var mage := await _appeler("squelette_mage_feu")
	var avant := _trois(mage)
	var dit := _dire("/ennemi vitesse 2 squelettes")
	_verifier(absf(mage.vitesse - avant[2] * 2.0) < 0.01, "%s" % dit)
	var nouveau := await _appeler("squelette_guerrier")
	_verifier(nouveau.essai["vitesse"] == 2.0, "celui qui arrive après l'est aussi")
	nouveau.renforcer(3.0, 1.5)
	_verifier(absf(nouveau.force - 1.5) < 0.001, "une vague peut encore le renforcer")
	var golem: String = Catalogue.obtenir_pnj("squelette_golem")["nom"]
	_verifier(_valeurs().sortes("golem") == ["squelette_golem"] and _valeurs().sortes(golem) == ["squelette_golem"], "« golem » suffit, son nom affiché (%s) aussi" % golem)
	_verifier(_valeurs().sortes("tous").size() > 10 and "dragon_boss" not in _valeurs().sortes("squelettes"), "« tous », et les squelettes sans Cethiel")
	_verifier(_valeurs().sortes("squelete").size() == _valeurs().sortes("squelettes").size(), "une faute de frappe passe")
	_verifier(_valeurs().sortes("Gaspard").is_empty(), "les marchands ne sont pas des ennemis")
	_verifier("squelette" in _dire("/ennemi vie 2 licornes"), "%s" % _dire("/ennemi vie 2 licornes"))
	_dire("/ennemi normal")
	var apres := await _appeler("squelette_guerrier")
	_verifier(apres.essai["vitesse"] == 1.0 and absf(mage.vitesse - avant[2]) < 0.01, "/ennemi normal : ceux d'ici et ceux qui viendront")
	_verifier(not node_added.is_connected(_valeurs()._sur_arrivee), "et le jeu n'écoute plus les arrivées")


# Chaque ennemi présent sur la carte : ce qu'il dit savoir changer change vraiment et revient.
func _les_particuliers() -> void:
	print("\n-- Chaque sorte présente sur la carte --")
	var vus := {}
	for e: Node in get_nodes_in_group("ennemis"):
		if e.get("id_pnj") == null or vus.has(e.id_pnj) or not e.est_vivant():
			continue
		vus[e.id_pnj] = true
		if not e.has_method("valeurs_d_essai") or e.valeurs_d_essai().is_empty():
			print("        %s : rien ne se change" % e.id_pnj)
			continue
		var avant := _trois(e)
		for valeur: String in e.valeurs_d_essai():
			e.regler_l_essai(valeur, 2.0)
		var pendant := _trois(e)
		var ok: bool = absi(pendant[0] - avant[0] * 2) <= 2 and pendant[0] == pendant[1]
		if "degats" in e.valeurs_d_essai():
			ok = ok and absf(pendant[4] - avant[4] * 2.0) < 0.01
		for valeur: String in e.valeurs_d_essai():
			e.regler_l_essai(valeur, 1.0)
		_verifier(ok and _trois(e) == avant, "%s : %s ; %s -> %s -> %s" % [e.id_pnj, ", ".join(e.valeurs_d_essai()), avant, pendant, _trois(e)])


func _les_refus() -> void:
	print("\n-- Refus --")
	var un: Node3D = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return e.get("id_pnj") == "squelette_guerrier" and e.est_vivant())[0]
	_choisir(un)
	var avant := _trois(un)
	for ligne: String in ["/ennemi vie 99", "/ennemi vie 0", "/ennemi vie -1", "/ennemi vie", "/ennemi vitesse 50", "/ennemi vie nan", "/ennemi vie 1e9",
			"/ennemi position 2", "/ennemi queue_free 1", "/ennemi script 1", "/ennemi butin 5", "/lumiere 0", "/lumiere 50", "/lumiere noir"]:
		var dit := _dire(ligne)
		_verifier(_trois(un) == avant and "C'est fait" not in dit, "%s : %s" % [ligne, dit])


func _la_lumiere() -> void:
	print("\n-- La lumière --")
	var ciel := root.find_world_3d().environment
	var avant := ciel.tonemap_exposure
	var dit := _dire("/lumiere 0.5")
	_verifier(is_equal_approx(ciel.tonemap_exposure, avant * 0.5), "%s" % dit)
	_dire("/lumiere 2")
	_verifier(is_equal_approx(ciel.tonemap_exposure, avant * 2.0), "deux fois de suite : à partir de l'origine")
	dit = _dire("/lumiere 1")
	_verifier(is_equal_approx(ciel.tonemap_exposure, avant), "%s" % dit)


func _rien_ne_reste() -> void:
	print("\n-- Rien n'est gardé --")
	var ciel := root.find_world_3d().environment
	var avant := ciel.tonemap_exposure
	_dire("/ennemi vie 5 tous")
	_dire("/lumiere 0.4")
	_auto.sauver() if _auto.has_method("sauver") else null
	await _ouvrir()
	_verifier(is_equal_approx(ciel.tonemap_exposure, avant) and is_equal_approx(root.find_world_3d().environment.tonemap_exposure, avant), "carte rouverte : la lumière est celle d'avant")
	_verifier(get_nodes_in_group("ennemis").all(func(e: Node) -> bool: return e.get("essai") == null or e.essai["vie"] == 1.0), "les ennemis aussi")
	_verifier(Array(DirAccess.get_files_at("user://")).all(func(f: String) -> bool: return "valeurs_en_direct" not in f), "aucun fichier écrit")
	for carte in ["jeanzantest", "jeu"]:
		await _ouvrir(carte)
		_verifier(_valeurs() == null, "%s : aucun système" % carte)
