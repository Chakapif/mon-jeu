extends SceneTree
## =============================================================================
## test_commandes_sorts.gd — /ulti et /sorts, sur la carte d'essai
## =============================================================================
##   godot --headless --path . -s res://scripts/test_commandes_sorts.gd

const BancTalents := preload("res://scripts/banc_talents.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const AideCommandes := preload("res://scripts/aide_commandes.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	var scene := await _ouvrir("essai")
	BancTalents.savoir(root.get_node("Joueur"))
	for i in 3:
		await process_frame  # l'écran montre sa barre à l'image d'après
	var combat: Node = scene.get_node("Player/CombatJoueur")
	var hud: Node = scene.get_node("Hud")
	var ultimes := Catalogue.lister_capacites().filter(func(c: Dictionary) -> bool: return c.get("ultime", false))
	_verifier(not ultimes.is_empty(), "il y a des coups ultimes : %s" % [ultimes.map(func(c: Dictionary) -> String: return c["id"])])
	var barre: Array = root.get_node("Joueur").personnage.sorts.obtenir_barre()
	for nom: String in ["ulti", "sorts"]:
		combat._recharges = {ultimes[0]["id"]: 90.0, barre[0]: 7.0, "blocage": 4.0}
		combat._signaler_recharge(barre[0])
		_verifier(hud.emplacements_sorts[0].sort_actuel["temps_recharge_restant"] > 6.0, "la case 1 attend")
		var dit := Commandes.executer("/" + nom)
		_verifier(combat._recharges.values().all(func(s: float) -> bool: return s == 0.0), "/%s : plus aucune attente, ultime compris %s" % [nom, combat._recharges])
		_verifier(hud.emplacements_sorts[0].sort_actuel["temps_recharge_restant"] == 0.0, "la case 1 est prête à l'écran")
		_verifier(dit == "Tes sorts sont tous prêts, coups ultimes compris.", "« %s »" % dit)
		_verifier(AideCommandes.marche_ici(nom) and AideCommandes.expliquer("/" + nom) == ""
			and "/%s : tous tes sorts" % nom in AideCommandes.repondre(PackedStringArray(["personnage"])), "/%s est dans /aide personnage" % nom)
	_verifier(Commandes.executer("/ulti") == "Tes sorts sont tous prêts, coups ultimes compris.", "rien n'attendait : la même phrase")
	await _ulti_du_soldat(scene)
	scene.free()
	scene = await _ouvrir("jeanzantest")
	_verifier("remplir la jauge" in Commandes.description("ulti") and not scene.has_node("CommandesSorts"), "Jeanzantest garde son /ulti")
	scene.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


## La façon prise, /ulti rend aussi l'avion, les grenades et le chargeur ; sans elle, rien.
func _ulti_du_soldat(scene: Node) -> void:
	var facons: Node = scene.get_node_or_null("FaconsDeJouer")
	var soldat: Node = facons.get_node_or_null("SoldatDuFutur") if facons != null else null
	_verifier(soldat != null and soldat.avion != null, "le soldat et son avion sont là")
	if soldat == null or soldat.avion == null:
		return
	var lignes: Array[String] = []
	var ecoute := func(ligne: String) -> void: lignes.append(ligne)
	root.get_node("Debug").ligne_notee.connect(ecoute)
	soldat.avion.attente = 60.0
	soldat.grenades = 0
	soldat.balles = 0
	var dit := Commandes.executer("/ulti")
	_verifier(dit == "Tes sorts sont tous prêts, coups ultimes compris.", "façon non prise, l'avion n'est pas nommé : « %s »" % dit)
	_verifier(soldat.avion.attente == 60.0, "façon non prise, l'attente de l'avion reste (%.0f s)" % soldat.avion.attente)
	_verifier(facons.prendre("soldat") == "", "le soldat est pris")
	for i in 5:
		await process_frame
	soldat.avion.attente = 60.0
	soldat.grenades = 0
	soldat._avant_grenade = 10.0
	soldat.balles = 3
	soldat.recharge = 1.5
	dit = Commandes.executer("/ulti")
	_verifier(dit == "Tes sorts sont tous prêts, coups ultimes compris, et l'avion aussi.", "la réponse nomme l'avion : « %s »" % dit)
	_verifier(soldat.avion.attente == 0.0, "l'avion est prêt (%.1f s)" % soldat.avion.attente)
	_verifier(soldat.grenades == int(soldat.reglages["grenade"]["nombre"]) and soldat._avant_grenade == 0.0, "les grenades sont toutes là (%d)" % soldat.grenades)
	_verifier(soldat.balles == int(soldat.reglages["fusil"]["balles"]) and soldat.recharge == 0.0, "le chargeur est plein (%d)" % soldat.balles)
	_verifier(not soldat.avion.refus().begins_with("L'avion revient"), "l'avion peut venir tout de suite : « %s »" % soldat.avion.refus())
	_verifier(lignes.any(func(l: String) -> bool: return "attentes remises à zéro" in l and "avion, grenades, chargeur" in l), "le journal nomme l'avion, les grenades et le chargeur")
	_verifier(lignes.any(func(l: String) -> bool: return "/ulti : avion, grenades, chargeur" in l), "le soldat note ce qu'il a remis")
	dit = Commandes.executer("/ulti")
	_verifier(dit == "Tes sorts sont tous prêts, coups ultimes compris.", "l'avion n'attendait pas : il n'est pas nommé : « %s »" % dit)
	root.get_node("Debug").ligne_notee.disconnect(ecoute)
	facons.rendre("fin du test")


func _ouvrir(carte: String) -> Node:
	root.get_node("Joueur").reinitialiser()
	var scene: Node = load(Cartes.CARTES[carte]["scene"]).instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 5:
		await process_frame
	return scene
