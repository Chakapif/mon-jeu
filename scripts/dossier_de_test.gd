extends Node
## =============================================================================
## dossier_de_test.gd — En se fermant, le jeu prépare l'archive que le testeur nous enverra
## =============================================================================
## Posé par debug.gd dans la version des testeurs (repère « testeur » de l'export), ou chez nous avec
## l'option --dossier-de-test. Il ne s'éveille jamais sans fenêtre, pendant un film (--write-movie), ni
## quand un programme joue à la place du joueur : pourquoi_pas() dit lequel de ces cas l'arrête.
##
## Tous les boutons « Quitter » passent par quitter(), la croix de la fenêtre par _notification() :
## la partie est déjà écrite, le jeu se met en pause derrière un fond uni, l'archive se fait dans un
## fil à part (dossier_de_test_contenu.gd), une petite fenêtre dit où elle est, et le jeu se ferme.
## Raté ou trop long, il se ferme quand même. Rien ne part : aucune connexion n'est ouverte. Le lien de
## notre Discord ne s'ouvre, dans le navigateur, que si le joueur clique dessus.
##
## Une partie en cours a son fichier dans user://dossier_de_test/seances/, récrit toutes les dix secondes.
## Il s'efface quand son archive est faite. Trouvé au lancement suivant, c'est que le jeu a planté ou
## a été coupé : l'archive de cette partie-là se fait alors, sans retarder l'accueil. Un jeu qui se
## relance de lui-même (relance_rendu.gd) laisse le sien marqué « relance » : la suite le reprend.
## Valeurs et textes : bdd/data/dossier_de_test.json. Tout va au journal, catégorie « dossier de test ».

const Contenu := preload("res://scripts/dossier_de_test_contenu.gd")
const Signaler := preload("res://scripts/signaler.gd")
const NotesDesModeles := preload("res://scripts/galerie/notes_des_modeles.gd")
const CHEMIN := "res://scripts/bdd/data/dossier_de_test.json"
const GROUPE := "dossier_de_test"
const OPTION := "--dossier-de-test"
const CATEGORIE := "dossier de test"
const TERMINAL := "res://scripts/terminal_test.gd"
## Un programme joue : le banc, le pilotage de debug_agent.gd, le pilote du paquet (outils/livraison).
const PILOTES := ["--bench", "--scenario=", "--agent-port=", "--pilote="]

## -1 : ce que dit le lancement ; 0 ou 1 : un test le force.
static var force := -1
## Un test les déplace. [param dossier_sortie] : "" suit les données.
static var racine := "user://dossier_de_test"
static var dossier_sortie := ""
static var dossier_messages := "user://messages"
static var dossier_du_programme := OS.get_executable_path().get_base_dir() if OS.has_feature("template") and OS.get_name() != "macOS" else ""

var _d := {}
var _seance := {}
var _suites := []          # les lancements dont celui-ci est la suite
var _fil: Thread
var _stop := [false]       # lu par le fil : finir au plus vite
var _coupees := []         # les parties coupées qui attendent leur archive
var _vues := {}            # celles déjà traitées dans ce lancement
var _en_fil := {}          # celle dont l'archive se fait
var _a_montrer := {}       # l'archive d'une partie coupée, à dire à l'accueil
var _ferme_depuis := 0     # ms ; 0 : le jeu ne se ferme pas
var _boite: AcceptDialog
var _vivant := true        # le héros, à l'image d'avant


## Vrai si on est dans la version que reçoivent les testeurs. Le chat s'en sert aussi (debug.gd).
static func version_des_testeurs() -> bool:
	return force == 1 or (force < 0 and (OS.has_feature("testeur") or OS.get_cmdline_user_args().has(OPTION)))


## Vrai si [param carte] ("" : aucune ne s'ouvre) reçoit chez les testeurs le chat qui ne lance rien.
static func chat_pour_ecrire(carte: String) -> bool:
	if carte == "" or not version_des_testeurs():
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return not carte in (d.get("cartes_sans_chat", []) if d is Dictionary else [])


## "" si l'archive se fait dans ce lancement, sinon la raison.
static func pourquoi_pas(arbre: SceneTree) -> String:
	if force >= 0:
		return "" if force == 1 else "coupé par un test"
	return decider(version_des_testeurs(), DisplayServer.get_name(), Engine.get_write_movie_path() != "" or OS.has_feature("movie"),
		arbre.get_script() != null, OS.get_cmdline_user_args(), OS.get_environment("MON_JEU_RELANCE"))


## Fonction pure : le test lui donne tout ce qu'elle lit.
static func decider(testeurs: bool, ecran: String, film: bool, script: bool, options: PackedStringArray, relance: String) -> String:
	if not testeurs:
		return "pas la version des testeurs"
	if ecran == "headless":
		return "sans fenêtre"
	if film:
		return "un film s'enregistre"
	if script or relance == "non":  # « -s » : un essai ou un pilote ; la variable : essais du serveur (relance_rendu.gd)
		return "un essai joue"
	for option in options:
		for pilote: String in PILOTES:
			if option.begins_with(pilote):
				return "un pilote joue (%s)" % pilote
	return ""


## Le seul chemin d'un bouton « Quitter », la partie déjà écrite.
static func quitter(arbre: SceneTree) -> void:
	var nous := arbre.get_first_node_in_group(GROUPE)
	if nous != null:
		nous.fermer("Quitter")
	else:
		arbre.quit()


## Le jeu va se relancer tout seul : pas d'archive, celui qui s'ouvre reprend cette partie. Faux : raté, on reste.
static func passer_la_main(arbre: SceneTree, oui: bool) -> void:
	var nous := arbre.get_first_node_in_group(GROUPE)
	if nous != null:
		nous._seance["relance"] = oui
		nous._ecrire_la_seance()


func _ready() -> void:
	name = "DossierDeTest"
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUPE)
	var lu = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	_d = lu if lu is Dictionary else {}
	get_tree().auto_accept_quit = false  # la croix passe par _notification()
	_ouvrir_la_seance()
	var battement := Timer.new()
	battement.wait_time = float(_d.get("battement_s", 10.0))
	battement.autostart = true
	battement.timeout.connect(_battre)
	add_child(battement)
	get_tree().create_timer(float(_d.get("attente_s", 3.0))).timeout.connect(_chercher_les_coupees)


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter(CATEGORIE, texte)


# --- La partie en cours -----------------------------------------------------------------------------

func _seances() -> String:
	return racine.path_join("seances")


func _ouvrir_la_seance() -> void:
	DirAccess.make_dir_recursive_absolute(_seances())
	var journal: Node = get_node("/root/Debug").module("log")
	var messages := dossier_messages.path_join("du_joueur.jsonl")
	var maintenant := int(Time.get_unix_time_from_system())
	_seance = {"id": "%d_%d" % [maintenant, OS.get_process_id()], "debut": maintenant, "vu": maintenant,
		"journal": journal._premier_fichier.get_file().trim_prefix("partie_").get_basename() if journal != null else "",
		"messages_depuis": FileAccess.get_size(messages) if FileAccess.file_exists(messages) else 0,
		"cartes": [], "morts": 0, "sauvegarde": "", "version": version(), "relance": false}
	_ecrire_la_seance()
	_garder_les_captures()


# Une capture que nous n'avons pas encore rangée ne s'efface pas (terminal_test.gd n'en garde que trente).
func _garder_les_captures() -> void:
	var debut := int(_seance["debut"])
	for s: Dictionary in _lire_les_seances():
		debut = mini(debut, int(s["debut"]))
	load(TERMINAL).captures_gardees_depuis = debut


static func version() -> String:
	var v := str(ProjectSettings.get_setting("application/config/version", ""))
	return v if v != "" else "sources"


func _ecrire_la_seance() -> void:
	var f := FileAccess.open(_seances().path_join(_seance["id"] + ".json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_seance))


func _battre() -> void:
	if _ferme_depuis > 0:
		return
	_mettre_a_jour()
	_ecrire_la_seance()
	_montrer_la_coupee()


func _mettre_a_jour() -> void:
	_seance["vu"] = int(Time.get_unix_time_from_system())
	var scene := get_tree().current_scene
	if scene != null and scene.get("carte") is String and scene.has_node("Player"):
		if not scene.get("carte") in _seance["cartes"]:
			_seance["cartes"].append(scene.get("carte"))
		_seance["sauvegarde"] = get_node("/root/Sauvegarde").chemin


# Une mort dure plus d'une image, et la partie peut recommencer avec un autre personnage : on regarde.
func _process(_delta: float) -> void:
	var personnage = get_node("/root/Joueur").get("personnage")
	var vivant: bool = personnage == null or personnage.est_vivant()
	if _vivant and not vivant:
		_seance["morts"] += 1
	_vivant = vivant
	if _fil != null and not _fil.is_alive():
		_fil_fini(_fil.wait_to_finish())
	if _ferme_depuis > 0 and _boite == null \
			and Time.get_ticks_msec() - _ferme_depuis > float(_d.get("ferme_quoi_qu_il_arrive_s", 15.0)) * 1000.0:
		_noter("trop long : le jeu se ferme sans attendre")
		_partir()


# --- L'archive -----------------------------------------------------------------------------------------

## Où ranger, le premier qui marche : « Documents », le dossier personnel, puis celui des parties.
func sorties() -> Array:
	if dossier_sortie != "":
		return [ProjectSettings.globalize_path(dossier_sortie)]
	var nom := str(_d.get("dossier", "{jeu}-dossiers-de-test")).format({"jeu": Contenu.nom_du_jeu()})
	var maison := OS.get_environment("USERPROFILE") if OS.get_name() == "Windows" else OS.get_environment("HOME")
	var liste := lieux(OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS), maison, OS.get_user_data_dir(),
		[OS.get_environment("OneDrive"), OS.get_environment("OneDriveConsumer"), OS.get_environment("OneDriveCommercial")])
	return liste.map(func(l: String) -> String: return l.path_join(nom))


## Fonction pure. Un « Documents » que OneDrive recopie en ligne ne sert pas : rien ne part tout seul.
static func lieux(documents: String, maison: String, parties: String, en_ligne: Array) -> Array:
	var simple := func(p: String) -> String: return p.replace("\\", "/").trim_suffix("/").to_lower() + "/"
	var liste := []
	for lieu: String in [documents, maison, parties]:
		if lieu == "" or lieu in liste or "/onedrive" in simple.call(lieu) or en_ligne.any(func(o: String) -> bool:
				return o != "" and simple.call(lieu).begins_with(simple.call(o))):
			continue
		liste.append(lieu)
	return liste


# Un numéro tiré au hasard, une fois : il relie les archives d'un même testeur sans dire qui il est.
func _testeur() -> String:
	var chemin := racine.path_join("testeur.txt")
	var lu := FileAccess.get_file_as_string(chemin).strip_edges() if FileAccess.file_exists(chemin) else ""
	if lu.length() == 8 and lu.is_valid_hex_number():
		return lu
	lu = Crypto.new().generate_random_bytes(4).hex_encode()
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	if f != null:
		f.store_string(lu)
	return lu


func _composer(seance: Dictionary, suites: Array, coupee: bool) -> void:
	_stop = [false]
	_en_fil = {"seance": seance, "suites": suites, "coupee": coupee}
	var infos := Signaler.infos(get_tree())
	if coupee:
		infos = "Partie arrêtée d'un coup ; ceci a été écrit au lancement suivant.\r\n" + infos
	var q := {"seance": seance.duplicate(true), "suites": suites.duplicate(true), "coupee": coupee, "d": _d, "infos": infos,
		"discord": discord(_d, dossier_du_programme), "secrets": Signaler.secrets_du_pc(), "journaux": Signaler.dossier_journaux, "messages": dossier_messages,
		"notes": NotesDesModeles.chemin, "sorties": sorties(), "jeu": Contenu.nom_du_jeu(), "testeur": _testeur(), "stop": _stop,
		"quand": int(seance["vu"]) if coupee else int(Time.get_unix_time_from_system()),
		"limite_ms": int(float(_d.get("temps_coupee_s" if coupee else "temps_s", 4.0)) * 1000.0)}
	for suite: Dictionary in suites:  # la partie a commencé avant la relance
		q["seance"]["debut"] = mini(q["seance"]["debut"], int(suite["debut"]))
		q["seance"]["messages_depuis"] = mini(q["seance"]["messages_depuis"], int(suite["messages_depuis"]))
	_fil = Thread.new()
	if _fil.start(Contenu.composer.bind(q), Thread.PRIORITY_LOW if coupee else Thread.PRIORITY_NORMAL) != OK:
		_fil = null
		_fil_fini(null)


# [param fait] : ce que rend composer(), null s'il s'est arrêté sur une erreur.
func _fil_fini(fait: Variant) -> void:
	_fil = null
	var de := _en_fil
	_en_fil = {}
	if not fait is Dictionary:
		fait = {"chemins": [], "erreur": "arrêté en route"}
	if fait["erreur"] == "":
		for s: Dictionary in de["suites"] + [de["seance"]]:
			DirAccess.remove_absolute(_seances().path_join(s["id"] + ".json"))
		_noter("archive prête%s : %s, %.2f Mo en %d ms ; %d message(s), %d capture(s), journaux %.1f Mo gardés, %.1f Mo laissés" % [
			" (partie coupée)" if de["coupee"] else "", ", ".join(fait["chemins"].map(func(c: String) -> String: return c.get_file())),
			fait["octets"] / 1e6, fait["ms"], fait["messages"], fait["captures"], fait["journaux_octets"] / 1e6, fait["laisses_octets"] / 1e6])
	else:
		_noter("ERREUR : archive pas préparée%s : %s" % [" (partie coupée)" if de["coupee"] else "",
			Signaler.nettoyer(fait["erreur"], Signaler.secrets_du_pc())["texte"]])
	if fait.get("captures_perdues", 0) > 0:
		_noter("ERREUR : %d capture(s) illisible(s), l'archive le dit" % fait["captures_perdues"])
	if de["coupee"]:
		if fait["erreur"] == "":
			_a_montrer = fait
		if _ferme_depuis > 0:
			_composer(_seance, _suites, false)
		else:
			_montrer_la_coupee()
			_la_coupee_suivante()
	else:
		_montrer(fait)


# --- La fermeture ---------------------------------------------------------------------------------------

func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_WM_CLOSE_REQUEST:
		fermer.call_deferred("la croix de la fenêtre")  # après sauvegarde.gd, qui écrit la partie


## Prépare l'archive, puis ferme le jeu. Demandé une deuxième fois, il se ferme tout de suite.
func fermer(par: String) -> void:
	if _ferme_depuis > 0:
		_noter("fermeture demandée une deuxième fois (%s) : le jeu se ferme" % par)
		_partir()
		return
	_ferme_depuis = Time.get_ticks_msec()
	_noter("le jeu se ferme (%s) : archive en préparation" % par)
	for chat in get_tree().get_nodes_in_group("terminal"):
		chat.conclure()  # la capture en cours et son commentaire
	_mettre_a_jour()
	_ecrire_la_seance()
	_poser_le_fond()
	if _boite != null:
		_boite.queue_free()
		_boite = null
	if _fil == null:
		_composer(_seance, _suites, false)
	else:
		_stop[0] = true  # celle d'une partie coupée finit d'abord, au plus court


# Le monde ne se dessine plus et ne s'entend plus ; ce qu'on lit est devant.
func _poser_le_fond() -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	AudioServer.set_bus_mute(0, true)
	get_tree().root.disable_3d = true
	var plan := CanvasLayer.new()
	plan.name = "Fond"
	plan.layer = 127
	var fond := ColorRect.new()
	fond.color = Color(0.05, 0.05, 0.06)
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	plan.add_child(fond)
	var texte := Label.new()
	texte.text = str(_d.get("prepare", ""))
	texte.set_anchors_preset(Control.PRESET_FULL_RECT)
	texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	texte.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	plan.add_child(texte)
	add_child(plan)


func _montrer(fait: Dictionary) -> void:
	if get_node_or_null("Fond") != null:
		(get_node("Fond").get_child(1) as Label).text = ""
	_boite = _creer_la_boite(fait, "")
	_boite.tree_exited.connect(_partir)
	add_child(_boite)
	_noter("fenêtre montrée, %d ms après la demande de fermeture" % (Time.get_ticks_msec() - _ferme_depuis))


func _creer_la_boite(fait: Dictionary, avant: String) -> AcceptDialog:
	var chemins: Array = fait["chemins"]
	var lien := discord(_d, dossier_du_programme)
	var textes := _d.duplicate()
	if not chemins.is_empty():
		textes["pret"] = avant + str(_d.get("pret", "")).format({
			"fichiers": "\n".join(chemins.map(func(c: String) -> String: return c.get_file())),
			"dossier": a_lire(chemins[0].get_base_dir(), OS.get_name()), "lien": "\n" + lien if lien != "" else "",
			"ce_fichier": "ce fichier" if chemins.size() == 1 else "ces %d fichiers" % chemins.size()})
	var boite := Signaler.fenetre({"chemin": chemins[0] if not chemins.is_empty() else "", "erreur": fait["erreur"]},
		get_node("/root/Debug"), textes, CATEGORIE, "FenetreDossierDeTest")
	if lien != "" and not chemins.is_empty():
		boite.add_button(str(_d.get("discord_bouton", "Ouvrir le Discord")), true, "discord")
		boite.add_button(str(_d.get("discord_copier", "Copier l'adresse")), true, "copier")
		boite.custom_action.connect(func(action: StringName) -> void:
			if action == &"discord":
				_noter("bouton « %s » : %s" % [_d.get("discord_bouton", ""), "ouvert" if OS.shell_open(lien) == OK else "ERREUR, pas ouvert"])
			elif action == &"copier":
				DisplayServer.clipboard_set(lien)
				_noter("bouton « %s » : adresse copiée" % _d.get("discord_copier", "")))
	return boite


## Le lien d'invitation : celui du fichier à côté du programme, sinon celui des données ; "" s'il n'y en a
## pas un vrai. Fonction pure. Un jeu lancé depuis ses sources n'a pas de tel fichier.
static func discord(d: Dictionary, a_cote: String) -> String:
	var essais := [str(d.get("discord", ""))]
	var chemin := a_cote.path_join(str(d.get("discord_fichier", "discord.txt")))
	if a_cote != "" and FileAccess.file_exists(chemin):
		var f := FileAccess.open(chemin, FileAccess.READ)
		if f != null:
			essais.push_front(f.get_buffer(500).get_string_from_utf8().trim_prefix("\uFEFF"))
	var bon := RegEx.create_from_string("^https://discord(?:\\.gg|\\.com/invite)/[A-Za-z0-9-]{2,64}/?$")
	for essai: String in essais:
		var ligne := essai.strip_edges().get_slice("\n", 0).strip_edges()
		if bon.search(ligne) != null:
			return ligne
	return ""


## Un chemin comme l'écrit le système du joueur.
static func a_lire(chemin: String, systeme: String) -> String:
	return chemin.replace("/", "\\") if systeme == "Windows" else chemin


# Rien ne retient plus le jeu, même un fil bloqué sur un disque qui ne répond pas.
func _partir() -> void:
	if not is_inside_tree():
		return
	_stop[0] = true
	if _fil != null and _fil.is_alive():
		OS.kill(OS.get_process_id())  # la partie est écrite ; l'archive se refera au prochain lancement
		return
	if _fil != null:
		_fil.wait_to_finish()
		_fil = null
	get_tree().quit()


# --- Après un plantage ------------------------------------------------------------------------------------

func _lire_les_seances() -> Array:
	var lues := []
	for nom in DirAccess.get_files_at(_seances()):
		var json := JSON.new()
		if nom != _seance["id"] + ".json" and json.parse(FileAccess.get_file_as_string(_seances().path_join(nom))) == OK \
				and json.data is Dictionary and json.data.has_all(["id", "debut", "vu", "messages_depuis", "journal"]) \
				and json.data["id"] + ".json" == nom:
			lues.append(json.data)
	lues.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["debut"] < b["debut"])
	return lues


func _chercher_les_coupees() -> void:
	if _ferme_depuis > 0:
		return
	var maintenant := Time.get_unix_time_from_system()
	var attendre := false
	var suites := []
	var toutes := _lire_les_seances()
	for i in toutes.size():
		var s: Dictionary = toutes[i]
		if s.get("relance", false):
			suites.append(s)
			continue
		if maintenant - float(s["vu"]) < float(_d.get("coupee_apres_s", 25.0)):
			attendre = true  # peut-être un autre jeu ouvert : on regardera plus tard
			suites = []
			continue
		s["messages_jusqu_a"] = toutes[i + 1]["messages_depuis"] if i + 1 < toutes.size() else _seance["messages_depuis"]
		if not _vues.has(s["id"]):
			_vues[s["id"]] = true
			_coupees.append([s, suites])
		suites = []
	_suites = suites  # les dernières : ce lancement est leur suite
	if not _coupees.is_empty():
		_noter("%d partie(s) arrêtée(s) d'un coup : leur archive se fait maintenant" % _coupees.size())
		_la_coupee_suivante()
	if attendre:
		get_tree().create_timer(float(_d.get("coupee_apres_s", 25.0)) + 5.0).timeout.connect(_chercher_les_coupees)


func _la_coupee_suivante() -> void:
	if _coupees.is_empty() or _fil != null:
		return
	var c: Array = _coupees.pop_front()
	_composer(c[0], c[1], true)


# À l'accueil seulement, et sans rien bloquer : on peut jouer sans la fermer.
func _montrer_la_coupee() -> void:
	var scene := get_tree().current_scene
	if _a_montrer.is_empty() or _boite != null or _ferme_depuis > 0 or scene == null \
			or scene.scene_file_path != preload("res://scripts/cartes.gd").ACCUEIL:
		return
	var boite := _creer_la_boite(_a_montrer, str(_d.get("pret_coupee", "")))
	_a_montrer = {}
	boite.exclusive = false
	_boite = boite
	boite.tree_exited.connect(func() -> void:
		if _boite == boite:
			_boite = null)
	add_child(boite)
