extends SceneTree
## =============================================================================
## test_attaque_fixee.gd — /degats 1000 : chaque coup automatique fait 1000
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_attaque_fixee.gd

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")

var _echecs := 0
var _joueur: Node
var _heros: CharacterBody3D
var _coups: Array = []


func _initialize() -> void:
	# Une erreur de script arrête _lancer() sans fermer Godot : sans ceci, il tournerait sans fin.
	create_timer(400.0, true, false, true).timeout.connect(func() -> void:
		print("  [ECHEC] pas fini en 400 s : une erreur de script plus haut ?")
		quit(1))
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _ouvrir(carte: String) -> void:
	var avant := current_scene
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	await _images(30)
	_heros = get_first_node_in_group("joueur")


# Les coups automatiques portés à un mannequin pendant [param images], sans les critiques.
func _frapper(loin: float, images := 420) -> Array:
	var cible: Node3D = current_scene.get_node("Essais/Mannequins").get_child(0)
	_heros.global_position = cible.global_position - _heros.devant() * loin
	_heros.velocity = Vector3.ZERO
	await _images(5)
	_heros.get_node("Ciblage").choisir(cible)
	_heros.get_node("CombatJoueur/CoupAutomatique").engagee = true
	_coups.clear()
	await _images(images)
	_heros.get_node("CombatJoueur/CoupAutomatique").engagee = false
	await _images(60)
	return _coups.duplicate()


func _signe() -> Label:
	return current_scene.get_node_or_null("Hud/Racine/ZoneVitales/SigneAttaqueFixee")


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_joueur = root.get_node("Joueur")
	await _ouvrir("essai")
	_joueur.coup_donne.connect(func(_cible: Node3D, sort: String, voulu: int, _pris: int, _evite: String, critique: bool) -> void:
		if sort == "auto_attaque" and not critique:
			_coups.append(voulu))
	var vraie: int = _joueur.attaque_automatique()

	print("\n-- Sans rien fixer --")
	_verifier("fait %d" % vraie in Commandes.executer("/degats") and _signe() == null, "/degats seul dit la valeur : %d" % vraie)
	var avant: Array = await _frapper(1.8)
	_verifier(not avant.is_empty() and avant.all(func(c: int) -> bool: return c <= vraie), "les coups d'avant : %s" % [avant.slice(0, 4)])

	print("\n-- 1000, à l'épée puis à l'arc --")
	print("  ", Commandes.executer("/degats 1000"))
	_verifier(_joueur.attaque_automatique() == 1000 and _signe() != null and _signe().text == "Attaque fixée : 1000", "fixée, et écrit à l'écran")
	var coups: Array = await _frapper(1.8)
	_verifier(coups.size() >= avant.size() - 1 and coups.size() > 0 and coups.all(func(c: int) -> bool: return c == 1000), "au contact : %d coups de 1000 %s" % [coups.size(), coups.slice(0, 4)])
	var arme: String = _joueur.personnage.equipement.obtenir("arme")
	_joueur.inventaire.ajouter("arc", 1)
	_joueur.equiper("arme", "arc")
	coups = await _frapper(8.0)
	_verifier(not coups.is_empty() and coups.all(func(c: int) -> bool: return c == 1000), "à l'arc : %d flèches de 1000 %s" % [coups.size(), coups.slice(0, 4)])
	if arme != "":
		_joueur.equiper("arme", arme)

	print("\n-- Les bornes --")
	_verifier("10000" in Commandes.executer("/degats 10000") and _joueur.attaque_fixee == 10000, "10000 passe")
	_verifier("le plus possible" in Commandes.executer("/degats 99999999999") and _joueur.attaque_fixee == 10000, "au-delà : 10000, et il le dit")
	for faux: String in ["/degats zut", "/degats -5"]:
		_verifier(Commandes.executer(faux).begins_with("Écris un nombre") and _joueur.attaque_fixee == 10000, "%s : refusé, rien ne change" % faux)

	print("\n-- Rien d'enregistré, la carte rechargée la garde --")
	var partie := JSON.stringify(_joueur.vers_dictionnaire())
	_verifier(not "10000" in partie and not "attaque_fixee" in partie, "la partie n'en sait rien")
	root.get_node("Sauvegarde").rechargement = true
	await _ouvrir("essai")
	root.get_node("Sauvegarde").rechargement = false
	_verifier(_joueur.attaque_fixee == 10000 and _signe() != null, "carte rechargée : toujours là, et toujours écrit")

	print("\n-- Revenir --")
	_verifier("/degats normal" in Commandes.executer("/degats"), "/degats seul propose le retour")
	print("  ", Commandes.executer("/degats normal"))
	await _images(2)
	_verifier(_joueur.attaque_fixee == 0 and _joueur.attaque_automatique() < 10000 and _signe() == null, "normale : %d" % _joueur.attaque_automatique())
	Commandes.executer("/degats 500")
	await _ouvrir("jeanzantest")
	_verifier(_joueur.attaque_fixee == 0, "carte quittée : la suivante a la vraie force")
	Commandes.executer("/degats 1000")
	_verifier(_joueur.attaque_fixee == 0, "Jeanzantest : la commande n'y change rien")
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
