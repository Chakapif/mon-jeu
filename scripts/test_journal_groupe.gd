extends SceneTree
## =============================================================================
## test_journal_groupe.gd — Le journal de partie écrit une fois par image
## =============================================================================
##   godot --headless --path . -s res://scripts/test_journal_groupe.gd
## Voir debug_log.gd. Les lignes ordinaires attendent la fin de l'image et partent
## ensemble ; une alerte ou une erreur part aussitôt, après celles qui attendent. Lire
## _chemin_fichier les écrit d'abord : les autres tests relisent le fichier ainsi.
## Le test mesure aussi ce que coûte une rafale de lignes dans une même image.

const DOSSIER := "user://essai_journal_groupe"
const RAFALE := 5000

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	await _mesurer()
	await _tester_l_image()
	await _tester_la_bascule()
	_tester_la_fin()
	_vider()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _nouveau_journal(par_fichier := 10485760) -> Node:
	var journal: Node = load("res://scripts/debug_log.gd").new()
	journal.nb_logs_a_conserver = 0
	journal.taille_max_octets_par_fichier = par_fichier
	journal.verbosite = "minimal"
	journal.dossier = DOSSIER
	root.add_child(journal)
	return journal


func _vider() -> void:
	for nom in DirAccess.get_files_at(DOSSIER):
		DirAccess.remove_absolute(DOSSIER + "/" + nom)
	DirAccess.remove_absolute(DOSSIER)


func _lignes(chemin: String) -> PackedStringArray:
	return FileAccess.get_file_as_string(chemin).split("\n", false)


# --- Ce que coûte une rafale -------------------------------------------------------------

## Jusqu'à 8 641 lignes dans une image, en vraie partie. Le temps compte l'écriture
## elle-même : la lecture de _chemin_fichier écrit ce qui attend.
func _mesurer() -> void:
	print("\n-- Une rafale de %d lignes dans une image --" % RAFALE)
	var journal := _nouveau_journal()
	await process_frame
	var debut := Time.get_ticks_usec()
	for i in RAFALE:
		journal.info("ARBRE", "+ Noeud%d (Node3D) chemin=/root/Essai/Monde/Noeud%d" % [i, i])
	var chemin: String = journal._chemin_fichier
	var duree := (Time.get_ticks_usec() - debut) / 1000.0
	print("        %d lignes : %.1f ms, %.2f µs par ligne" % [RAFALE, duree, duree * 1000.0 / RAFALE])
	var lues := _lignes(chemin)
	_verifier(lues.size() >= RAFALE + 2 and lues[-1].ends_with("chemin=/root/Essai/Monde/Noeud%d" % (RAFALE - 1)),
		"toutes les lignes sont dans le fichier, dans l'ordre : %d" % lues.size())
	journal.free()


# --- Une fois par image -------------------------------------------------------------------

func _tester_l_image() -> void:
	print("\n-- Une seule écriture par image --")
	var journal := _nouveau_journal()
	await process_frame
	var chemin: String = journal._chemin_fichier
	var avant := _lignes(chemin).size()
	for i in 10:
		journal.info("ARBRE", "ligne ordinaire %d" % i)
	_verifier(_lignes(chemin).size() == avant, "une ligne ordinaire attend la fin de l'image")
	journal.attention("JOUEUR", "une alerte")
	var lues := _lignes(chemin)
	_verifier(lues.size() == avant + 11 and lues[-1].ends_with("[ATTENTION] [JOUEUR] une alerte")
		and lues[-2].ends_with("ligne ordinaire 9"), "une alerte part aussitôt, après les lignes qui attendaient")
	journal.info("ARBRE", "encore une")
	journal.erreur("MOTEUR", "une erreur")
	_verifier(_lignes(chemin)[-1].ends_with("[ERREUR] [MOTEUR] une erreur"), "une erreur aussi")
	journal.info("ARBRE", "la dernière de l'image")
	await process_frame
	await process_frame
	_verifier(_lignes(chemin)[-1].ends_with("la dernière de l'image"), "à l'image suivante, tout est écrit")
	journal.info("ARBRE", "lue par un test")
	_verifier(_lignes(journal._chemin_fichier)[-1].ends_with("lue par un test"),
		"lire _chemin_fichier écrit d'abord ce qui attend")
	var texte := FileAccess.get_file_as_string(chemin)
	_verifier(texte.count("[INFO] [ARBRE] ligne ordinaire 3") == 1, "aucune ligne écrite deux fois")
	journal.free()


# --- La bascule par taille ----------------------------------------------------------------

func _tester_la_bascule() -> void:
	print("\n-- Un fichier trop gros passe au suivant --")
	var journal := _nouveau_journal(20000)
	await process_frame
	var premier: String = journal._chemin_fichier
	for i in 600:
		journal.info("ARBRE", "bascule %d" % i)
	await process_frame
	await process_frame
	var dernier: String = journal._chemin_fichier
	_verifier(dernier != premier, "la partie continue dans un autre fichier : %s" % dernier.get_file())
	var toutes := PackedStringArray()
	for nom in DirAccess.get_files_at(DOSSIER):
		if nom.begins_with(premier.get_file().get_basename()):
			toutes.append_array(_lignes(DOSSIER + "/" + nom))
	var vues := Array(toutes).filter(func(l: String) -> bool: return "[ARBRE] bascule " in l)
	_verifier(vues.size() == 600, "aucune ligne perdue ni doublée : %d / 600" % vues.size())
	_verifier(FileAccess.get_size(premier) < 20000 + 2000, "un fichier ne dépasse pas sa taille de plus d'une ligne : %d octets"
		% FileAccess.get_size(premier))
	journal.free()


# --- La fin de la partie ------------------------------------------------------------------

func _tester_la_fin() -> void:
	print("\n-- La fin de la partie --")
	var journal := _nouveau_journal()
	var chemin: String = journal._chemin_fichier
	journal.info("ARBRE", "juste avant la fin")
	journal.free()
	var texte := FileAccess.get_file_as_string(chemin)
	_verifier("juste avant la fin" in texte and "Fin de partie" in texte, "rien ne se perd à la fermeture")
