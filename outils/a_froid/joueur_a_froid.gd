extends SceneTree
## =============================================================================
## joueur_a_froid.gd — Joue comme quelqu'un qui vient de récupérer le jeu
## =============================================================================
##   godot --path <clone> --resolution 1280x720 --script <ce fichier> -- etape=premier|retour|cartes
## Lancé par outils/a_froid/a_froid.sh, hors du clone : le clone reste tel que GitHub le donne.
## Rien que des touches et des clics envoyés à la fenêtre (Input.parse_input_event), au centre
## des vrais boutons, après l'écran d'accueil du projet (run/main_scene).
##   premier : accueil, « Carte d'essai » (partie neuve), quelques pas, menu, retour ;
##             « Découverte guidée », F2, chapitre « Siège », « Y aller » : le grand siège ;
##             menu, retour, « Quitter ».
##   retour  : nouveau lancement ; la carte d'essai dit sa partie, elle se rouvre, le héros est là.
##   jeanzantest : Jeanzantest s'ouvre ; clic droit sur Luthien, « Accepter » : elle donne sa quête.
##   cartes  : chaque carte du menu s'ouvre depuis l'accueil, puis retour.
##   chaine  : partie neuve, puis les dix-huit quêtes de l'histoire à la suite, sans commande ni
##             « /histoire N ». Le pilote se pose aux lieux et sur les repères de secours, parle aux
##             personnages comme le dialogue (histoire.replique), et abat les cibles par leurs propres
##             dégâts (subir_degats), héros immortel. Une étape qu'il ne sait pas faire en 25 s bloque
##             la chaîne ; elle est notée, finie de force (« forcée »), et la suite continue pour
##             tout voir. Ligne « CHAÎNE : quêtes 1 à N, bloque à … ».
## Chaque pas a sa ligne « A_FROID <heure> … ». Code 1 si un pas rate.

const ATTENTE_CARTE := 600.0  # secondes : la première ouverture compile tout, dessinée par le processeur
const ETAT := "user://a_froid_etat.json"
## La quête de l'histoire lancée par son bouton : la nuit du grand siège (choix provisoire).
const QUETE := 11

var _echecs := 0
var _t0 := 0
var _journal: Array[String] = []  # les lignes du journal de partie


func _initialize() -> void:
	_t0 = Time.get_ticks_msec()
	_jouer.call_deferred()


func noter(texte: String) -> void:
	print("A_FROID %s %6.1f s %s" % [Time.get_time_string_from_system(), (Time.get_ticks_msec() - _t0) / 1000.0, texte])


func verifier(vrai: bool, texte: String) -> bool:
	noter(("[OK] " if vrai else "[ECHEC] ") + texte)
	if not vrai:
		_echecs += 1
	return vrai


## Sans image (--headless), le jeu n'écrit pas la partie, exprès (sauvegarde.gd) : rien à vérifier.
func verifier_partie(vrai: bool, texte: String) -> bool:
	if DisplayServer.get_name() == "headless":
		noter("[SANS IMAGE] " + texte + " (la sauvegarde est coupée sans image : à voir avec image)")
		return true
	return verifier(vrai, texte)


func _jouer() -> void:
	var etape := "premier"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("etape="):
			etape = a.substr(6)
	var debug := root.get_node_or_null("Debug")
	if debug != null and debug.has_signal("ligne_notee"):
		debug.ligne_notee.connect(func(l: String) -> void:
			_journal.append(l)
			if l.contains("[histoire]") or l.contains("[sauvegarde]") or l.contains("erreur"):
				noter("journal : " + l))
	noter("lancement, étape %s, Godot %s, données %s" % [etape, Engine.get_version_info()["string"], OS.get_user_data_dir()])
	var ok := await _accueil()
	if ok:
		match etape:
			"premier":
				await _premier()
			"retour":
				await _retour()
			"cartes":
				await _cartes()
			"decouverte":
				await _decouverte()
			"chaine":
				await _chaine()
			"jeanzantest":
				await _jeanzantest()
	noter("FIN étape %s : %s" % [etape, "PASSE" if _echecs == 0 else "%d échec(s)" % _echecs])
	quit(1 if _echecs > 0 else 0)


# ---------- les gestes ----------

func _images(n: int) -> void:
	for i in n:
		await process_frame


func _secondes(s: float) -> void:
	var fin := Time.get_ticks_msec() + int(s * 1000)
	while Time.get_ticks_msec() < fin:
		await process_frame


func _vers_fenetre(p: Vector2) -> Vector2:
	return root.get_final_transform() * p


func cliquer(bouton: Control, quoi: String) -> void:
	var p := _vers_fenetre(bouton.get_global_rect().get_center())
	noter("clic sur « %s » en %d, %d" % [quoi, p.x, p.y])
	var bouge := InputEventMouseMotion.new()
	bouge.position = p
	bouge.global_position = p
	Input.parse_input_event(bouge)
	await _images(3)
	for appui in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = appui
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if appui else 0
		e.position = p
		e.global_position = p
		Input.parse_input_event(e)
		await _images(3)


func cliquer_au(p: Vector2, quoi: String) -> void:
	p = _vers_fenetre(p)
	noter("clic sur « %s » en %d, %d" % [quoi, p.x, p.y])
	for appui in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = appui
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if appui else 0
		e.position = p
		e.global_position = p
		Input.parse_input_event(e)
		await _images(3)


func touche(code: Key, duree := 0.1) -> void:
	noter("touche %s, %.1f s" % [OS.get_keycode_string(code), duree])
	for appui in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = appui
		Input.parse_input_event(e)
		if appui:
			await _secondes(duree)
	await _images(3)


func boutons_visibles(depuis: Node = null) -> Array:
	var L: Array = []
	var pile: Array = [root if depuis == null else depuis]
	while not pile.is_empty():
		var n: Node = pile.pop_back()
		if n is BaseButton and (n as Control).is_visible_in_tree():
			L.append(n)
		pile.append_array(n.get_children())
	return L


func trouver(texte: String, depuis: Node = null) -> Button:
	for b in boutons_visibles(depuis):
		if b is Button and (b as Button).text == texte and not (b as Button).disabled:
			return b
	return null


func montrer_les_boutons() -> void:
	var t: Array = []
	for b in boutons_visibles():
		if b is Button and (b as Button).text != "":
			t.append((b as Button).text.replace("\n", " "))
	noter("boutons visibles : " + ", ".join(PackedStringArray(t)))


func attendre_bouton(texte: String, s := 20.0) -> Button:
	var fin := Time.get_ticks_msec() + int(s * 1000)
	while Time.get_ticks_msec() < fin:
		var b := trouver(texte)
		if b != null:
			return b
		await process_frame
	return null


func attendre_scene(chemin: String, s := ATTENTE_CARTE) -> bool:
	var debut := Time.get_ticks_msec()
	var fin := debut + int(s * 1000)
	while Time.get_ticks_msec() < fin:
		if current_scene != null and current_scene.scene_file_path == chemin and current_scene.is_node_ready():
			await _images(30)
			noter("%s ouverte en %.1f s" % [chemin, (Time.get_ticks_msec() - debut) / 1000.0])
			return true
		await process_frame
	return false


# ---------- l'accueil ----------

func _accueil() -> bool:
	var principale := String(ProjectSettings.get_setting("application/run/main_scene", ""))
	noter("scène de départ du projet : " + principale)
	change_scene_to_file(principale)
	if not verifier(await attendre_scene(principale, 120.0), "l'accueil s'ouvre"):
		return false
	montrer_les_boutons()
	return verifier(_bouton_de_carte("essai") != null, "le bouton « Carte d'essai » est là")


func _colonne(carte: String) -> Node:
	var b := _bouton_de_carte(carte)
	return b.get_parent() if b != null else null


func _bouton_de_carte(carte: String) -> Button:
	if current_scene == null or not "boutons" in current_scene:
		return null
	var boutons: Dictionary = current_scene.get("boutons")
	var b: Button = boutons.get(carte)
	return b if b != null and b.is_visible_in_tree() else null


func _etat_de(carte: String) -> String:
	var c := _colonne(carte)
	return String(c.get_node("Etat").text) if c != null and c.has_node("Etat") else "?"


func _revenir_a_l_accueil(quoi: String) -> bool:
	await touche(KEY_ESCAPE)
	var b := await attendre_bouton("Changer de carte", 10.0)
	if b == null:  # une fenêtre ouverte a pris Échap : encore une fois
		montrer_les_boutons()
		await touche(KEY_ESCAPE)
		b = await attendre_bouton("Changer de carte", 10.0)
	if not verifier(b != null, quoi + " : Échap ouvre le menu, « Changer de carte » est là"):
		montrer_les_boutons()
		return false
	await cliquer(b, "Changer de carte")
	var principale := String(ProjectSettings.get_setting("application/run/main_scene", ""))
	return verifier(await attendre_scene(principale, 120.0), quoi + " : retour à l'accueil")


func _heros() -> Node3D:
	return get_first_node_in_group("joueur") as Node3D if get_first_node_in_group("joueur") is Node3D else null


# ---------- premier lancement ----------

func _premier() -> void:
	var cartes: Dictionary = load("res://scripts/cartes.gd").CARTES
	var essai := String(cartes["essai"]["scene"])
	verifier(_etat_de("essai") == "Nouvelle partie", "carte d'essai : « %s » (attendu « Nouvelle partie »)" % _etat_de("essai"))
	await cliquer(_bouton_de_carte("essai"), "Carte d'essai")
	if not verifier(await attendre_scene(essai), "la carte d'essai s'ouvre, partie neuve"):
		return
	await _secondes(3.0)
	montrer_les_boutons()
	var heros := _heros()
	await _pieds_au_sol(heros)
	var avant: Vector3 = heros.global_position if heros != null else Vector3.ZERO
	await touche(KEY_W, 1.5)
	await touche(KEY_SPACE)
	if heros != null:
		noter("héros : de %s à %s" % [avant, heros.global_position])
	noter("histoire au départ : %s" % _histoire())
	# Une quête de l'histoire, par son bouton de la liste « À tester » (F2)
	var numero := QUETE
	var aller := await _bouton_de_quete(numero)
	if verifier(aller != null, "la liste « À tester » a le bouton de la quête %d" % numero):
		await cliquer(aller, "%s (quête %d)" % [aller.text, numero])
		await _secondes(4.0)
		verifier(_lignes_vues("quête %d commencée" % numero) or _histoire().begins_with("quête %d " % numero),
			"la quête %d commence : %s" % [numero, _histoire()])
	# Le grand siège, depuis l'accueil
	if not await _revenir_a_l_accueil("carte d'essai"):
		return
	verifier_partie(_etat_de("essai").begins_with("Niveau"), "la partie d'essai est enregistrée : « %s »" % _etat_de("essai"))
	if verifier(_bouton_de_carte("grand_siege") != null, "l'accueil a le bouton du grand siège"):
		await cliquer(_bouton_de_carte("grand_siege"), String(_bouton_de_carte("grand_siege").text))
		if verifier(await attendre_scene(String(cartes["grand_siege"]["scene"])), "le grand siège s'ouvre"):
			await _secondes(5.0)
			montrer_les_boutons()
			await touche(KEY_W, 1.0)
			noter("histoire au siège : %s" % _histoire())
			if not await _revenir_a_l_accueil("grand siège"):
				return
	var etat := {"niveau": _niveau(), "histoire": _histoire()}
	var f := FileAccess.open(ETAT, FileAccess.WRITE)
	f.store_string(JSON.stringify(etat))
	f.close()
	noter("état noté pour la réouverture : %s" % JSON.stringify(etat))
	var quitter := trouver("Quitter")
	if verifier(quitter != null, "l'accueil a son bouton « Quitter »"):
		noter("BILAN avant « Quitter » : %d échec(s)" % _echecs)
		await cliquer(quitter, "Quitter")
		await _secondes(5.0)
		verifier(false, "« Quitter » n'a pas fermé le jeu en 5 s")


# Personnages, mannequins et objets de la cour et du départ : les pieds au sol (liste, sans échec).
func _pieds_au_sol(heros: Node3D) -> void:
	var moi: Script = get_script()
	var chemin: String = (moi.resource_path.get_base_dir() + "/../../scripts/pieds_au_sol.gd").simplify_path()
	if not FileAccess.file_exists(chemin):
		chemin = "res://scripts/pieds_au_sol.gd"
	if not FileAccess.file_exists(chemin) or heros == null:
		noter("pieds au sol : pas de contrôle (%s)" % ("pas de héros" if heros == null else "pas de " + chemin))
		return
	var PiedsAuSol: GDScript = load(chemin)
	var ecarts: Array = await PiedsAuSol.controler(self, PiedsAuSol.zones_de_l_essai(heros.global_position))
	for e: Dictionary in ecarts:
		noter("SOL %s (%s) : %s m, en %s, %s" % [e["nom"], e["zone"], "aucun sol" if is_nan(e["ecart"]) else "%+.2f" % e["ecart"], e["position"], e["chemin"]])
	noter("SOL bilan : %d hors du sol à 5 cm près" % ecarts.size())


func _niveau() -> int:
	var joueur := root.get_node_or_null("Joueur")
	if joueur != null and joueur.get("personnage") != null and joueur.personnage.has_method("obtenir_niveau"):
		return int(joueur.personnage.obtenir_niveau())
	return -1


## « quête 11 La nuit du grand siège, étape nuit », ou ce qui manque.
func _histoire() -> String:
	var h := root.get_node_or_null("Histoire")
	if h == null or h.get("deroulement") == null:
		return "pas d'histoire ici"
	var q: Dictionary = h.deroulement.quete_en_cours()
	var e: Dictionary = h.deroulement.etape_en_cours()
	return "quête %s %s, étape %s" % [q.get("numero", "?"), q.get("titre", ""), e.get("id", "aucune")]


func _lignes_vues(texte: String) -> bool:
	for l in _journal:
		if texte in l:
			return true
	return false


func _bouton_de_quete(numero: int) -> Button:
	var id := "histoire_%02d" % numero
	for essai_n in 4:
		var rangee: Node = null
		var pile: Array = [root]
		while not pile.is_empty() and rangee == null:
			var n: Node = pile.pop_back()
			if n.name == id and n is Control and n.has_node("Aller"):
				rangee = n
			pile.append_array(n.get_children())
		if rangee != null and (rangee as Control).is_visible_in_tree():
			var defile := rangee.get_parent()
			while defile != null and not defile is ScrollContainer:
				defile = defile.get_parent()
			if defile != null:
				(defile as ScrollContainer).ensure_control_visible(rangee)
				await _images(5)
			return rangee.get_node("Aller") as Button
		noter("liste « À tester » : %s pas visible, F2" % id)
		await touche(KEY_F2)
		await _images(20)
	return null


# La découverte guidée : ses chapitres sont la suite de l'histoire, chacun lancé par son bouton.
func _decouverte() -> void:
	var cartes = load("res://scripts/cartes.gd").CARTES
	var b: Button = await attendre_bouton("Découverte guidée", 2.0)
	if not verifier(b != null, "l'accueil propose « Découverte guidée »"):
		return
	await cliquer(b, "Découverte guidée")
	var fin := Time.get_ticks_msec() + int(ATTENTE_CARTE * 1000)
	while Time.get_ticks_msec() < fin and (current_scene == null or current_scene.scene_file_path == String(ProjectSettings.get_setting("application/run/main_scene"))):
		await process_frame
	var ouverte := String(current_scene.scene_file_path) if current_scene != null else ""
	if not verifier(await attendre_scene(ouverte), "la découverte ouvre sa carte (%s)" % ouverte):
		return
	await _secondes(3.0)
	montrer_les_boutons()
	var aller: Button = null
	for essai_n in 3:
		await touche(KEY_F2)
		await _images(10)
		aller = await _y_aller("siege")
		if aller != null:
			break
	if not verifier(aller != null, "F2 : la liste des chapitres, « Y aller » du grand siège"):
		montrer_les_boutons()
		return
	await cliquer(aller, "Y aller (L'aube du grand siège)")
	var siege := String(cartes["grand_siege"]["scene"]) if cartes.has("grand_siege") else ""
	if not verifier(await attendre_scene(siege), "le grand siège s'ouvre (%s)" % siege):
		return
	await _secondes(5.0)
	montrer_les_boutons()
	await touche(KEY_W, 1.0)
	await _revenir_a_l_accueil("grand siège")


func _y_aller(chapitre: String) -> Button:
	var onglets: TabContainer = null
	var pile: Array = [root]
	while not pile.is_empty():
		var n: Node = pile.pop_back()
		if n is TabContainer and (n as Control).is_visible_in_tree() and n.has_node(chapitre):
			onglets = n
			break
		pile.append_array(n.get_children())
	if onglets == null:
		return null
	var page := onglets.get_node(chapitre) as Control
	var i := page.get_index()
	if onglets.current_tab != i:
		var barre := onglets.get_tab_bar()
		var r := barre.get_tab_rect(i)
		await cliquer_au(barre.get_global_transform() * r.get_center(), "onglet " + onglets.get_tab_title(i))
		await _images(5)
	return trouver("Y aller", page)


# ---------- second lancement ----------

func _retour() -> void:
	var essai := String(load("res://scripts/cartes.gd").CARTES["essai"]["scene"])
	var avant: Dictionary = {}
	if FileAccess.file_exists(ETAT):
		avant = JSON.parse_string(FileAccess.get_file_as_string(ETAT))
	verifier(not avant.is_empty(), "le premier lancement a laissé son état")
	verifier_partie(_etat_de("essai").begins_with("Niveau"), "après fermeture, l'accueil dit la partie : « %s »" % _etat_de("essai"))
	await cliquer(_bouton_de_carte("essai"), "Carte d'essai")
	if not verifier(await attendre_scene(essai), "la partie d'essai se rouvre"):
		return
	await _secondes(3.0)
	if avant.has("niveau"):
		verifier(_niveau() == int(avant["niveau"]), "même niveau qu'à la fermeture : %d (noté %d)" % [_niveau(), int(avant["niveau"])])
	if avant.has("histoire"):
		var maintenant := _histoire()
		noter("histoire à la réouverture : %s (à la fermeture : %s)" % [maintenant, avant["histoire"]])
		verifier_partie(maintenant.get_slice(",", 0) == String(avant["histoire"]).get_slice(",", 0), "la même quête de l'histoire à la réouverture : %s" % maintenant)
	await touche(KEY_W, 1.0)
	await touche(KEY_ESCAPE)
	var q := await attendre_bouton("Quitter", 10.0)
	if verifier(q != null, "le menu a « Quitter »"):
		noter("BILAN avant « Quitter » : %d échec(s)" % _echecs)
		await cliquer(q, "Quitter")
		await _secondes(5.0)
		verifier(false, "« Quitter » n'a pas fermé le jeu en 5 s")


# ---------- toutes les cartes ----------

func _cartes() -> void:
	var cartes: Dictionary = load("res://scripts/cartes.gd").CARTES
	for carte: String in cartes:
		var b := _bouton_de_carte(carte)
		if b == null:
			noter("%s : pas dans le menu" % carte)
			continue
		await cliquer(b, String(b.text))
		if verifier(await attendre_scene(String(cartes[carte]["scene"])), "%s s'ouvre (%s)" % [carte, cartes[carte]["scene"]]):
			await _secondes(2.0)
			if not await _revenir_a_l_accueil(carte):
				return
		else:
			return


# ---------- la chaîne de l'histoire ----------

const PAR_ETAPE_S := 25.0


func _chaine() -> void:
	var cartes: Dictionary = load("res://scripts/cartes.gd").CARTES
	var essai := String(cartes["essai"]["scene"])
	await cliquer(_bouton_de_carte("essai"), "Carte d'essai")
	if not verifier(await attendre_scene(essai), "la carte d'essai s'ouvre, partie neuve"):
		return
	await _secondes(3.0)
	var h := root.get_node_or_null("Histoire")
	if not verifier(h != null and h.get("deroulement") != null, "l'histoire est là"):
		return
	var d = h.deroulement
	var joueur := root.get_node("Joueur")
	joueur.personnage.immortel = true
	noter("CHAÎNE pilote : héros immortel ; départ : %s" % _histoire())
	var jusqu_a := 18
	for a in OS.get_cmdline_user_args():
		if a.begins_with("jusqu_a="):
			jusqu_a = int(a.substr(8))
	var finies := 0          # quêtes finies sans rien forcer, à la suite
	var premier_blocage := ""
	var forcees: Array[String] = []
	var derniere := ""
	for garde in 200:
		var q: Dictionary = d.quete_en_cours()
		var e: Dictionary = d.etape_en_cours()
		if q.is_empty() or e.is_empty() or int(q.get("numero", 0)) > jusqu_a:
			break
		var cle: String = d.cle_de_l_etape()
		if cle == derniere:
			continue
		derniere = cle
		noter("CHAÎNE étape %s (%s) : %s" % [cle, e.get("type", "?"), e.get("journal", "")])
		var fait := await _faire_l_etape(h, d, e)
		await _images(10)
		if d.cle_de_l_etape() == cle:  # toujours là : bloquée
			var raison := "%s (%s) : %s" % [cle, e.get("type", "?"), fait if fait != "" else "rien ne l'a finie en %d s" % int(PAR_ETAPE_S)]
			noter("CHAÎNE BLOQUE %s" % raison)
			if premier_blocage == "":
				premier_blocage = raison
			forcees.append(cle)
			if e.get("type", "") == "choisir" and not e.get("options", []).is_empty():
				d.choisir(str(e["options"][0]["id"]))
			else:
				d.finir_etape(str(e.get("id", "")))
			await _images(5)
		if premier_blocage == "" and d.quete_en_cours().get("numero", -1) != q.get("numero", -1):
			finies = int(q.get("numero", 0))
		if current_scene == null or current_scene.scene_file_path != essai:
			await _revenir_a_l_essai(essai)
	var fin: bool = d.quete_en_cours().is_empty() or int(d.quete_en_cours().get("numero", 0)) > jusqu_a
	noter("CHAÎNE : quêtes 1 à %d sans rien forcer, %s ; %d étape(s) forcée(s)%s ; fin de l'histoire %s" % [finies,
		"bloque à " + premier_blocage if premier_blocage != "" else "aucun blocage", forcees.size(),
		" : " + ", ".join(PackedStringArray(forcees)) if not forcees.is_empty() else "", "atteinte" if fin else "pas atteinte (%s)" % _histoire()])
	noter("CHAÎNE fin : %s" % ("atteinte" if fin else "pas atteinte"))


func _revenir_a_l_essai(essai: String) -> void:
	noter("CHAÎNE retour à la carte d'essai depuis %s" % (current_scene.scene_file_path if current_scene != null else "?"))
	if await _revenir_a_l_accueil("chaîne"):
		await cliquer(_bouton_de_carte("essai"), "Carte d'essai")
		await attendre_scene(essai)
		await _secondes(2.0)


func _poser_le_heros(p: Vector3) -> void:
	var heros := _heros()
	if heros == null:
		return
	heros.global_position = p + Vector3.UP * 0.5
	if heros is CharacterBody3D:
		(heros as CharacterBody3D).velocity = Vector3.ZERO
	await _images(20)


func _pnjs_de(ids: Array) -> Array:
	var L: Array = []
	for n: Node in get_nodes_in_group("pnj"):
		if n is Node3D and str(n.get("id_pnj")) in ids and (not n.has_method("est_vivant") or n.est_vivant()):
			L.append(n)
	return L


## Fait l'étape comme un joueur pressé. Renvoie ce qui manque, "" si rien n'est à dire.
func _faire_l_etape(h: Node, d, e: Dictionary) -> String:
	var cle: String = d.cle_de_l_etape()
	var fin := Time.get_ticks_msec() + int(PAR_ETAPE_S * 1000)
	var dit := ""
	while Time.get_ticks_msec() < fin and d.cle_de_l_etape() == cle:
		var reperes: Array = h.reperes_de_secours() if h.has_method("reperes_de_secours") else []
		var type := str(e.get("type", ""))
		if not reperes.is_empty():
			noter("CHAÎNE   repère de secours : le héros s'y pose")
			await _poser_le_heros((reperes[0]["noeud"] as Node3D).global_position)
		elif type == "aller" and e.get("lieu") is Array:
			await _poser_le_heros(Vector3(e["lieu"][0], e["lieu"][1], e["lieu"][2]))
		elif type == "aller" and e.has("carte"):
			var cartes: Dictionary = load("res://scripts/cartes.gd").CARTES
			if not cartes.has(str(e["carte"])):
				return "carte %s inconnue" % e["carte"]
			if await _revenir_a_l_accueil("chaîne") and _bouton_de_carte(str(e["carte"])) != null:
				await cliquer(_bouton_de_carte(str(e["carte"])), str(e["carte"]))
				await attendre_scene(String(cartes[str(e["carte"])]["scene"]))
				await _secondes(3.0)
			else:
				return "pas de bouton pour la carte %s" % e["carte"]
		elif type in ["parler", "porter"] or (type == "choisir" and e.get("options", []).any(func(o: Dictionary) -> bool: return o.has("qui"))):
			var qui := str(e.get("qui", ""))
			if type == "choisir":
				qui = str(e["options"].filter(func(o: Dictionary) -> bool: return o.has("qui"))[0]["qui"])
			var id := _pnj_de_qui(qui)
			var L := _pnjs_de([id])
			if L.is_empty():
				return "personne ici pour %s (pnj %s)" % [qui, id]
			await _poser_le_heros((L[0] as Node3D).global_position + Vector3(1.5, 0, 0))
			var r: String = h.replique(id, false)
			noter("CHAÎNE   parle à %s : %s" % [qui, r.left(80)])
			if type == "porter" and d.cle_de_l_etape() == cle:
				return "il faut %s dans le sac" % e.get("objet", "?")
		elif type == "battre" and e.has("cible"):
			var ids: Array = e["cible"] if e["cible"] is Array else [e["cible"]]
			var L := _pnjs_de(ids)
			if L.is_empty():
				dit = "aucun %s vivant sur la carte" % "/".join(PackedStringArray(ids))
				await _secondes(1.0)
				continue
			await _poser_le_heros((L[0] as Node3D).global_position + Vector3(3, 0, 0))
			for n in L:
				if n.has_method("subir_degats"):
					n.subir_degats(1000000)
			await _secondes(1.0)
		else:
			dit = "à jouer pour de vrai : %s" % (e.get("trace", e.get("quete", e.get("script", type))))
			await _secondes(1.0)
	return dit


func _pnj_de_qui(qui: String) -> String:
	return String(load("res://scripts/histoire/recit.gd").pnj_de(qui))


# ---------- Jeanzantest : Luthien donne une quête ----------

func _jeanzantest() -> void:
	var cartes: Dictionary = load("res://scripts/cartes.gd").CARTES
	if not verifier(_bouton_de_carte("jeanzantest") != null, "l'accueil a le bouton Jeanzantest"):
		return
	await cliquer(_bouton_de_carte("jeanzantest"), "Jeanzantest")
	if not verifier(await attendre_scene(String(cartes["jeanzantest"]["scene"])), "Jeanzantest s'ouvre"):
		return
	await _secondes(3.0)
	var luthien: Node3D = null
	for n: Node in get_nodes_in_group("pnj_amicaux"):
		if n is Node3D and ((str(n.get("id_pnj")) == "pnj_villageoise" or str(n.get("id_pnj")).to_lower().contains("luthien")) or String(n.name).to_lower().contains("luthien")):
			luthien = n
			break
	if verifier(luthien != null, "Luthien est sur la carte"):
		var heros := _heros()
		var camera := root.get_viewport().get_camera_3d()
		var ouvert := false
		for essai_n in 3:
			if heros != null and camera != null:
				var devant := -camera.global_transform.basis.z
				devant.y = 0.0
				devant = devant.normalized() if devant.length() > 0.1 else Vector3.FORWARD
				heros.global_position = luthien.global_position - devant * (2.5 + essai_n)
				if heros is CharacterBody3D:
					(heros as CharacterBody3D).velocity = Vector3.ZERO
				await _secondes(1.0)
				camera = root.get_viewport().get_camera_3d()
			var visee := luthien.global_position + Vector3.UP * 1.1
			if camera == null or camera.is_position_behind(visee):
				noter("Luthien derrière la caméra")
				continue
			var p := camera.unproject_position(visee)
			noter("clic droit sur Luthien en %d, %d" % [p.x, p.y])
			for appui in [true, false]:
				var e := InputEventMouseButton.new()
				e.button_index = MOUSE_BUTTON_RIGHT
				e.pressed = appui
				e.button_mask = MOUSE_BUTTON_MASK_RIGHT if appui else 0
				e.position = _vers_fenetre(p)
				e.global_position = e.position
				Input.parse_input_event(e)
				await _images(2)
			await _secondes(1.0)
			if trouver("Accepter") != null or trouver("Qu'ils viennent") != null:
				ouvert = true
				break
		montrer_les_boutons()
		if verifier(ouvert, "clic droit sur Luthien : son dialogue s'ouvre"):
			var accepter := trouver("Accepter")
			if accepter == null:
				accepter = trouver("Qu'ils viennent")
			var avant := _journal.size()
			await cliquer(accepter, accepter.text)
			await _secondes(2.0)
			var vu := false
			for l in _journal.slice(avant):
				if l.contains("quete") or l.contains("quête") or l.contains("vague"):
					noter("journal : " + l)
					vu = true
			verifier(vu, "Luthien donne sa quête (une ligne de quête au journal)")
	await _revenir_a_l_accueil("Jeanzantest")
	var quitter := trouver("Quitter")
	if quitter != null:
		noter("BILAN avant « Quitter » : %d échec(s)" % _echecs)
		await cliquer(quitter, "Quitter")
		await _secondes(5.0)
