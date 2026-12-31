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
##   boutons : chaque ligne de la liste « À tester » livrée : « Y aller », où il emmène, ce que dit
##             le terminal, puis « Revenir » s'il y en a un. Une ligne « BOUTON … » par ligne.
##   vague2  : dix fois la vague de la quête 2, héros de niveau 1 et équipement d'une partie neuve,
##             horloge du monde allumée comme chez un joueur ; un pilote simple se bat (lignes VAGUE2).
##             Avec --fixed-fps 60, le jeu tourne aussi vite que le processeur.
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
		if a.begins_with("limite_s="):
			_fin_ms = Time.get_ticks_msec() + int(float(a.substr(9)) * 1000.0)
		if a.begins_with("style="):
			_style = a.substr(6)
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
			"boutons":
				await _boutons()
			"vague2":
				await _vague2()
			"gros":
				await _gros()
			"moyen":
				await _moyen()
			"facon":
				await _au_banc_des_facons()
			"images":
				await _images_de_l_histoire()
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
	# L'état de la partie d'essai, avant de la quitter : le grand siège a la sienne
	var etat := {"niveau": _niveau(), "histoire": _histoire()}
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
var _fin_ms := 1 << 62  # « limite_s=N » : tout s'arrête là, le bilan écrit
var _seul_geste := ""
var _style := "moyen"  # « style=applique » : les gros joués par le pilote de leur test, qui sait la règle  # non vide : le seul geste lancé (avec l'attaque automatique)
var _secours_dit := ""  # l'étape dont le repère de secours est déjà dit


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
	(load("res://scripts/horloge_du_monde.gd") as GDScript).set("imposee", 1)  # comme chez un joueur
	noter("CHAÎNE pilote : héros immortel, horloge du monde allumée ; départ : %s" % _histoire())
	var jusqu_a := 18
	for a in OS.get_cmdline_user_args():
		if a.begins_with("jusqu_a="):
			jusqu_a = int(a.substr(8))
		if a.begins_with("depuis="):  # pour reprendre plus loin : ce qui précède est fait d'office
			d.preparer(int(a.substr(7)))
			await _secondes(3.0)
			for b in OS.get_cmdline_user_args():
				if b.begins_with("a_l_etape="):  # et, dans la quête, les étapes d'avant celle-ci
					for garde in 20:
						if str(d.etape_en_cours().get("id", "")) == b.substr(10) or d.etape_en_cours().is_empty():
							break
						noter("CHAÎNE pilote : étape %s faite d'office" % d.cle_de_l_etape())
						d.finir_etape(str(d.etape_en_cours().get("id", "")))
						await _images(5)
			noter("CHAÎNE pilote : reprise à la quête %s, ce qui précède fait d'office ; %s" % [a.substr(7), _histoire()])
			for b in OS.get_cmdline_user_args():
				if b.begins_with("matos="):
					await _equiper(b.substr(6), d, "CHAÎNE pilote")
	var finies := 0          # quêtes finies sans rien forcer, à la suite
	var premier_blocage := ""
	var forcees: Array[String] = []
	var derniere := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("limite_s="):
			_fin_ms = Time.get_ticks_msec() + int(float(a.substr(9)) * 1000.0)
	for garde in 200:
		if Time.get_ticks_msec() >= _fin_ms:
			noter("CHAÎNE limite de temps atteinte, sur %s" % d.cle_de_l_etape())
			break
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
		if fait.begins_with("forcé") and d.cle_de_l_etape() != cle:
			noter("CHAÎNE BLOQUE %s (%s) : %s" % [cle, e.get("type", "?"), fait])
			if premier_blocage == "":
				premier_blocage = "%s : %s" % [cle, fait]
			forcees.append(cle)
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
		if d.quete_en_cours().get("numero", -1) != q.get("numero", -1):
			if premier_blocage == "":
				finies = int(q.get("numero", 0))
			noter("CHAÎNE : quêtes 1 à %d sur 18 franchies%s ; %d étape(s) forcée(s) jusqu'ici%s" % [int(q.get("numero", 0)),
				" sans rien forcer" if premier_blocage == "" else ", la chaîne vraie s'arrête à la %d (%s)" % [finies + 1, premier_blocage],
				forcees.size(), " : " + ", ".join(PackedStringArray(forcees)) if not forcees.is_empty() else ""])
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
	while Time.get_ticks_msec() < mini(fin, _fin_ms) and d.cle_de_l_etape() == cle:
		var reperes: Array = h.reperes_de_secours() if h.has_method("reperes_de_secours") else []
		var type := str(e.get("type", ""))
		if cle == "14_vorndrak/vorndrak" and get_first_node_in_group("duel_dragons") != null:
			dit = await _vorndrak(d, cle)
			break
		elif cle.begins_with("04_") and get_first_node_in_group("histoire_phare") != null:
			dit = await _au_phare(d, e, cle)
			if d.cle_de_l_etape() == cle:
				break
		elif not reperes.is_empty():
			if _secours_dit != cle:
				_secours_dit = cle
				noter("CHAÎNE   repère de secours : le héros s'y pose (%d repère(s))" % reperes.size())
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
			var la := (L[0] as Node3D).global_position
			if heros_loin_de(la, 40.0):
				await _poser_le_heros(_sol_a(la + Vector3(25, 0, 0)))
			noter("CHAÎNE   il se bat contre %s, avec sa barre (immortel)" % "/".join(PackedStringArray(ids)))
			var r := await _jouer_la_vague(d, cle, la, true, 45.0)
			noter("CHAÎNE   combat : %s en %.0f s de jeu, %d tués" % [r["cause"], r["duree"], r["tues"]])
			await _secondes(1.0)
			if d.cle_de_l_etape() == cle:
				for n in _pnjs_de(ids):
					if n.has_method("subir_degats"):
						n.subir_degats(1000000)
				await _secondes(1.0)
				return "forcé : coup de pilote après le combat (%s)" % r["cause"]
			return ""
		elif str(e.get("trace", "")).contains("porte\\] refermée"):
			dit = await _fermer_une_porte()
			await _secondes(2.0)
		elif str(e.get("trace", "")).contains("\\[vagues\\]") or (type == "tenir" and str(e.get("trace", "")).contains("vague")):
			noter("CHAÎNE   la vague : il se bat pour de vrai (immortel), jusqu'à ce que le jeu change d'étape")
			var r := {}
			for v in 12:
				r = await _jouer_la_vague(d, cle)
				noter("CHAÎNE   vague %d : %s en %.0f s de jeu (%.0f s de machine, %.0f s en pause), %d tués" % [v + 1, r["cause"], r["duree"], r["reel"], r["pause"], r["tues"]])
				if d.cle_de_l_etape() != cle or not r["tenue"]:
					break
			await _secondes(2.0)
			if d.cle_de_l_etape() == cle:
				dit = "vague jouée (%s), l'étape ne finit pas" % r.get("cause", "?")
				break
		elif _village(h) != null and str(e.get("id", "")) in ["tables", "portes", "plancher"]:
			dit = await _fouiller_le_village(d, e, cle)
		elif e.get("lieu") is Array and type in ["script", "battre", "tenir", "attendre", "choisir"]:
			dit = await _jouer_au_lieu(d, e, cle)
			break
		else:
			dit = "à jouer pour de vrai : %s" % (e.get("trace", e.get("quete", e.get("script", type))))
			await _secondes(1.0)
	return dit


func heros_loin_de(p: Vector3, m: float) -> bool:
	var heros := _heros()
	return heros == null or heros.global_position.distance_to(p) > m


## Court (W tenu) vers [param cible] par les chemins de la carte ; s'arrête à 2 m, quand
## l'étape change, ou bloqué 3 s. Le temps compte en images de jeu.
func _courir_vers(cible: Vector3, d, cle: String, max_s := 90.0) -> String:
	var heros := _heros() as CharacterBody3D
	var nav := get_first_node_in_group("navigations_ennemis")
	var route := PackedVector3Array()
	if nav != null and nav.est_prete():
		route = nav.chemin(heros.global_position, cible)
	var t := 0.0
	var avant := INF
	var t_avant := 0.0
	var dit := ""
	_cle_tenue(KEY_W, true)
	while t < max_s and d.cle_de_l_etape() == cle and Time.get_ticks_msec() < _fin_ms:
		await physics_frame
		if paused:
			continue
		t += 1.0 / float(Engine.physics_ticks_per_second)
		while route.size() > 1 and ((route[0] - heros.global_position) * Vector3(1, 0, 1)).length() < 1.2:
			route.remove_at(0)
		var reste := ((cible - heros.global_position) * Vector3(1, 0, 1)).length()
		if reste < 2.0:
			break
		var vise := ((route[0] if not route.is_empty() else cible) - heros.global_position) * Vector3(1, 0, 1)
		if vise.length() > 0.05:
			heros.tourner(wrapf(atan2(vise.x, vise.z) - float(heros.get("cap")), -PI, PI))
		if t - t_avant >= 3.0:
			if avant - reste < 0.5:
				dit = "bloqué à %.0f m du but, en %s" % [reste, heros.global_position.snapped(Vector3.ONE * 0.1)]
				break
			avant = reste
			t_avant = t
	_cle_tenue(KEY_W, false)
	await _images(5)
	return dit


func _noeud_au_script(depuis: Node, fin: String) -> Node:
	var sc: Script = depuis.get_script()
	if sc != null and sc.resource_path.ends_with(fin):
		return depuis
	for c in depuis.get_children():
		var n := _noeud_au_script(c, fin)
		if n != null:
			return n
	return null


## Les gros, joués par le pilote de leur test (celui qui sait la règle) : les orages avec
## les lances, Garm autour des pierres, le roi du tumulus avec la couronne sur un tombeau.
func _avec_le_pilote_du_test(d, e: Dictionary, cle: String) -> String:
	var heros := _heros() as CharacterBody3D
	var perso = root.get_node("Joueur").personnage
	var lieu := Vector3(float(e["lieu"][0]), float(e["lieu"][1]), float(e["lieu"][2]))
	var LieuVivant: GDScript = load("res://scripts/lieux/lieu_vivant.gd")
	var quoi := "garm" if cle.ends_with("/garm") else str(e.get("cible", ""))
	if heros_loin_de(lieu, 50.0):
		await _poser_le_heros(_sol_a(lieu + Vector3(40, 0, 0)))
	await _courir_vers(lieu, d, cle, 40.0)
	var pilote = null
	var t := 0.0
	var dit_a := -10.0
	while d.cle_de_l_etape() == cle and t < 300.0 and Time.get_ticks_msec() < _fin_ms and perso.est_vivant():
		await physics_frame
		if paused:
			continue
		var dt := 1.0 / float(Engine.physics_ticks_per_second)
		t += dt
		if pilote == null:
			match quoi:
				"gardien_orages":
					var l: Node3D = LieuVivant.trouver(self, "orages")
					if l != null:
						pilote = load("res://scripts/lieux/orages/pilote_orages.gd").new(heros, l, "lances")
				"roi_du_tumulus":
					var l: Node3D = LieuVivant.trouver(self, "tumulus")
					if l != null:
						pilote = load("res://scripts/lieux/tumulus/pilote_tumulus.gd").new(heros, l)
				"garm":
					var cour := _noeud_au_script(current_scene, "cour_de_garm.gd") if current_scene != null else null
					if cour != null and cour.get("combat") != null and is_instance_valid(cour.combat.get("garm")):
						pilote = load("res://scripts/mondes/garm/pilote_garm.gd").new(heros, cour, cour.combat.garm, "tours")
			if pilote != null:
				noter("CHAÎNE   %s : le pilote de son test prend la main, en %s" % [quoi, heros.global_position.snapped(Vector3.ONE * 0.1)])
			elif t - dit_a >= 15.0:
				dit_a = t
				noter("CHAÎNE   %s : pas encore de quoi le jouer (lieu ou cour absents), héros en %s" % [quoi, heros.global_position.snapped(Vector3.ONE * 0.1)])
			continue
		if quoi == "roi_du_tumulus":
			pilote.jouer()
		else:
			pilote.jouer(dt)
	if pilote != null:
		if quoi == "roi_du_tumulus":
			pilote.lacher_tout()
		else:
			pilote.tout_relacher()
	var fin := "%s en %.0f s de jeu, vie %d/%d" % ["gagné" if d.cle_de_l_etape() != cle else ("mort" if not perso.est_vivant() else "pas fini"),
		t, perso.obtenir_pv(), perso.obtenir_pv_max()]
	noter("CHAÎNE   %s, pilote du test : %s" % [quoi, fin])
	return "" if d.cle_de_l_etape() != cle else "pilote du test : " + fin


## Une étape jouée sur place : il y entre en courant, puis se bat avec ce qu'il a
## (immortel) ou reste là, jusqu'à ce que le jeu change d'étape.
func _jouer_au_lieu(d, e: Dictionary, cle: String) -> String:
	if _style == "applique" and (str(e.get("cible", "")) in ["gardien_orages", "roi_du_tumulus"] or cle.ends_with("/garm")):
		return await _avec_le_pilote_du_test(d, e, cle)
	var lieu := Vector3(float(e["lieu"][0]), float(e["lieu"][1]), float(e["lieu"][2]))
	var rayon := float(e.get("rayon_m", 20.0))
	if heros_loin_de(lieu, rayon + 30.0):
		await _poser_le_heros(_sol_a(lieu + Vector3(rayon + 15.0, 0, 0)))
		noter("CHAÎNE   posé à %.0f m du lieu (%s), il y entre en courant" % [rayon + 15.0, lieu])
	var dit := await _courir_vers(lieu, d, cle)
	if d.cle_de_l_etape() != cle:
		noter("CHAÎNE   au lieu : l'étape a changé en y entrant")
		return ""
	if dit != "":
		noter("CHAÎNE   en y allant : %s" % dit)
	if heros_loin_de(lieu, maxf(rayon * 0.8, 8.0)) and d.cle_de_l_etape() == cle:
		noter("CHAÎNE   pas arrivé à pied : posé au bord du lieu (le chemin de la carte ne l'y mène pas)")
		await _poser_le_heros(_sol_a(lieu + Vector3(minf(rayon * 0.5, 10.0), 0, 0)))
	var trace := str(e.get("trace", ""))
	var grands: Array = []
	if trace.contains("boss") or str(e.get("cible", "")).contains("boss"):
		grands.append("boss")
	if trace.contains("dragon volant"):
		grands.append("dragons_volants")
	if str(e.get("script", "")).contains("melusine"):
		# « Le héros revient près d'elle » : là où elle est, pas au lieu de la fiche.
		var elle: Node3D = null
		for n in get_nodes_in_group("pnj_amicaux"):
			if str(n.get("id_pnj")) == "pnj_enchanteresse" and n is Node3D:
				elle = n
		if elle != null:
			noter("CHAÎNE   Mélusine est en %s : il va près d'elle" % elle.global_position.snapped(Vector3.ONE * 0.1))
			await _poser_le_heros(_sol_a(elle.global_position + Vector3(12, 0, 0)))
			await _courir_vers(elle.global_position + Vector3(2, 0, 0), d, cle, 30.0)
			var fin := Time.get_ticks_msec() + 60000
			while d.cle_de_l_etape() == cle and Time.get_ticks_msec() < fin:
				await _secondes(1.0)
			return "" if d.cle_de_l_etape() != cle else "près de Mélusine, rien ne finit l'étape"
	noter("CHAÎNE   au lieu ; il se bat avec sa barre, ou attend (immortel)%s" % (" ; il attend aussi %s, où qu'ils soient" % ", ".join(PackedStringArray(grands)) if not grands.is_empty() else ""))
	var r := await _jouer_la_vague(d, cle, lieu, true, maxf(rayon, 40.0), grands)
	noter("CHAÎNE   au lieu : %s en %.0f s de jeu, %d tués" % [r["cause"], r["duree"], r["tues"]])
	return "" if d.cle_de_l_etape() != cle else "au lieu, rien ne finit l'étape (%s)" % r["cause"]


## Quête 14 : Vorndrak en vol. Le pilote des tests (duel_dragons/pilote_dragons.gd) joue
## chaque image : au sol, il court au tremplin de combat le plus proche ; en vol, voler().
func _vorndrak(d, cle: String) -> String:
	var duel := get_first_node_in_group("duel_dragons")
	var heros := _heros() as CharacterBody3D
	var Pilote: GDScript = load("res://scripts/duel_dragons/pilote_dragons.gd")
	var pilote = Pilote.new(heros, duel)
	var vol: Node = heros.get_node("VolPlane")
	var volant: Node = duel.get("combat")
	var t := 0.0
	var decollages := 0
	var en_l_air := false
	var dit_a := -10.0
	noter("CHAÎNE   Vorndrak : le pilote des dragons (tests) prend la main ; tremplins sur la carte : %d" % get_nodes_in_group("tremplin").size())
	while d.cle_de_l_etape() == cle and t < 600.0 and Time.get_ticks_msec() < _fin_ms:
		await physics_frame
		if paused:
			continue
		var dt := 1.0 / float(Engine.physics_ticks_per_second)
		t += dt
		if vol.en_vol_de_combat():
			if not en_l_air:
				decollages += 1
				noter("CHAÎNE   Vorndrak : en vol de combat (%d), en %s" % [decollages, heros.global_position.snapped(Vector3.ONE * 0.1)])
			en_l_air = true
			pilote.voler(dt)
		else:
			if en_l_air:
				noter("CHAÎNE   Vorndrak : posé, en %s" % heros.global_position.snapped(Vector3.ONE * 0.1))
			en_l_air = false
			Pilote.tout_relacher()
			var plus_pres: Node3D = null
			for tr in get_nodes_in_group("tremplin"):
				if tr is Node3D and bool(tr.get("vol_de_combat")) and (plus_pres == null or tr.global_position.distance_to(heros.global_position) < plus_pres.global_position.distance_to(heros.global_position)):
					plus_pres = tr
			if plus_pres != null:
				var vers := (plus_pres.global_position - heros.global_position) * Vector3(1, 0, 1)
				if vers.length() > 0.05:
					heros.tourner(wrapf(atan2(vers.x, vers.z) - float(heros.get("cap")), -PI, PI))
				Input.action_press("avancer")
			if t - dit_a >= 15.0:
				dit_a = t
				var tous: Array[String] = []
				for tr in get_nodes_in_group("tremplin"):
					if tr is Node3D:
						tous.append("%s %s%s" % [tr.get("nom"), (tr as Node3D).global_position.snapped(Vector3.ONE * 0.1), " (combat)" if bool(tr.get("vol_de_combat")) else ""])
				noter("CHAÎNE   Vorndrak : %s au sol en %s ; tremplin de combat %s ; tous : %s" % [heros.name, heros.global_position.snapped(Vector3.ONE * 0.1),
					plus_pres.global_position.snapped(Vector3.ONE * 0.1) if plus_pres != null else "aucun", ", ".join(PackedStringArray(tous))])
	Pilote.tout_relacher()
	var vie := ""
	if volant != null and is_instance_valid(volant.get("cible")):
		var p = volant.cible.personnage
		vie = "vie de Vorndrak %d/%d" % [p.obtenir_pv(), p.obtenir_pv_max()]
	noter("CHAÎNE   Vorndrak : %.0f s de jeu, %d vol(s) ; %s" % [t, decollages, vie])
	return "" if d.cle_de_l_etape() != cle else "Vorndrak vivant après %.0f s (%d vols, %s)" % [t, decollages, vie]


func _village(_h: Node) -> Node:
	var Acte: GDScript = load("res://scripts/histoire/acte1a/acte1a.gd") if ResourceLoader.exists("res://scripts/histoire/acte1a/acte1a.gd") else null
	var acte: Node = Acte.ici(current_scene) if Acte != null and current_scene != null else null
	return acte.get("village") if acte != null else null


# Comme un joueur qui fouille : d'une table à l'autre, puis chaque porte, puis la trappe ;
# l'enfant sorti, il revient vers Isaure au pas, en l'attendant.
func _fouiller_le_village(d, e: Dictionary, cle: String) -> String:
	var village := _village(null)
	var heros := _heros()
	var a_voir: Array = []
	match str(e.get("id", "")):
		"tables":
			a_voir = village.get("tables")
		"portes":
			a_voir = village.get("portes")
		"plancher":
			a_voir = [village.get("trappe")]
	for chose in a_voir:
		if d.cle_de_l_etape() != cle or not is_instance_valid(chose):
			break
		noter("CHAÎNE   fouille : %s" % (chose as Node).name)
		await _poser_le_heros((chose as Node3D).global_position + Vector3(1.2, 0, 1.2))
		await _secondes(1.0)
	if str(e.get("id", "")) == "plancher" and d.cle_de_l_etape() == cle:
		return await _ramener_l_enfant(village, d, cle)
	return "" if d.cle_de_l_etape() != cle else "fouillé, rien ne le dit"


# ---------- Quête 4, le phare : à pied et à la touche F, comme un joueur ----------

func _sol_a(p: Vector3, haut := 40.0) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * haut, p + Vector3.DOWN * 40.0)
	for j: Node in get_nodes_in_group("joueur"):
		if j is CollisionObject3D:
			q.exclude += [(j as CollisionObject3D).get_rid()]
	var r: Dictionary = (current_scene as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
	return r["position"] if r.has("position") else p


func _cle_tenue(code: Key, bas: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = bas
	Input.parse_input_event(e)


func _ou_au_phare(phare: Node3D, heros: Node3D) -> String:
	var l := phare.to_local(heros.global_position)
	var col := (heros as CharacterBody3D).get_last_slide_collision() if heros is CharacterBody3D else null
	return "local (%.2f, %.2f, %.2f), à %.2f m du centre, au sol %s%s" % [l.x, l.y, l.z, Vector2(l.x, l.z).length(),
		"oui" if (heros as CharacterBody3D).is_on_floor() else "non",
		", touche %s (normale %s)" % [(col.get_collider() as Node).name if col != null and col.get_collider() is Node else "?",
			col.get_normal().snapped(Vector3.ONE * 0.01)] if col != null else ""]


## Il marche (Maj + W tenus) d'un point à l'autre ; tourné vers chacun comme à la souris.
## Renvoie "" arrivé, sinon où il s'est arrêté.
func _marcher_par(points: Array, phare: Node3D, quoi: String) -> String:
	var heros := _heros() as CharacterBody3D
	_cle_tenue(KEY_SHIFT, true)
	_cle_tenue(KEY_W, true)
	var dit := ""
	for i in points.size():
		var cible: Vector3 = points[i]
		var t := 0.0
		var avant := INF
		var t_avant := 0.0
		while true:
			var vers := (cible - heros.global_position) * Vector3(1, 0, 1)
			if vers.length() < 0.45:
				break
			var cap := atan2(vers.x, vers.z)
			heros.tourner(wrapf(cap - float(heros.get("cap")), -PI, PI))
			await physics_frame
			t += 1.0 / float(Engine.physics_ticks_per_second)
			if t - t_avant >= 2.0:
				if avant - vers.length() < 0.25:
					dit = "%s : arrêté au point %d sur %d, %s" % [quoi, i + 1, points.size(), _ou_au_phare(phare, heros)]
					break
				avant = vers.length()
				t_avant = t
			if heros.global_position.y < phare.global_position.y - 3.0:
				dit = "%s : tombé, %s" % [quoi, _ou_au_phare(phare, heros)]
				break
		if dit != "":
			break
	_cle_tenue(KEY_W, false)
	_cle_tenue(KEY_SHIFT, false)
	await _images(10)
	return dit


## F, puis il ne bouge plus tant que le geste se fait. Frappé, il recommence (trois fois).
func _tenir_f(geste: Node, quoi: String, cle: String, d) -> String:
	for essai in 3:
		await touche(KEY_F)
		noter("CHAÎNE   F au %s : %s" % [quoi, "commencé" if geste.get("en_cours") else "rien ne commence (à portée : %s, permis : %s)" % [geste.a_portee(), geste.get("permis")]])
		if not geste.get("en_cours") and not geste.get("fini"):
			return "F ne fait rien au %s, %s" % [quoi, _ou_au_phare(get_first_node_in_group("histoire_phare"), _heros())]
		var fin := Time.get_ticks_msec() + int((float(geste.get("duree_s")) + 4.0) * 1000)
		while Time.get_ticks_msec() < fin and geste.get("en_cours"):
			await physics_frame
		await _secondes(1.0)
		if geste.get("fini") or d.cle_de_l_etape() != cle:
			return ""
		var ennemis: Array = []
		for n in get_nodes_in_group("pnj"):
			if n is Node3D and n.is_in_group("ennemis") and (n as Node3D).global_position.distance_to(_heros().global_position) < 15.0 \
					and n.has_method("est_vivant") and n.est_vivant() and n.has_method("subir_degats"):
				ennemis.append(n)
		noter("CHAÎNE   geste interrompu au %s ; %d ennemi(s) à 15 m, abattus de force" % [quoi, ennemis.size()])
		for n in ennemis:
			n.subir_degats(1000000)
		await _secondes(1.0)
	return "le geste du %s ne se finit pas en trois fois" % quoi


func _au_phare(d, e: Dictionary, cle: String) -> String:
	var phare := get_first_node_in_group("histoire_phare") as Node3D
	var heros := _heros()
	var reglages: Dictionary = phare.get("reglages")
	var h := float(phare.get("hauteur"))
	var r_tour := float(reglages["tour"]["rayon_m"])
	match str(e.get("id", "")):
		"cote":
			await _poser_le_heros(_sol_a(phare.to_global(Vector3(14, 0, 0))))
			var dit := await _marcher_par([phare.to_global(Vector3(7, 0, 0))], phare, "vers le phare")
			await _secondes(2.0)
			return dit
		"porte":
			if heros.global_position.distance_to(phare.to_global(Vector3(r_tour + 1.4, 0, 0))) > 3.0:
				await _poser_le_heros(_sol_a(phare.to_global(Vector3(r_tour + 1.6, 0, 0))))
			var dit := await _marcher_par([phare.to_global(Vector3(r_tour + 1.3, 0, 0))], phare, "à la porte")
			heros.tourner(wrapf(atan2(-1.0, 0.0) - float(heros.get("cap")), -PI, PI))
			return await _tenir_f(phare.get("porte"), "mur de la porte", cle, d) if dit == "" else dit
		"sommet":
			var rampe: Dictionary = reglages["rampe"]
			var R := float(rampe["rayon_m"])
			var n := int(rampe["marches"])
			var depart := deg_to_rad(float(rampe["depart_deg"]))
			var pas: Array = []
			for i in n:
				var t := (i + 0.5) / n
				var a := depart + t * float(rampe["tours"]) * TAU
				pas.append(phare.to_global(Vector3(cos(a), 0.0, sin(a)) * R + Vector3.UP * (t * h)))
			var a0 := depart - 0.35
			await _poser_le_heros(_sol_a(phare.to_global(Vector3(cos(a0), 0.0, sin(a0)) * R), 2.0))  # sous le premier tour de la rampe
			noter("CHAÎNE   phare : au pied de la rampe, %s ; il monte, au pas" % _ou_au_phare(phare, heros))
			var dit := await _marcher_par(pas, phare, "sur la rampe")
			if dit != "":
				return dit
			var fin_rampe := phare.to_local(heros.global_position)
			noter("CHAÎNE   phare : au bout de la rampe, %s ; vers le centre de la dalle" % _ou_au_phare(phare, heros))
			var vers_centre := Vector3(fin_rampe.x, 0, fin_rampe.z).normalized()
			dit = await _marcher_par([phare.to_global(vers_centre * (r_tour - 0.6) + Vector3.UP * h),
				phare.to_global(vers_centre * 1.2 + Vector3.UP * h)], phare, "de la rampe à la dalle")
			noter("CHAÎNE   phare : %s" % (dit if dit != "" else "sur la dalle, " + _ou_au_phare(phare, heros)))
			await _secondes(1.5)
			if dit != "" and d.cle_de_l_etape() == cle:
				noter("CHAÎNE   phare : il saute (Espace) vers la dalle, pour voir")
				_cle_tenue(KEY_W, true)
				await touche(KEY_SPACE)
				await _secondes(0.6)
				_cle_tenue(KEY_W, false)
				await _secondes(1.0)
				noter("CHAÎNE   phare : après le saut, %s" % _ou_au_phare(phare, heros))
			return dit
		"allumer":
			var foyer: Node = phare.get("foyer")
			if not foyer.a_portee():
				noter("CHAÎNE   phare : pas à portée du foyer, %s" % _ou_au_phare(phare, heros))
				return "pas à portée du foyer : %s" % _ou_au_phare(phare, heros)
			return await _tenir_f(foyer, "foyer", cle, d)
		"gardien":
			var fin := Time.get_ticks_msec() + 20000
			while Time.get_ticks_msec() < fin and (phare.get("gardien") == null or not is_instance_valid(phare.get("gardien"))):
				await _secondes(0.5)
			var g = phare.get("gardien")
			if g == null or not is_instance_valid(g):
				return "pas de gardien levé"
			noter("CHAÎNE   phare : le gardien est là, à %.1f m ; abattu de force, comme les autres « battre »" % (g as Node3D).global_position.distance_to(heros.global_position))
			g.subir_degats(1000000)
			await _secondes(2.0)
			return ""
	return "étape du phare inconnue : %s" % e.get("id", "")


const ISAURE := Vector3(77, 0, -15.2)  # acte1a.json, village_vide.enfant.isaure
const RAMENER_MAX_S := 240.0          # en temps de jeu

# L'enfant sorti, le héros court (W tenu, comme un joueur ; l'enfant va un peu moins vite) vers Isaure,
# tourné vers elle comme à la souris ; si l'enfant est à plus de 12 m, il l'attend sur place.
# Le temps compte en images de jeu, pas en secondes de la machine.
func _ramener_l_enfant(village: Node, d, cle: String) -> String:
	var heros := _heros() as CharacterBody3D
	var enfant: Node3D = village.get("enfant")
	var noms_etat := ["caché", "sort", "suit", "attend", "assis"]
	var t := 0.0
	var t_trappe := -1.0
	var dit_a := -10.0
	var w := false
	var nav := get_first_node_in_group("navigations_ennemis")
	var route := PackedVector3Array()
	var isaure: Vector3 = village.call("_isaure") if village.has_method("_isaure") else ISAURE  # là où le jeu la cherche
	noter("CHAÎNE   enfant : Isaure, pour le jeu, en %s ; arrivée à %s m d'elle" % [isaure.snapped(Vector3.ONE * 0.1), village.get("reglages")["enfant"]["arrivee_m"]])
	var suivi_t := 0.0
	var suivi_reste := INF
	var butees := 0
	var de_cote := 0.0
	while d.cle_de_l_etape() == cle and t < RAMENER_MAX_S:
		await physics_frame
		if paused:
			continue
		t += 1.0 / float(Engine.physics_ticks_per_second)
		var etat := int(village.get("etat"))
		if t_trappe < 0.0 and etat != 0:
			t_trappe = t
		var loin := heros.global_position.distance_to(enfant.global_position) if is_instance_valid(enfant) else -1.0
		var vers := (isaure - heros.global_position) * Vector3(1, 0, 1)
		# Par les chemins de la carte (ceux des ennemis), donc par la porte, pas à travers le mur.
		if route.is_empty() and nav != null and nav.est_prete():
			route = nav.chemin(heros.global_position, isaure)
			noter("CHAÎNE   enfant : chemin de la carte vers Isaure, %d points%s" % [route.size(), "" if route.size() > 0 else " (aucun : tout droit)"])
		while route.size() > 1 and ((route[0] - heros.global_position) * Vector3(1, 0, 1)).length() < 1.2:
			route.remove_at(0)
		var vise := ((route[0] if not route.is_empty() else isaure) - heros.global_position) * Vector3(1, 0, 1)
		var marcher := etat == 2 and loin < 12.0 and vers.length() > 3.0
		if de_cote > 0.0:  # il contourne : un quart de tour, 1,5 s
			de_cote -= 1.0 / float(Engine.physics_ticks_per_second)
			vise = vise.rotated(Vector3.UP, PI / 2.0 * (1 if butees % 2 == 1 else -1))
		if marcher and vise.length() > 0.05:
			heros.tourner(wrapf(atan2(vise.x, vise.z) - float(heros.get("cap")), -PI, PI))
		# Il bute : où, contre quoi, et ce qui reste du chemin ; puis il contourne.
		if not w:
			suivi_t = t
			suivi_reste = vers.length()
		elif t - suivi_t >= 3.0:
			if suivi_reste - vers.length() < 0.5 and de_cote <= 0.0:
				butees += 1
				var col := heros.get_last_slide_collision()
				noter("CHAÎNE   enfant : le héros bute (%d), en %s, à %.1f m d'Isaure, contre %s (normale %s) ; chemin restant %d points, prochain %s" % [butees,
					heros.global_position.snapped(Vector3.ONE * 0.1), vers.length(),
					(col.get_collider() as Node).name if col != null and col.get_collider() is Node else "rien", col.get_normal().snapped(Vector3.ONE * 0.01) if col != null else "-",
					route.size(), route[0].snapped(Vector3.ONE * 0.1) if not route.is_empty() else "-"])
				route = PackedVector3Array()  # un chemin neuf, d'ici
				de_cote = 1.5
			suivi_t = t
			suivi_reste = vers.length()
		if marcher != w:
			_cle_tenue(KEY_W, marcher)
			w = marcher
		if t - dit_a >= 10.0:
			dit_a = t
			noter("CHAÎNE   enfant, %.0f s de jeu (%.0f depuis la trappe) : héros %s, %s, à %.1f m d'Isaure ; enfant %s, %s, à %.1f m du héros" % [
				t, t - t_trappe if t_trappe >= 0.0 else -1.0, heros.global_position.snapped(Vector3.ONE * 0.1),
				"marche" if w else "arrêté", vers.length(), enfant.global_position.snapped(Vector3.ONE * 0.1) if is_instance_valid(enfant) else "?",
				noms_etat[etat] if etat < noms_etat.size() else str(etat), loin])
	_cle_tenue(KEY_W, false)
	var fin := "héros %s, à %.1f m d'Isaure ; enfant %s, état %s, à %.1f m du héros ; %.0f s de jeu, %.0f depuis la trappe ; le héros courait (W tenu), jamais posé" % [
		heros.global_position.snapped(Vector3.ONE * 0.1), ((isaure - heros.global_position) * Vector3(1, 0, 1)).length(),
		enfant.global_position.snapped(Vector3.ONE * 0.1) if is_instance_valid(enfant) else "?", int(village.get("etat")),
		heros.global_position.distance_to(enfant.global_position) if is_instance_valid(enfant) else -1.0, t, t - t_trappe]
	noter("CHAÎNE   enfant, à l'arrêt : %s" % fin)
	return "" if d.cle_de_l_etape() != cle else "l'enfant ne suit pas jusqu'à Isaure : " + fin


func _fermer_une_porte() -> String:
	var chateau := get_first_node_in_group("chateau_cassable")
	if chateau == null or chateau.get("portes") == null:
		return "pas de château à portes"
	for p in (chateau.get("portes") as Dictionary).values():
		if p.get("ouverte"):
			await _poser_le_heros((p as Node3D).global_position + Vector3(2, 0, 0))
			noter("CHAÎNE   il ferme la porte %s" % (p as Node).name)
			p.basculer()
			return ""
	return "aucune porte ouverte"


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


# ---------- Les boutons de la liste « À tester » ----------

func _rangees_a_tester() -> Array:
	var L: Array = []
	var pile: Array = [root]
	while not pile.is_empty():
		var n: Node = pile.pop_back()
		if n is HBoxContainer and n.has_node("Aller") and n.has_node("Texte") and n.has_node("Case"):
			L.append(n)
		pile.append_array(n.get_children())
	L.reverse()
	return L


func _boutons() -> void:
	var cartes: Dictionary = load("res://scripts/cartes.gd").CARTES
	var essai := String(cartes["essai"]["scene"])
	await cliquer(_bouton_de_carte("essai"), "Carte d'essai")
	if not verifier(await attendre_scene(essai), "la carte d'essai s'ouvre, partie neuve"):
		return
	await _secondes(3.0)
	var ids: Array[String] = []
	for r in _rangees_a_tester():
		ids.append(String(r.name))
	noter("BOUTONS : %d lignes dans la liste « À tester » : %s" % [ids.size(), ", ".join(PackedStringArray(ids))])
	var depart := _heros().global_position if _heros() != null else Vector3.ZERO
	var marchent := 0
	for id in ids:
		if current_scene == null or current_scene.scene_file_path != essai:
			await _revenir_a_l_essai(essai)
		await get_root_unpause()
		var rangee: Node = null
		for r in _rangees_a_tester():
			if String(r.name) == id:
				rangee = r
		var aller := await _bouton_de_quete_par_id(id)
		if rangee == null or aller == null:
			noter("BOUTON %s : NE MARCHE PAS — ligne ou bouton introuvable (liste fermée ?)" % id)
			continue
		var texte := String((rangee.get_node("Texte") as Control).get("text"))
		var heros := _heros()
		if heros != null:
			heros.global_position = depart
			if heros is CharacterBody3D:
				(heros as CharacterBody3D).velocity = Vector3.ZERO
			await _images(5)
		var avant_pos := heros.global_position if heros != null else Vector3.ZERO
		var avant := _journal.size()
		noter("BOUTON_DEBUT %s" % id)
		await cliquer(aller, "Y aller : " + texte)
		await _secondes(4.0)
		var ici := String(current_scene.scene_file_path) if current_scene != null else "?"
		heros = _heros()
		var bouge := heros.global_position.distance_to(avant_pos) if heros != null and ici == essai else 0.0
		var terminal := ""
		var refus := false
		for l in _journal.slice(avant):
			if l.begins_with("[terminal]") or l.begins_with("[essai]") or l.begins_with("[lieu]") or l.begins_with("[carte]"):
				if terminal == "":
					terminal = l.left(140)
				if l.contains("refus") or l.contains("inconnu") or l.contains("introuvable") or l.contains("impossible"):
					refus = true
					terminal = l.left(140)
		var emmene := "carte %s" % ici.get_file() if ici != essai else ("déplacé de %.0f m" % bouge if bouge > 1.0 else "sur place")
		var retour := "sans retour"
		var revenir: Button = trouver("Revenir")
		if revenir != null:
			var avant_r := _journal.size()
			await cliquer(revenir, "Revenir")
			await _secondes(3.0)
			var dit := ""
			for l in _journal.slice(avant_r):
				if l.begins_with("[terminal]"):
					dit = l.left(100)
					break
			retour = "Revenir cliqué%s" % (" : " + dit if dit != "" else "")
			if trouver("Revenir") != null:
				retour += " ; « Revenir » toujours là"
		var ok := not refus and (terminal != "" or bouge > 1.0 or ici != essai)
		if ok:
			marchent += 1
		noter("BOUTON %s « %s » : %s — emmène : %s ; journal : %s ; %s" % [id, texte, "MARCHE" if ok else "NE MARCHE PAS",
			emmene, terminal if terminal != "" else "rien", retour])
		noter("BOUTON_FIN %s" % id)
		if get_tree_paused():
			await touche(KEY_ESCAPE)
	noter("BOUTONS bilan : %d sur %d emmènent quelque part sans refus" % [marchent, ids.size()])


func get_root_unpause() -> void:
	if paused:
		noter("le jeu était en pause : Échap")
		await touche(KEY_ESCAPE)


func get_tree_paused() -> bool:
	return paused


func _bouton_de_quete_par_id(id: String) -> Button:
	for essai_n in 3:
		for r in _rangees_a_tester():
			if String(r.name) == id and (r as Control).is_visible_in_tree():
				var defile: Node = r.get_parent()
				while defile != null and not defile is ScrollContainer:
					defile = defile.get_parent()
				if defile != null:
					(defile as ScrollContainer).ensure_control_visible(r)
					await _images(3)
				return r.get_node("Aller") as Button
		await touche(KEY_F2)
		await _images(10)
	return null


# ---------- La vague de la quête 2, dix fois ----------

const PORTE_QUETE_2 := Vector3(68, 0, -2)
const ESSAIS_VAGUE := 10
const VAGUE_MAX_S := 300.0


const OS_QUETE_1 := Vector3(-35, 0.4, -28)  # 01_trois_tas_d_os.json, étape « os »


## Un essai par lancement : une partie neuve n'existe qu'au lancement (la sauvegarde est
## éteinte sans écran, mais la mémoire du jeu reste d'une carte à l'autre).
## Arguments : quete=1|2, gestes=oui|non, essai=<n>. Sans geste : l'attaque automatique
## seule (le système « auto_attaque_joueur » forcé, il est éteint aujourd'hui), engagée
## comme d'un clic droit sur la cible ; les potions restent.
func _vague2() -> void:
	var quete := 2
	var gestes := true
	var n := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("quete="):
			quete = int(a.substr(6))
		elif a.begins_with("gestes="):
			gestes = a.substr(7) != "non"
		elif a.begins_with("essai="):
			n = int(a.substr(6))
	var nom := "QUETE%d %s essai %d" % [quete, "avec gestes" if gestes else "sans geste", n]
	var Cat: GDScript = load("res://scripts/bdd/catalogue.gd")
	var auto_avant: bool = Cat.systeme_actif("auto_attaque_joueur")
	if not gestes:
		Cat.forcer_systeme("auto_attaque_joueur", true)
	var cartes: Dictionary = load("res://scripts/cartes.gd").CARTES
	var essai := String(cartes["essai"]["scene"])
	(load("res://scripts/horloge_du_monde.gd") as GDScript).set("imposee", 1)  # chez un joueur, l'horloge tourne
	await cliquer(_bouton_de_carte("essai"), "Carte d'essai")
	if not await attendre_scene(essai):
		noter("%s : la carte ne s'ouvre pas" % nom)
		return
	await _secondes(2.0)
	var h := root.get_node_or_null("Histoire")
	if h == null:
		noter("%s : pas d'histoire" % nom)
		return
	var d = h.deroulement
	var perso = root.get_node("Joueur").personnage
	var heros := _heros()
	var combat: Node = heros.get_node_or_null("CombatJoueur")
	noter("%s : départ %s ; niveau %d, vie %d/%d, %d objet(s) au sac ; attaque automatique %s (le jeu : %s), CoupAutomatique %s" % [nom, _histoire(),
		perso.obtenir_niveau(), perso.obtenir_pv(), perso.obtenir_pv_max(), root.get_node("Joueur").inventaire.vers_dictionnaire().size(),
		Cat.systeme_actif("auto_attaque_joueur"), auto_avant, "posé" if combat != null and combat.has_node("CoupAutomatique") else "absent"])
	var r := {}
	if quete == 1:
		# Maëlle d'abord (parler), puis les squelettes de l'orée, à pied jusqu'à 6 m.
		for garde in 3:
			if str(d.etape_en_cours().get("id", "")) != "reveil":
				break
			var L := _pnjs_de([_pnj_de_qui("maelle")])
			if L.is_empty():
				break
			await _poser_le_heros((L[0] as Node3D).global_position + Vector3(1.5, 0, 0))
			h.replique(_pnj_de_qui("maelle"), false)
			await _secondes(1.0)
		await _poser_le_heros(OS_QUETE_1 + Vector3(8, 0, 0))
		noter("%s : à l'orée, %s" % [nom, _histoire()])
		r = await _jouer_la_vague(d, d.cle_de_l_etape(), OS_QUETE_1, gestes, 40.0)
		r["tenue"] = r["tenue"] and int(d.quete_en_cours().get("numero", 1)) != 1
	else:
		# La quête 1 passée de force, comme un joueur qui l'a faite, avec ce qu'elle donne.
		for garde in 20:
			if int(d.quete_en_cours().get("numero", 0)) != 1:
				break
			d.finir_etape(str(d.etape_en_cours().get("id", "")))
			await _images(3)
		noter("%s : quête 1 passée de force ; niveau %d, vie %d/%d" % [nom, perso.obtenir_niveau(), perso.obtenir_pv(), perso.obtenir_pv_max()])
		await _poser_le_heros(PORTE_QUETE_2)
		await _secondes(3.0)
		if str(d.etape_en_cours().get("id", "")) == "portes":
			var ferme: String = await _fermer_une_porte()
			noter("%s : porte %s" % [nom, "fermée" if ferme == "" else ferme])
		await _secondes(1.0)
		noter("%s : avant la vague, %s" % [nom, _histoire()])
		r = await _jouer_la_vague(null, "", PORTE_QUETE_2, gestes)
	var donnes := 0
	for l in _journal:
		if l.contains("auto_attaque") or l.contains("coup automatique"):
			donnes += 1
	noter("%s : lignes d'attaque automatique au journal : %d ; arme en main : %s" % [nom, donnes, perso.equipement.obtenir("arme")])
	noter("%s : %s en %.0f s de jeu ; %d tués, vie %d/%d, %d potion(s) ; %s ; après : %s" % [nom,
		"TENUE" if r["tenue"] else "PERDUE", r["duree"], r["tues"], r["pv"], r["pv_max"], r["potions"], r["cause"], _histoire()])


# ---------- Le joueur moyen : quête 1 puis la vague de la quête 2 ----------

## Partie neuve, héros mortel, ni soin ni aide. Il sort l'arc du sac, recule en tirant, fait
## un pas de côté quand un coup s'annonce, prend les squelettes un par un (le plus proche),
## lance ce que sa barre a de prêt, et place ses points de talent dès qu'il les gagne.
## Les déplacements : les vraies touches (W, S, pas de côté), le cap tourné comme à la souris.
## Entre les deux quêtes seulement, il est posé à l'orée puis à la porte.
func _moyen() -> void:
	var n := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("essai="):
			n = int(a.substr(6))
	var nom := "MOYEN essai %d" % n
	var cartes: Dictionary = load("res://scripts/cartes.gd").CARTES
	var essai := String(cartes["essai"]["scene"])
	(load("res://scripts/horloge_du_monde.gd") as GDScript).set("imposee", 1)
	await cliquer(_bouton_de_carte("essai"), "Carte d'essai")
	if not await attendre_scene(essai):
		noter("%s : la carte ne s'ouvre pas" % nom)
		return
	await _secondes(2.0)
	var h := root.get_node_or_null("Histoire")
	var d = h.deroulement
	var joueur := root.get_node("Joueur")
	var perso = joueur.personnage
	var Butin: GDScript = load("res://scripts/butin.gd")
	for c in joueur.inventaire.cases():
		var cle_o := str(c.get("cle", c.get("id", "")))
		if str(Butin.objet_possede(cle_o)["id"]) == "arc":
			perso.equipement.equiper_objet("arme", cle_o)
	noter("%s : départ ; niveau %d, vie %d/%d, arme en main %s, gestes à la barre : %s" % [nom, perso.obtenir_niveau(),
		perso.obtenir_pv(), perso.obtenir_pv_max(), perso.equipement.obtenir("arme"), _barre()])
	# Quête 1 : Maëlle, puis les squelettes de l'orée.
	for garde in 3:
		if str(d.etape_en_cours().get("id", "")) != "reveil":
			break
		var L := _pnjs_de([_pnj_de_qui("maelle")])
		if L.is_empty():
			break
		await _poser_le_heros((L[0] as Node3D).global_position + Vector3(1.5, 0, 0))
		h.replique(_pnj_de_qui("maelle"), false)
		await _secondes(1.0)
	await _poser_le_heros(OS_QUETE_1 + Vector3(16, 0, 0))
	var r := await _combat_moyen(d, d.cle_de_l_etape(), OS_QUETE_1, 40.0, false)
	noter("%s : QUÊTE 1 %s ; %s ; niveau %d, vie %d/%d, points mis %d, restants %d" % [nom, "PASSÉE" if r["passe"] else "PERDUE",
		r["cause"], perso.obtenir_niveau(), perso.obtenir_pv(), perso.obtenir_pv_max(), joueur.talents.points_mis(), joueur.talents.points_restants()])
	if not r["passe"]:
		_bilan_moyen(nom, "quête 1", r)
		return
	# Quête 2 : la porte (la quête 1 rendue, la route faite), une porte fermée, la vague.
	for garde in 10:
		if str(d.etape_en_cours().get("id", "")) in ["portes", "vague"] or int(d.quete_en_cours().get("numero", 0)) != 2:
			break
		await _poser_le_heros(PORTE_QUETE_2)
		await _secondes(2.0)
	if str(d.etape_en_cours().get("id", "")) == "portes":
		await _fermer_une_porte()
		await _secondes(2.0)
	noter("%s : avant la vague, %s" % [nom, _histoire()])
	r = await _combat_moyen(d, d.cle_de_l_etape(), PORTE_QUETE_2, 80.0, true)
	noter("%s : VAGUE 2 %s ; %s" % [nom, "PASSÉE" if r["passe"] else "PERDUE", r["cause"]])
	_bilan_moyen(nom, "vague de la quête 2", r)


func _bilan_moyen(nom: String, ou: String, r: Dictionary) -> void:
	var joueur := root.get_node("Joueur")
	var perso = joueur.personnage
	var mis: Array[String] = []
	for t in joueur.talents.talents():
		var id := str(t.get("id", ""))
		if joueur.talents.rang(id) > 0:
			mis.append(id)
	noter("%s : FIN %s, %s ; niveau %d, vie %d/%d ; points mis %d (%s), restants %d ; barre : %s ; %d esquives, %d coups lancés" % [nom,
		"vivant" if perso.est_vivant() else "MORT à la " + ou, r["cause"], perso.obtenir_niveau(), perso.obtenir_pv(), perso.obtenir_pv_max(),
		joueur.talents.points_mis(), ", ".join(PackedStringArray(mis)), joueur.talents.points_restants(), _barre(), r["esquives"], r["gestes"]])


func _barre() -> String:
	var combat: Node = _heros().get_node_or_null("CombatJoueur") if _heros() != null else null
	var L: Array[String] = []
	if combat != null and combat.get("pouvoirs") != null and combat.pouvoirs.has_method("barre"):
		for c in combat.pouvoirs.barre():
			L.append(str(c))
	return ", ".join(PackedStringArray(L)) if not L.is_empty() else "?"


func _touche_de(action: String) -> Key:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			return (ev as InputEventKey).physical_keycode if (ev as InputEventKey).physical_keycode != 0 else (ev as InputEventKey).keycode
	return KEY_NONE


func _placer_les_points() -> void:
	var talents = root.get_node("Joueur").talents
	for garde in 10:
		if talents.points_restants() <= 0:
			return
		var choix := ""
		for t in talents.talents():
			var id := str(t.get("id", ""))
			if talents.refus(id) == "" and (choix == "" or t.has("debloque") and not talents.talent(choix).has("debloque")):
				choix = id
		if choix == "" or not talents.mettre(choix):
			return
		noter("MOYEN   point placé : %s%s" % [choix, " (débloque %s)" % talents.talent(choix)["debloque"] if talents.talent(choix).has("debloque") else ""])


func _combat_moyen(d, cle: String, centre: Vector3, rayon: float, vague: bool) -> Dictionary:
	var heros := _heros() as CharacterBody3D
	var perso = root.get_node("Joueur").personnage
	var combat: Node = heros.get_node("CombatJoueur")
	var ciblage: Node = heros.get_node_or_null("Ciblage")
	var r := {"passe": false, "cause": "?", "esquives": 0, "gestes": 0, "tues": 0}
	var touches := {"avancer": _touche_de("avancer"), "reculer": _touche_de("reculer"),
		"gauche": _touche_de("pas_gauche"), "droite": _touche_de("pas_droite")}
	var tenue := ""
	var t := 0.0
	var debut := _journal.size()
	var lu := debut
	var esquive := 0.0
	var cote := "gauche"
	var engagee: Node3D = null
	var points_t := 0.0
	var vus := {}
	while t < 300.0 and Time.get_ticks_msec() < _fin_ms:
		await physics_frame
		if paused:
			continue
		var dt := 1.0 / float(Engine.physics_ticks_per_second)
		t += dt
		if not perso.est_vivant():
			var der: Array[String] = []
			for l in _journal.slice(debut):
				if l.contains("[combat]") and (l.contains("touché") or l.contains("mort")):
					der.append(l.left(100))
			r["cause"] = "mort après %.0f s : %s" % [t, " | ".join(PackedStringArray(der.slice(-2)))]
			break
		if d.cle_de_l_etape() != cle:
			r["passe"] = true
			r["cause"] = "étape finie (%s) en %.0f s" % [d.cle_de_l_etape(), t]
			break
		if vague:
			var finie := false
			for l in _journal.slice(debut):
				if l.begins_with("[vagues] vague ") and (l.contains(" finie") or l.contains(" repoussée")):
					finie = true
			if finie:
				r["passe"] = true
				r["cause"] = "vague finie en %.0f s" % t
				break
		points_t += dt
		if points_t >= 1.0:
			points_t = 0.0
			_placer_les_points()
		var ennemis := _ennemis_de_la_vague(centre, rayon)
		for e in ennemis:
			vus[e] = true
		var cible: Node3D = null
		for e in ennemis:
			if cible == null or (e as Node3D).global_position.distance_to(heros.global_position) < cible.global_position.distance_to(heros.global_position):
				cible = e
		# Un coup qui s'annonce, près de lui : un pas de côté.
		while lu < _journal.size():
			var l: String = _journal[lu]
			lu += 1
			if l.begins_with("[combat]") and l.ends_with(": annoncé") and cible != null and cible.global_position.distance_to(heros.global_position) < 9.0:
				esquive = 0.8
				cote = "droite" if cote == "gauche" else "gauche"
				r["esquives"] += 1
		var voulue := ""
		if cible == null:
			var vers_c := (centre - heros.global_position) * Vector3(1, 0, 1)
			if vers_c.length() > 4.0:
				heros.tourner(wrapf(atan2(vers_c.x, vers_c.z) - float(heros.get("cap")), -PI, PI))
				voulue = "avancer"
		else:
			var vers := (cible.global_position - heros.global_position) * Vector3(1, 0, 1)
			heros.tourner(wrapf(atan2(vers.x, vers.z) - float(heros.get("cap")), -PI, PI))
			if cible != engagee and ciblage != null:
				engagee = cible
				ciblage.attaquer(cible)
			if esquive > 0.0:
				esquive -= dt
				voulue = cote
			elif vers.length() < 6.0:
				voulue = "reculer"
			elif vers.length() > 13.0:
				voulue = "avancer"
			if not combat.en_action():
				for i in 9:
					if combat.lancer_case(i):
						r["gestes"] += 1
						break
		if voulue != tenue:
			if tenue != "":
				_cle_tenue(touches[tenue], false)
			if voulue != "":
				_cle_tenue(touches[voulue], true)
			tenue = voulue
	if tenue != "":
		_cle_tenue(touches[tenue], false)
	if r["cause"] == "?":
		r["cause"] = "pas fini en %.0f s" % t
	for e in vus:
		if not is_instance_valid(e) or (e.has_method("est_vivant") and not e.est_vivant()):
			r["tues"] += 1
	r["cause"] += ", %d tués" % r["tues"]
	return r


## L'équipement du héros. « faible » : tout retiré, une épée commune de niveau 9. « pieces » :
## ce qu'il porte déjà reste, et chaque pièce des quêtes finies (elles ont un niveau dans leur
## clé, pas les objets de la partie neuve) va à sa place. Les deux : l'attaque automatique et
## le coup puissant seulement, comme le joueur de la pré-alpha.
func _equiper(matos: String, d, nom: String) -> void:
	if not matos in ["faible", "pieces"]:
		return
	var perso = root.get_node("Joueur").personnage
	var Butin: GDScript = load("res://scripts/butin.gd")
	var Cat: GDScript = load("res://scripts/bdd/catalogue.gd")
	_seul_geste = "coup_puissant"
	if matos == "faible":
		for emp in perso.equipement.portes().keys():
			perso.equipement.retirer_objet(emp)
		perso.equipement.equiper_objet("arme", Butin.cle("epee", Butin.RARETE_COMMUNE, 9))
		noter("%s : équipement faible, épée commune de niveau 9 seule" % nom)
		return
	var Pieces: GDScript = load("res://scripts/pieces_des_quetes.gd")
	Pieces.rattraper(root.get_node("Joueur"), d)
	var mises: Array[String] = []
	for c in root.get_node("Joueur").inventaire.cases():
		var cle_o := str(c.get("cle", c.get("id", "")))
		if cle_o == "" or Butin.objet_possede(cle_o).get("niveau") == null:
			continue
		var emp := str(Cat.obtenir_objet(str(Butin.objet_possede(cle_o)["id"])).get("emplacement", ""))
		if emp != "" and perso.equipement.equiper_objet(emp, cle_o):
			mises.append("%s=%s" % [emp, cle_o])
	if perso.equipement.obtenir("arme") == "":
		perso.equipement.equiper_objet("arme", Butin.cle("epee", Butin.RARETE_COMMUNE, 9))
		mises.append("arme=épée commune 9 (pas de pièce d'arme)")
	noter("%s : pièces mises : %s ; reçues : %s ; porté : %s" % [nom, ", ".join(PackedStringArray(mises)),
		Pieces.recues(root.get_node("Joueur")), perso.equipement.portes()])


## Un gros ennemi des quêtes 7 à 11, sans /kill ni coup forcé, héros MORTEL, avec ce
## qu'un joueur a sur lui à ce moment (preparer(quete) : niveau de la fiche, récompenses
## d'avant). Arguments : quete=N pas=<id de l'étape> essai=<n>. Un lancement par essai.
func _gros() -> void:
	var quete := 7
	var etape := ""
	var n := 1
	var matos := "preparer"  # faible : une épée commune de niveau 9, rien d'autre ; pieces : les pièces des quêtes, mises
	for a in OS.get_cmdline_user_args():
		if a.begins_with("quete="):
			quete = int(a.substr(6))
		elif a.begins_with("pas="):
			etape = a.substr(4)
		elif a.begins_with("matos="):
			matos = a.substr(6)
		elif a.begins_with("essai="):
			n = int(a.substr(6))
	var cartes: Dictionary = load("res://scripts/cartes.gd").CARTES
	var essai := String(cartes["essai"]["scene"])
	(load("res://scripts/horloge_du_monde.gd") as GDScript).set("imposee", 1)
	await cliquer(_bouton_de_carte("essai"), "Carte d'essai")
	if not await attendre_scene(essai):
		noter("GROS q%d %s essai %d : la carte ne s'ouvre pas" % [quete, etape, n])
		return
	await _secondes(2.0)
	var h := root.get_node_or_null("Histoire")
	var d = h.deroulement
	d.preparer(quete)
	await _secondes(2.0)
	for garde in 20:
		if str(d.etape_en_cours().get("id", "")) == etape or d.etape_en_cours().is_empty():
			break
		d.finir_etape(str(d.etape_en_cours().get("id", "")))
		await _images(5)
	var nom := "GROS q%d %s %s essai %d" % [quete, etape, matos, n]
	var perso = root.get_node("Joueur").personnage
	var Butin: GDScript = load("res://scripts/butin.gd")
	var Cat: GDScript = load("res://scripts/bdd/catalogue.gd")
	await _equiper(matos, d, nom)
	await _images(10)
	var e: Dictionary = d.etape_en_cours()
	var cle: String = d.cle_de_l_etape()
	noter("%s : départ %s ; niveau %d, vie %d/%d, arme %s, %d objet(s) au sac" % [nom, _histoire(), perso.obtenir_niveau(),
		perso.obtenir_pv(), perso.obtenir_pv_max(), perso.equipement.obtenir("arme"), root.get_node("Joueur").inventaire.vers_dictionnaire().size()])
	if str(e.get("id", "")) != etape or not e.get("lieu") is Array:
		noter("%s : l'étape %s n'est pas là (%s)" % [nom, etape, cle])
		return
	var t0 := Time.get_ticks_msec()
	var dit := await _jouer_au_lieu(d, e, cle)
	var gagne: bool = d.cle_de_l_etape() != cle and perso.est_vivant()
	noter("%s : %s ; vie %d/%d ; %s ; après : %s ; %.0f s de machine" % [nom, "GAGNÉ" if gagne else ("MORT" if not perso.est_vivant() else "PAS FINI"),
		perso.obtenir_pv(), perso.obtenir_pv_max(), dit if dit != "" else "l'étape a changé", _histoire(), (Time.get_ticks_msec() - t0) / 1000.0])


func _ennemis_de_la_vague(centre := PORTE_QUETE_2, rayon := 80.0) -> Array:
	var vagues := get_first_node_in_group("vagues")
	var L: Array = []
	if centre == PORTE_QUETE_2 and vagues != null and vagues.has_method("ennemis_vivants"):
		L = vagues.ennemis_vivants()
	else:
		L = get_nodes_in_group("ennemis")
	var vivants: Array = []
	for e in L:
		if is_instance_valid(e) and e is Node3D and (not e.has_method("est_vivant") or e.est_vivant()) \
				and (e as Node3D).global_position.distance_to(centre) < rayon:
			vivants.append(e)
	return vivants


# Il va à la porte, attend la cloche, puis frappe le plus proche avec ce qu'il a dans sa barre,
# boit une potion sous un tiers de vie. Pas d'esquive : un joueur pressé.
func _jouer_la_vague(d = null, cle := "", centre := PORTE_QUETE_2, gestes := true, rayon := 80.0, grands: Array = []) -> Dictionary:
	var heros := _heros() as CharacterBody3D
	var perso = root.get_node("Joueur").personnage
	var combat: Node = heros.get_node_or_null("CombatJoueur") if heros != null else null
	var r := {"tenue": false, "duree": 0.0, "tues": 0, "potions": 0, "pv": 0, "pv_max": 0, "cause": "?", "reel": 0.0, "pause": 0.0}
	var t_machine := Time.get_ticks_msec()
	var en_pause := 0.0
	var pause_dite := -1
	var engagee_sur: Node3D = null
	var sans_personne := 0.0
	if heros == null or combat == null:
		r["cause"] = "pas de héros ou pas de CombatJoueur"
		return r
	var debut := _journal.size()
	var t := 0.0
	var vus_vivants := {}
	var lancee := false
	while t < VAGUE_MAX_S and Time.get_ticks_msec() < _fin_ms:
		await physics_frame
		var dt := 1.0 / float(Engine.physics_ticks_per_second)
		if paused:  # le jeu arrêté (un menu, une fenêtre) : ce temps-là ne compte pas
			en_pause += dt
			if int(en_pause / 5.0) != pause_dite:
				pause_dite = int(en_pause / 5.0)
				noter("VAGUE   le jeu est en pause pendant la vague ; boutons : %s" % ", ".join(PackedStringArray(boutons_visibles().map(func(b: Button) -> String: return b.text))))
			if en_pause > 30.0:
				r["cause"] = "le jeu reste en pause"
				break
			continue
		t += dt
		if d != null and d.cle_de_l_etape() != cle:
			r["tenue"] = true
			r["cause"] = "l'étape a changé (%s)" % d.cle_de_l_etape()
			break
		if not perso.est_vivant():
			var dernieres: Array[String] = []
			for l in _journal.slice(debut):
				if l.contains("reçu") or l.contains("touch") or l.contains("coup") or l.contains("mort") or l.contains("frappe"):
					dernieres.append(l.left(110))
			r["cause"] = "mort : " + (" | ".join(PackedStringArray(dernieres.slice(-3))) if not dernieres.is_empty() else "aucune ligne de coup")
			break
		var ennemis := _ennemis_de_la_vague(centre, rayon)
		for g in grands:  # les gros (un boss, un dragon volant) : où qu'ils soient
			for n in get_nodes_in_group(g):
				if is_instance_valid(n) and n is Node3D and not n in ennemis and (not n.has_method("est_vivant") or n.est_vivant()):
					ennemis.append(n)
		for e in ennemis:
			vus_vivants[e] = true
		if not ennemis.is_empty():
			lancee = true
		var finie := false
		for l in _journal.slice(debut):
			if l.begins_with("[vagues] vague ") and (l.contains(" finie") or l.contains(" repoussée")):
				finie = true
				break
		if ennemis.is_empty():
			sans_personne += dt
		else:
			sans_personne = 0.0
		# Pour une étape (d donné), personne autour ne suffit pas : il reste 20 s au milieu.
		if lancee and (finie or ennemis.is_empty() and (d == null or sans_personne > 20.0)) and grands.is_empty():
			r["tenue"] = true
			r["cause"] = "vague finie" if finie else "plus personne"
			break
		var vise: Vector3 = centre
		var cible: Node3D = null
		for e in ennemis:
			if cible == null or (e as Node3D).global_position.distance_to(heros.global_position) < cible.global_position.distance_to(heros.global_position):
				cible = e
		if cible != null:
			vise = cible.global_position
		var vers := (vise - heros.global_position) * Vector3(1, 0, 1)
		if vers.length() > 0.05:
			# Le cap du héros aussi (comme à la souris) : l'attaque automatique ne frappe que devant lui.
			heros.tourner(wrapf(atan2(vers.x, vers.z) - float(heros.get("cap")), -PI, PI))
			if combat.has_method("regarder"):
				combat.regarder(vers.normalized())
		if cible != null and heros.has_node("Ciblage"):
			var ciblage: Node = heros.get_node("Ciblage")
			if gestes:
				ciblage.choisir(cible)
			elif cible != engagee_sur:  # sans geste : le clic droit sur elle engage l'attaque automatique
				engagee_sur = cible
				ciblage.attaquer(cible)
		var portee := 2.4
		if vers.length() > (portee if cible != null else 0.8):
			heros.global_position += vers.normalized() * minf(7.0 * dt, vers.length() - (1.6 if cible != null else 0.0))
		elif gestes and _seul_geste != "" and cible != null:
			if cible != engagee_sur and heros.has_node("Ciblage"):
				engagee_sur = cible
				heros.get_node("Ciblage").attaquer(cible)
			if not combat.en_action():
				combat.lancer(_seul_geste)
		elif gestes and cible != null and not combat.en_action():
			for i in 9:
				if combat.lancer_case(i):
					break
		if perso.obtenir_pv() < perso.obtenir_pv_max() / 3 and _boire_une_potion():
			r["potions"] += 1
	if t >= VAGUE_MAX_S:
		r["cause"] = "pas de vague en %d s" % int(VAGUE_MAX_S) if not lancee else "la vague dure plus de %d s" % int(VAGUE_MAX_S)
	r["duree"] = t
	r["reel"] = (Time.get_ticks_msec() - t_machine) / 1000.0
	r["pause"] = en_pause
	r["pv"] = perso.obtenir_pv()
	r["pv_max"] = perso.obtenir_pv_max()
	for e in vus_vivants:
		if not is_instance_valid(e) or (e.has_method("est_vivant") and not e.est_vivant()):
			r["tues"] += 1
	return r


# Comme grand_siege/pilote.gd : une potion à la fois, et l'attente entre deux.
func _boire_une_potion() -> bool:
	var joueur: Node = root.get_node("Joueur")
	var potion: Variant = Catalogue.obtenir_objet("potion_vie")
	if potion == null or joueur.attente_de(potion).x > 0.0 or not joueur.inventaire.possede("potion_vie"):
		return false
	joueur.commencer_l_attente(potion)
	joueur.inventaire.retirer("potion_vie")
	joueur.personnage.modifier_pv(joueur.personnage.effet_de_potion(potion).x)
	return true


# ---------- Images : la quête 3 et la nuit de la quête 2 ----------

func _photo(nom: String, cible: Vector3, d_m: float, haut_m: float, cote := Vector3(1, 0, 0.4)) -> void:
	var cam := Camera3D.new()
	cam.fov = 70.0
	current_scene.add_child(cam)
	cam.global_position = cible + cote.normalized() * d_m + Vector3.UP * haut_m
	cam.look_at(cible + Vector3.UP * 0.6, Vector3.UP)
	cam.make_current()
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var dossier := OS.get_environment("PWD")
	var chemin := (dossier if dossier != "" else ProjectSettings.globalize_path("res://")).path_join(nom)
	var err := image.save_jpg(chemin, 0.9)
	noter("IMAGE %s : %s (%s), vers %s" % [nom, "écrite" if err == OK else "ratée %d" % err, chemin, cible])
	cam.queue_free()


func _images_de_l_histoire() -> void:
	var cartes: Dictionary = load("res://scripts/cartes.gd").CARTES
	var essai := String(cartes["essai"]["scene"])
	await cliquer(_bouton_de_carte("essai"), "Carte d'essai")
	if not verifier(await attendre_scene(essai), "la carte d'essai s'ouvre"):
		return
	await _secondes(3.0)
	var Acte: GDScript = load("res://scripts/histoire/acte1a/acte1a.gd")
	var acte: Node = Acte.ici(current_scene)
	var h := root.get_node_or_null("Histoire")
	if not verifier(acte != null and h != null, "l'acte 1a et l'histoire sont là"):
		return
	var d = h.deroulement
	d.set("tout_jouer", true)
	# La quête 3, comme au moment où on y arrive
	d.preparer(3)
	await _secondes(3.0)
	noter("histoire : %s" % _histoire())
	var village: Node = acte.get("village")
	var tables: Array = village.get("tables") if village != null and village.get("tables") != null else []
	var trappe: Node3D = village.get("trappe") if village != null else null
	if verifier(not tables.is_empty(), "quête 3 : les tables sont posées (%d)" % tables.size()):
		var t0: Node3D = tables[0]
		if _heros() != null:
			_heros().global_position = t0.global_position + Vector3(4, 0.5, 2)
		await _secondes(1.0)
		await _photo("q3_tables.jpg", t0.global_position, 4.5, 1.7)
		if tables.size() > 1:
			await _photo("q3_tables_2.jpg", (tables[1] as Node3D).global_position, 4.5, 1.7, Vector3(-1, 0, 0.5))
	if verifier(trappe != null and is_instance_valid(trappe), "quête 3 : la trappe est posée"):
		await _photo("q3_trappe.jpg", trappe.global_position, 3.0, 1.8)
	# La nuit de la quête 2 et ses torches
	var Horloge: GDScript = load("res://scripts/horloge_du_monde.gd")
	Horloge.set("imposee", 1)
	d.preparer(2)
	await _secondes(1.0)
	if _heros() != null:
		_heros().global_position = PORTE_QUETE_2 + Vector3(0, 0.5, 0)
	var torches: Node = acte.get("torches")
	var fin := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < fin and not (torches != null and torches.get("allumees")):
		await process_frame
	verifier(torches != null and torches.get("allumees"), "quête 2 : la nuit tombe, les torches s'allument")
	await _secondes(3.0)
	var premiere: Node3D = null
	if torches != null:
		for n in torches.get_children():
			if n is Node3D:
				premiere = n
				break
	await _photo("q2_nuit_porte.jpg", PORTE_QUETE_2, 9.0, 2.5, Vector3(-1, 0, 0.3))
	if premiere != null:
		await _photo("q2_torche.jpg", premiere.global_position, 4.0, 1.6)
	await _photo("q2_nuit_cour.jpg", Vector3(88, 0, 4), 16.0, 6.0, Vector3(-1, 0, -0.6))


# --- Le banc des façons (outils/facons_pilote/) : les mêmes appels que pilote_alpha.gd ---------
## etape=facon facon=arc|tisseombre essai=N : quête 1 (Maëlle, l'orée), puis la vague de la
## quête 2, la façon seule au combat (vraies touches, vrais clics). Mortel : une mort finit l'essai.

var _joueur: CharacterBody3D
var _pivot: Node3D
var _camera: Camera3D
var _scene: Node
var _joueur_commun: Node
var _temps := 0.0
var _fini_sur_mort := false


func _noter(t: String) -> void:
	noter(t)


func _personnage():
	return _joueur_commun.personnage


func _touche(code: Key, bas: bool) -> void:
	_cle_tenue(code, bas)


func _appuyer(code: Key) -> void:
	_cle_tenue(code, true)
	await process_frame
	_cle_tenue(code, false)
	await process_frame
	await process_frame


func _souris_banc(ou: Vector2, bouton := MOUSE_BUTTON_NONE, enfonce := false) -> void:
	if bouton == MOUSE_BUTTON_NONE:
		var m := InputEventMouseMotion.new()
		m.position = ou
		root.push_input(m, true)
		return
	var c := InputEventMouseButton.new()
	c.button_index = bouton
	c.position = ou
	c.pressed = enfonce
	root.push_input(c, true)


func _clic(ou: Vector2, bouton: MouseButton) -> void:
	_souris_banc(ou)
	await process_frame
	await process_frame
	_souris_banc(ou, bouton, true)
	await process_frame
	_souris_banc(ou, bouton, false)
	await process_frame
	await process_frame


func _attendre(s: float) -> void:
	for i in ceili(s * 60):
		await physics_frame
	_temps += s


func _distance(c: Node3D) -> float:
	if not is_instance_valid(c) or _joueur == null or not is_instance_valid(_joueur):
		return INF
	var v := c.global_position - _joueur.global_position
	return Vector2(v.x, v.z).length()


func _ennemi_proche(rayon: float) -> Node3D:
	var meilleur: Node3D = null
	for e in get_nodes_in_group("ennemis"):
		var sc: Script = e.get_script()
		if e is Node3D and e.has_method("est_vivant") and e.est_vivant() and _distance(e) < rayon \
				and not (sc != null and sc.resource_path.ends_with("/mannequin.gd")) \
				and (meilleur == null or _distance(e) < _distance(meilleur)):
			meilleur = e
	return meilleur


func _au_banc_des_facons() -> void:
	var n := 1
	var quelle := "arc"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("essai="):
			n = int(a.substr(6))
		elif a.begins_with("facon="):
			quelle = a.substr(6)
	var nom := "BANC %s essai %d" % [quelle, n]
	var cartes: Dictionary = load("res://scripts/cartes.gd").CARTES
	(load("res://scripts/horloge_du_monde.gd") as GDScript).set("imposee", 1)
	await cliquer(_bouton_de_carte("essai"), "Carte d'essai")
	if not await attendre_scene(String(cartes["essai"]["scene"])):
		noter("%s : la carte ne s'ouvre pas" % nom)
		return
	await _secondes(2.0)
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	_pivot = _joueur.get_node("CameraPivot")
	_camera = _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D/Camera3D")
	_joueur_commun = root.get_node("Joueur")
	var h := root.get_node_or_null("Histoire")
	var d = h.deroulement
	var facon = load("res://outils/facons_pilote/%s.gd" % quelle).new(self)
	await facon.au_depart()
	noter("%s : départ ; niveau %d, vie %d/%d, arme « %s », barre %s" % [nom, _personnage().obtenir_niveau(),
		_personnage().obtenir_pv(), _personnage().obtenir_pv_max(), _personnage().equipement.obtenir("arme"), facon._barre()])
	for garde in 3:
		if str(d.etape_en_cours().get("id", "")) != "reveil":
			break
		var L := _pnjs_de([_pnj_de_qui("maelle")])
		if L.is_empty():
			break
		await _poser_le_heros((L[0] as Node3D).global_position + Vector3(1.5, 0, 0))
		h.replique(_pnj_de_qui("maelle"), false)
		await _secondes(1.0)
	await _poser_le_heros(OS_QUETE_1 + Vector3(16, 0, 0))
	var r := await _combat_de_facon(facon, d, OS_QUETE_1, false)
	noter("%s : QUÊTE 1 %s ; %s" % [nom, "PASSÉE" if r["passe"] else "PERDUE", r["cause"]])
	if r["passe"]:
		for garde in 10:
			if str(d.etape_en_cours().get("id", "")) in ["portes", "vague"] or int(d.quete_en_cours().get("numero", 0)) != 2:
				break
			await _poser_le_heros(PORTE_QUETE_2)
			await _secondes(2.0)
		if str(d.etape_en_cours().get("id", "")) == "portes":
			await _fermer_une_porte()
			await _secondes(2.0)
		r = await _combat_de_facon(facon, d, PORTE_QUETE_2, true)
		noter("%s : VAGUE 2 %s ; %s" % [nom, "PASSÉE" if r["passe"] else "PERDUE", r["cause"]])
	facon.relacher()
	var t := _scene.get_node_or_null("FaconsDeJouer/Tisseombre")
	var combat: Node = _joueur.get_node_or_null("CombatJoueur") if is_instance_valid(_joueur) else null
	noter("%s : FIN %s ; niveau %d, vie %d/%d ; points mis %d, restants %d ; Tisseombre éveillé %s ; barre %s ; aides %s" % [nom,
		"vivant" if _personnage().est_vivant() else "MORT", _personnage().obtenir_niveau(), _personnage().obtenir_pv(),
		_personnage().obtenir_pv_max(), _joueur_commun.talents.points_mis(), _joueur_commun.talents.points_restants(),
		"oui" if t != null and combat != null and combat.get("facon") == t else "non", facon._barre(),
		"aucune" if facon.aides.is_empty() else ", ".join(facon.aides)])


func _combat_de_facon(facon, d, centre: Vector3, vague: bool) -> Dictionary:
	var cle: String = d.cle_de_l_etape()
	var debut := _journal.size()
	var t0 := _temps
	var vide := 0.0
	while _temps - t0 < 300.0 and Time.get_ticks_msec() < _fin_ms:
		if not _personnage().est_vivant():
			return {"passe": false, "cause": "mort après %.0f s : %s" % [_temps - t0, " | ".join(PackedStringArray(_journal.slice(debut).filter(
				func(l: String) -> bool: return l.contains("[combat]") and l.contains("touché")).slice(-2)))]}
		if d.cle_de_l_etape() != cle:
			return {"passe": true, "cause": "étape finie (%s) en %.0f s" % [d.cle_de_l_etape(), _temps - t0]}
		if vague and _journal.slice(debut).any(func(l: String) -> bool:
				return l.begins_with("[vagues] vague ") and (l.contains(" finie") or l.contains(" repoussée"))):
			return {"passe": true, "cause": "vague finie en %.0f s" % (_temps - t0)}
		var cible := _ennemi_proche(40.0 if not vague else 80.0)
		if cible == null:
			vide += 1.0
			var vers := (centre - _joueur.global_position) * Vector3(1, 0, 1)
			if vers.length() > 4.0:
				_pivot.rotation.y = atan2(-vers.x, -vers.z)
				_pivot.aligner_le_heros()
				facon._tenir("avancer")
			else:
				facon._tenir("")
				await facon.apres_combat()
			await _attendre(1.0)
			continue
		vide = 0.0
		await facon.combattre(cible, 60.0)
		if _ennemi_proche(15.0) == null:
			await facon.apres_combat()
	return {"passe": false, "cause": "pas fini en %.0f s" % (_temps - t0)}
