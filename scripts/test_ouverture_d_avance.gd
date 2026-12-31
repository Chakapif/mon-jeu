extends SceneTree
## =============================================================================
## test_ouverture_d_avance.gd — La carte d'essai se lit pendant l'accueil, l'écran vit
## =============================================================================
## Accueil ouvert : la carte d'essai se lit en tâche de fond (ouverture_d_avance.gd). Clic avant
## la fin : la barre avance, aucune image ne gèle pendant la lecture, la carte s'ouvre avec la scène
## lue. Retour à l'accueil, second clic : rien à relire. La carte de jeu, qui se lit comme avant,
## attend la fin du fichier en cours. Puis la carte d'essai rouverte avec l'étalement (etalement.gd) :
## lieux, éléphants, phare et village de la quête 3 se posent un par image, dans l'ordre, et
## tous sont posés. Chaque étape a sa ligne au journal (« ouverture »).
##   godot --headless --path . -s res://scripts/test_ouverture_d_avance.gd

const Cartes := preload("res://scripts/cartes.gd")
const Accueil := preload("res://scripts/accueil.gd")
const OuvertureDAvance := preload("res://scripts/ouverture_d_avance.gd")
const Etalement := preload("res://scripts/etalement.gd")
const GEL_MAX_MS := 500

var _echecs := 0
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _lignes(morceau: String) -> int:
	return _journal.filter(func(l: String) -> bool: return l.contains("[ouverture]") and l.contains(morceau)).size()


# Attend la carte [param scene] ; rend le plus long arrêt vu pendant que l'accueil était là.
func _attendre_la_carte(scene: String) -> int:
	var pire := 0
	var avant := Time.get_ticks_msec()
	for i in 20000:
		await process_frame
		var t := Time.get_ticks_msec()
		var accueil := current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL
		if accueil:
			pire = maxi(pire, t - avant)
		avant = t
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _images(5)
	return pire


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _journal.append(l))
	Accueil.d_avance_sans_fenetre = true
	var essai: String = Cartes.CARTES["essai"]["scene"]
	_verifier(OuvertureDAvance.active() and OuvertureDAvance.pour("essai") and not OuvertureDAvance.pour("jeu"),
		"lecture d'avance allumée pour la carte d'essai, pas pour la carte de jeu (ouverture.json)")

	print("\n-- Accueil : la carte d'essai se lit seule --")
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(3)
	var accueil: Node = current_scene
	_verifier(_lignes("essai : lecture en tâche de fond demandée") == 1, "demande écrite au journal dès l'accueil")
	_verifier(_lignes("déjà en mémoire") == 1, "ce qui est déjà en mémoire est compté")
	await _images(2)
	_verifier(not OuvertureDAvance.finie(), "la lecture est en cours pendant que l'accueil vit")

	print("\n-- Clic avant la fin --")
	accueil.choisir("essai")
	await _images(4)
	_verifier(accueil.get_node_or_null("Barre") != null and accueil.chargement.visible, "écran de chargement et sa barre")
	var pire := await _attendre_la_carte(essai)
	print("  plus long arrêt pendant la lecture : %d ms" % pire)
	_verifier(pire < GEL_MAX_MS, "aucune image ne gèle plus de %d ms pendant la lecture" % GEL_MAX_MS)
	_verifier(current_scene != null and current_scene.scene_file_path == essai and current_scene.carte == "essai"
		and current_scene.has_node("Player"), "la carte d'essai s'ouvre, avec son héros")
	_verifier(_lignes("essai : scène lue dans le jeu") == 1, "la scène lue dans le jeu, jamais dans un fil, au journal")
	# « , abandonné : » et pas « abandonné » : la ligne de fin (« 0 ratés ou abandonnés ») le contient toujours.
	var perdus := _journal.filter(func(l: String) -> bool:
		return ["SECOURS", ", abandonné :", "tâche de fond ratée", "demande refusée"].any(
			func(mot: String) -> bool: return l.contains(mot)))
	for ligne: String in perdus:
		print("  perdu : ", ligne)
	_verifier(perdus.is_empty(), "aucune sortie de secours, aucun fichier abandonné ni raté")
	for ligne: String in _journal.filter(func(l: String) -> bool: return l.contains("tout est lu en tâche de fond") or l.contains("a attendu la lecture")):
		print("  ", ligne)
	_verifier(_lignes(".tscn : lu en tâche de fond") == 0 and _lignes(".gd : lu en tâche de fond") == 0,
		"aucune scène ni aucun script lu dans un fil")
	_verifier(_lignes("l'écran de chargement a attendu la lecture") == 1, "l'attente de l'écran au journal")
	_verifier(_lignes("tout est lu en tâche de fond") == 1, "la fin de la lecture au journal")

	print("\n-- Retour à l'accueil, seconde ouverture --")
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(5)
	_verifier(OuvertureDAvance.finie() and OuvertureDAvance.lue(essai) is PackedScene, "la scène est gardée, rien à relire")
	_verifier(_lignes("essai : lecture en tâche de fond demandée") >= 2, "l'accueil revu redemande, au journal")
	_verifier(_lignes("Mo, vidéo") >= 1, "la mémoire utilisée est au journal")
	var debut := Time.get_ticks_msec()
	current_scene.choisir("essai")
	await _attendre_la_carte(essai)
	_verifier(_lignes("essai : déjà lue en tâche de fond, rien à attendre") == 1, "second clic : rien à attendre, au journal")
	_verifier(_lignes("essai : scène lue dans le jeu") == 1 and _lignes("essai : scène déjà en mémoire") == 1,
		"la scène n'a pas été relue")
	_verifier(current_scene.scene_file_path == essai, "la carte d'essai se rouvre (%d ms)" % (Time.get_ticks_msec() - debut))

	print("\n-- La carte de jeu se lit comme avant --")
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(3)
	current_scene.choisir("jeu")
	await _attendre_la_carte(Cartes.CARTES["jeu"]["scene"])
	_verifier(current_scene.scene_file_path == Cartes.CARTES["jeu"]["scene"] and OuvertureDAvance.finie(),
		"la carte de jeu s'ouvre, plus rien en lecture de fond")

	print("\n-- La carte d'essai, ses gros travaux étalés --")
	Etalement.meme_sans_fenetre = true
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(3)
	var avant := _journal.size()
	current_scene.choisir("essai")
	await _attendre_la_carte(essai)
	for i in 600:
		if Etalement.en_attente() == 0:
			break
		await process_frame
	var tours: Array[String] = []
	var images := {}
	for ligne in _journal.slice(avant):
		if ligne.contains("[ouverture]") and ligne.contains("étalement : "):
			tours.append(ligne.get_slice("étalement : ", 1).get_slice(" à l'image", 0))
			images[ligne.get_slice("à l'image ", 1).get_slice(",", 0)] = true
	print("  tours : %s" % ", ".join(tours))
	_verifier(Etalement.en_attente() == 0, "tout est posé")
	_verifier(tours.size() >= 4 and images.size() == tours.size(), "%d gros travaux, chacun dans son image" % tours.size())
	var village := tours.find("village vide de la quête 3")
	var lieu := tours.find("lieu village_abandonne")
	_verifier(village < 0 or lieu < 0 or lieu < village, "le lieu du village avant ce que la quête 3 y pose")
	_verifier(get_first_node_in_group("elephants_guerre") == null or tours.has("éléphants de guerre"), "les éléphants ont eu leur tour")
	Etalement.meme_sans_fenetre = false

	Accueil.d_avance_sans_fenetre = false
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
