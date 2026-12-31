extends SceneTree
## =============================================================================
## test_dossier_de_test.gd — L'archive que les testeurs nous envoient : complète, propre, à la bonne taille
## =============================================================================
##   godot --headless --path . -s res://scripts/test_dossier_de_test.gd
## Tout est fabriqué ici : un compte avec des accents et une espace, une machine, des clés, des onglets
## privés, des journaux et des captures. On cherche ensuite tout cela, octet par octet, dans les archives.
## Les vraies fermetures, avec une fenêtre : outils/dossiers_de_test/essai_reel.sh. Code 1 si échec.

const Dossier := preload("res://scripts/dossier_de_test.gd")
const Contenu := preload("res://scripts/dossier_de_test_contenu.gd")
const Signaler := preload("res://scripts/signaler.gd")
const Terminal := preload("res://scripts/terminal_test.gd")
const ICI := "user://essai_dossier_de_test"
const COMPTE := "Élodie Müller"
const MACHINE := "PC-SALON-7QX"
const PRIVE := "phrase-privee-du-deuxieme-onglet"

var _echecs := 0
var _journal: Array[String] = []
var _d := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _lancer() -> void:
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _journal.append(l))
	_effacer(ICI)
	_d = JSON.parse_string(FileAccess.get_file_as_string(Dossier.CHEMIN))
	_quand_il_dort()
	_ou_ranger()
	_ou_est_le_chat()
	_le_lien()
	_sans_connexion()
	_le_nettoyage()
	_une_partie_ordinaire()
	_sans_message()
	_vingt_captures()
	_capture_illisible()
	_trop_gros()
	_impossible_a_ecrire()
	_les_dix_dernieres()
	await _le_chat_qui_n_ecrit_que()
	await _apres_un_plantage()
	await _la_fermeture()
	_effacer(ICI)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# --- Les exemples ---------------------------------------------------------------------------------

func _effacer(dossier: String) -> void:
	if not DirAccess.dir_exists_absolute(dossier):
		return
	for f in DirAccess.get_files_at(dossier):
		DirAccess.remove_absolute(dossier.path_join(f))
	for sous in DirAccess.get_directories_at(dossier):
		_effacer(dossier.path_join(sous))
	DirAccess.remove_absolute(dossier)


func _ecrire(chemin: String, texte: String) -> void:
	DirAccess.make_dir_recursive_absolute(chemin.get_base_dir())
	FileAccess.open(chemin, FileAccess.WRITE).store_string(texte)


## Les faux du piège s'écrivent en morceaux : le dépôt ne garde ni chemin, ni adresse, ni clé entiers.
func _f(texte: String) -> String:
	return texte.format({"U": "Us" + "ers", "H": "ho" + "me", "A": "@", "PRIV": "PRIV" + "ATE", "C": COMPTE, "M": MACHINE})


func _secrets() -> Dictionary:
	var s := Signaler.secrets_du_pc()
	s["noms"].append(COMPTE)
	s["machines"].append(MACHINE)
	s["chemins"][_f("C:\\{U}\\{C}")] = "<dossier>"
	s["chemins"][_f("D:/Mes jeux/{C}/Bureau")] = "<dossier>"
	return s


const CLE_FAUSSE := "MIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQC7VJTUt9Us8cKj"


func _pieges() -> PackedStringArray:
	return _f("\n".join([
		"C:\\{U}\\{C}\\AppData\\Roaming\\jeu\\logs",
		"C:\\\\{U}\\\\{C}\\\\AppData dans un JSON",
		"C:/{U}/{C}/Documents, et file:///C:/{U}/%C3%89lodie%20M%C3%BCller/x",
		"D:\\Mes jeux\\{C}\\Bureau\\capture.png",
		"/mnt/c/{U}/quelquun/Desktop et /{H}/quelquun/jeu",
		"le compte {C}, ÉLODIE MÜLLER, élodie müller, Élodie_Müller, Elodie Muller, E\u0301lodie Mu\u0308ller",
		"abîmé : \uFFFDlodie M\uFFFDller",
		"machine {M} et pc-salon-7qx.local",
		"écris à elodie{A}exemple.fr",
		"-----BEGIN {PRIV} KEY-----\\n" + CLE_FAUSSE + "\\n-----END {PRIV} KEY-----",
		"une ligne seule : " + CLE_FAUSSE,
		"gh" + "p_" + "abcdefghij0123456789ABCDEFGHIJ",
	])).split("\n")


## Combien de choses interdites se lisent dans ce texte.
func _restes(texte: String, ceux_d_ici := true) -> PackedStringArray:
	var bas := texte.to_lower()
	var trouves := PackedStringArray()
	for m: String in [COMPTE, "müller", "muller", "elodie", "lodie", "quelquun", "m%c3%bc", MACHINE, PRIVE, CLE_FAUSSE, "abcdefghij0123456789", "exemple.fr"]:
		if bas.contains(m.to_lower()):
			trouves.append(m)
	var s := Signaler.secrets_du_pc()
	for mot: String in s["noms"] + s["machines"] if ceux_d_ici else []:  # sans les écrire
		if mot.strip_edges() != "" and RegEx.create_from_string("(?i)(?<![A-Za-z0-9])" + Signaler._echapper(mot.strip_edges()) + "(?![A-Za-z0-9])").search(texte) != null:
			trouves.append("(un vrai nom de ce PC)")
	return trouves


func _image(i: int, bruit := 0) -> Image:
	var image := Image.create(320, 180, false, Image.FORMAT_RGB8)
	var hasard := RandomNumberGenerator.new()
	hasard.seed = i
	for y in 180:
		for x in 320:
			var b := hasard.randf() * bruit / 100.0
			image.set_pixel(x, y, Color(fmod(x / 320.0 + i * 0.05 + b, 1.0), y / 180.0 * 0.7 + b * 0.3, 0.3 + 0.3 * sin(x * y / 900.0) + b * 0.3))
	image.resize(1280, 720, Image.INTERPOLATE_NEAREST if bruit > 0 else Image.INTERPOLATE_CUBIC)
	return image


## Une partie d'essai dans un dossier neuf. Rend la demande que lit composer().
func _partie(nom: String, messages: int, captures: int, journal_mo := 1.0, bruit := 0) -> Dictionary:
	var ici := ICI + "/" + nom
	_effacer(ici)
	DirAccess.make_dir_recursive_absolute(ici + "/messages")
	_ecrire(ici + "/chat.json", JSON.stringify({"courant": 1, "onglets": [{"nom": "Onglet 1", "messages": []}, {"nom": "à moi", "messages": [{"texte": PRIVE}]}]}))
	_ecrire(ici + "/mj/cle_privee.key", CLE_FAUSSE)
	var avant := JSON.stringify({"numero": 1, "texte": "un message d'une autre partie"}) + "\n"
	var lignes := avant
	var pieges := _pieges()
	for i in messages:
		lignes += JSON.stringify({"numero": i + 2, "heure": "2026-12-31 18:%02d:00" % (i % 60), "texte": "message %d : %s" % [i, pieges[i % pieges.size()]], "carte": "essai", "position": [i, 0.1, 2], "image": null}) + "\n"
	var une: PackedByteArray = _image(0, bruit).save_png_to_buffer() if captures > 0 else PackedByteArray()
	for i in captures:
		var fichier := "capture_%d_%03d.png" % [1798000000 + i, i]
		if i < 20:
			_image(i, bruit).save_png(ici + "/messages/" + fichier)
		else:
			FileAccess.open(ici + "/messages/" + fichier, FileAccess.WRITE).store_buffer(une)
		lignes += JSON.stringify({"numero": 1000 + i, "heure": "2026-12-31 19:%02d:00" % (i % 60), "texte": "capture %d" % i, "carte": "essai", "position": [0, 0, 0],
			"image": _f("C:\\{U}\\{C}\\AppData\\Roaming\\jeu\\messages\\") + fichier}) + "\n"
	_ecrire(ici + "/messages/du_joueur.jsonl", lignes)
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 7
	var bloc := PackedStringArray()
	for i in 4000:
		bloc.append("[PARTIE] [%02d:%02d.%03d] [INFO] [combat] coup de hache sur squelette#%d : %d dégâts en (%.1f, %.1f, %.1f)" % [i / 60 % 60, i % 60, hasard.randi() % 1000,
			hasard.randi() % 900, hasard.randi() % 400, hasard.randf() * 500, hasard.randf() * 9, hasard.randf() * 500])
	bloc.append_array(pieges)
	bloc.append("[PARTIE] [00:01.000] [DEBUG] [ARBRE] + Cachette (Node3D) chemin=/root/Main/Cachette")
	var texte := "\n".join(bloc) + "\n"
	var reste := journal_mo * 1e6
	var rang := 1
	while reste > 0:
		var f := FileAccess.open("%s/logs/partie_20261231_180000%s.log" % [ici, "" if rang == 1 else "_%d" % rang], FileAccess.WRITE) if DirAccess.make_dir_recursive_absolute(ici + "/logs") == OK else null
		if rang == 1:
			f.store_string("[PARTIE] TOUT DEBUT, version et PC\n")
		var ecrits := 0
		while reste > 0 and ecrits < 10485760:
			f.store_string(texte)
			ecrits += texte.length()
			reste -= texte.length()
			if ecrits > 3000000 and ecrits < 3000000 + texte.length() and rang == 1:
				f.store_string("[PARTIE] [05:00.000] [ERREUR] [moteur] une erreur au milieu, %d\n" % rang)
		if reste <= 0:
			f.store_string("[PARTIE] TOUTE FIN de la partie\n")
		rang += 1
	_ecrire(ici + "/logs/godot.log", "[PARTIE] déjà dans l'autre\nSCRIPT ERROR: quelque chose, %s\n" % pieges[0])
	_ecrire(ici + "/logs/partie_20260101_000000.log", "UNE AUTRE PARTIE\n")
	_ecrire(ici + "/logs/combat_20261231_180000.jsonl", "{\"qui\": \"squelette\"}\n")
	_ecrire(ici + "/partie.json", JSON.stringify({"partie": {"position": {"x": 1}, "joueur": {"personnage": {"niveau": 12}, "quetes": {"q1": "rendue"}, "histoire": {"faits": {}}, "inventaire": {"epee": 1}}}}))
	return {"seance": {"id": "1798000000_1", "debut": 1798000000, "vu": 1798003600, "journal": "20261231_180000", "messages_depuis": avant.to_utf8_buffer().size(),
			"cartes": ["essai"], "morts": 3, "sauvegarde": ici + "/partie.json", "version": "essai"},
		"suites": [], "infos": "Carte graphique : essai\r\n" + "\r\n".join(pieges), "secrets": _secrets(), "d": _d, "journaux": ici + "/logs", "messages": ici + "/messages",
		"sorties": [ProjectSettings.globalize_path(ici + "/sortie")], "jeu": Contenu.nom_du_jeu(), "discord": "https://discord.gg/essai", "quand": 1798003600, "coupee": false, "testeur": "0a1b2c3d", "limite_ms": 4000, "stop": [false]}


## Tout ce que contiennent ces archives : nom -> octets (les fichiers communs : ceux de la dernière).
func _ouvrir(chemins: Array) -> Dictionary:
	var tout := {}
	for c: String in chemins:
		var zip := ZIPReader.new()
		if zip.open(c) != OK:
			return {}
		for n in zip.get_files():
			if not n.ends_with("/"):
				tout[n] = zip.read_file(n)
		zip.close()
	return tout


func _propre(chemins: Array, tout: Dictionary) -> bool:
	var trouves := PackedStringArray(["rien à lire"] if tout.is_empty() else [])
	for n: String in tout:
		trouves.append_array(_restes(n))
		if not n.ends_with(".jpg"):
			trouves.append_array(_restes(tout[n].get_string_from_utf8()))
	for c: String in chemins:
		trouves.append_array(_restes(c.get_file()))
	if not trouves.is_empty():
		print("        restes : ", ", ".join(trouves))
	return trouves.is_empty()


func _texte(tout: Dictionary, nom: String) -> String:
	return tout[nom].get_string_from_utf8() if tout.has(nom) else ""


# --- Les cas ------------------------------------------------------------------------------------------

func _quand_il_dort() -> void:
	var rien := PackedStringArray()
	_verifier(Dossier.decider(true, "windows", false, false, rien, "") == "", "version des testeurs, une fenêtre, un joueur : l'archive se fait")
	var endormi := {"pas testeur": [false, "windows", false, false, rien, ""], "sans fenêtre": [true, "headless", false, false, rien, ""],
		"film": [true, "x11", true, false, rien, ""], "essai -s": [true, "x11", false, true, rien, ""], "serveur": [true, "x11", false, false, rien, "non"],
		"pilote du paquet": [true, "x11", false, false, PackedStringArray(["--pilote=premier"]), ""], "banc": [true, "x11", false, false, PackedStringArray(["--bench"]), ""],
		"scénario": [true, "x11", false, false, PackedStringArray(["--scenario=x"]), ""], "agent": [true, "x11", false, false, PackedStringArray(["--agent-port=7777"]), ""]}
	for cas: String in endormi:
		_verifier(Dossier.decider.callv(endormi[cas]) != "", "%s : rien ne se fait" % cas)
	_verifier(Dossier.pourquoi_pas(self) != "" and get_first_node_in_group(Dossier.GROUPE) == null, "dans cet essai-ci, il dort")


func _ou_ranger() -> void:
	var u := _f("C:\\{U}\\x")
	_verifier(Dossier.lieux(u + "\\Documents", u, u + "\\AppData", ["", "", ""]) == [u + "\\Documents", u, u + "\\AppData"], "« Documents » d'abord, puis le dossier personnel, puis celui des parties")
	_verifier(Dossier.lieux(u + "\\OneDrive\\Documents", u, u + "\\AppData", [""])[0] == u, "« Documents » dans OneDrive : le dossier personnel, rien ne part en ligne")
	_verifier(Dossier.lieux("E:\\Nuage\\Documents", u, u + "\\AppData", ["e:/nuage"])[0] == u, "OneDrive sous un autre nom : reconnu aussi")
	_verifier(not Contenu.nom_du_jeu().contains(" ") and Contenu.nom_du_jeu().to_ascii_buffer().get_string_from_ascii() == Contenu.nom_du_jeu(), "le nom du jeu, bon pour un fichier : %s" % Contenu.nom_du_jeu())


# Chez les testeurs seulement, et jamais là où « cartes_sans_chat » le dit.
func _ou_est_le_chat() -> void:
	_verifier(not Dossier.chat_pour_ecrire("jeu") and not Dossier.chat_pour_ecrire("essai"), "chez nous, rien ne change : pas de chat de plus")
	Dossier.force = 1
	_verifier(["essai", "jeu", "nord", "grand_siege"].all(Dossier.chat_pour_ecrire), "chez les testeurs, Entrée ouvre le chat sur les cartes et les mondes")
	_verifier(not Dossier.chat_pour_ecrire("jeanzantest") and not Dossier.chat_pour_ecrire(""), "aucun chat sur Jeanzantest, ni à l'accueil")
	Dossier.force = -1
	_verifier(Dossier.a_lire("C:/x/Documents", "Windows") == "C:\\x\\Documents" and Dossier.a_lire("/x/y", "Linux") == "/x/y", "le chemin montré s'écrit comme chez le joueur")


func _le_lien() -> void:
	var ici := ICI + "/programme"
	var vide := {"discord": ""}
	_verifier(Dossier.discord(vide, ici) == "" and Dossier.discord(vide, "") == "", "aucun fichier : aucun lien")
	for bon: String in ["https://discord.gg/AbC-123", "  https://discord.com/invite/abc \r\n", "\uFEFFhttps://discord.gg/abc\r\nle reste"]:
		_ecrire(ici + "/discord.txt", bon)
		_verifier(Dossier.discord(vide, ici).begins_with("https://discord."), "lien accepté : %s" % bon.c_escape())
	for mauvais: String in ["", "\n\n", "bonjour", "http://discord.gg/abc", "https://discord.gg.exemple.fr/abc", "https://discord.gg/", "https://exemple.fr/?https://discord.gg/abc",
			"https://discord.gg/abc?x=1", "https://discord.gg/abc /x", "file:///etc/passwd", "https://discord.gg" + "@exemple.fr/abc"]:
		_ecrire(ici + "/discord.txt", mauvais)
		_verifier(Dossier.discord(vide, ici) == "", "refusé : %s" % mauvais.c_escape())
	FileAccess.open(ici + "/discord.txt", FileAccess.WRITE).store_buffer(PackedByteArray([255, 254, 0, 104, 200]))
	_verifier(Dossier.discord(vide, ici) == "" and Dossier.discord({"discord": "https://discord.gg/donnees"}, ici) == "https://discord.gg/donnees", "fichier illisible : pas de lien, ou celui des données")


func _capture_illisible() -> void:
	var q := _partie("illisible", 1, 2)
	_ecrire(q["messages"].path_join("capture_1798000001_001.png"), "pas une image")
	var fait := Contenu.composer(q)
	var tout := _ouvrir(fait["chemins"])
	_verifier(fait["captures_perdues"] == 1 and _texte(tout, "messages.txt").contains("IMAGE PERDUE") and _texte(tout, "messages.txt").contains("capture 1"),
		"une capture abîmée : son message reste, et l'archive dit que l'image manque")


func _sans_connexion() -> void:
	for script: String in ["dossier_de_test.gd", "dossier_de_test_contenu.gd", "signaler.gd"]:
		var source := FileAccess.get_file_as_string("res://scripts/" + script)
		var trouves := ["HTTPRequest", "HTTPClient", "StreamPeerTCP", "PacketPeerUDP", "WebSocket", "ENet", "OS.execute", "create_process"].filter(
			func(m: String) -> bool: return source.contains(m))
		_verifier(trouves.is_empty() and source.count("shell_open") == int(script == "dossier_de_test.gd"), "%s : aucune connexion, aucun programme lancé %s" % [script, str(trouves)])


func _le_nettoyage() -> void:
	var motifs := Signaler.motifs(_secrets())
	for piege: String in _pieges():
		var propre := Signaler.nettoyer_avec(piege, motifs)
		var restes := _restes(propre)
		_verifier(restes.is_empty() and propre.contains("<"), "nettoyé : %s%s" % [propre.left(110), "" if restes.is_empty() else "  RESTE " + str(restes)])
	# Un compte de deux lettres, une machine de deux signes : retirés aussi, comme mots entiers.
	var courts := Signaler.motifs({"noms": ["Jo"], "machines": ["K7"]})
	_verifier(Signaler.nettoyer_avec("Jo a joué, dit JO (jo@k7) sur K7 ; le jovial k78 reste", courts) == "<nom> a joué, dit <nom> (<nom>@<machine>) sur <machine> ; le jovial k78 reste",
		"un compte de deux lettres et une machine de deux signes sont retirés, sans manger les mots")
	_verifier(Signaler.motifs({"noms": ["J"]}).size() == Signaler.motifs({}).size() + 1 and Signaler.motifs({"noms": ["7"]}).size() == Signaler.motifs({}).size(), "une seule lettre aussi ; un chiffre seul, non")
	var long := "res://assets/modeles/animaux/loup_gris/loup_gris.glb, coup de hache : 12 dégâts, élan paré, Molière"
	_verifier(Signaler.nettoyer_avec(long, motifs) == long, "une ligne ordinaire ne change pas")


func _une_partie_ordinaire() -> void:
	var q := _partie("ordinaire", 24, 2, 3.0)
	var fait := Contenu.composer(q)
	_verifier(fait["erreur"] == "" and fait["chemins"].size() == 1, "une partie ordinaire : une archive, %s (%.2f Mo, %d ms) %s" % [str(fait["chemins"].map(func(c: String) -> String: return c.get_file())), fait["octets"] / 1e6, fait["ms"], fait["erreur"]])
	var tout := _ouvrir(fait["chemins"])
	for voulu: String in ["LISEZ-MOI.txt", "infos.txt", "messages.txt", "messages.jsonl", "partie.json", "journaux/partie_20261231_180000.log", "journaux/godot.log", "journaux/combat_20261231_180000.jsonl"]:
		_verifier(tout.has(voulu), "elle contient %s" % voulu)
	_verifier(_propre(fait["chemins"], tout), "nom de compte, machine, clés, onglet privé, dossiers : zéro dans toute l'archive")
	var lisez := _texte(tout, "LISEZ-MOI.txt")
	_verifier(["processeur", "mémoire", "écran", "langue", "images par seconde", "dossiers-de-test", "problèmes", "https://discord.gg/essai"].all(func(m: String) -> bool: return lisez.contains(m)) and not lisez.contains("{"),
		"LISEZ-MOI.txt dit tout ce qu'infos.txt contient, et où déposer l'archive")
	var messages := _texte(tout, "messages.txt")
	_verifier(messages.contains("message 23") and not messages.contains("une autre partie"), "les 24 messages de cette partie, et pas ceux d'avant")
	_verifier(messages.contains("image : captures/capture_1798000001_001.jpg") and tout.has("captures/capture_1798000001_001.jpg"), "chaque capture est là, nommée par son message")
	var partie = JSON.parse_string(_texte(tout, "partie.json"))
	_verifier(partie is Dictionary and partie["morts"] == 3 and partie["duree_s"] == 3600 and partie["histoire"]["niveau"] == 12 and partie["histoire"]["quetes"].has("q1") and not str(partie).contains("epee"),
		"partie.json : durée, morts, niveau et quêtes, sans le reste de la sauvegarde")
	_verifier(not tout.keys().any(func(n: String) -> bool: return n.contains("20260101")), "les journaux d'une autre partie restent dehors")
	_verifier(not _texte(tout, "journaux/godot.log").contains("déjà dans l'autre") and not _texte(tout, "journaux/partie_20261231_180000.log").contains("Cachette"), "ni doublon, ni liste des nœuds")


func _sans_message() -> void:
	var fait := Contenu.composer(_partie("muette", 0, 0))
	var tout := _ouvrir(fait["chemins"])
	_verifier(fait["erreur"] == "" and _texte(tout, "messages.txt").contains("Aucun message"), "partie sans message : l'archive se fait et le dit")
	var q := _partie("sans_chat", 0, 0)
	DirAccess.remove_absolute(q["messages"].path_join("du_joueur.jsonl"))
	q["seance"]["messages_depuis"] = 0
	_verifier(Contenu.composer(q)["erreur"] == "", "chat jamais ouvert, aucun fichier de messages : l'archive se fait")


func _vingt_captures() -> void:
	var q := _partie("vingt", 3, 20, 30.0, 25)
	var avant := 0
	for f in DirAccess.get_files_at(q["messages"]):
		avant += FileAccess.get_size(q["messages"].path_join(f))
	var fait := Contenu.composer(q)
	var tout := _ouvrir(fait["chemins"])
	var captures := tout.keys().filter(func(n: String) -> bool: return n.begins_with("captures/"))
	_verifier(captures.size() == 20 and fait["captures"] == 20, "vingt captures : les vingt y sont (%.1f Mo en PNG), %d archive(s), %.2f Mo, %d ms" % [avant / 1e6, fait["chemins"].size(), fait["octets"] / 1e6, fait["ms"]])
	_verifier(not fait["chemins"].is_empty() and fait["chemins"].all(func(c: String) -> bool: return FileAccess.get_size(c) <= 9e6), "aucune archive ne dépasse 9 Mo")


func _trop_gros() -> void:
	var q := _partie("trop", 30, 60, 90.0, 60)
	var fait := Contenu.composer(q)
	var tout := _ouvrir(fait["chemins"])
	print("        %d archives : %s Mo ; journaux %.1f Mo gardés, %.1f Mo laissés ; %d ms" % [fait["chemins"].size(),
		str(fait["chemins"].map(func(c: String) -> float: return snappedf(FileAccess.get_size(c) / 1e6, 0.01))), fait["journaux_octets"] / 1e6, fait["laisses_octets"] / 1e6, fait["ms"]])
	_verifier(fait["erreur"] == "" and fait["chemins"].size() > 1 and fait["chemins"][0].get_file().contains("_1-sur-%d" % fait["chemins"].size()), "beaucoup trop : plusieurs archives numérotées")
	_verifier(not fait["chemins"].is_empty() and fait["chemins"].all(func(c: String) -> bool: return FileAccess.get_size(c) <= 9e6), "aucune ne dépasse 9 Mo")
	_verifier(tout.keys().filter(func(n: String) -> bool: return n.begins_with("captures/")).size() == 60 and _texte(tout, "messages.txt").contains("message 29"), "aucune capture ni aucun message perdu")
	_verifier(not fait["chemins"].is_empty() and fait["chemins"].all(func(c: String) -> bool:
		var une := _ouvrir([c])
		return une.has("LISEZ-MOI.txt") and une.has("infos.txt") and une.has("messages.txt") and une.has("partie.json")), "chacune se lit seule")
	var journaux := tout.keys().filter(func(n: String) -> bool: return n.begins_with("journaux/"))
	var colle := "".join(journaux.map(func(n: String) -> String: return _texte(tout, n)))
	_verifier(colle.contains("TOUT DEBUT") and colle.contains("TOUTE FIN") and colle.contains("retirés ici"), "le début et la fin de la partie sont là, ce qui manque est dit")
	_verifier(colle.contains("une erreur au milieu"), "l'erreur d'un morceau retiré est gardée")
	_verifier(_propre(fait["chemins"], tout), "zéro nom, machine ou clé, dans toutes les archives")


func _impossible_a_ecrire() -> void:
	var q := _partie("interdit", 2, 1)
	_ecrire(ICI + "/interdit/bouchon", "un fichier, pas un dossier")
	var bouchon := ProjectSettings.globalize_path(ICI + "/interdit/bouchon")
	var bon: String = q["sorties"][0]
	q["sorties"] = [bouchon + "/dossier"]
	var fait := Contenu.composer(q)
	_verifier(fait["erreur"] != "" and fait["chemins"].is_empty(), "dossier impossible à écrire : dit, sans planter (%s)" % fait["erreur"])
	q["sorties"] = [bouchon + "/dossier", bon]
	fait = Contenu.composer(q)
	_verifier(fait["erreur"] == "" and fait["chemins"][0].begins_with(bon), "le lieu suivant prend le relais")
	_verifier(DirAccess.get_files_at(bon).size() == 1, "aucun morceau d'archive ne traîne")


func _les_dix_dernieres() -> void:
	var dossier := ProjectSettings.globalize_path(ICI + "/dix")
	for i in 14:
		for n in ([1, 2] if i == 13 else [1]):
			_ecrire(dossier.path_join(Contenu.nom_de_l_archive(_d, "Jeu", 1798000000 + i * 60, n, 2 if i == 13 else 1)), "x")
	_ecrire(dossier + "/mes photos.zip", "à lui")
	Contenu.garder_les_dernieres(dossier, _d, "Jeu")
	var restent := DirAccess.get_files_at(dossier)
	_verifier(restent.size() == 12 and "mes photos.zip" in restent, "on garde les dix dernières (une en deux morceaux), et jamais on n'efface autre chose")


func _le_chat_qui_n_ecrit_que() -> void:
	var chat := Terminal.new()
	chat.dossier = ICI + "/chat"
	chat.sans_commandes = true
	root.add_child(chat)
	await process_frame
	var lancees: int = Terminal.Commandes.lancees
	chat.envoyer("/heros niveau=60")
	chat.envoyer("-bonjour")
	chat._conversations.creer()
	chat._conversations.choisir(1)
	chat.envoyer(PRIVE)
	chat._conversations.choisir(0)
	var ecrit := FileAccess.get_file_as_string(ICI + "/chat/du_joueur.jsonl")
	_verifier(Terminal.Commandes.lancees == lancees and ecrit.count("\n") == 2 and ecrit.contains("/heros niveau=60") and ecrit.contains("-bonjour") and ecrit.count("resultat") == 1,
		"chez les testeurs, une commande tapée est gardée et refusée, rien ne se lance")
	_verifier(not ecrit.contains(PRIVE) and not _journal.any(func(l: String) -> bool: return l.contains(PRIVE)), "l'onglet privé ne va ni dans le fichier, ni au journal")
	Terminal.Commandes.ajouter("essai_du_bouton", "", func(_mots) -> String: return "fait")
	_verifier(chat.lancer("/essai_du_bouton", "un bouton") == "fait", "un bouton livré avec le jeu marche toujours")
	Terminal.Commandes.oublier("essai_du_bouton")
	chat.ouvrir()
	chat._ligne.text = "écrit au moment de fermer"
	chat.conclure()
	_verifier(FileAccess.get_file_as_string(ICI + "/chat/du_joueur.jsonl").contains("écrit au moment de fermer") and not paused, "le jeu se ferme pendant qu'on écrit : le message part aussi")
	chat.queue_free()
	await process_frame


func _attendre(condition: Callable, secondes: float) -> bool:
	var fin := Time.get_ticks_msec() + int(secondes * 1000)
	while not condition.call() and Time.get_ticks_msec() < fin:
		await process_frame
	return condition.call()


# Le nœud, sur une partie que rien n'a fermée.
func _apres_un_plantage() -> void:
	var q := _partie("plantage", 4, 1)
	var ici := ICI + "/plantage"
	DirAccess.make_dir_recursive_absolute(ici + "/sortie")
	DirAccess.rename_absolute(ici + "/logs/godot.log", ici + "/logs/godot2026-12-31T19.00.00.log")
	_ecrire(ici + "/logs/godot.log", "LE JEU D'APRES\n")
	Dossier.force = 1
	Dossier.racine = ici + "/racine"
	Dossier.dossier_messages = ici + "/messages"
	Dossier.dossier_sortie = ici + "/sortie"
	Signaler.dossier_journaux = ici + "/logs"
	_ecrire(ici + "/racine/seances/1798000000_1.json", JSON.stringify(q["seance"]))
	_ecrire(ici + "/racine/seances/abime.json", "{pas fini")
	var nous := Dossier.new()
	root.get_node("Debug").add_child(nous)
	_verifier(Terminal.captures_gardees_depuis == 1798000000, "les captures de la partie coupée ne s'effacent pas en attendant")
	_verifier(await _attendre(func() -> bool: return DirAccess.get_files_at(ici + "/sortie").size() == 1, 20.0), "après un plantage, l'archive se fait au lancement suivant")
	_verifier(await _attendre(func() -> bool: return not FileAccess.file_exists(ici + "/racine/seances/1798000000_1.json"), 5.0), "elle ne se refera pas")
	var chemins := Array(DirAccess.get_files_at(ici + "/sortie")).map(func(n: String) -> String: return ici + "/sortie/" + n)
	var tout := _ouvrir(chemins)
	var partie = JSON.parse_string(_texte(tout, "partie.json"))
	_verifier(partie is Dictionary and partie["fermeture"] == "coupée" and partie["messages"] == 5, "elle dit que la partie a été coupée, avec ses messages")
	_verifier(tout.has("journaux/godot2026-12-31T19.00.00.log") and not str(tout.keys()).contains("journaux/godot.log"), "avec le journal du moteur de cette partie-là")
	nous.queue_free()
	await _images(3)


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _la_fermeture() -> void:
	var ici := ICI + "/plantage"
	Dossier.dossier_sortie = ici + "/sortie2"
	var nous := Dossier.new()
	root.get_node("Debug").add_child(nous)
	await _images(3)
	_verifier(not auto_accept_quit, "la croix ne ferme plus le jeu avant l'archive")
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_verifier(await _attendre(func() -> bool: return nous._boite != null, 20.0), "la croix : l'archive, puis la fenêtre")
	if nous._boite != null:
		var texte: String = nous._boite.dialog_text
		_verifier(nous._boite.title == "Ton dossier de test est prêt" and texte.contains(".zip") and texte.contains("Rien n'a été envoyé") and texte.contains("glisse ce fichier dans le salon « dossiers-de-test »") and texte.contains("« problèmes »")
			and texte.contains("carte graphique, écran") and texte.contains("où tu en es dans l'histoire"), "elle dit où, tout ce qu'il y a dedans, où le déposer, et que rien n'est parti")
		var lien := Dossier.discord(_d, "")
		_verifier(not texte.contains("{") and texte.contains(lien) and texte.contains("http") == (lien != ""), "l'adresse du Discord est écrite en clair : %s" % lien)
		var boutons: Array = nous._boite.get_ok_button().get_parent().get_children().filter(func(b: Node) -> bool: return b is Button and b.visible).map(func(b: Button) -> String: return b.text)
		_verifier("Ouvrir le dossier" in boutons and "Fermer" in boutons and ("Ouvrir le Discord" in boutons) == (lien != "") and ("Copier l'adresse" in boutons) == (lien != ""), "boutons : %s" % str(boutons))
	_verifier(paused and root.disable_3d, "derrière, le jeu ne calcule plus rien")
	_verifier(not FileAccess.file_exists(ici + "/racine/seances/%s.json" % nous._seance["id"]), "partie finie : son fichier est effacé")
	_verifier(_journal.any(func(l: String) -> bool: return l.begins_with("[dossier de test] archive prête")), "tout est au journal")
	_verifier(not _journal.filter(func(l: String) -> bool: return l.contains("[dossier de test]")).any(func(l: String) -> bool: return not _restes(l, false).is_empty() or l.contains(OS.get_user_data_dir())), "le journal ne dit aucun vrai nom")
	# On retire le nœud sans passer par « Fermer », qui fermerait cet essai avant son bilan.
	nous._boite.tree_exited.disconnect(nous._partir)
	nous.queue_free()
	paused = false
	root.disable_3d = false
	Dossier.force = -1
	await _images(3)
