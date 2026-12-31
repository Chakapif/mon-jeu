extends SceneTree
## =============================================================================
## test_siege_vraie_mort.gd — Au siège en deux temps, une mort est une vraie mort
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_siege_vraie_mort.gd
## Tomber pendant une vague du château, puis dans la gorge : chaque fois la partie est perdue,
## le siège recommence à zéro, sans mercenaires, et rien ne reste du voyage. Dans la gorge, la
## nuit ne met pas en garde. N'écrit que dans un fichier à lui, effacé à la fin. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const Siege := preload("res://scripts/siege_deux_temps/siege_deux_temps.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const CHEMIN := "user://test_siege_vraie_mort.json"
const LOIN := Vector3(-90.0, 1.0, -20.0)

var _echecs := 0
var _auto: Node
var _joueur: Node
var _pertes := 0
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _pas(n: int) -> void:
	for i in n:
		await physics_frame


func _noter(ligne: String) -> void:
	if ligne.begins_with("[siège] "):
		_journal.append(ligne.trim_prefix("[siège] "))


func _dit(ligne: String) -> String:
	var texte := Commandes.executer(ligne)
	print("  %s -> %s" % [ligne, texte])
	return texte


func _siege() -> Node:
	return get_first_node_in_group(Siege.GROUPE)


# Une carte prête, et le siège qu'on n'a pas encore vu (après une mort, la carte est refaite).
func _attendre(carte: String, avant: Node) -> Node:
	for i in 60 * 90:
		await physics_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"] \
				and current_scene.is_node_ready() and (carte != "essai" or _siege() != null and _siege() != avant):
			break
	await _pas(60)
	for ennemi in get_nodes_in_group("ennemis"):
		if not ennemi.has_meta("origine"):
			ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	var horloge := get_first_node_in_group("horloge_du_monde")
	if horloge != null:
		horloge.memoire["evenements"]["dragons"]["quand_s"] = 1000000.0
	var corps: Node3D = current_scene.get_node_or_null("Player")
	if carte == "essai" and corps != null:
		corps.global_position = LOIN
		corps.reset_physics_interpolation()
	return _siege() if carte == "essai" else get_first_node_in_group(&"grand_siege")


func _tomber() -> void:
	_joueur.personnage.modifier_pv(-_joueur.personnage.obtenir_pv())


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	root.get_node("Debug").ligne_notee.connect(_noter)
	Horloge.imposee = 1  # sous un outil, l'horloge refuserait l'appel
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.partie_perdue.connect(func() -> void: _pertes += 1)
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	_auto.chemin = CHEMIN
	_auto.demarrer()
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	var siege: Node = await _attendre("essai", null)
	_verifier(siege != null and _auto.tout_perdu(), "sur la carte d'essai, le siège, et la mort fait tout perdre")
	if siege == null:
		quit(1)
		return

	print("\n-- Tomber pendant une vague --")
	_dit("/siege mercenaires")
	_dit("/siege vague 3")
	var horloge := get_first_node_in_group("horloge_du_monde")
	for i in 400:
		if horloge.etat("vagues") == Horloge.LA:
			break
		horloge.avancer(0.5)
	await _pas(10)
	_verifier(siege.vague() == 3 and siege.compagnie.debout().size() == 5, "vague 3, cinq mercenaires debout")
	_verifier(get_first_node_in_group("mort_gratuite") == null, "rien ne rend la mort gratuite")
	_tomber()
	siege = await _attendre("essai", siege)
	_verifier(_pertes == 1, "la partie est perdue, une seule fois")
	_verifier(siege != null and siege.etape() == Siege.ATTENTE and siege.vague() == 0, "le siège recommence à zéro : il attend de nouveau")
	_verifier(siege != null and siege.compagnie.debout().is_empty(), "sans mercenaires : il faudra les payer de nouveau")
	_verifier(_joueur.personnage.est_vivant() and _joueur.personnage.obtenir_niveau() == 1, "un héros neuf, debout")

	print("\n-- Dans la gorge --")
	_dit("/siege mercenaires")
	_verifier(_dit("/siege gorge") == "En route vers la gorge.", "la porte cède, on part")
	var nuit: Node = await _attendre("grand_siege", null)
	_verifier(nuit != null and get_first_node_in_group(&"arrivee_gorge") != null, "on arrive dans la gorge")
	if nuit == null:
		quit(1)
		return
	var phrase: String = nuit.ce_qu_on_joue()
	_verifier(nuit.vraie_mort() and phrase == "Tiens jusqu'à l'aube." and not "meurs" in nuit.etat_porte._phrase.text,
		"une vraie mort, sans mise en garde : « %s »" % phrase.replace("\n", " "))
	nuit._passer(nuit.Acte.ECHELLES)
	nuit._attente_echelle = 100000.0
	await _pas(60)
	_tomber()
	siege = await _attendre("essai", null)
	_verifier(_pertes == 2 and not _auto.en_visite(), "tomber dans la gorge perd la partie, retour sur la carte d'essai")
	_verifier(siege != null and siege.etape() == Siege.ATTENTE and siege.vague() == 0 and siege.compagnie.debout().is_empty(),
		"le siège recommence à zéro")
	_verifier(Siege.emporte_en_route.is_empty() and Siege.vers_la_gorge(siege).is_empty(), "rien ne reste du voyage")

	Horloge.imposee = 0
	_auto.visite = {}
	_auto.actif = false
	for fichier: String in [CHEMIN, CHEMIN + ".precedent"]:
		DirAccess.remove_absolute(fichier)
	print("\n%s (%d échec(s))" % ["TOUT EST BON" if _echecs == 0 else "ÉCHECS", _echecs])
	quit(1 if _echecs > 0 else 0)
