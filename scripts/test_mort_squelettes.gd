extends SceneTree
## Mort des squelettes en éclats : allumée sur la carte d'essai, éteinte sur la
## carte de jeu.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mort_squelettes.gd

const Effets := preload("res://scripts/effets_os.gd")
const Cartes := preload("res://scripts/cartes.gd")
const SecousseCamera := preload("res://scripts/secousse_camera.gd")


## Ce que Godot écrit en rouge quand un appel différé ne peut pas partir.
class Erreurs extends Logger:
	var vues: Array = []

	func _log_error(_fonction: String, _fichier: String, _ligne: int, code: String, _raison: String,
			_prevenir: bool, _type: int, _piles: Array[ScriptBacktrace]) -> void:
		if "deferred" in code:
			vues.append(code)


var _echecs := 0
var _nb := 0


func _init() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	_nb += 1
	if not vrai:
		_echecs += 1
	print(("OK    " if vrai else "ECHEC ") + quoi)


func _images(n: int) -> void:
	for i in n:
		root.get_node("Joueur").personnage.invulnerable = true
		await physics_frame


func _ouvrir(carte: String) -> Node:
	var monde: Node = load(Cartes.CARTES[carte]["scene"]).instantiate()
	root.add_child(monde)
	current_scene = monde
	await _images(30)
	return monde


## [nombre] squelettes posés devant le joueur, comme ceux des vagues.
func _squelettes(monde: Node, nombre: int) -> Array:
	var joueur := get_first_node_in_group("joueur") as Node3D
	var poses := []
	for i in nombre:
		var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
		ennemi.set("id_pnj", "squelette_guerrier")
		ennemi.position = joueur.global_position + Vector3(-6.0 + (i % 7) * 2.0, 0.0, -6.0 - (i / 7) * 2.0)
		ennemi.set("reapparition", 0.0)
		monde.add_child(ennemi)
		poses.append(ennemi)
	await _images(20)
	return poses


## De combien l'écran tremble, en mètres : par la secousse commune de la carte d'essai
## (secousse_camera.gd), ou par les os eux-mêmes sans elle.
func _secousse(effets: Node) -> float:
	var commune := get_first_node_in_group(SecousseCamera.GROUPE)
	return maxf(effets.secousse, commune.force if commune != null else 0.0)


## Détruit dans l'image où il arrive : sans erreur, et le suivant prépare les morceaux.
func _detruit_aussitot(monde: Node) -> void:
	var joueur := get_first_node_in_group("joueur")
	Effets.pour(joueur).free()
	var erreurs := Erreurs.new()
	OS.add_logger(erreurs)
	var bref: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	bref.set("id_pnj", "squelette_guerrier")
	monde.add_child(bref)
	bref.free()
	await _images(2)
	OS.remove_logger(erreurs)
	_verifier(erreurs.vues.is_empty(), "détruit aussitôt : aucune erreur %s" % [erreurs.vues])
	await _squelettes(monde, 1)
	_verifier(Effets.pour(joueur)._chaud, "le squelette suivant prépare les morceaux")


func _tout() -> void:
	var monde := await _ouvrir("essai")
	var un: Node3D = (await _squelettes(monde, 1))[0]
	var effets := Effets.pour(un)
	_verifier(effets.morceaux_en_vol() == 0, "essai : rien ne vole avant la mort")
	var lieu := un.global_position
	un.subir_degats(100000)
	_verifier(effets.morceaux_en_vol() >= 4, "essai : il vole en morceaux (%d)" % effets.morceaux_en_vol())
	_verifier(not un.modele_racine.visible, "essai : le corps disparaît")
	_verifier(un.global_position.distance_to(lieu) < 0.01, "essai : le point de fouille ne bouge pas")
	if not un.butin.is_empty():
		_verifier(un.get_node("SigneButin").is_visible_in_tree(), "essai : le signe du butin reste visible")
	_verifier(_secousse(effets) > 0.0 and _secousse(effets) <= Effets.SECOUSSE_MORT, "essai : secousse faible (%.3f)" % _secousse(effets))
	await _images(180)
	_verifier(effets.morceaux_en_vol() == 0 and _secousse(effets) == 0.0, "essai : tout retombe et s'efface en 3 s")

	var vingt := await _squelettes(monde, 20)
	var pire := 0
	var secousse := 0.0
	for ennemi in vingt:
		ennemi.subir_degats(100000)
		for i in 6:
			await physics_frame
			pire = maxi(pire, effets.morceaux_en_vol())
			secousse = maxf(secousse, _secousse(effets))
	_verifier(pire > 20 and pire <= Effets.MAX_MORCEAUX, "20 morts en 2 s : %d morceaux au plus" % pire)
	_verifier(secousse <= Effets.SECOUSSE_MORT, "20 morts : la secousse ne s'ajoute pas (%.3f)" % secousse)
	_verifier(get_nodes_in_group(Effets.GROUPE).size() == 1, "un seul nœud d'effets sur la carte")
	for boss in get_nodes_in_group("boss"):
		_verifier(not boss._vole_en_eclats(), "Cethiel garde sa mort")
	await _detruit_aussitot(monde)
	monde.queue_free()
	await _images(5)

	monde = await _ouvrir("jeu")
	un = (await _squelettes(monde, 1))[0]
	un.subir_degats(100000)
	await _images(5)
	_verifier(un.modele_racine.visible and get_nodes_in_group(Effets.GROUPE).is_empty(),
			"carte de jeu : mort comme avant")
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)
