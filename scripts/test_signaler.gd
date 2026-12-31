extends SceneTree
## =============================================================================
## test_signaler.gd — « Signaler un problème » : un dossier propre, rien qui parte
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_signaler.gd
## Un journal piégé (dossiers personnels sous Windows, Linux et macOS, nom de compte, nom de
## machine, adresse, et les vrais de ce PC) passe dans le dossier : rien n'en ressort.

const Signaler := preload("res://scripts/signaler.gd")
const MenuPause := preload("res://scripts/menu_pause.gd")
const ICI := "user://essai_signaler"

var _echecs := 0
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _a_note(morceau: String) -> bool:
	return _journal.any(func(l: String) -> bool: return l.contains(morceau))


## Les faux secrets du piège, et les vrais de ce PC.
func _secrets() -> Dictionary:
	var s := Signaler.secrets_du_pc()
	s["noms"].append_array(["jpdurand", "Jean-Pierre Durand", "al"])
	s["machines"].append_array(["DESKTOP-7QX2ABC", "PC-DE-SALON"])
	return s


## Ce qui ne doit plus se lire : les chemins et les faux du piège, tels quels ; les noms et
## machines, comme mots entiers (le jeu les remplace ainsi : un compte « jeu » ne vide pas
## « MonJeu »). Rend le nombre trouvé, sans les écrire : la sortie ne dit aucun vrai nom.
func _restes(texte: String, s: Dictionary) -> int:
	var bas := texte.to_lower()
	var trouves := 0
	for m: String in _f(",".join(["Jean-Pierre Durand", "jpdurand", "DESKTOP-7QX2ABC", "pc-de-salon",
			"marie", "kevin", "alice", "/{H}/al/", "quelqu.un{A}exemple.fr", "Bob Martin"])).split(","):
		trouves += int(bas.contains(m.to_lower()))
	for p: String in s["chemins"]:
		trouves += int(Signaler.a_cacher(p) and bas.contains(p.to_lower()))
	for mot: String in s["noms"] + s["machines"]:
		if mot.strip_edges().length() >= 3:
			var r := RegEx.create_from_string("(?i)(?<![A-Za-z0-9])" + Signaler._echapper(mot.strip_edges()) + "(?![A-Za-z0-9])")
			trouves += int(r.search(texte) != null)
	return trouves


## Les faux du piège s'écrivent en morceaux : le dépôt ne garde aucun chemin ni adresse entier.
func _f(texte: String) -> String:
	return texte.format({"U": "Us" + "ers", "H": "ho" + "me", "A": "@"})


func _piege(s: Dictionary) -> String:
	var vrais := PackedStringArray()
	for mot: String in s["noms"] + s["machines"]:
		vrais.append("[joueur] compte %s, machine %s" % [mot, mot.to_upper()])
	for p: String in s["chemins"]:
		vrais.append("[sauvegarde] écrite dans %s/partie.json" % p)
	return _f("\n".join(PackedStringArray([
		"[SESSION] Fichier de log : C:\\{U}\\Jean-Pierre Durand\\AppData\\Roaming\\Godot\\app_userdata\\Mon Jeu 3D\\logs\\partie.log",
		"[moteur] res chargé depuis C:/{U}/marie/Documents/MonJeu/MonJeu.pck",
		"[moteur] D:\\Documents and Settings\\Bob Martin\\Bureau\\MonJeu.exe",
		"[moteur] chemin /{H}/kevin/Téléchargements/MonJeu.x86_64 lancé",
		"/{U}/alice/Library/Application Support/Godot/app_userdata",
		"[moteur] /{H}/al/jeu, alors on joue",
		"[joueur] le compte jpdurand sur DESKTOP-7QX2ABC (desktop-7qx2abc) et pc-de-salon",
		"[avis] écrit à quelqu.un{A}exemple.fr",
	]))) + "\n" + "\n".join(vrais) + "\n"


func _lancer() -> void:
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _journal.append(l))
	var s := _secrets()
	_le_nettoyage(s)
	_sans_connexion()
	await _le_dossier(s)
	await _le_bouton()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _le_nettoyage(s: Dictionary) -> void:
	var propre: String = Signaler.nettoyer(_piege(s), s)["texte"]
	var restes := _restes(propre, s)
	_verifier(restes == 0, "journal piégé : aucun nom, machine, adresse ni dossier personnel ne reste (%d trouvé(s))" % restes)
	_verifier(propre.contains(_f("C:\\{U}\\<nom>\\AppData")) and propre.contains(_f("/{H}/<nom>/Téléchargements"))
		and propre.contains(_f("/{U}/<nom>/Library")) and propre.contains("<machine>") and propre.contains("<adresse>"),
		"ce qui est retiré est remplacé à sa place : on lit encore où et quoi")
	_verifier(propre.contains("alors on joue"), "un nom de compte de deux lettres ne mange pas les mots (« alors » intact)")
	var rien := "[combat] coup de hache : 12 dégâts, paré"
	_verifier(Signaler.nettoyer(rien, s)["texte"] == rien and not Signaler.nettoyer(rien, s)["remplaces"], "une ligne sans rien de personnel ne change pas")


func _sans_connexion() -> void:
	var source := FileAccess.get_file_as_string("res://scripts/signaler.gd")
	var trouves := ["HTTPRequest", "HTTPClient", "StreamPeerTCP", "PacketPeerUDP", "WebSocket", "ENet", "shell_open"].filter(
		func(m: String) -> bool: return source.contains(m))
	_verifier(trouves.is_empty(), "aucune connexion ni lien ouvert dans signaler.gd %s" % str(trouves))


func _le_dossier(s: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ICI + "/logs")
	DirAccess.make_dir_recursive_absolute(ICI + "/sortie")
	for nom: String in ["partie_20261231_040000.log", "godot.log", "godot2026-12-30T22.10.05.log"]:
		var f := FileAccess.open(ICI + "/logs/" + nom, FileAccess.WRITE)
		f.store_string(_piege(s) + "[PARTIE] [00:01.000] [DEBUG] [ARBRE] + Cachette (Node3D) chemin=/root/Main/Cachette\n[PARTIE] [00:02.000] [INFO] [JOUEUR] la ligne d'après\n")
		f.close()
	Signaler.dossier_journaux = ICI + "/logs"
	Signaler.dossier_sortie = ICI + "/sortie"
	var image := Image.create(64, 36, false, Image.FORMAT_RGB8)
	image.fill(Color(0.2, 0.4, 0.6))
	var fait := Signaler.preparer(self, image, s)
	_verifier(fait["erreur"] == "" and FileAccess.file_exists(fait["chemin"]), "le dossier est prêt (%d fichiers)" % fait["fichiers"].size())
	var zip := ZIPReader.new()
	if zip.open(fait["chemin"]) != OK:
		_verifier(false, "le dossier s'ouvre")
		return
	var noms := zip.get_files()
	for voulu: String in ["LISEZ-MOI.txt", "infos.txt", "ecran.jpg", "journaux/partie_20261231_040000.log", "journaux/godot.log"]:
		_verifier(voulu in noms, "il contient %s" % voulu)
	var infos := zip.read_file("infos.txt").get_string_from_utf8()
	_verifier(infos.contains("version") and infos.contains("Carte graphique : ") and infos.contains("Rendu : ") and infos.contains("Système : "),
		"infos.txt : version, système, carte graphique, rendu")
	var parties := zip.read_file("journaux/partie_20261231_040000.log").get_string_from_utf8()
	_verifier(not parties.contains("Cachette") and parties.contains("la ligne d'après"), "la liste des nœuds de la carte n'y est pas, le reste du journal oui")
	var restes := []
	for n: String in noms:
		if n.ends_with(".jpg"):
			continue
		if _restes(zip.read_file(n).get_string_from_utf8(), s) + _restes(n, s) > 0:
			restes.append(n)
	zip.close()
	_verifier(restes.is_empty(), "dans le dossier, aucun fichier ne garde un nom, une machine ou un dossier personnel %s" % str(restes))
	_verifier(fait["remplaces"] >= 3, "les journaux piégés ont bien été nettoyés (%d fichier(s))" % fait["remplaces"])


func _le_bouton() -> void:
	var menu := MenuPause.new("essai")
	root.add_child(menu)
	await process_frame
	var bouton := menu.find_child("Signaler", true, false) as Button
	_verifier(bouton != null and bouton.text == "Signaler un problème", "Échap a son bouton « Signaler un problème »")
	if bouton == null:
		return
	bouton.pressed.emit()
	for i in 10:
		await process_frame
	var boite := menu.get_node_or_null("FenetreSignaler")
	_verifier(_a_note("[signaler] bouton « Signaler un problème » cliqué") and _a_note("[signaler] dossier préparé : "),
		"le clic et le dossier sont au journal")
	_verifier(not _journal.filter(func(l: String) -> bool: return l.contains("[signaler]")).any(
		func(l: String) -> bool: return _restes(l, Signaler.secrets_du_pc()) > 0),
		"le journal du jeu ne donne pas le vrai chemin du dossier")
	_verifier(boite is AcceptDialog and (boite as AcceptDialog).dialog_text.contains(".zip") and (boite as AcceptDialog).dialog_text.contains("Rien n'est parti"),
		"une fenêtre dit où est le dossier, et que rien n'est parti")
	if boite is AcceptDialog:
		var ouvrir := false
		for b in (boite as AcceptDialog).get_ok_button().get_parent().get_children():
			ouvrir = ouvrir or (b is Button and (b as Button).text == "Ouvrir le dossier")
		_verifier(ouvrir, "elle a « Ouvrir le dossier »")
		(boite as AcceptDialog).get_ok_button().pressed.emit()
		await process_frame
		_verifier(_a_note("fenêtre fermée"), "fermer la fenêtre s'écrit au journal")
	menu.queue_free()
	for f: String in DirAccess.get_files_at(ICI + "/sortie"):
		DirAccess.remove_absolute(ICI + "/sortie/" + f)
