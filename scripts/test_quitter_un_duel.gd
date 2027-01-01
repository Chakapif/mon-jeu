extends SceneTree
## =============================================================================
## test_quitter_un_duel.gd — Quitter le jeu pendant un duel de la quête 12, ou après l'avoir gagné
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_quitter_un_duel.gd
## De vrais lancements séparés, chacun avec ses fichiers : l'accueil, la carte, la porte, on quitte ; puis
## un autre lancement rouvre la partie. Benkei, Talos et Garlon ; pendant, ou gagné sans être rentré ; par
## le menu, ou par la croix. Le duel est mis en route et gagné par le code : on ne juge ici que la fermeture.
## Aucune erreur, la partie d'avant est entière, la victoire reste, un duel pas fini est à refaire.
## Code 1 si échec. Un seul cas : … -- --cas=gagne:talos:croix

const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Cartes := preload("res://scripts/cartes.gd")
const MOI := "res://scripts/test_quitter_un_duel.gd"
const DUELS := {"benkei": ["sabres", "pont_des_sabres", "commencer"], "talos": ["labyrinthe", "labyrinthe", "recommencer"],
	"garlon": ["clairiere", "clairiere", "recommencer"]}
const A_LA_FOIS := 3
const PIECES := 1234
const LIMITE_S := 600.0
## Ce que le moteur dit en se fermant sans qu'aucun code du jeu soit en cause.
const DU_MOTEUR := ["resources still in use", "ObjectDB instances", "RID", "leaked", "Leaked"]

var _echecs := 0
var _dossier := ProjectSettings.globalize_path("user://quitter_un_duel")  # lu avant de changer XDG_DATA_HOME


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	_echecs += int(not ok)


func _lancer() -> void:
	var role := ""
	var seul := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--role="):
			role = argument.trim_prefix("--role=")
		elif argument.begins_with("--cas="):
			seul = argument.trim_prefix("--cas=")
	if role != "":
		await _jouer(role.split(":"))
		return
	var cas: Array = [seul] if seul != "" else _tous()
	var reste := cas.duplicate()
	var en_route := []
	while not reste.is_empty() or not en_route.is_empty():
		while en_route.size() < A_LA_FOIS and not reste.is_empty():
			en_route.append(_partir(reste.pop_front(), false))
		await create_timer(0.25, true, false, true).timeout
		for lance: Dictionary in en_route.duplicate():
			if OS.is_process_running(lance["pid"]):
				if Time.get_ticks_msec() < lance["limite"]:
					continue
				OS.kill(lance["pid"])
			en_route.erase(lance)
			lance["code"] = OS.get_process_exit_code(lance["pid"])
			if _juger(lance):
				en_route.append(_partir(lance["cas"], true, lance["avant"]))
	print("\n== Bilan : %d cas, %d échec(s) ==" % [cas.size(), _echecs])
	quit(1 if _echecs > 0 else 0)


func _tous() -> Array:
	var tous := []
	for quoi in ["duel", "gagne"]:
		for qui: String in DUELS:
			for par in ["menu", "croix"]:
				tous.append("%s:%s:%s" % [quoi, qui, par])
	return tous


# --- Celui qui lance et qui juge ----------------------------------------------------------

func _partir(cas: String, relire: bool, avant := {}) -> Dictionary:
	var dossier := _dossier.path_join(cas.replace(":", "_"))
	var journal := dossier.path_join("relire.txt" if relire else "quitter.txt")
	if not relire:
		_vider(dossier)
		DirAccess.make_dir_recursive_absolute(dossier)
	OS.set_environment("XDG_DATA_HOME", dossier)  # ses réglages et ses journaux à lui
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--fixed-fps", "60", "--audio-driver", "Dummy",
		"--log-file", journal, "--path", ProjectSettings.globalize_path("res://"), "-s", MOI, "--",
		"--sauvegarde=" + dossier.path_join("partie.json"), "--role=" + ("relire:" + cas if relire else cas)])
	return {"pid": pid, "cas": cas, "relire": relire, "avant": avant, "dossier": dossier, "journal": journal,
		"limite": Time.get_ticks_msec() + int(LIMITE_S * 1000.0)}


func _vider(dossier: String) -> void:
	for nom in DirAccess.get_files_at(dossier):
		DirAccess.remove_absolute(dossier.path_join(nom))


# Vrai s'il reste à rouvrir la partie.
func _juger(lance: Dictionary) -> bool:
	var cas: String = lance["cas"]
	print("\n-- %s%s --" % [cas.replace(":", ", "), ", partie rouverte" if lance["relire"] else ""])
	var texte := FileAccess.get_file_as_string(lance["journal"])
	_verifier(lance["code"] == 0, "le jeu se ferme tout seul (code %d)" % lance["code"])
	var erreurs := _erreurs(texte)
	_verifier(erreurs.is_empty(), "aucune erreur%s" % ("" if erreurs.is_empty() else " : " + "\n          ".join(erreurs.slice(0, 8))))
	var etats := {}
	for ligne in texte.split("\n"):
		if ligne.begins_with("ETAT "):
			var lu: Variant = JSON.parse_string(ligne.get_slice(" ", 2))
			etats[ligne.get_slice(" ", 1)] = lu if lu is Dictionary else {}
	if not lance["relire"]:
		_verifier(etats.has("avant") and etats.has("quitte"), "joué jusqu'au bout")
		if not etats.has("avant"):
			return false
		_verifier(etats.get("quitte", {}).get("en_essai", false), "le duel est bien un essai")
		_sur_le_disque(lance["dossier"].path_join("partie.json"), cas, etats["avant"])
		lance["avant"] = etats["avant"]
		return true
	_rouverte(cas, lance["avant"], etats.get("relue", {}))
	return false


func _erreurs(texte: String) -> Array:
	var lues := []
	var lignes := texte.split("\n")
	for i in lignes.size():
		var l := lignes[i].strip_edges()
		if (l.begins_with("SCRIPT ERROR") or l.begins_with("ERROR:") or l.contains("handle_crash")) \
				and not DU_MOTEUR.any(func(m: String) -> bool: return l.contains(m)):
			lues.append(l + (" | " + lignes[i + 1].strip_edges() if i + 1 < lignes.size() else ""))
	return lues


func _sur_le_disque(chemin: String, cas: String, avant: Dictionary) -> void:
	var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	var partie: Dictionary = lu.get("partie", {}) if lu is Dictionary else {}
	_verifier(not partie.is_empty(), "la partie est écrite")
	if partie.is_empty():
		return
	_verifier(not partie.has("quitter_tue"), "quitter un duel ne compte pas comme une mort")
	_verifier(int(partie["joueur"].get("pieces", -1)) == PIECES, "ses pièces d'avant le duel (%s)" % partie["joueur"].get("pieces"))
	var place := Vector3(partie["position"]["x"], partie["position"]["y"], partie["position"]["z"])
	var la: Array = avant["place"]
	_verifier(place.distance_to(Vector3(la[0], la[1], la[2])) < 3.0, "sa place devant la porte (%s)" % place.snappedf(0.1))
	var faits: Dictionary = partie["joueur"].get("histoire", {}).get("faits", {})
	_verifier(faits.has("fait:vaincu_" + DUELS[cas.get_slice(":", 1)][1]) == cas.begins_with("gagne"), "la victoire est dans le fichier, ou pas s'il n'a pas gagné")


func _rouverte(cas: String, avant: Dictionary, apres: Dictionary) -> void:
	if apres.is_empty():
		_verifier(false, "la partie se rouvre")
		return
	var gagne := cas.begins_with("gagne")
	_verifier(int(apres["pieces"]) == PIECES and int(apres["niveau"]) == int(avant["niveau"]), "rien de perdu : %s pièces, niveau %s" % [apres["pieces"], apres["niveau"]])
	_verifier(bool(apres["victoire"]) == gagne, "la victoire %s" % ("reste" if gagne else "n'est pas donnée"))
	_verifier((apres["etape"] != avant["etape"]) == gagne, "%s : %s" % ["l'étape est finie" if gagne else "le duel est à refaire", apres["etape"]])


# --- Celui qui joue, dans son lancement à lui ----------------------------------------------

func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _jusqu_a(quoi: Callable, s: float) -> bool:
	for i in roundi(s * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return quoi.call()


func _ouverte() -> bool:
	return current_scene != null and current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"] \
		and current_scene.is_node_ready() and _heros() != null and root.has_node("Histoire")


func _heros() -> CharacterBody3D:
	return get_first_node_in_group("joueur")


func _dire(quand: String, monde: String, de_plus := {}) -> void:
	var joueur := root.get_node("Joueur")
	var p := _heros().global_position
	var etat := {"etape": root.get_node("Histoire").deroulement.cle_de_l_etape(), "victoire": joueur.histoire.sait("fait:vaincu_" + monde),
		"niveau": joueur.personnage.obtenir_niveau(), "pieces": joueur.inventaire.pieces, "place": [p.x, p.y, p.z]}
	etat.merge(de_plus)
	print("ETAT %s %s" % [quand, JSON.stringify(etat).replace(" ", "")])


func _jouer(cas: PackedStringArray) -> void:
	var relire := cas[0] == "relire"
	if relire:
		cas = cas.slice(1)
	change_scene_to_file(Cartes.ACCUEIL)  # comme un vrai lancement
	await _secondes(1.0)
	Cartes.aller(self, Cartes.CARTES["essai"]["scene"])
	if not await _jusqu_a(_ouverte, 90.0):
		quit(3)
		return
	await _secondes(4.0)
	var monde: String = DUELS[cas[1]][1] if DUELS.has(cas[1]) else ""
	if relire:
		_dire("relue", monde)
		quit(0)
		return
	await _preparer(cas)
	await _quitter(cas[2])


# Le duel, jusqu'au moment de quitter.
func _preparer(cas: PackedStringArray) -> void:
	var duel: Array = DUELS[cas[1]]
	await _a_l_etape("12", duel[0])
	_dire("avant", duel[1])
	var passage := PassageMonde.de(_heros())
	passage.partir(_heros(), duel[1])
	await _jusqu_a(func() -> bool: return passage.nom == duel[1] and not passage._en_route, 30.0)
	var combat: Node = passage.monde.combat
	combat.call(duel[2])
	await _secondes(3.0)
	if cas[0] == "gagne":
		combat._mourir()
		await _secondes(1.0)
	root.get_node("Joueur").inventaire.pieces = 7  # ramassé pendant l'essai : ne reste pas
	_dire("quitte", duel[1], {"en_essai": combat.essai.en_essai})


func _a_l_etape(quete: String, etape: String) -> void:
	var joueur := root.get_node("Joueur")
	var histoire := root.get_node("Histoire")
	joueur.personnage.immortel = true
	joueur.personnage.gagner_niveaux(40)
	histoire._commande({"numero": quete})
	for i in 20:
		if str(histoire.deroulement.cle_de_l_etape()).get_slice("/", 1) == etape:
			break
		histoire.deroulement.finir_etape(str(histoire.deroulement.cle_de_l_etape()).get_slice("/", 1))
	await _secondes(1.0)
	joueur.inventaire.pieces = PIECES
	root.get_node("Sauvegarde").ecrire_maintenant()


# Les deux chemins du joueur : le bouton du menu Échap, et la croix telle que le moteur la dit.
func _quitter(par: String) -> void:
	if par == "menu":
		var menu := current_scene.get_node("MenuPause")
		menu.ouvrir()
		await process_frame
		for bouton: Button in menu.find_children("*", "Button", true, false):
			if bouton.text == "Quitter":
				bouton.pressed.emit()
				return
		quit(4)
		return
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	root.close_requested.emit()
