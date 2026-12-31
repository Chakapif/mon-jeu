extends SceneTree
## =============================================================================
## test_siege_quete10_avant.gd — Pourquoi le siège attend la quête 10 : ce qui se passait avant
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_siege_quete10_avant.gd
## Avant, le siège commençait dès l'ouverture d'une partie neuve. On le refait ici (commencer()
## tout de suite), le héros loin, le temps accéléré : en 75 minutes sans rien faire, la grande
## porte cède. Puis la quête 10 arrive : elle trouve la porte tombée et compte toutes ses vagues
## comme tenues, jusqu'à « chute ». Ce test montre le défaut ; la règle d'aujourd'hui est
## vérifiée par test_siege_quete10.gd. N'écrit que dans un fichier à lui. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const Siege := preload("res://scripts/siege_deux_temps/siege_deux_temps.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const CHEMIN := "user://test_siege_quete10_avant.json"
const LOIN := Vector3(-90.0, 1.0, -20.0)
const DUREE_S := 75.0 * 60.0

var _echecs := 0
var _horloge: Node
var _siege: Node
var _histoire_au_journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _noter(ligne: String) -> void:
	if ligne.begins_with("[histoire] "):
		_histoire_au_journal.append(ligne)


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	root.get_node("Debug").ligne_notee.connect(_noter)
	Horloge.imposee = -1  # l'horloge n'avance qu'à la main
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	root.get_node("Sauvegarde").chemin = CHEMIN
	root.get_node("Sauvegarde").demarrer()
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"] and current_scene.is_node_ready():
			break
	for i in 30:
		await physics_frame
	root.get_node("Joueur").personnage.immortel = true
	var corps: CharacterBody3D = current_scene.get_node("Player")
	corps.velocity = Vector3.ZERO
	corps.global_position = LOIN
	corps.reset_physics_interpolation()
	_horloge = get_first_node_in_group("horloge_du_monde")
	_siege = get_first_node_in_group(Siege.GROUPE)
	if _siege == null:
		_verifier(false, "le siège est là")
		quit(1)
		return
	_horloge.memoire["evenements"]["dragons"]["quand_s"] = 1000000.0

	print("\n-- Comme avant : le siège commence avec la partie --")
	_siege.commencer("comme avant : dès l'ouverture de la partie")
	var passe := 0.0
	var cede_a := -1.0
	while passe < DUREE_S:
		_horloge.avancer(0.5)
		passe += 0.5
		if cede_a < 0.0 and _siege.etape() == Siege.REPLI:
			cede_a = passe
		if int(passe * 2.0) % 200 == 0:
			await physics_frame
	print("  le joueur n'a rien fait ; la grande porte a cédé au bout de %.0f minutes" % (cede_a / 60.0))
	_verifier(cede_a > 0.0 and _siege.vague() == _siege.nombre_de_vagues(),
		"AVANT : sans le joueur, les dix vagues passent et la grande porte cède (vague %d)" % _siege.vague())

	print("\n-- Puis la quête 10 arrive --")
	print("  /histoire 10 -> %s" % Commandes.executer("/histoire 10"))
	for i in 60:
		await physics_frame
	print("  /histoire_passer -> %s" % Commandes.executer("/histoire_passer"))  # on a parlé à Roland
	for i in 240:
		await physics_frame
	var histoire := root.get_node_or_null("Histoire")
	var ici: String = str(histoire.deroulement.etape_en_cours().get("id", "")) if histoire != null else ""
	print("  étape de la quête : %s" % ici)
	for ligne in _histoire_au_journal.filter(func(l: String) -> bool: return "vague" in l or "porte" in l):
		print("  " + ligne)
	_verifier(ici == "chute" or ici == "noms" or ici == "repli",
		"AVANT : la quête trouve la porte tombée et saute à « chute » sans une seule vague jouée (%s)" % ici)

	Horloge.imposee = 0
	root.get_node("Sauvegarde").actif = false
	for fichier: String in [CHEMIN, CHEMIN + ".precedent"]:
		DirAccess.remove_absolute(fichier)
	print("\n%s (%d échec(s))" % ["TOUT EST BON" if _echecs == 0 else "ÉCHECS", _echecs])
	quit(1 if _echecs > 0 else 0)
