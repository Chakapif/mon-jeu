extends SceneTree
## =============================================================================
## filmer.gd — Faire une vidéo du jeu, en une commande
## =============================================================================
## Depuis le dossier du projet (mode d'emploi : LISEZMOI.md) :
##   godot --headless --path outils/films -s filmer.gd -- premier_film
## Il lance le jeu dans une fenêtre, laisse jouer scenarios/<nom>.gd, et range la vidéo
## dans outils/films/videos/. L'enregistrement est celui de Godot (--write-movie). Avec
## ffmpeg installé, le chargement et les passages à couper sont retirés et la vidéo finit
## en .mp4 ; sans lui, elle reste en .ogv, entière.
## Le jeu filmé a des données neuves, effacées à la fin : ta sauvegarde n'est ni lue ni
## changée.
## Options, après le nom : --essai (sans vidéo ni fenêtre, pour vérifier un scénario),
##   --ips=30  --taille=1280x720  --compatibilite (vieille carte graphique)
##   --duree-max=1500 (secondes de tournage)  --ffmpeg=chemin  --godot=chemin  --montrer (écrit la
##   commande sans la lancer)
## Codes : 0 vidéo faite, 1 quelque chose a raté, 2 commande mal écrite.

const PAUSE_S := 0.5
const IMAGE_TOUTES_LES := 4  # secondes, pour les images de contrôle

var _options := {"ips": "30", "taille": "1280x720", "duree-max": "1500", "ffmpeg": "", "godot": "",
	"essai": false, "compatibilite": false, "montrer": false}
var _nom := ""


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var refus := _lire_la_commande()
	if refus != "":
		print(refus)
		quit(2)
		return
	quit(await _filmer())


# Rend ce qui ne va pas, ou "".
func _lire_la_commande() -> String:
	for mot in OS.get_cmdline_user_args():
		if not mot.begins_with("--"):
			_nom = mot.trim_suffix(".gd")
			continue
		var cle := mot.trim_prefix("--").get_slice("=", 0)
		if not _options.has(cle):
			return "Option inconnue : %s. La liste est en tête de filmer.gd." % mot
		if _options[cle] is bool:
			_options[cle] = true
		elif mot.contains("="):
			_options[cle] = mot.substr(mot.find("=") + 1)
		else:
			return "Il manque une valeur : %s=…" % mot
	if _nom == "" or not FileAccess.file_exists("res://scenarios/%s.gd" % _nom):
		var dispo := []
		for fichier in DirAccess.get_files_at("res://scenarios"):
			if fichier.ends_with(".gd"):
				dispo.append(fichier.trim_suffix(".gd"))
		return "Quel film ? Ajoute son nom après « -- ». Films disponibles : %s." % ", ".join(dispo)
	if int(_options["ips"]) < 1 or int(_options["duree-max"]) < 1:
		return "--ips et --duree-max attendent un nombre plus grand que zéro."
	if not RegEx.create_from_string("^[0-9]+x[0-9]+$").search(_options["taille"]):
		return "--taille s'écrit comme ceci : --taille=1280x720."
	if not DirAccess.dir_exists_absolute(_jeu().path_join(".godot/imported")):
		return "Ouvre d'abord le projet une fois dans Godot : ses fichiers ne sont pas encore importés."
	return ""


func _jeu() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../..").simplify_path()


func _filmer() -> int:
	var heure := Time.get_datetime_string_from_system().replace("-", "").replace(":", "").replace("T", "-")
	var dossier := ProjectSettings.globalize_path("res://").path_join("videos")
	DirAccess.make_dir_recursive_absolute(dossier)
	var ffmpeg := "" if _options["essai"] else _trouver_ffmpeg()
	# Avec ffmpeg, l'AVI de Godot (moins compressé) sert de brouillon ; sinon l'OGV se garde.
	var brut := dossier.path_join("%s-%s.%s" % [_nom, heure, "avi" if ffmpeg != "" else "ogv"])
	var journal := dossier.path_join("%s-%s.log" % [_nom, heure])
	var arguments := _arguments(brut, journal)
	var godot: String = _options["godot"] if _options["godot"] != "" else OS.get_executable_path()
	if _options["montrer"]:
		print("%s %s" % [godot, " ".join(arguments)])
		return 0

	var donnees := DirAccess.create_temp("film")
	if donnees == null:
		print("Impossible de créer un dossier de données neuf : rien n'est lancé.")
		return 1
	_donnees_a_part(donnees.get_current_dir())
	print("Film « %s » : c'est parti.%s" % [_nom, "" if _options["essai"]
		else " Une fenêtre s'ouvre ; ne la réduis pas, et laisse-la finir seule."])
	var programme := OS.create_process(godot, arguments)
	if programme <= 0:
		print("Godot n'a pas démarré : %s" % godot)
		return 1
	var debut := Time.get_ticks_msec()
	var trop_long := false
	while OS.is_process_running(programme):
		await create_timer(PAUSE_S).timeout
		if Time.get_ticks_msec() - debut > int(_options["duree-max"]) * 1000:
			trop_long = true
			OS.kill(programme)
			break
	print("Tournage : %d s." % ((Time.get_ticks_msec() - debut) / 1000))
	var bon := _lire_le_journal(journal)
	if trop_long:
		print("Arrêté : plus de %s s. Change --duree-max si le film est vraiment long." % _options["duree-max"])
	if _options["essai"]:
		return 0 if bon and not trop_long else 1
	if not FileAccess.file_exists(brut):
		print("Aucune vidéo. Le journal dit pourquoi : %s" % journal)
		return 1
	if ffmpeg != "":
		bon = _monter(ffmpeg, brut, journal, dossier.path_join(_nom + ".mp4")) and bon
	else:
		print("Vidéo : %s" % brut)
		print("ffmpeg n'est pas installé : le chargement et les passages noirs restent dans la vidéo.")
	return 0 if bon and not trop_long else 1


func _arguments(brut: String, journal: String) -> PackedStringArray:
	var a := PackedStringArray(["--path", _jeu(), "--fixed-fps", _options["ips"], "--log-file", journal])
	if _options["essai"]:
		a.append("--headless")
	else:
		# Dummy : le son va dans la vidéo, rien ne sort des haut-parleurs.
		a.append_array(["--windowed", "--resolution", _options["taille"], "--audio-driver", "Dummy", "--write-movie", brut])
	if _options["compatibilite"]:
		a.append_array(["--rendering-method", "gl_compatibility"])
	a.append_array(["-s", "res://outils/films/scenarios/%s.gd" % _nom, "--", "--film", "--nouvelle-partie"])
	return a


# Le jeu lancé ensuite lit et écrit ses données là, et non dans les tiennes. Windows lit
# APPDATA ; Linux et macOS lisent les deux autres.
func _donnees_a_part(ou: String) -> void:
	for variable in ["APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME"]:
		OS.set_environment(variable, ou)


# Montre ce que le scénario a dit, et rend faux si quelque chose a raté.
func _lire_le_journal(journal: String) -> bool:
	var texte := FileAccess.get_file_as_string(journal)
	var fini := false
	var rates := 0
	var manquants := {}
	for ligne in texte.split("\n"):
		ligne = ligne.strip_edges()
		if ligne.begins_with("FILM fin"):
			fini = true
		elif ligne.begins_with("[OK]") or ligne.begins_with("PILOTE"):
			print("  ", ligne)
		elif ligne.begins_with("[ECHEC]") or ligne.contains("SCRIPT ERROR") or ligne.contains("Parse Error"):
			rates += 1
			print("  ", ligne)
		elif ligne.contains("Failed loading resource"):
			manquants[ligne] = true
	for ligne: String in manquants:
		print("  ", ligne)
	if not manquants.is_empty():
		print("Des fichiers du jeu manquent : ouvre le projet dans Godot, puis refais le film.")
	if not fini:
		print("Le scénario n'est pas allé au bout.")
	print("Journal : %s" % journal)
	return fini and rates == 0 and manquants.is_empty()


# --- ffmpeg, s'il est là ----------------------------------------------------------

func _trouver_ffmpeg() -> String:
	var voulu: String = _options["ffmpeg"] if _options["ffmpeg"] != "" else "ffmpeg"
	return voulu if OS.execute(voulu, ["-version"]) == 0 else ""


# Les morceaux à garder, en images : du début à la fin du film, sans les passages coupés.
func _morceaux(journal: String) -> Array:
	var gardes := []
	var depuis := 0
	for ligne in FileAccess.get_file_as_string(journal).split("\n"):
		var mots := ligne.strip_edges().split(" ")
		if mots.size() != 3 or not mots[2].is_valid_int():
			continue
		match mots[0] + " " + mots[1]:
			"FILM debut", "COUPE fin":
				depuis = int(mots[2])
			"COUPE debut", "FILM fin":
				if depuis >= 0 and int(mots[2]) > depuis:
					gardes.append([depuis, int(mots[2])])
				depuis = -1
	return gardes


func _monter(ffmpeg: String, brut: String, journal: String, video: String) -> bool:
	var morceaux := _morceaux(journal)
	if morceaux.is_empty():
		print("Montage impossible, la vidéo entière est gardée : %s" % brut)
		return false
	var ips := float(_options["ips"])
	var filtre := ""
	var suite := ""
	var duree := 0.0
	for i in morceaux.size():
		var a: float = morceaux[i][0] / ips
		var b: float = morceaux[i][1] / ips
		duree += b - a
		filtre += "[0:v]trim=%.4f:%.4f,setpts=PTS-STARTPTS[v%d];[0:a]atrim=%.4f:%.4f,asetpts=PTS-STARTPTS[a%d];" % [a, b, i, a, b, i]
		suite += "[v%d][a%d]" % [i, i]
	filtre += "%sconcat=n=%d:v=1:a=1[v][son];[v]scale=out_range=tv:out_color_matrix=bt709,format=yuv420p[image]" % [suite, morceaux.size()]
	print("Montage…")
	var sortie := []
	var code := OS.execute(ffmpeg, ["-hide_banner", "-loglevel", "error", "-y", "-i", brut, "-filter_complex", filtre,
		"-map", "[image]", "-map", "[son]", "-c:v", "libx264", "-crf", "21", "-colorspace", "bt709", "-color_range", "tv",
		"-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", video], sortie, true)
	if code != 0:
		print("ffmpeg a raté, la vidéo entière est gardée : %s\n%s" % [brut, "".join(sortie)])
		return false
	DirAccess.remove_absolute(brut)
	var images := video.get_basename() + "-images"
	DirAccess.make_dir_recursive_absolute(images)
	for ancienne in DirAccess.get_files_at(images):
		if ancienne.ends_with(".jpg"):
			DirAccess.remove_absolute(images.path_join(ancienne))
	OS.execute(ffmpeg, ["-hide_banner", "-loglevel", "error", "-i", video, "-vf", "fps=1/%d,scale=640:-1" % IMAGE_TOUTES_LES,
		images.path_join("%03d.jpg")])
	print("Vidéo : %s (%d min %02d)" % [video, int(duree) / 60, int(duree) % 60])
	print("Images de contrôle, une toutes les %d s : %s" % [IMAGE_TOUTES_LES, images])
	return true
