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
## le nom de sa machine et les adresses électroniques sont remplacés par <dossier>, <nom>,
## <machine> et <adresse>. test_signaler.gd le prouve sur un journal piégé.
## Valeurs et textes : bdd/data/signaler.json. Tout va au journal (catégorie « signaler »).

const CHEMIN := "res://scripts/bdd/data/signaler.json"
const ReglagesImage := preload("res://scripts/reglages_image.gd")
const NOM := "<nom>"
const MACHINE := "<machine>"
const DOSSIER := "<dossier>"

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
static func nettoyer(texte: String, secrets: Dictionary, nom_court := 3) -> Dictionary:
	var avant := texte
	var chemins: Dictionary = secrets.get("chemins", {})
	var longs := chemins.keys().filter(func(p: String) -> bool: return a_cacher(p))
	longs.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	for p: String in longs:
		var propre := p.trim_suffix("/").trim_suffix("\\")
		for forme: String in [propre, propre.replace("\\", "/"), propre.replace("/", "\\")]:
			texte = _sans(texte, "(?i)" + _echapper(forme), chemins[p])
	# Ce que les variables n'ont pas dit : tout dossier personnel, sous Windows, Linux ou macOS.
	texte = _sans(texte, "(?i)([a-z]:[\\\\/]+(?:users|documents and settings)[\\\\/]+)[^\\\\/\\r\\n\"'<>|:*?]+", "$1" + NOM)
	texte = _sans(texte, "((?:^|[^a-zA-Z0-9_])/(?:home|Users|var/home)/)[^/\\s\"':]+", "$1" + NOM)
	texte = _sans(texte, "[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}", "<adresse>")
	for sorte: Array in [[secrets.get("noms", []), NOM], [secrets.get("machines", []), MACHINE]]:
		var mots: Array = sorte[0].duplicate()
		mots.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
		for mot: String in mots:
			if mot.strip_edges().length() >= nom_court and mot not in [NOM, MACHINE]:
				texte = _sans(texte, "(?i)(?<![A-Za-z0-9])" + _echapper(mot.strip_edges()) + "(?![A-Za-z0-9])", sorte[1])
	return {"texte": texte, "remplaces": avant != texte}


## Un chemin assez long pour dire qui est le joueur (pas « /tmp » ni « C:\\ »).
static func a_cacher(p: String) -> bool:
	return p.length() > 3 and p.trim_suffix("/") not in ["/tmp", "/usr", "/var", "/home", "/root", "/usr/bin", "/usr/local/bin", "/opt"]


static func _sans(texte: String, motif: String, par: String) -> String:
	var r := RegEx.create_from_string(motif)
	return r.sub(texte, par, true) if r != null and r.is_valid() else texte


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
	var zip := ZIPPacker.new()
	var erreur := zip.open(chemin)
	if erreur != OK:
		return {"chemin": chemin, "fichiers": [], "remplaces": 0, "erreur": "zip pas ouvert, %s" % error_string(erreur)}
	var fichiers := []
	var remplaces := 0
	var court := int(d.get("nom_court", 3))
	var propre := nettoyer(String(d.get("lisez_moi", "")), secrets, court)  # tout ce qui part y passe
	_ranger(zip, "LISEZ-MOI.txt", propre["texte"].to_utf8_buffer(), fichiers)
	propre = nettoyer(infos(arbre), secrets, court)
	remplaces += int(propre["remplaces"])
	_ranger(zip, "infos.txt", propre["texte"].to_utf8_buffer(), fichiers)
	if image != null and not image.is_empty():
		_ranger(zip, "ecran.jpg", image.save_jpg_to_buffer(0.85), fichiers)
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
		_ranger(zip, "journaux/" + sur, propre["texte"].to_utf8_buffer(), fichiers)
	zip.close()
	return {"chemin": chemin, "fichiers": fichiers, "remplaces": remplaces, "erreur": ""}


static func _ranger(zip: ZIPPacker, nom: String, contenu: PackedByteArray, fichiers: Array) -> void:
	zip.start_file(nom)
	zip.write_file(contenu)
	zip.close_file()
	fichiers.append("%s (%d Ko)" % [nom, ceili(contenu.size() / 1024.0)])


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
	if DisplayServer.get_name() != "headless":
		for i in 2:
			await RenderingServer.frame_post_draw
		image = arbre.root.get_texture().get_image()
	else:
		await arbre.process_frame
	if visible:
		cacher.visible = true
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


## La fenêtre qui dit où est le dossier.
static func fenetre(fait: Dictionary, debug: Node, d: Dictionary) -> AcceptDialog:
	var boite := AcceptDialog.new()
	boite.name = "FenetreSignaler"
	boite.title = String(d.get("titre", "Signaler un problème"))
	boite.process_mode = Node.PROCESS_MODE_ALWAYS
	boite.dialog_autowrap = true
	boite.ok_button_text = String(d.get("fermer", "Fermer"))
	var rate: bool = fait["erreur"] != ""
	boite.dialog_text = (String(d.get("rate", "%s")) % fait["erreur"]) if rate else (String(d.get("pret", "%s")) % fait["chemin"])
	if not rate:
		boite.add_button(String(d.get("ouvrir", "Ouvrir le dossier")), true, "ouvrir")
	boite.custom_action.connect(func(action: StringName) -> void:
		if action == &"ouvrir":
			var e := OS.shell_show_in_file_manager(fait["chemin"])
			debug.noter("signaler", "bouton « %s » : %s" % [d.get("ouvrir", ""), "dossier ouvert" if e == OK else "ERREUR, dossier pas ouvert (%s)" % error_string(e)]))
	boite.confirmed.connect(func() -> void: debug.noter("signaler", "bouton « %s » : fenêtre fermée" % boite.ok_button_text))
	boite.canceled.connect(func() -> void: debug.noter("signaler", "fenêtre du signalement fermée"))
	boite.visibility_changed.connect(func() -> void:
		if not boite.visible:
			boite.queue_free())
	boite.ready.connect(func() -> void: boite.popup_centered(Vector2i(720, 300)))
	return boite
