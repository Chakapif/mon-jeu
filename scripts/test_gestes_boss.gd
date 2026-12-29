extends SceneTree
## Tests headless de /geste : rien n'est perdu ni sauvegardé pendant un essai.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_gestes_boss.gd
## La sauvegarde écrit dans un fichier à part, jamais dans la partie du joueur.

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const CHEMIN := "user://test_gestes_boss.json"
const POTION := "potion_vie"


class Journal extends Node:
	var lignes: Array = []

	func info(categorie: String, message: String) -> void:
		lignes.append("[%s] %s" % [categorie, message])


var _echecs := 0
var _journal := Journal.new()
var _donnees: Node
var _sauvegarde: Node
var _joueur: CharacterBody3D
var _gestes: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"] and i > 10:
			break
	await _images(60)
	_joueur = current_scene.get_node("Player")
	_gestes = current_scene.get_node_or_null("GestesBoss")


func _nettoyer() -> void:
	for suffixe in ["", ".tmp", ".precedent", ".abri"]:
		if FileAccess.file_exists(CHEMIN + suffixe):
			DirAccess.remove_absolute(CHEMIN + suffixe)


func _position_ecrite() -> Vector3:
	var p: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))["partie"]["position"]
	return Vector3(p["x"], p["y"], p["z"])


func _geste(texte: String) -> String:
	return Commandes.executer("/geste " + texte)


func _lancer() -> void:
	_donnees = root.get_node("Joueur")
	_sauvegarde = root.get_node("Sauvegarde")
	_nettoyer()
	root.add_child(_journal)

	print("\n-- Carte de jeu : éteint --")
	await _ouvrir("jeu")
	_verifier(_gestes == null, "pas de gestes sur la carte de jeu")

	print("\n-- Carte d'essai : la commande --")
	await _ouvrir("essai")
	_sauvegarde.chemin = CHEMIN
	_sauvegarde.actif = true
	_sauvegarde.suivre(_joueur)
	_verifier(_geste("nimporte").begins_with("Usage"), "un nom inconnu : l'usage")
	_verifier("regard" in _gestes.disponibles(), "regard est proposé")
	_verifier("bascule" not in _gestes.disponibles(), "bascule, éteint, ne l'est plus")
	_verifier(_geste("bascule").contains("éteint") and not _gestes.en_cours(), "/geste bascule dit pourquoi, et rien ne part")
	_verifier(_geste("stop") == "Aucun geste en cours.", "stop sans geste en cours")
	_donnees.vague = 3
	_verifier(_geste("regard").contains("/vague stop") and not _gestes.en_cours(), "refusé pendant les vagues")
	_donnees.vague = 0

	root.get_node("Debug")._modules["log"] = _journal
	for nom in _gestes.disponibles():
		await _essayer(nom)
	root.get_node("Debug")._modules.erase("log")
	_journal.free()
	await _fermer_en_plein_essai()
	_sauvegarde.actif = false
	_nettoyer()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _essayer(nom: String) -> void:
	print("\n-- %s : rien n'est perdu --" % nom)
	var personnage: Personnage = _donnees.personnage
	personnage.definir_niveau(5)
	personnage.restaurer_tout()
	personnage.modifier_pv(-7)
	personnage.modifier_mana(-3)
	_donnees.inventaire.ajouter(POTION, 3)
	await _images(2)
	var camera: Camera3D = _joueur.camera_rig.get_node("PitchPivot/SpringArm3D/Camera3D")
	var ciel := camera.environment
	var loin := camera.far
	_joueur.camera_rig.rotation.y = 1.0
	_joueur.cap = 0.5
	# Juste avant le lancement : la régénération continue pendant l'attente.
	var pv := personnage.obtenir_pv()
	var mana := personnage.obtenir_mana()
	var ici := _joueur.global_position
	var avant: Dictionary = _donnees.vers_dictionnaire()
	_verifier(_geste(nom).contains("lancé"), "/geste %s" % nom)
	var depart := _joueur.global_position
	_verifier(_gestes.en_cours() and depart.y > 500.0, "le joueur est en l'air (%.0f m)" % depart.y)
	_verifier(_position_ecrite().distance_to(ici) < 0.1, "la partie est écrite au départ, au sol")
	var ecrite := FileAccess.get_md5(CHEMIN)
	await _images(30)
	# Dans les courants, on est porté sans sol, et déjà plus loin.
	var porte: bool = not _joueur.is_physics_processing()
	var pres := 5.0 if porte else 1.5
	_verifier((porte or _joueur.is_on_floor()) and absf(_joueur.global_position.y - depart.y) < pres, "il ne tombe pas")
	if _gestes.lire_reglages(nom).has("vide"):
		_verifier(camera.far < 500.0, "la carte est hors de vue")

	_donnees.inventaire.retirer(POTION, 2)
	_donnees.personnage.equipement.retirer_objet("arme")
	_sauvegarde.demander_sauvegarde()
	await _images(3)
	_verifier(FileAccess.get_md5(CHEMIN) == ecrite, "rien ne s'écrit pendant l'essai")

	var morts := [0]
	var compter := func(vie: int, _maximum: int) -> void: morts[0] += int(vie <= 0)
	personnage.pv_change.connect(compter)
	_joueur.global_position += Vector3(3.0, 0.0, 0.0)
	_joueur.get_node("CombatJoueur").tuer(true)
	await _images(5)
	personnage.pv_change.disconnect(compter)
	_verifier(morts[0] == 0 and not _joueur.get_node("RetourAuSpawn").en_cours(), "la mort n'a pas lieu")
	# Certains gestes rendent invincible : le coup mortel n'y fait rien du tout.
	var invincible: bool = _joueur.get_node("StatsVitales").invincible
	if not invincible:
		_verifier(_joueur.global_position.distance_to(depart) < pres and _gestes.en_cours(), "mort : retour au départ du geste")
		_verifier(personnage.obtenir_pv() == personnage.obtenir_pv_max(), "mort : vie pleine")
	_verifier(personnage.obtenir_niveau() == 5 and _gestes.en_cours(), "un coup mortel : niveau gardé, l'essai continue")

	_joueur.global_position += Vector3.DOWN * (_gestes._chute_m + 40.0)
	await _images(5)
	_verifier(_joueur.global_position.distance_to(depart) < pres, "chute : retour au départ du geste")
	_verifier(FileAccess.get_md5(CHEMIN) == ecrite, "ni la mort ni la chute ne s'écrivent")

	# Un objet jeté : il ne doit pas exister deux fois au retour.
	var au_sol: Node = current_scene.get_node("Essais/ObjetsAuSol")
	var rang: int = _donnees.inventaire.cases().find_custom(func(c): return c.get("cle", "") == POTION)
	var jete: bool = au_sol.jeter(rang, POTION)
	await _images(3)

	_geste("stop")
	await _images(1)
	_verifier(not _gestes.en_cours() and _joueur.global_position.distance_to(ici) < 0.3, "stop : retour à la même place")
	_verifier(_joueur.is_physics_processing() and not _joueur.get_node("StatsVitales").invincible,
		"et le joueur remarche, plus invincible")
	_verifier(jete and _sauvegarde.au_sol.is_empty() and get_nodes_in_group("objets_jetes").is_empty(),
		"l'objet jeté pendant l'essai a disparu")
	var apres: Dictionary = _donnees.vers_dictionnaire()
	_verifier(apres["inventaire"] == avant["inventaire"], "le sac est rendu")
	_verifier(apres["personnage"]["equipement"] == avant["personnage"]["equipement"], "l'équipement est rendu")
	_verifier(personnage.obtenir_pv() == personnage.obtenir_pv_max() and personnage.obtenir_mana() == personnage.obtenir_mana_max()
		and personnage.repit, "vie et mana pleines, et protégé (%d, avant : %d ; %d, avant : %d)" % [personnage.obtenir_pv(), pv, personnage.obtenir_mana(), mana])
	_verifier(is_equal_approx(_joueur.cap, 0.5) and is_equal_approx(_joueur.camera_rig.rotation.y, 1.0), "la vue est rendue")
	_verifier(camera.environment == ciel and camera.far == loin, "le ciel et la distance de vue sont rendus")
	_verifier(not personnage.filet.is_valid(), "la mort redevient normale")
	_verifier(not AudioServer.is_bus_mute(AudioServer.get_bus_index("Ambiance"))
		and AudioServer.get_bus_effect_count(AudioServer.get_bus_index("Bruitages")) == 0, "les sons sont rendus")
	await _images(3)
	_verifier(_gestes.find_children("*", "StaticBody3D", true, false).is_empty(), "la scène du geste est détruite")
	_sauvegarde.demander_sauvegarde()
	await _images(3)
	_verifier(_position_ecrite().distance_to(ici) < 0.3, "la sauvegarde remarche, au sol")
	var lignes: Array = _journal.lignes.filter(func(l: String) -> bool: return l.begins_with("[gestes] %s : " % nom))
	print("\n".join(lignes))
	_verifier(lignes[0].ends_with("lancé") and lignes[-1].contains("fini") and lignes[-2].contains("bilan")
		and lignes.any(func(l: String) -> bool: return l.contains("retour au départ")), "le journal raconte l'essai (%d lignes)" % lignes.size())


func _fermer_en_plein_essai() -> void:
	print("\n-- Quitter en plein essai --")
	var ici := _joueur.global_position
	_geste("regard")
	await _images(10)
	_donnees.inventaire.retirer(POTION, 1)
	var potions: int = _donnees.inventaire.vers_dictionnaire()[POTION] + 1
	change_scene_to_file(Cartes.CARTES["jeu"]["scene"])
	await _images(5)
	_verifier(_position_ecrite().distance_to(ici) < 0.3, "la partie quittée est écrite au sol")
	var sac: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))["partie"]["joueur"]["inventaire"]
	_verifier(int(sac[POTION]) == potions, "avec tout son sac")
	_verifier(not _donnees.personnage.filet.is_valid(), "et la mort redevient normale")
