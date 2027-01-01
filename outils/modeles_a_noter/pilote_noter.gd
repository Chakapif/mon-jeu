extends "../livraison/pilote_paquet.gd"
## pilote_noter.gd — Note des modèles dans une version exportée (essayer_noter.sh le pose, avec pilote_paquet.gd).
## Essai ciblé, pas une preuve de l'histoire. Aides, et rien d'autre : le héros est posé devant le montreur, et la
## conversation avec lui est ouverte par le code. Ensuite, seulement la souris et le clavier.
##   --noter=un     avec le paquet : noter, revenir, corriger, passer, fermer
##   --noter=deux   parties effacées : on reprend au bon modèle, puis la catégorie
##   --noter=trois  un paquet dont deux modèles sur trois sont absents ou coupés
##   --noter=quatre sans le paquet : ses notes restent, on note ceux du jeu

const Notes := preload("res://scripts/galerie/notes_des_modeles.gd")

var _tour := ""
var _lignes: Array[String] = []
var _f: Node        # la fenêtre où l'on note


func _lancer() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--noter="):
			_tour = a.get_slice("=", 1)
		elif a.begins_with("--rapport="):
			_rapport = a.get_slice("=", 1)
		elif a.begins_with("--photos="):
			_photos = a.get_slice("=", 1)
	get_node("/root/Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	var jouer: Button = null
	var fin := Time.get_ticks_msec() + 180000
	while jouer == null and Time.get_ticks_msec() < fin:
		jouer = await _bouton_de_l_accueil()
	_noter(OS.has_feature("template") and jouer != null, "tour %s : version exportée, accueil « %s »" % [_tour, jouer.text if jouer else "?"])
	if jouer == null:
		get_tree().quit(1)
		return
	if _tour == "deux":
		_noter(jouer.text == "Jouer", "les parties sont effacées : l'accueil dit « Jouer »")
	await _cliquer_jusqu_a_effet(jouer)
	_repondre_au_rendu()
	_noter(await _attendre_la_carte(["essai"]), "la partie s'ouvre")
	var arene := get_tree().current_scene.get_node_or_null("Galerie")
	if arene == null:
		_noter(false, "pas d'arène")
		get_tree().quit(1)
		return
	_heros().global_position = arene.montreur.global_position + Vector3(-2.4, 0.1, 0.0)
	await _secondes(2.0)
	arene.fenetre.ouvrir(arene.montreur)
	var bouton: Button = await _attendre_le_bouton("Noter les modèles", 20.0)
	await _photo("montreur-" + _tour)
	_noter(bouton != null, "le montreur a le bouton « Noter les modèles »")
	if bouton == null:
		get_tree().quit(1)
		return
	_f = arene.fenetre_noter
	await _cliquer_jusqu_a_effet(bouton)
	await _pret()
	_noter(_f.est_ouverte() and get_tree().paused, "la fenêtre s'ouvre, le jeu attend : %s ; paquet « %s »" % [_f._compte.text, _f.liste.paquet.get_file()])
	_noter(_f.liste.caches > 0 and not _f.liste.modeles.any(func(m: Dictionary) -> bool: return m.has("quete")), "%d boss pas encore rencontrés sont cachés, et elle le dit : %s" % [_f.liste.caches, _f._pied.text.get_slice("\n", 0)])
	var mana: int = get_node("/root/Joueur").personnage.obtenir_mana()
	await call("_" + _tour)
	_noter(get_node("/root/Joueur").personnage.obtenir_mana() == mana, "la mana n'a pas bougé (%d)" % mana)
	await _taper(KEY_ESCAPE)
	await _images(5)
	_noter(not _f.est_ouverte() and not get_tree().paused, "Échap ferme la fenêtre, le jeu reprend")
	await _fermer_le_jeu()


# Une touche avec son caractère, comme en envoie un vrai clavier : un champ de texte n'écrit que lui.
func _ecrire_une_lettre(lettre: String) -> void:
	for appuyee in [true, false]:
		var e := InputEventKey.new()
		e.keycode = OS.find_keycode_from_string(lettre)
		e.physical_keycode = e.keycode
		e.unicode = lettre.unicode_at(0) if appuyee else 0
		e.pressed = appuyee
		Input.parse_input_event(e)
		await _images(2)


# Un modèle à l'écran, qui accepte une note.
func _pret() -> void:
	var fin := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < fin:
		await _images(1)
		if _f.rang < 0 or _f._repond():
			return
	_noter(false, "aucun modèle en une minute")


func _id() -> String:
	return _f.courants[_f.rang]["id"] if _f.rang >= 0 else ""


func _un() -> void:
	_noter(_f.liste.paquet != "" and _f.courants[0]["tour"] == 1, "avec le paquet, on commence par la réserve : %s" % _id())
	_noter(_f._aide.visible, "la première fois, elle explique")
	await _photo("noter-aide")
	await _cliquer_le_bouton(_bouton("J'ai compris"))
	await _secondes(1.5)
	await _photo("noter-1")
	var vus := []
	var debut := _lignes.size()
	for touche: Key in [KEY_7, KEY_KP_3, KEY_0, KEY_9]:
		vus.append(_id())
		await _taper(touche)
		await _pret()
	_noter(vus.size() == 4 and vus.all(func(v: String) -> bool: return v != _id()), "quatre touches, quatre modèles, et le cinquième est là")
	var n := Notes.new()
	_noter([n.note(vus[0]), n.note(vus[1]), n.note(vus[2]), n.note(vus[3])] == [7, 3, 0, 9], "les notes 7, 3 (pavé), 0 et 9 sont dans le fichier")
	var autres := _lignes.slice(debut).filter(func(l: String) -> bool: return not "[notes]" in l)
	_noter(true, "pendant ce temps, le journal n'a que %d autre(s) ligne(s) : %s" % [autres.size(), autres.slice(0, 5)])
	var cinq := _id()
	await _cliquer_le_bouton(_f._chiffres[6])
	await _pret()
	_noter(Notes.new().note(cinq) == 6 and _id() != cinq, "un clic sur « 6 » note aussi")
	var courant := _id()
	await _taper(KEY_LEFT)
	await _pret()
	_noter(_id() == cinq, "flèche gauche : le modèle d'avant revient")
	await _photo("noter-retour")
	await _taper(KEY_1)
	await _pret()
	_noter(Notes.new().note(cinq) == 1 and _id() == courant, "la note est corrigée, et on revient où l'on en était")
	await _taper(KEY_RIGHT)
	await _pret()
	_noter(Notes.new().passes.has(courant) and _id() != courant, "passer : pas de note, le suivant arrive")
	for i in 6:
		await _photo("noter-%d" % (i + 2))
		await _taper(KEY_5)
		await _pret()
	_noter(Notes.new().notes.size() == 11, "onze notes en tout : %s" % _f._compte.text)
	FileAccess.open("user://repere_noter.json", FileAccess.WRITE).store_string(JSON.stringify({"id": _id(), "notes": Notes.new().notes.size()}))


func _deux() -> void:
	var avant: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://repere_noter.json"))
	_noter(_id() == avant["id"] and Notes.new().notes.size() == int(avant["notes"]), "on reprend au même modèle, %d notes : %s" % [Notes.new().notes.size(), _id()])
	var voulue: String = _f.liste.familles[0]
	await _cliquer_le_bouton(_f._familles.get_child(1))
	await _pret()
	_noter(_f.famille == voulue and _f.courants.all(func(m: Dictionary) -> bool: return m["categorie"] == voulue), "une famille seule : %s, %d modèles" % [voulue, _f.courants.size()])
	await _secondes(1.0)
	await _photo("noter-famille")
	await _cliquer_le_bouton(_f._filtres[2])
	await _pret()
	_noter(_f.courants.all(func(m: Dictionary) -> bool: return Notes.new().note(m["id"]) >= 8), "« Mes préférés » : %d" % _f.courants.size())
	await _cliquer_le_bouton(_f._filtres[0])
	await _cliquer_le_bouton(_f._familles.get_child(0))
	await _cliquer(_vers_la_fenetre(_f.recherche.get_global_rect().get_center()))
	var avant_mot := Notes.new().notes.size()
	for lettre in "orc7":
		await _ecrire_une_lettre(lettre)
	_noter(_f.recherche.text == "orc7" and Notes.new().notes.size() == avant_mot, "un chiffre tapé dans la recherche ne note rien : « %s »" % _f.recherche.text)
	await _taper(KEY_BACKSPACE)
	await _secondes(1.0)
	_noter(_f.recherche.text == "orc" and not _f.courants.is_empty(), "chercher « %s » : %d modèles" % [_f.recherche.text, _f.courants.size()])
	await _photo("noter-recherche")
	await _taper(KEY_ENTER)
	_f.recherche.text = ""
	_f.choisir_la_famille("")
	await _pret()


func _trois() -> void:
	_noter(_id() == "essai/bon" or not _id().begins_with("essai/"), "un modèle absent ou coupé ne ferme pas le jeu : %s" % _id())
	while _id() != "essai/bon" and _f._voisin(-1) >= 0:
		await _taper(KEY_LEFT)
		await _pret()
	await _taper(KEY_4)
	await _pret()
	# La place de chacun est tirée au sort : on passe tout ce qui vient de ce petit paquet.
	var sautes := _lignes.filter(func(l: String) -> bool: return "sauté : essai/" in l).size()
	_noter(sautes == 2 and Notes.new().note("essai/bon") == 4 and not _id().begins_with("essai/"), "les deux abîmés sont sautés, le bon est noté, la suite arrive : %s" % _id())


func _quatre() -> void:
	var avant := Notes.new().notes.size()
	_noter(_f.liste.paquet == "" and _f.liste.nom_du_paquet in _f._pied.text, "sans le paquet, la fenêtre le dit : %s" % _f._pied.text)
	await _photo("noter-sans-paquet")
	var id := _id()
	await _taper(KEY_8)
	await _pret()
	_noter(Notes.new().note(id) == 8 and Notes.new().notes.size() == avant + 1 and id.begins_with("assets/"), "un modèle du jeu est noté, les %d notes d'avant restent" % avant)


# Échap > Quitter, puis la petite fenêtre de l'archive.
func _fermer_le_jeu() -> void:
	await _taper(KEY_ESCAPE)
	var quitter: Button = await _attendre_le_bouton("Quitter", 20.0)
	if quitter == null:
		_noter(false, "pas de bouton « Quitter »")
		get_tree().quit(1)
		return
	print("[pilote] fin : %d échec(s)" % _echecs)
	await _cliquer_le_bouton(quitter)
	var fin := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < fin:
		await _images(1)
		var boite := get_tree().root.find_child("FenetreDossierDeTest", true, false) as AcceptDialog
		if boite != null and boite.visible:
			_noter(true, "la petite fenêtre de l'archive est là")
			boite.confirmed.emit()
			boite.hide()
			await _secondes(5.0)
			if is_inside_tree():
				boite.queue_free()  # sa disparition ferme le jeu
				await _secondes(20.0)
	_noter(false, "le jeu ne s'est pas fermé")
	get_tree().quit(1)
