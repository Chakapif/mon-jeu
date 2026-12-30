extends SceneTree
## =============================================================================
## test_commandes_sorts.gd — /ulti et /sorts, sur la carte d'essai
## =============================================================================
##   godot --headless --path . -s res://scripts/test_commandes_sorts.gd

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
	scene.free()
	scene = await _ouvrir("jeanzantest")
	_verifier("remplir la jauge" in Commandes.description("ulti") and not scene.has_node("CommandesSorts"), "Jeanzantest garde son /ulti")
	scene.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> Node:
	root.get_node("Joueur").reinitialiser()
	var scene: Node = load(Cartes.CARTES[carte]["scene"]).instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 5:
		await process_frame
	return scene
