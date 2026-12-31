extends SceneTree
## =============================================================================
## test_donneurs_muets.gd — Après la carte d'essai, les autres cartes gardent leurs quêtes
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_donneurs_muets.gd
## L'histoire fait taire Maëlle sur la carte d'essai. Le même jeu ouvert ensuite sur
## Jeanzantest ou sur la carte de jeu : ce personnage y donne sa quête, avec son « ! ».

const Cartes := preload("res://scripts/cartes.gd")
const DONNEUR := "pnj_villageoise"

var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var quetes: GestionnaireQuetes = root.get_node("Joueur").quetes
	for carte: String in ["jeanzantest", "jeu"]:
		print("-- La carte d'essai, puis %s --" % carte)
		await _ouvrir("essai")
		_verifier(quetes.quete_du_donneur(DONNEUR) == "", "essai : l'histoire la fait taire")
		_lignes.clear()
		await _ouvrir(carte)
		var id := quetes.quete_du_donneur(DONNEUR)
		_verifier(id != "" and quetes.situation(id) == "a_donner", "%s : elle donne sa quête (« %s »)" % [carte, id])
		var pnj := get_nodes_in_group("pnj_amicaux").filter(func(p: Node) -> bool: return p.id_pnj == DONNEUR)
		_verifier(pnj.size() == 1 and pnj[0].marque.text == "!", "%s : le « ! » est au-dessus d'elle" % carte)
		_verifier(_lignes.any(func(l: String) -> bool: return DONNEUR in l and "redonnent leurs quêtes" in l), "%s : une ligne au journal" % carte)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin and current_scene.is_node_ready():
			break
	for i in 30:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
