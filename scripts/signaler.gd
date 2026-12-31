extends RefCounted
## =============================================================================
## signaler.gd — « Signaler un problème » : un dossier que le joueur envoie lui-même
## =============================================================================
## Le bouton est dans Échap (menu_pause.gd). Il range dans un seul fichier .zip, sur l'ordinateur
## du joueur (user://signalements) : LISEZ-MOI.txt, infos.txt (version, système, carte
## graphique, réglages de l'image), ecran.jpg (l'écran sans le menu) et journaux/ (les
## derniers journaux du jeu et de Godot). Puis une fenêtre dit où il est, avec « Ouvrir le
## dossier ». Rien ne part : aucune connexion n'est ouverte.
## Tout ce qui est écrit passe par nettoyer() : les chemins de ses dossiers, son nom de compte,
## le nom de sa machine, les adresses électroniques et les clés sont remplacés par <dossier>, <nom>,
## <machine>, <adresse> et <clé>. test_signaler.gd le prouve sur un journal piégé.
## L'archive de la fermeture (dossier_de_test.gd) se sert du même nettoyage, de infos(), de
## fabriquer() et de fenetre().
## Valeurs et textes : bdd/data/signaler.json. Tout va au journal (catégorie « signaler »).

const CHEMIN := "res://scripts/bdd/data/signaler.json"
const ReglagesImage := preload("res://scripts/reglages_image.gd")
const NOM := "<nom>"
const MACHINE := "<machine>"
const DOSSIER := "<dossier>"
const CLE := "<clé>"
const PARTIEL := ".partiel"

## Un test les déplace.
static var dossier_journaux := "user://logs"
static var dossier_sortie := ""
static var _en_cours := false


static func donnees() -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return lu if lu is Dictionary else {}


# --- Ce qui dit qui est le joueur ----------------------------------------------------------------

## {chemins: {chemin: remplacement}, noms: [...], machines: [...]}, lus sur ce PC.
static func secrets_du_pc() -> Dictionary:
	var chemins := {}
	for v: String in ["USERPROFILE", "HOME", "APPDATA", "LOCALAPPDATA", "TEMP", "TMP", "TMPDIR", "OneDrive", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"]:
		chemins[OS.get_environment(v)] = DOSSIER
	for d in [OS.SYSTEM_DIR_DESKTOP, OS.SYSTEM_DIR_DOCUMENTS, OS.SYSTEM_DIR_DOWNLOADS]:
		chemins[OS.get_system_dir(d)] = DOSSIER
	for p: String in [OS.get_data_dir(), OS.get_config_dir(), OS.get_cache_dir()]:
		chemins[p] = DOSSIER
	chemins[OS.get_user_data_dir()] = "<données du jeu>"
	chemins[OS.get_executable_path().get_base_dir()] = "<dossier du jeu>"
	chemins[ProjectSettings.globalize_path("res://").trim_suffix("/")] = "<dossier du jeu>"
	var noms := []
	for v: String in ["USERNAME", "USER", "LOGNAME"]:
		noms.append(OS.get_environment(v))
	for v: String in ["USERPROFILE", "HOME"]:
		noms.append(OS.get_environment(v).replace("\\", "/").trim_suffix("/").get_file())
	var machines := []
	for v: String in ["COMPUTERNAME", "HOSTNAME", "USERDOMAIN", "NAME"]:
		machines.append(OS.get_environment(v))
	if FileAccess.file_exists("/etc/hostname"):
		machines.append(FileAccess.get_file_as_string("/etc/hostname").strip_edges())
	return {"chemins": chemins, "noms": noms, "machines": machines}


static func _echapper(texte: String) -> String:
	var sortie := ""
	for c in texte:
		sortie += ("\\" + c) if c in "\\.^$|?*+()[]{}-/#" else c
	return sortie


## Le texte sans rien qui dise qui est le joueur. Rend {texte, remplaces}. Fonction pure.
static func nettoyer(texte: String, secrets: Dictionary, nom_court := 1) -> Dictionary:
	var propre := nettoyer_avec(texte, motifs(secrets, nom_court))
	return {"texte": propre, "remplaces": propre != texte}


## Chaque motif a ses indices : sans aucun d'eux dans le texte, il ne peut rien y trouver, et on ne le
## cherche pas. Un journal se nettoie ainsi dix fois plus vite.
static func nettoyer_avec(texte: String, liste: Array) -> String:
	var bas := texte.to_lower()
	for m: Array in liste:
		if m[2].is_empty() or m[2].any(func(indice: String) -> bool: return bas.contains(indice)):
			texte = (m[0] as RegEx).sub(texte, m[1], true)
	return texte


## La même chose dans une valeur lue d'un JSON : ses textes, à toute profondeur, pas ses clés.
static func nettoyer_valeur(valeur: Variant, liste: Array) -> Variant:
	if valeur is String:
		return nettoyer_avec(valeur, liste)
	if valeur is Array:
		return valeur.map(func(v: Variant) -> Variant: return nettoyer_valeur(v, liste))
	if valeur is Dictionary:
		var sortie := {}
		for cle: Variant in valeur:
			sortie[cle] = nettoyer_valeur(valeur[cle], liste)
		return sortie
	return valeur


## Ce qu'on cherche et ce qu'on met à la place, [[RegEx, texte, indices], ...], dans l'ordre. À garder
## quand on a beaucoup à nettoyer.
static func motifs(secrets: Dictionary, nom_court := 1) -> Array:
	var liste := []
	# Une clé collée dans un message : en entier, ou ses longues lignes de lettres mêlées.
	_motif(liste, "-----BEGIN [A-Z ]+-----[\\s\\S]*?(?:-----END [A-Z ]+-----|$)", CLE, ["-----begin "])
	_motif(liste, "\\b(?:gh[pousr]_|github_pat_|sk-ant-)[A-Za-z0-9_-]{16,}", CLE, ["_", "sk-ant-"])
	_motif(liste, "[A-Za-z0-9+/](?<![A-Za-z0-9+/]{2})(?=[A-Za-z0-9+/]{59})(?=[a-z0-9+/]*[A-Z])(?=[A-Z0-9+/]*[a-z])(?=[A-Za-z+/]*[0-9])[A-Za-z0-9+/]+={0,2}", CLE, [])
	var chemins: Dictionary = secrets.get("chemins", {})
	var longs := chemins.keys().filter(func(p: String) -> bool: return a_cacher(p))
	longs.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	for p: String in longs:
		# Une barre dans un sens ou dans l'autre, doublée ou non (dans un JSON).
		var morceaux := Array(p.replace("\\", "/").trim_suffix("/").split("/"))
		_motif(liste, "(?i)" + "[\\\\/]+".join(morceaux.map(_souple)) + "(?![\\p{L}\\p{N}])", chemins[p], [_indice(morceaux[-1])])
	# Ce que les variables n'ont pas dit : tout dossier personnel, sous Windows, Linux ou macOS.
	_motif(liste, "(?i)((?:[a-z]:|/mnt/[a-z]|/[a-z](?=/users))[\\\\/]+(?:users|documents and settings)[\\\\/]+)[^\\\\/\\r\\n\"'<>|:*?]+", "$1" + NOM, ["users", "documents and settings"])
	_motif(liste, "((?:^|[^a-zA-Z0-9_])/(?:home|Users|var/home)/)[^/\\s\"':<]+", "$1" + NOM, ["/home/", "/users/"])
	_motif(liste, "[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}", "<adresse>", ["@"])
	for sorte: Array in [[secrets.get("noms", []), NOM], [secrets.get("machines", []), MACHINE]]:
		var mots := {}
		for mot: String in sorte[0]:
			mot = mot.strip_edges()
			# Un compte « 1 » viderait le journal de ses nombres, et ne dit pas qui est le joueur.
			if mot.length() >= nom_court and mot not in ["", NOM, MACHINE] and not (mot.length() < 3 and mot.is_valid_int()):
				mots[mot] = true
		var tries := mots.keys()
		tries.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
		if not tries.is_empty():
			_motif(liste, "(?i)(?<![A-Za-z0-9])(?:" + "|".join(tries.map(_souple)) + ")(?![A-Za-z0-9])", sorte[1], tries.map(_indice))
	return liste


# La plus longue suite de lettres sans accent et de chiffres : elle se lit dans toutes les formes du mot.
static func _indice(mot: String) -> String:
	var mieux := ""
	for m in RegEx.create_from_string("[a-z0-9]+").search_all(mot.to_lower()):
		if m.get_string().length() > mieux.length():
			mieux = m.get_string()
	return mieux


static func _motif(liste: Array, motif: String, par: String, indices: Array) -> void:
	var r := RegEx.create_from_string(motif)
	if r != null and r.is_valid():
		liste.append([r, par, [] if "" in indices else indices])
	else:  # dans le doute, plus rien ne sort
		push_error("signaler.gd : motif illisible, tout le texte est retiré")
		liste.append([RegEx.create_from_string("[\\s\\S]+"), "<retiré>", []])


# Un nom comme il peut être écrit : l'accent entier, perdu, défait en deux signes ou abîmé par un
# autre encodage ; l'espace telle quelle, en « _ » ou en « %20 » ; et tout le nom comme dans une adresse.
static func _souple(mot: String) -> String:
	var sortie := ""
	for c in mot:
		if c == " ":
			sortie += "(?:[ _+]|%20)"
		elif c.unicode_at(0) > 127:
			sortie += "(?:[A-Za-z]?[^\\x00-\\x7F]{1,3}|[A-Za-z])"
		else:
			sortie += _echapper(c)
	var adresse := mot.uri_encode()
	return sortie if adresse == mot else "(?:%s|%s)" % [sortie, _echapper(adresse)]


## Un chemin assez long pour dire qui est le joueur (pas « /tmp » ni « C:\\ »).
static func a_cacher(p: String) -> bool:
	return p.length() > 3 and p.trim_suffix("/") not in ["/tmp", "/usr", "/var", "/home", "/root", "/usr/bin", "/usr/local/bin", "/opt"]


# --- Le dossier ----------------------------------------------------------------------------------

## Le texte de infos.txt (avant nettoyage).
static func infos(arbre: SceneTree) -> String:
	var version := String(ProjectSettings.get_setting("application/config/version", ""))
	var ecran := DisplayServer.screen_get_size()
	var fenetre := DisplayServer.window_get_size()
	var image := arbre.get_first_node_in_group(ReglagesImage.GROUPE)
	var reglages := ConfigFile.new()
	reglages.load("user://reglages.cfg")
	var scene := arbre.current_scene.scene_file_path if arbre.current_scene != null else "aucune"
	var lignes := PackedStringArray([
		"Jeu : %s, version %s, %s%s" % [ProjectSettings.get_setting("application/config/name", "?"),
			version if version != "" else "sans numéro", "exporté" if OS.has_feature("template") else "depuis les sources",
			", version testeur" if OS.has_feature("testeur") else ""],
		"Godot : %s" % Engine.get_version_info().get("string", "?"),
		"Écrit le : %s" % Time.get_datetime_string_from_system(false, true),
		"Système : %s %s (%s), langue %s" % [OS.get_name(), OS.get_version(), OS.get_distribution_name(), OS.get_locale()],
		"Processeur : %s, %d fils ; mémoire %.1f Go" % [OS.get_processor_name(), OS.get_processor_count(),
			float(OS.get_memory_info().get("physical", 0)) / (1 << 30)],
		"Carte graphique : %s (%s), type %d, pilote %s" % [RenderingServer.get_video_adapter_name(),
			RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_type(), RenderingServer.get_video_adapter_api_version()],
		"Rendu : %s, %s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name()],
		"Écran : %dx%d à %.0f Hz ; fenêtre %dx%d, %s" % [ecran.x, ecran.y, DisplayServer.screen_get_refresh_rate(),
			fenetre.x, fenetre.y, ["fenêtre", "réduite", "agrandie", "plein écran", "plein écran exclusif"][clampi(DisplayServer.window_get_mode(), 0, 4)]],
		"Qualité : %s ; rythme : %s ; choisie à la première ouverture : %s" % [
			image.choisi("finesses") if image != null else str(reglages.get_value("image", "finesses", "départ")),
			image.choisi("rythmes") if image != null else str(reglages.get_value("image", "rythmes", "départ")),
			str(reglages.get_value("image", "auto", "non"))],
		"Images par seconde : %.0f ; échelle du décor %.2f" % [Engine.get_frames_per_second(), arbre.root.scaling_3d_scale],
		"Scène : %s" % scene,
	])
	return "\r\n".join(lignes) + "\r\n"


## Les journaux à prendre, les plus récents d'abord, dans la limite des données.
static func journaux(dossier: String, d: Dictionary) -> PackedStringArray:
	var limites: Dictionary = d.get("journaux", {})
	var tous := Array(DirAccess.get_files_at(dossier))
	var parties := tous.filter(func(n: String) -> bool: return n.begins_with("partie_"))
	parties.sort()
	parties.reverse()
	var moteur := tous.filter(func(n: String) -> bool: return n.begins_with("godot") and n.ends_with(".log"))
	moteur.sort_custom(func(a: String, b: String) -> bool:
		return FileAccess.get_modified_time(dossier.path_join(a)) > FileAccess.get_modified_time(dossier.path_join(b)))
	var pris := PackedStringArray()
	for n: String in moteur.slice(0, int(limites.get("moteur", 3))) + parties.slice(0, int(limites.get("parties", 3))):
		pris.append(n)
	return pris


## Le journal sans les lignes qui portent un de ces mots (« lignes_otees »).
static func sans_les_lignes(texte: String, mots: Array) -> String:
	if mots.is_empty():
		return texte
	var gardees := PackedStringArray()
	for ligne in texte.split("\n"):
		if not mots.any(func(mot: String) -> bool: return ligne.contains(mot)):
			gardees.append(ligne)
	return "\n".join(gardees)


## Fabrique le .zip. [param image] : l'écran, ou null. Rend {chemin, fichiers, remplaces, erreur}.
static func preparer(arbre: SceneTree, image: Image, secrets: Dictionary) -> Dictionary:
	var d := donnees()
	var dossier := dossier_sortie if dossier_sortie != "" else String(d.get("dossier", "user://signalements"))
	DirAccess.make_dir_recursive_absolute(dossier)
	var nom := "probleme_%s.zip" % Time.get_datetime_string_from_system().replace("-", "").replace(":", "").replace("T", "_")
	var chemin := ProjectSettings.globalize_path(dossier.path_join(nom))
	var entrees := []
	var remplaces := 0
	var court := int(d.get("nom_court", 1))
	var propre := nettoyer(String(d.get("lisez_moi", "")), secrets, court)  # tout ce qui part y passe
	entrees.append(["LISEZ-MOI.txt", propre["texte"].to_utf8_buffer()])
	propre = nettoyer(infos(arbre), secrets, court)
	remplaces += int(propre["remplaces"])
	entrees.append(["infos.txt", propre["texte"].to_utf8_buffer()])
	if image != null and not image.is_empty():
		entrees.append(["ecran.jpg", image.save_jpg_to_buffer(0.85)])
	var reste := int(float(d.get("journaux", {}).get("max_mo", 40)) * 1048576.0)
	for n: String in journaux(dossier_journaux, d):
		var contenu := sans_les_lignes(FileAccess.get_file_as_string(dossier_journaux.path_join(n)),
			d.get("journaux", {}).get("lignes_otees", []))
		reste -= contenu.length()
		if reste < 0:
			break
		propre = nettoyer(contenu, secrets, court)
		remplaces += int(propre["remplaces"])
		var sur: String = nettoyer(n, secrets, court)["texte"]
		entrees.append(["journaux/" + sur, propre["texte"].to_utf8_buffer()])
	var erreur := fabriquer(chemin, entrees)
	return {"chemin": chemin, "fichiers": [] if erreur != "" else entrees.map(func(e: Array) -> String:
		return "%s (%d Ko)" % [e[0], ceili(e[1].size() / 1024.0)]), "remplaces": remplaces, "erreur": erreur}


## Écrit [param entrees], [[nom, octets], ...], dans le .zip [param chemin]. À côté d'abord, relu, puis
## renommé : jamais une archive à moitié, même disque plein. Rend l'erreur, "" si tout va bien.
static func fabriquer(chemin: String, entrees: Array) -> String:
	var a_cote := chemin + PARTIEL
	var zip := ZIPPacker.new()
	var e := zip.open(a_cote)
	if e != OK:
		return "zip pas ouvert, %s" % error_string(e)
	for entree: Array in entrees:
		zip.compression_level = ZIPPacker.COMPRESSION_NONE if entree[0].ends_with(".jpg") else ZIPPacker.COMPRESSION_DEFAULT  # déjà serrée
		if e == OK:
			e = zip.start_file(entree[0])
		if e == OK:
			e = zip.write_file(entree[1])
		if e == OK:
			e = zip.close_file()
	var fin := zip.close()
	e = fin if e == OK else e
	var raison := "zip pas écrit, %s" % error_string(e) if e != OK else ""
	if raison == "" and not _complet(a_cote, entrees):
		raison = "zip incomplet (disque plein ?)"
	if raison == "":
		e = DirAccess.rename_absolute(a_cote, chemin)
		raison = "" if e == OK else "zip pas renommé, %s" % error_string(e)
	if raison != "":
		DirAccess.remove_absolute(a_cote)
	return raison


static func _complet(chemin: String, entrees: Array) -> bool:
	var zip := ZIPReader.new()
	if zip.open(chemin) != OK:
		return false
	# ZIPPacker ajoute une ligne par dossier (« journaux/ ») : elle ne compte pas.
	var noms := Array(zip.get_files()).filter(func(n: String) -> bool: return not n.ends_with("/"))
	var bon: bool = noms.size() == entrees.size() \
		and (entrees.is_empty() or zip.read_file(entrees[-1][0]) == entrees[-1][1])
	zip.close()
	return bon


# --- Le bouton -----------------------------------------------------------------------------------

## Appelé par le bouton. [param cacher] : le menu, caché le temps de prendre l'écran.
static func signaler(parent: Node, cacher: CanvasItem, ou: String) -> void:
	var debug := parent.get_node("/root/Debug")
	var d := donnees()
	if _en_cours:
		debug.noter("signaler", "bouton « %s » (%s) : rien, un dossier se prépare déjà" % [d.get("bouton", ""), ou])
		return
	_en_cours = true
	debug.noter("signaler", "bouton « %s » cliqué (%s)" % [d.get("bouton", ""), ou])
	var arbre := parent.get_tree()
	var visible := cacher != null and cacher.visible
	if visible:
		cacher.visible = false
	var image: Image = null
	# Le chat aussi : ses dernières lignes peuvent venir d'un onglet privé.
	var chat := arbre.get_first_node_in_group("terminal") as CanvasLayer
	var chat_visible := chat != null and chat.visible
	if chat_visible:
		chat.visible = false
	if DisplayServer.get_name() != "headless":
		for i in 2:
			await RenderingServer.frame_post_draw
		image = arbre.root.get_texture().get_image()
	else:
		await arbre.process_frame
	if visible:
		cacher.visible = true
	if chat_visible and is_instance_valid(chat):
		chat.visible = true
	var secrets := secrets_du_pc()
	var fait := preparer(arbre, image, secrets)
	var montre := String(nettoyer(fait["chemin"], secrets)["texte"])
	if fait["erreur"] != "":
		debug.noter("signaler", "ERREUR : dossier pas préparé (%s) : %s" % [montre, fait["erreur"]])
	else:
		debug.noter("signaler", "dossier préparé : %s ; %s ; nettoyé : %s ; %s" % [montre, ", ".join(fait["fichiers"]),
			"%d fichier(s) avaient un nom, une machine ou un dossier à retirer" % fait["remplaces"] if fait["remplaces"] > 0 else "rien à retirer",
			"sans image (sans fenêtre)" if image == null else "écran %dx%d" % [image.get_width(), image.get_height()]])
	parent.add_child(fenetre(fait, debug, d))
	_en_cours = false


## La fenêtre qui dit où est le dossier. [param categorie] : celle de ses lignes au journal.
static func fenetre(fait: Dictionary, debug: Node, d: Dictionary, categorie := "signaler", nom := "FenetreSignaler") -> AcceptDialog:
	var boite := AcceptDialog.new()
	boite.name = nom
	boite.title = String(d.get("titre", "Signaler un problème"))
	boite.process_mode = Node.PROCESS_MODE_ALWAYS
	boite.dialog_autowrap = true
	boite.ok_button_text = String(d.get("fermer", "Fermer"))
	var rate: bool = fait["erreur"] != ""
	boite.dialog_text = String(d.get("rate" if rate else "pret", "%s")).replace("%s", fait["erreur" if rate else "chemin"])
	if not rate:
		boite.add_button(String(d.get("ouvrir", "Ouvrir le dossier")), true, "ouvrir")
	boite.custom_action.connect(func(action: StringName) -> void:
		if action == &"ouvrir":
			var e := OS.shell_show_in_file_manager(fait["chemin"])
			debug.noter(categorie, "bouton « %s » : %s" % [d.get("ouvrir", ""), "dossier ouvert" if e == OK else "ERREUR, dossier pas ouvert (%s)" % error_string(e)]))
	boite.confirmed.connect(func() -> void: debug.noter(categorie, "bouton « %s » : fenêtre fermée" % boite.ok_button_text))
	boite.canceled.connect(func() -> void: debug.noter(categorie, "fenêtre du dossier fermée par sa croix"))
	boite.visibility_changed.connect(func() -> void:
		if not boite.visible:
			boite.queue_free())
	boite.ready.connect(func() -> void: boite.popup_centered(Vector2i(720, 300)))
	return boite
