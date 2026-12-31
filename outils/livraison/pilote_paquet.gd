extends Node
## pilote_paquet.gd : joue une version des joueurs exportée, comme un joueur, pour essayer_paquet.sh.
## Le jeu exporté ignore --script : le pilote entre par un override.cfg posé à côté du jeu (un réglage
## de Godot, lu au lancement), comme autoload ; le paquet lui-même ne change pas.
##   override.cfg : [autoload] Pilote="*/chemin/pilote_paquet.gd"
##   ./MonJeu3D.x86_64 -- --pilote=premier|second --rapport=<fichier>
## premier : l'accueil, « Jeu libre », un pas, l'autre carte (le siège), Échap > Quitter.
## second : l'accueil dit qu'une partie existe, « Jeu libre » la rouvre, Échap > Quitter.
## Chaque étape écrit une ligne dans le rapport : « OK … » ou « ECHEC … ». Rien n'est changé dans le jeu.

var _rapport := ""
var _echecs := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_lancer.call_deferred()


func _noter(ok: bool, quoi: String) -> void:
	var ligne := "%s %s %s" % [Time.get_time_string_from_system(), "OK" if ok else "ECHEC", quoi]
	print("[pilote] ", ligne)
	if not ok:
		_echecs += 1
	var f := FileAccess.open(_rapport, FileAccess.READ_WRITE if FileAccess.file_exists(_rapport) else FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_line(ligne)
		f.close()


func _attendre_la_carte(noms: Array, images := 2400) -> bool:
	for i in images:
		await get_tree().process_frame
		var s := get_tree().current_scene
		if s != null and s.is_node_ready() and s.scene_file_path.get_file().get_basename() in noms and get_tree().get_first_node_in_group("joueur") != null:
			for _j in 120:
				await get_tree().process_frame
			return true
	return false


# La question du rendu (relance_rendu.gd), si elle vient : on garde ce lancement, et on le dit.
func _repondre_au_rendu() -> void:
	for i in 600:
		await get_tree().process_frame
		if get_tree().get_first_node_in_group("joueur") != null:
			_noter(true, "aucune question du rendu avant la carte")
			return
		for b in get_tree().root.find_children("*", "Button", true, false):
			if b.is_visible_in_tree() and b.text == "Continuer comme ça":
				_noter(false, "la question du rendu est posée au joueur : réponse « Continuer comme ça »")
				b.pressed.emit()
				return


func _lancer() -> void:
	var tour := "premier"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pilote="):
			tour = a.get_slice("=", 1)
		elif a.begins_with("--rapport="):
			_rapport = a.get_slice("=", 1)
	_noter(OS.has_feature("template") and OS.has_feature("joueurs"), "tour %s : version exportée, repère joueurs (%s)" % [tour, ProjectSettings.get_setting("application/config/version", "?")])
	_noter(OS.get_user_data_dir().ends_with("mon-jeu"), "dossier des parties : " + OS.get_user_data_dir())
	# Le jeu ouvre lui-même sa première scène (l'accueil) : on l'attend.
	for i in 1200:
		await get_tree().process_frame
		var s := get_tree().current_scene
		if s != null and s.is_node_ready() and s.has_method("choisir") and i > 30:
			break
	var accueil := get_tree().current_scene
	_noter(accueil != null and accueil.has_method("choisir"), "l'accueil s'ouvre")
	if accueil == null or not accueil.has_method("choisir"):
		get_tree().quit(1)
		return
	var visibles := []
	for b in accueil.find_children("*", "Button", true, false):
		if b.is_visible_in_tree():
			visibles.append(b.text)
	_noter(true, "boutons de l'accueil : %s" % [visibles])
	var etat := accueil.find_child("Etat", true, false) as Label
	if tour == "second":
		var partie := accueil.etat_sauvegarde(get_node("/root/Sauvegarde").chemin_de("essai"))
		_noter(partie != "Nouvelle partie", "la partie d'avant est là : " + partie)
	accueil.choisir("essai")
	_repondre_au_rendu()
	# Au second tour, la partie reprend là où elle a été quittée : au siège, ou chez elle.
	var voulues := ["essai"] if tour == "premier" else ["essai", "grand_siege"]
	_noter(await _attendre_la_carte(voulues), "« Jeu libre » ouvre la partie : %s" % (get_tree().current_scene.scene_file_path.get_file() if get_tree().current_scene else "?"))
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	_noter(heros != null, "le héros est là, en %s" % (heros.global_position.snappedf(0.1) if heros else "?"))
	_noter(get_tree().current_scene.get_node_or_null("Essais/PanneauF1") == null and get_tree().get_first_node_in_group("terminal") == null, "ni F1 ni terminal")
	if tour == "premier":
		var sauvegarde := get_node("/root/Sauvegarde")
		_noter(sauvegarde.partir_en_visite("grand_siege"), "départ pour le grand siège (changement de carte)")
		_noter(await _attendre_la_carte(["grand_siege"]), "le grand siège s'ouvre")
	var menu := get_tree().current_scene.find_child("MenuPause", true, false)
	_noter(menu != null, "le menu Échap est là")
	print("[pilote] fin du tour %s : %d échec(s)" % [tour, _echecs])
	if menu != null:
		menu._quitter()  # Échap > Quitter : la partie se conclut, le jeu se ferme
	else:
		get_tree().quit(1)
