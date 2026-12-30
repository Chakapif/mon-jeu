extends SceneTree
## =============================================================================
## photos_longue_vue.gd — La longue-vue en images, un endroit par lancement (court)
## =============================================================================
##   godot --path . --resolution 1280x720 -s res://scripts/photos_longue_vue.gd -- --endroit=<e> --photos=<dossier>
## <e> : siege (en vol, dans la visée), retour (toujours en main, rangée, remise),
## dalle (sur la dalle de Sauron : en main, dans la visée), envoi (une remarque visée
## et envoyée par le terminal, comme le joueur). Sans fenêtre, rien ne se photographie.
## Mêmes gestes que test_longue_vue_gestes.gd (gestes_longue_vue.gd). Le journal du jeu
## (Debug.ligne_notee) est recopié dans <dossier>/journal.txt. Code 1 si échec.
## « envoi » écrit au vrai dossier des remarques (user://messages) seulement si les données
## du lancement sont jetables (/tmp : le serveur en donne de neuves à chaque lancement).

const VUE := "longue_vue"
const MESSAGE := "photo : ce qui est sous le point rouge"

var _echecs := 0
var _gestes: RefCounted
var _photos := ""
var _journal: FileAccess


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	_ecrire_au_journal(("OK " if ok else "ECHEC ") + texte)
	if not ok:
		_echecs += 1


func _ecrire_au_journal(ligne: String) -> void:
	if _journal != null:
		_journal.store_line("%s %s" % [Time.get_time_string_from_system(), ligne])
		_journal.flush()


func _lancer() -> void:
	var endroit := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--photos="):
			_photos = argument.trim_prefix("--photos=")
		elif argument.begins_with("--endroit="):
			endroit = argument.trim_prefix("--endroit=")
	if _photos != "":
		DirAccess.make_dir_recursive_absolute(_photos)
		_journal = FileAccess.open(_photos.path_join("journal.txt"), FileAccess.WRITE)
	root.get_node("Debug").ligne_notee.connect(_ecrire_au_journal)
	_gestes = load("res://scripts/gestes_longue_vue.gd").new(self, _verifier)
	_gestes.photos = _photos
	var auto := root.get_node("Sauvegarde")
	auto.chemin_carnet = "user://photos_longue_vue.cfg"
	auto._automatique = true
	auto._autre_chemin = "user://photos_longue_vue.json"
	root.size = Vector2i(1280, 720)
	print("-- photos de la longue-vue : %s, fenêtre %s, %s --" % [endroit, root.size, DisplayServer.get_name()])
	_ecrire_au_journal("début %s" % endroit)
	match endroit:
		"siege": await _au_siege()
		"retour": await _au_retour()
		"dalle": await _sur_la_dalle()
		"envoi": await _envoi()
		_: _verifier(false, "endroit inconnu : « %s »" % endroit)
	auto._automatique = false
	print("\n=== %d échec(s) ===" % _echecs)
	_ecrire_au_journal("fin : %d échec(s)" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _joueur() -> Node:
	return root.get_node("Joueur")


func _en_main() -> bool:
	return _joueur().longue_vue_en_main


## Une image entière, 1280×720, sans la réduire.
func _photo(nom: String) -> void:
	if _photos == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_jpg(_photos.path_join(nom + ".jpg"), 0.9)
	print("        photo : %s (%dx%d)" % [nom, image.get_width(), image.get_height()])
	_ecrire_au_journal("photo %s %dx%d en %s" % [nom, image.get_width(), image.get_height(),
		_gestes.heros().global_position.snappedf(0.1)])


func _arriver(carte: String, allumee: bool) -> void:
	if allumee:
		await _gestes.appuyer(KEY_V)
	await _gestes.changer_de_carte(carte)
	_joueur().personnage.immortel = true
	await _gestes.jusqu_a(_gestes.debout, 1200)


## Ce que fait le chevalier pendant le vol : l'animation jouée, où elle en est.
func _allure() -> String:
	var lecteur: AnimationPlayer = _gestes.heros().animation_player
	var nom := lecteur.current_animation if lecteur.current_animation != "" else lecteur.assigned_animation
	var anim: Animation = lecteur.get_animation(nom) if nom != "" and lecteur.has_animation(nom) else null
	return "animation « %s », jouée %s, à %.2f s sur %.2f, boucle %s" % [nom, lecteur.is_playing(),
		lecteur.current_animation_position if lecteur.is_playing() else -1.0,
		anim.length if anim != null else -1.0, anim.loop_mode if anim != null else -1]


## Espace tenu : il monte ; la photo est prise en montant, puis de côté et de près.
func _voler_en_photo(prefixe: String) -> bool:
	await _gestes.tenir(KEY_SPACE, true)
	var envole: bool = await _gestes.jusqu_a(_gestes.vol().actif, 120)
	var bas: float = _gestes.heros().global_position.y
	var monte: bool = envole and await _gestes.jusqu_a(func() -> bool: return _gestes.heros().global_position.y > bas + 3.0, 180)
	print("        en vol : ", _allure())
	_ecrire_au_journal("en vol : " + _allure())
	await _photo(prefixe + "-en-vol")
	await _gestes.tenir(KEY_SPACE, false)
	await _gestes.images(45)  # il plane, immobile, un moment
	print("        1,5 s plus tard : ", _allure())
	_ecrire_au_journal("en vol, 1,5 s plus tard : " + _allure())
	# De côté et de près : la caméra tourne d'un quart de tour, le bras au plus court.
	var rig: Node3D = _gestes.heros().camera_rig
	var longueur: float = rig.spring_arm.spring_length
	rig.tourner(PI / 2.0, 0.0, false)
	rig.spring_arm.spring_length = rig.zoom_min
	await _gestes.images(10)
	await _photo(prefixe + "-en-vol-de-pres")
	rig.tourner(-PI / 2.0, 0.0, false)
	rig.spring_arm.spring_length = longueur
	await _gestes.images(10)
	return monte


## Les lignes du chat, et combien de « Longue-vue en main » se suivent à la fin.
func _chat_en_main(ou: String) -> void:
	var chat := get_first_node_in_group("terminal")
	if chat == null:
		_ecrire_au_journal("%s : pas de terminal" % ou)
		return
	var textes := []
	for ligne in chat._historique.get_children():
		if ligne is Label:
			textes.append(ligne.text)
	var en_main := textes.filter(func(t: String) -> bool: return t.begins_with("Longue-vue en main"))
	print("        chat (%s) : %d ligne(s) « Longue-vue en main » sur %d : %s" % [ou, en_main.size(), textes.size(), textes.slice(-4)])
	_ecrire_au_journal("chat (%s) : %d « Longue-vue en main » sur %d lignes : %s" % [ou, en_main.size(), textes.size(), textes.slice(-4)])


## Tourne la visée vers [param but], comme la souris le ferait.
func _regarder(vue: Node, but: Vector3) -> void:
	var vise := Basis.looking_at((but - vue._origine).normalized()).get_euler()
	var lacet: float = vue._lacet
	var tangage: float = vue._tangage
	var sensibilite: float = vue._sensibilite
	var zoom: float = vue.zoom()
	var pixels := Vector2(-wrapf(vise.y - lacet, -PI, PI), -(vise.x - tangage)) / sensibilite * maxf(zoom, 1.0)
	vue.tourner(pixels)


## Un but lointain que le point rouge touche vraiment : un ennemi, un habitant, un bâtiment, une tour.
func _viser_loin(vue: Node, de := 40.0, a := 400.0) -> Node3D:
	vue._poursuivre_le_releve(true)
	var ici: Vector3 = vue._origine
	var candidats := []
	for groupe in ["boss", "boss_final", "ennemis", "dragons_volants", "pnj", "pnj_amicaux", "batiments_ouverts", "constructions", "tremplin"]:
		for n in get_nodes_in_group(groupe):
			if n is Node3D and n.is_visible_in_tree() and not candidats.has(n):
				var d: float = n.global_position.distance_to(ici)
				if d >= de and d <= a:
					candidats.append(n)
	candidats.sort_custom(func(x: Node3D, y: Node3D) -> bool: return x.global_position.distance_to(ici) > y.global_position.distance_to(ici))
	for n: Node3D in candidats:
		for haut in [1.5, 4.0, 0.5]:
			var but: Vector3 = n.global_position + Vector3.UP * haut
			_regarder(vue, but)
			if not vue.vise.is_empty() and vue.vise["position"].distance_to(but) < 6.0:
				_ecrire_au_journal("but lointain : %s (%s) à %.0f m" % [n.name, n.get_path(), but.distance_to(ici)])
				return n
	_ecrire_au_journal("aucun but lointain touché parmi %d" % candidats.size())
	return null


## Clic droit tenu, le regard sur un but lointain : une photo à l'œil nu, cinq crans de
## molette, une photo grossie ; puis la remarque part (clic gauche, Entrée), la visée se ferme.
func _viser_en_photo(prefixe: String) -> bool:
	var vue: Node = _gestes.vue()
	_gestes.droit(true)
	if not await _gestes.jusqu_a(vue.est_ouverte, 120):
		_gestes.droit(false)
		return false
	await _gestes.images(10)
	var but := _viser_loin(vue)
	await _gestes.images(10)
	var avant: float = vue.zoom()
	_ecrire_au_journal("visée %s : %s, zoom ×%.1f" % [prefixe, vue.vise, avant])
	await _photo(prefixe + "-visee-sans-zoom")
	for i in 5:
		_gestes._bouton(Vector2(640, 300), MOUSE_BUTTON_WHEEL_UP, true)
		_gestes._bouton(Vector2(640, 300), MOUSE_BUTTON_WHEEL_UP, false)
	await _gestes.images(40)
	_ecrire_au_journal("visée %s grossie : %s, zoom ×%.1f" % [prefixe, vue.vise, vue.zoom()])
	await _photo(prefixe + "-visee-avec-zoom")
	var ok: bool = but != null and vue.zoom() > avant * 2.0 and paused
	ok = await _gestes._envoyer_une_remarque() and ok
	_gestes.droit(false)
	return await _gestes.jusqu_a(func() -> bool: return not vue.est_ouverte() and not paused, 240) and ok


# --- 1. Au grand siège : en vol, puis dans la visée --------------------------------------

func _au_siege() -> void:
	await _arriver("grand_siege", true)
	_verifier(_en_main(), "grand siège : arrivé longue-vue en main")
	_chat_en_main("grand siège, à l'arrivée")
	await _photo("siege-1-en-main")
	_verifier(await _voler_en_photo("siege-2"), "grand siège : Espace tenu, il vole")
	_verifier(await _viser_en_photo("siege-3"), "grand siège : en vol, clic droit tenu, un but lointain, molette : la visée grossit, la remarque part, le jeu repart")


# --- 2. Au retour du siège : toujours en main, puis remise après l'avoir rangée -----------

func _au_retour() -> void:
	await _arriver("grand_siege", true)
	_verifier(_en_main(), "retour : au siège, longue-vue en main")
	await _gestes.changer_de_carte("essai")
	_joueur().personnage.immortel = true
	await _gestes.jusqu_a(_gestes.debout, 1200)
	_verifier(_en_main() and _gestes.vol().tenue, "retour : de retour sur la carte d'essai, toujours en main")
	_chat_en_main("retour, à l'arrivée")
	await _photo("retour-1-toujours-en-main")
	await _gestes.appuyer(KEY_V)
	_verifier(not _en_main(), "retour : V, rangée")
	await _photo("retour-2-rangee")
	await _gestes.appuyer(KEY_V)
	_verifier(_en_main() and _gestes.vol().tenue, "retour : V, remise en main")
	await _photo("retour-3-remise")
	_verifier(await _voler_en_photo("retour-4"), "retour : remise, Espace tenu, il vole")


# --- 3. Sur la dalle de Sauron : en main, puis dans la visée -----------------------------

func _sur_la_dalle() -> void:
	await _arriver("essai", false)
	print("  ", load("res://scripts/commandes_terminal.gd").executer("/phase 1"))
	var combat := get_first_node_in_group("boss_final")
	_verifier(await _gestes.jusqu_a(func() -> bool: return combat.en_cours() and _gestes.heros().global_position.y > 700.0, 1200), "dalle : il est sur la dalle, le combat a commencé")
	await _gestes.jusqu_a(_gestes.debout, 600)
	await _gestes.appuyer(KEY_V)
	_verifier(_en_main(), "dalle : V, en main")
	await _gestes.images(10)
	await _photo("dalle-1-en-main")
	_verifier(await _viser_en_photo("dalle-2"), "dalle : clic droit tenu, un but lointain, molette : la visée grossit, la remarque part, le jeu repart")
	_verifier(combat.en_cours(), "dalle : le combat continue")


# --- 4. Une capture prise à travers la longue-vue, envoyée avec un message ----------------

## Le plus proche qui se voit : un habitant, sinon un ennemi.
func _cible() -> Node3D:
	var ici: Vector3 = _gestes.heros().global_position
	var meilleur: Node3D = null
	for groupe in ["pnj", "pnj_amicaux", "ennemis"]:
		for n in get_nodes_in_group(groupe):
			if n is Node3D and n.is_visible_in_tree() and n.global_position.distance_to(ici) > 6.0 \
					and (meilleur == null or n.global_position.distance_to(ici) < meilleur.global_position.distance_to(ici)):
				meilleur = n
		if meilleur != null and meilleur.global_position.distance_to(ici) < 120.0:
			return meilleur
	return meilleur


func _envoi() -> void:
	await _arriver("essai", false)
	var chat := get_first_node_in_group("terminal")
	_verifier(chat != null, "envoi : le terminal du jeu est là")
	if chat == null:
		return
	var neuves := OS.get_user_data_dir().begins_with("/tmp/")
	if not neuves:
		chat.dossier = OS.get_cache_dir().path_join("photos_longue_vue")
		chat._numero = -1
	_ecrire_au_journal("remarques dans %s (%s)" % [ProjectSettings.globalize_path(chat.dossier), "le vrai dossier du jeu" if neuves else "un dossier à part"])
	var fichier: String = chat.dossier.path_join("du_joueur.jsonl")
	var avant := FileAccess.get_file_as_string(fichier).split("\n", false).size()

	var cible := _cible()
	_verifier(cible != null, "envoi : quelqu'un à viser (%s)" % (cible.name if cible != null else "personne"))
	await _gestes.appuyer(KEY_V)
	_verifier(_en_main(), "envoi : V, en main")
	_chat_en_main("envoi, après V")
	var vue: Node = _gestes.vue()
	_gestes.droit(true)
	_verifier(await _gestes.jusqu_a(vue.est_ouverte, 120), "envoi : clic droit tenu, la visée s'ouvre")
	if not vue.est_ouverte():
		_gestes.droit(false)
		return
	if cible != null:  # le regard sur lui, comme la souris le ferait
		_regarder(vue, cible.global_position + Vector3.UP * 1.2)
	for i in 4:
		_gestes._bouton(Vector2(640, 300), MOUSE_BUTTON_WHEEL_UP, true)
		_gestes._bouton(Vector2(640, 300), MOUSE_BUTTON_WHEEL_UP, false)
	await _gestes.images(40)
	var pointe: Dictionary = vue.vise.duplicate()
	print("        pointe : ", pointe, ", zoom ×%.1f" % vue.zoom())
	_ecrire_au_journal("pointe : %s, zoom ×%.1f" % [pointe, vue.zoom()])
	await _photo("envoi-1-la-visee-avant-le-clic")

	_gestes._bouton(Vector2(640, 300), MOUSE_BUTTON_LEFT, true)
	_gestes._bouton(Vector2(640, 300), MOUSE_BUTTON_LEFT, false)
	_verifier(await _gestes.jusqu_a(chat.est_ouvert, 120), "envoi : clic gauche, la saisie s'ouvre")
	chat._ligne.text = MESSAGE
	await _gestes.images(5)
	await _photo("envoi-2-le-message-tape")
	await _gestes.appuyer(KEY_ENTER)
	await _gestes.jusqu_a(func() -> bool: return FileAccess.get_file_as_string(fichier).split("\n", false).size() > avant, 300)
	await _gestes.images(10)
	await _photo("envoi-3-apres-l-envoi")

	var lignes := FileAccess.get_file_as_string(fichier).split("\n", false)
	_verifier(lignes.size() == avant + 1, "envoi : une seule ligne de plus dans %s (%d → %d)" % [fichier, avant, lignes.size()])
	var ligne = JSON.parse_string(lignes[-1]) if not lignes.is_empty() else null
	_verifier(ligne is Dictionary, "envoi : la ligne se lit")
	if not ligne is Dictionary:
		return
	print("        ligne : ", lignes[-1])
	_ecrire_au_journal("ligne : " + lignes[-1])
	_verifier(ligne.get("texte") == MESSAGE, "envoi : le message est dans la ligne")
	_verifier(ligne.get("image") is String and FileAccess.file_exists(ligne["image"]), "envoi : l'image est enregistrée (%s)" % ligne.get("image"))
	_verifier(ligne.get("carte") == "essai", "envoi : la carte est notée")
	if not pointe.is_empty():
		var p: Array = ligne.get("point_vise", [0, 0, 0])
		_verifier(Vector3(p[0], p[1], p[2]).distance_to(pointe["position"]) < 0.05, "envoi : le point pointe de la ligne est celui du point rouge")
		_verifier(ligne.get("objet_vise") is Dictionary and ligne["objet_vise"].get("nom") == pointe["nom"], "envoi : l'objet pointe est nommé (%s)" % pointe["nom"])
	if cible != null and not pointe.is_empty():
		_verifier(str(pointe["chemin"]).contains(str(cible.name)) or pointe["position"].distance_to(cible.global_position) < 3.0,
			"envoi : le point rouge est sur %s (%s)" % [cible.name, pointe["chemin"]])
	if ligne.get("image") is String and FileAccess.file_exists(ligne["image"]):
		var image := Image.load_from_file(ligne["image"])
		_verifier(image != null and not image.is_empty(), "envoi : l'image se lit (%dx%d)" % [image.get_width(), image.get_height()])
		if _photos != "":
			image.save_png(_photos.path_join("envoi-4-la-capture-envoyee.png"))
			var copie := FileAccess.open(_photos.path_join("du_joueur.jsonl"), FileAccess.WRITE)
			copie.store_string("\n".join(lignes) + "\n")
	await _gestes.jusqu_a(func() -> bool: return not chat.est_ouvert(), 60)
	_gestes.droit(false)
	_verifier(await _gestes.jusqu_a(func() -> bool: return not vue.est_ouverte() and not paused, 240), "envoi : clic droit relâché, la visée se ferme et le jeu repart")
