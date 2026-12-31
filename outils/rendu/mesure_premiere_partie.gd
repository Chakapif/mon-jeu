extends SceneTree
## =============================================================================
## mesure_premiere_partie.gd — Ce que coûte la préparation des shaders à la première partie
## =============================================================================
## À lancer chez le joueur, avec une carte graphique, par outils/rendu/mesure_premiere_partie.sh
## (dossier de données neuf, deux ouvertures de suite : la seconde trouve les shaders déjà
## préparés, l'écart est le prix de la préparation). Peut aussi se lancer seul :
##   godot --path . --rendering-method gl_compatibility -s res://outils/rendu/mesure_premiere_partie.gd -- <dossier> <rang>
## Ouvre la carte d'essai comme une partie neuve, puis note chaque image de plus de 100 ms : son rang,
## sa durée, ce qui se passait (écran de chargement, tour de caméra) et combien de fichiers le cache
## des shaders a gagnés pendant elle. Une ligne « MESURE » par fait, écrite tout de suite dans
## <dossier>/ouverture_<rang>.txt (rien ne se perd si le jeu est coupé), et un résumé à la fin.
## Sécurités : la partie ne s'écrit pas (Sauvegarde coupée), le héros ne meurt pas, Échap arrête
## tout de suite, et la mesure s'arrête seule après DUREE_MAX_S ou quand le jeu tourne rond.

const CARTE := "res://scenes/essai.tscn"
const LONGUE_MS := 100
const CALMES := 120       # images de suite sous LONGUE_MS : le jeu tourne rond, c'est fini
const DUREE_MAX_S := 420.0
## Où Godot range les shaders préparés, selon les versions ; le premier trouvé sert.
const CACHES := ["user://shader_cache", "user://.shader_cache"]

var _fichier: FileAccess
var _debut := 0
var _cache := ""


func _initialize() -> void:
	_lancer.call_deferred()


func _ecrire(texte: String) -> void:
	var ligne := "MESURE %.2f s %s" % [(Time.get_ticks_msec() - _debut) / 1000.0, texte]
	print(ligne)
	if _fichier != null:
		_fichier.store_line(ligne)
		_fichier.flush()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	var dossier := mots[0] if mots.size() > 0 else OS.get_user_data_dir().path_join("mesure_premiere_partie")
	var rang := mots[1] if mots.size() > 1 else "1"
	DirAccess.make_dir_recursive_absolute(dossier)
	_fichier = FileAccess.open(dossier.path_join("ouverture_%s.txt" % rang), FileAccess.WRITE)
	_debut = Time.get_ticks_msec()
	root.get_node("Sauvegarde").actif = false
	_ecrire("départ, ouverture %s ; carte graphique %s (%s), pilote %s ; rendu %s ; données %s" % [rang,
		RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor(),
		RenderingServer.get_video_adapter_api_version(), ProjectSettings.get_setting("rendering/renderer/rendering_method"),
		OS.get_user_data_dir()])
	_cache = _trouver_le_cache()
	_ecrire("cache des shaders au départ : %s" % _decrire_le_cache())
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	var avant := Time.get_ticks_msec()
	change_scene_to_file(CARTE)
	var rangs := 0
	var longues := 0
	var pire := 0
	var total_long := 0
	var calmes := 0
	var fichiers := _fichiers_du_cache()
	var pose := -1.0
	while calmes < CALMES and Time.get_ticks_msec() - _debut < DUREE_MAX_S * 1000.0:
		await process_frame
		rangs += 1
		if Input.is_key_pressed(KEY_ESCAPE):
			_ecrire("Échap : arrêt demandé")
			break
		var maintenant := Time.get_ticks_msec()
		var duree := maintenant - avant
		avant = maintenant
		var carte := current_scene != null and current_scene.scene_file_path == CARTE
		if carte and pose < 0.0:
			pose = (maintenant - _debut) / 1000.0
			_ecrire("carte posée (image %d)" % rangs)
			var joueur := root.get_node("Joueur")
			if joueur.personnage != null:
				joueur.personnage.immortel = true
		var ecran := get_first_node_in_group("prechauffage") != null
		if duree >= LONGUE_MS:
			calmes = 0
			longues += 1
			total_long += duree
			pire = maxi(pire, duree)
			var maintenant_fichiers := _fichiers_du_cache()
			_ecrire("image %d : %d ms, %s, %d shaders préparés pendant elle" % [rangs, duree,
				"pas encore la carte" if not carte else ("écran de chargement" if ecran else "carte affichée"),
				maintenant_fichiers - fichiers])
			fichiers = maintenant_fichiers
		elif carte and not ecran:
			calmes += 1
	_ecrire("RÉSUMÉ ouverture %s : carte posée à %.1f s, jeu rond à %.1f s ; %d images longues (%.1f s en tout), la pire %.1f s ; %s" % [
		rang, pose, (Time.get_ticks_msec() - _debut) / 1000.0, longues, total_long / 1000.0, pire / 1000.0, _decrire_le_cache()])
	_fichier.close()
	quit()


func _trouver_le_cache() -> String:
	for chemin: String in CACHES:
		if DirAccess.dir_exists_absolute(chemin):
			return chemin
	return CACHES[0]


func _fichiers_du_cache() -> int:
	if _cache == "" or not DirAccess.dir_exists_absolute(_cache):
		_cache = _trouver_le_cache()
	return _compter(_cache)[0]


func _decrire_le_cache() -> String:
	if not DirAccess.dir_exists_absolute(_cache):
		return "%s absent" % _cache
	var compte := _compter(_cache)
	return "%s : %d fichiers, %.1f Mo" % [ProjectSettings.globalize_path(_cache), compte[0], compte[1] / 1048576.0]


# [fichiers, octets] sous [param dossier], sous-dossiers compris.
static func _compter(dossier: String) -> Array:
	var d := DirAccess.open(dossier)
	if d == null:
		return [0, 0]
	var n := 0
	var octets := 0
	for f in d.get_files():
		n += 1
		octets += FileAccess.get_size(dossier.path_join(f))
	for s in d.get_directories():
		var sous := _compter(dossier.path_join(s))
		n += sous[0]
		octets += sous[1]
	return [n, octets]
