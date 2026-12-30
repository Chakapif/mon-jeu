extends SceneTree
## =============================================================================
## test_journal_groupe.gd — Le journal de partie : tout dans le fichier, aussitôt
## =============================================================================
##   godot --headless --path . -s res://scripts/test_journal_groupe.gd
## Voir debug_log.gd. Chaque ligne va dans le fichier aussitôt ; stdout (et godot.log)
## les reçoit ensemble, une fois par image, et tout de suite pour une alerte ou un
## plantage. Le test vérifie que rien ne manque ni ne change d'ordre, fait planter puis
## tuer un second jeu en pleine image, et mesure ce que coûte une rafale de lignes.
## « -- --plante=crash » ou « --plante=kill » : le second jeu, lancé par le premier.

const DOSSIER := "user://essai_journal_groupe"
const DOSSIER_PLANTE := "user://essai_journal_plante"
const RAFALE := 2000
const AVANT_LE_PLANTAGE := 3000
## En vraie partie : 158 000 lignes en 78 minutes, jusqu'à 8 641 dans une image.
const LIGNES_PAR_SECONDE := 158000.0 / (78.0 * 60.0)
const PIRE_IMAGE := 8641
const IMAGES_PAR_SECONDE := 60.0


## Ce qui part sur stdout, ligne par ligne.
class Oreille extends Logger:
	var _verrou := Mutex.new()
	var lignes := PackedStringArray()

	func _log_message(message: String, _erreur: bool) -> void:
		_verrou.lock()
		for ligne in message.split("\n", false):
			if ligne.begins_with("[PARTIE]"):
				lignes.append(ligne)
		_verrou.unlock()


var _nb := 0
var _echecs := 0
var _oreille := Oreille.new()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--plante="):
			await _planter(argument.get_slice("=", 1))
			return
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	await _mesurer()  # sans l'oreille, qui ralentirait chaque print
	OS.add_logger(_oreille)
	await _tester_l_image()
	await _tester_memes_lignes()
	_tester_la_fin()
	OS.remove_logger(_oreille)
	_vider(DOSSIER)
	_tester_un_plantage("crash")
	_tester_un_plantage("kill")
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _nouveau_journal(dossier := DOSSIER, par_fichier := 10485760) -> Node:
	var journal: Node = load("res://scripts/debug_log.gd").new()
	journal.nb_logs_a_conserver = 0
	journal.taille_max_octets_par_fichier = par_fichier
	journal.verbosite = "minimal"
	journal.dossier = dossier
	root.add_child(journal)
	return journal


func _vider(dossier: String) -> void:
	if not DirAccess.dir_exists_absolute(dossier):
		return
	for nom in DirAccess.get_files_at(dossier):
		DirAccess.remove_absolute(dossier + "/" + nom)
	DirAccess.remove_absolute(dossier)


func _lignes(chemin: String) -> PackedStringArray:
	return FileAccess.get_file_as_string(chemin).split("\n", false)


## Tous les fichiers d'une partie, dans l'ordre : « partie_<date>.log », puis « _2 », « _3 »...
func _lignes_de_la_partie(premier: String) -> PackedStringArray:
	var lignes := _lignes(premier)
	var rang := 2
	while FileAccess.file_exists(premier.get_basename() + "_%d.log" % rang):
		lignes.append_array(_lignes(premier.get_basename() + "_%d.log" % rang))
		rang += 1
	return lignes


func _entendues() -> PackedStringArray:
	_oreille._verrou.lock()
	var lignes := _oreille.lignes.duplicate()
	_oreille._verrou.unlock()
	return lignes


func _oublier() -> void:
	_oreille._verrou.lock()
	_oreille.lignes.clear()
	_oreille._verrou.unlock()


func _usec(debut: int) -> float:
	return float(Time.get_ticks_usec() - debut)


# --- Ce que coûte une rafale -------------------------------------------------------------

## Avant : un print par ligne (stdout et godot.log, flushés) et le fichier. Après : le
## fichier par ligne, un seul print. Ici stdout va dans un fichier : dans une console
## (Windows), chaque print coûte bien plus.
func _mesurer() -> void:
	print("\n-- Une rafale de %d lignes dans une image --" % RAFALE)
	var lignes := PackedStringArray()
	for i in RAFALE:
		lignes.append("[PARTIE] [01:02.345] [DEBUG] [ARBRE] + Noeud%d (Node3D) chemin=/root/Essai/Monde/Noeud%d" % [i, i])
	var fichier := FileAccess.open(DOSSIER + "/mesure.log", FileAccess.WRITE)
	await process_frame
	var debut := Time.get_ticks_usec()
	for ligne in lignes:
		print(ligne)
		fichier.store_line(ligne)
		fichier.flush()
	var avant := _usec(debut)
	await process_frame
	debut = Time.get_ticks_usec()
	for ligne in lignes:
		fichier.store_line(ligne)
		fichier.flush()
	var seul_le_fichier := _usec(debut)
	debut = Time.get_ticks_usec()
	print("\n".join(lignes))
	var apres := seul_le_fichier + _usec(debut)
	fichier = null
	print("        avant : %.2f µs par ligne (fichier seul : %.2f)" % [avant / RAFALE, seul_le_fichier / RAFALE])
	print("        après : %.2f µs par ligne" % [apres / RAFALE])
	var gain := (avant - apres) / RAFALE  # µs par ligne
	print("        gagné : %.1f ms dans une image de %d lignes ; %.4f ms par image en moyenne (%.0f lignes par seconde, %d images par seconde)"
		% [gain * PIRE_IMAGE / 1000.0, PIRE_IMAGE, gain * LIGNES_PAR_SECONDE / IMAGES_PAR_SECONDE / 1000.0,
		LIGNES_PAR_SECONDE, IMAGES_PAR_SECONDE])

	var journal := _nouveau_journal()
	await process_frame
	debut = Time.get_ticks_usec()
	for i in RAFALE:
		journal.info("ARBRE", "+ Noeud%d (Node3D) chemin=/root/Essai/Monde/Noeud%d" % [i, i])
	journal._afficher()
	print("        le journal lui-même : %.2f µs par ligne, mise en forme comprise" % [_usec(debut) / RAFALE])
	var lues := _lignes(journal._chemin_fichier)
	_verifier(lues.size() >= RAFALE + 2 and lues[-1].ends_with("chemin=/root/Essai/Monde/Noeud%d" % (RAFALE - 1)),
		"toutes les lignes sont dans le fichier, dans l'ordre : %d" % lues.size())
	journal.free()


# --- Une fois par image -------------------------------------------------------------------

func _tester_l_image() -> void:
	print("\n-- Le fichier aussitôt, stdout une fois par image --")
	var journal := _nouveau_journal()
	await process_frame
	await process_frame
	var chemin: String = journal._chemin_fichier
	var avant := _lignes(chemin).size()
	_oublier()
	for i in 10:
		journal.info("ARBRE", "ligne ordinaire %d" % i)
	_verifier(_lignes(chemin).size() == avant + 10, "une ligne ordinaire est aussitôt dans le fichier")
	_verifier(_entendues().is_empty(), "stdout l'aura à la fin de l'image")
	journal.attention("JOUEUR", "une alerte")
	var entendues := _entendues()
	_verifier(entendues.size() == 11 and entendues[-1].ends_with("[ATTENTION] [JOUEUR] une alerte")
		and entendues[-2].ends_with("ligne ordinaire 9"), "une alerte part aussitôt sur stdout, après les lignes qui attendaient")
	journal.info("ARBRE", "encore une")
	journal.erreur("MOTEUR", "une erreur")
	_verifier(_entendues()[-1].ends_with("[ERREUR] [MOTEUR] une erreur"), "une erreur aussi")
	journal.info("ARBRE", "la dernière de l'image")
	await process_frame
	var miennes := Array(_entendues()).filter(func(l: String) -> bool:
		return ["ligne ordinaire", "une alerte", "encore une", "une erreur", "la dernière"].any(
			func(m: String) -> bool: return m in l))
	_verifier(miennes.size() == 14 and miennes[-1].ends_with("la dernière de l'image"),
		"à la fin de l'image, stdout a tout, une seule fois : %d / 14" % miennes.size())
	journal.free()


# --- Mêmes lignes, même ordre -------------------------------------------------------------

## Plusieurs images, des alertes, trois bascules de fichier : stdout et le fichier ont
## exactement les mêmes lignes, dans le même ordre. Seule la ligne [BASCULE], qui clôt un
## fichier, n'a jamais été sur stdout.
func _tester_memes_lignes() -> void:
	print("\n-- Mêmes lignes, même ordre, partout --")
	_oublier()
	var journal := _nouveau_journal(DOSSIER, 6000)
	var premier: String = journal._chemin_fichier
	var envoyees := PackedStringArray()
	for image in 8:
		for i in 25:
			var texte := "image %d, ligne %d" % [image, i]
			if i == 7:
				journal.attention("ESSAI", texte)
			elif i == 19 and image % 3 == 0:
				journal.erreur("ESSAI", texte)
			else:
				journal.info("ESSAI", texte)
			envoyees.append(texte)
		await process_frame
	journal.free()
	var ecrites := Array(_lignes_de_la_partie(premier)).filter(func(l: String) -> bool:
		return not l.begins_with("[PARTIE] [BASCULE]"))
	var entendues := Array(_entendues())
	_verifier(FileAccess.file_exists(premier.get_basename() + "_3.log"), "la partie a basculé dans plusieurs fichiers")
	_verifier(ecrites == entendues, "le fichier et stdout : mêmes lignes, même ordre (%d et %d)"
		% [ecrites.size(), entendues.size()])
	if ecrites != entendues:
		for i in mini(ecrites.size(), entendues.size()):
			if ecrites[i] != entendues[i]:
				print("    ligne %d :\n      fichier : %s\n      stdout  : %s" % [i, ecrites[i], entendues[i]])
				break
	var essai := ecrites.filter(func(l: String) -> bool: return "] [ESSAI] " in l).map(func(l: String) -> String:
		return l.get_slice("] [ESSAI] ", 1))
	_verifier(essai == Array(envoyees), "chaque ligne envoyée est écrite une fois, à sa place : %d / %d"
		% [essai.size(), envoyees.size()])
	_verifier(ecrites[-1].contains("Nombre d'alertes"), "le bilan de fin est écrit en dernier")


# --- La fin de la partie ------------------------------------------------------------------

func _tester_la_fin() -> void:
	print("\n-- La fin de la partie --")
	_oublier()
	var journal := _nouveau_journal()
	var chemin: String = journal._chemin_fichier
	journal.info("ARBRE", "juste avant la fin")
	journal.free()
	var texte := FileAccess.get_file_as_string(chemin)
	_verifier("juste avant la fin" in texte and "Fin de partie" in texte, "rien ne se perd à la fermeture, dans le fichier")
	var entendues := "\n".join(_entendues())
	_verifier("juste avant la fin" in entendues and "Fin de partie" in entendues, "ni sur stdout")


# --- Un plantage en pleine image ----------------------------------------------------------

## Le second jeu : une image pleine de lignes, puis il plante ou il est tué avant sa fin.
func _planter(facon: String) -> void:
	var journal := _nouveau_journal(DOSSIER_PLANTE)
	await process_frame
	for i in AVANT_LE_PLANTAGE:
		journal.info("ARBRE", "avant le plantage %d" % i)
	if facon == "crash":
		OS.crash("essai du journal : plantage voulu")
	else:
		OS.kill(OS.get_process_id())  # SIGKILL : rien ne peut le rattraper
	print("TOUJOURS EN VIE")
	quit(0)


func _tester_un_plantage(facon: String) -> void:
	print("\n-- Le jeu %s en pleine image --" % ("plante" if facon == "crash" else "est tué"))
	_vider(DOSSIER_PLANTE)
	var sortie := []
	OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"-s", "res://scripts/test_journal_groupe.gd", "--", "--plante=" + facon], sortie, true)
	var fichiers := Array(DirAccess.get_files_at(DOSSIER_PLANTE)).filter(func(n: String) -> bool:
		return n.begins_with("partie_"))
	var texte: String = sortie[0] if not sortie.is_empty() else ""
	_verifier(not "TOUJOURS EN VIE" in texte and fichiers.size() == 1,
		"le second jeu s'est arrêté net, son journal est là : %s" % [fichiers])
	if fichiers.size() != 1:
		return
	var lignes := Array(_lignes(DOSSIER_PLANTE + "/" + fichiers[0])).filter(func(l: String) -> bool:
		return "avant le plantage" in l)
	_verifier(lignes.size() == AVANT_LE_PLANTAGE and lignes[-1].ends_with("avant le plantage %d" % (AVANT_LE_PLANTAGE - 1)),
		"le fichier a toutes les lignes d'avant : %d / %d" % [lignes.size(), AVANT_LE_PLANTAGE])
	if facon == "crash":
		_verifier(texte.count("avant le plantage") == AVANT_LE_PLANTAGE,
			"stdout aussi, le moteur prévient le journal avant de s'arrêter : %d" % texte.count("avant le plantage"))
	else:
		print("        stdout du jeu tué : %d lignes de l'image (le fichier fait foi)" % texte.count("avant le plantage"))
	_vider(DOSSIER_PLANTE)
