extends SceneTree
## =============================================================================
## banc_image.gd — Ce que coûte chaque chose de la carte d'essai, en millisecondes
## =============================================================================
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##         --audio-driver Dummy -s res://outils/banc/banc_image.gd -- --nouvelle-partie \
##         --sortie=<dossier> [--version=<nom>] [--petite] [--photos] [--duree-max=<s>]
## Sous Windows : outils/banc/banc_windows.sh (depuis WSL), qui pose ce fichier à côté de
## n'importe quelle version du jeu sans la changer.
##
## Partie neuve, grande fenêtre (--petite : la taille donnée à Godot), réglages par défaut,
## vsync coupée, aucune limite d'images. Cinq endroits, caméra fixe : départ, cour du château,
## marché, porte du Nord, église noire. À chacun : temps par image (total, processeur de
## dessin, carte graphique), appels de dessin, triangles, ombres ; médiane et pire image. Puis
## une chose éteinte à la fois, remesurée, rallumée, remesurée : la mesure ne vaut que si le
## rallumage rend le temps du début, et c'est écrit à chaque ligne.
## Horloge du monde, vagues et ennemis figés. Ne lit ni n'écrit aucune sauvegarde (avec
## --nouvelle-partie ; le lanceur Windows donne aussi un dossier de données neuf) ni réglage
## du joueur, coupe le son, n'affiche rien. Échap : arrêt tout de suite, résultat déjà écrit.
## Se ferme seul : la mesure s'arrête 5 min 30 après la carte ouverte, et à 7 min tout s'arrête ;
## la carte pas ouverte au bout de 5 min, ou 8 min depuis le lancement : tout s'arrête aussi, même
## si la boucle du jeu est bloquée (un fil à part tue le processus). --places=depart,cour : ceux-là seuls.
## --rapide : deux images par mesure (serveur). --banc=2 : le second banc (départ et église ; anticrénelage,
## ciel, matière du sol, brume, lueurs, chaque réglage de l'environnement, filtre des ombres, eau, et l'image
## à moitié de définition pour comprendre), chaque chose éteinte deux fois en alternant, avec l'écart.
## --banc=3 : la course (le grand chemin, du départ au château, caméra du jeu, deux passages : saccades
## comprises) et le combat (8, 16 puis 32 squelettes qui se battent autour du héros immortel, au départ). --duree-max=<s> : une limite depuis le lancement.
## Écrit dans <dossier> : banc_<version>_<heure>.txt (lisible, refait après chaque mesure) et
## banc_<version>_<heure>_brut.jsonl (une ligne par mesure, écrite tout de suite).
## Ce qui n'existe pas dans la version mesurée est sauté, et dit.
## Aucune référence aux classes du jeu : ce fichier marche aussi sur les versions d'hier.

const CARTE := "res://scenes/essai.tscn"
const VERSION_BANC := 2
## Banc 2 (--banc=2) : trois endroits, et ce que le premier banc n'expliquait pas (la carte graphique).
const PLACES_BANC_2 := ["depart", "eglise"]
## Banc 3 : la course suit le grand chemin, du départ à la grande porte du château (x, z).
const COURSE := [Vector2(-20, 184), Vector2(-28, 168), Vector2(-34, 150), Vector2(-26, 134), Vector2(-10, 118),
	Vector2(8, 96), Vector2(20, 75), Vector2(32, 50), Vector2(42, 28)]
const COURSES := 2                    # deux passages, pour l'écart
const COMBAT_PALIERS := [8, 16, 32]   # ennemis autour du héros
const COMBAT_IDS := ["squelette_guerrier", "squelette_hache", "squelette_bretteur", "squelette_arbaletrier"]
const COMBAT_POSE_S := 3.0
const COMBAT_MESURE_S := 6.0
const SHADERS_EAU := ["res://scripts/eau.gdshader", "res://scripts/eau_lande.gdshader", "res://scripts/iles_eau.gdshader"]
const SHADERS_SOL := ["res://scripts/sol_lande.gdshader", "res://scripts/ambiance_sol.gdshader", "res://scripts/monde/sol_monde.gdshader"]

## Endroits, en coordonnées de la carte : les mêmes d'une version à l'autre.
## joueur : où le héros est posé (ce qui se charge autour de lui) ; cam / vise : la caméra.
## tout : toutes les choses y passent ; sinon les plus grosses, plus celles de « propres ».
const PLACES := [
	{"id": "depart", "nom": "départ", "joueur": Vector3(-20, 0, 184), "cam": Vector3(-20, 4.5, 192), "vise": Vector3(-20, 2.5, 168), "tout": true},
	{"id": "cour", "nom": "cour du château", "joueur": Vector3(88, 0, 5), "cam": Vector3(80, 4.0, 3), "vise": Vector3(98, 1.5, 6), "tout": true},
	{"id": "marche", "nom": "marché", "joueur": Vector3(77, 0, -7), "cam": Vector3(77, 4.0, -3), "vise": Vector3(77, 1.5, -18), "propres": ["personnages"]},
	{"id": "porte_nord", "nom": "porte de guerre du nord", "joueur": Vector3(-75, 0, -186), "cam": Vector3(-75, 5.0, -180), "vise": Vector3(-75, 4.0, -215), "propres": ["terres_du_nord", "muraille"], "attente_max_s": 14.0},
	{"id": "eglise", "nom": "église noire", "joueur": Vector3(38, 0, -160), "cam": Vector3(36, 5.0, -158), "vise": Vector3(60, 4.0, -169), "propres": ["eglise"], "attente_max_s": 15.0},
]
## Combien des plus grosses choses (mesurées au départ et dans la cour) aux trois autres endroits.
const PLUS_GROSSES := 4

## Durées, en secondes de vraie horloge.
const ATTENTE_MIN_S := 2.0      # après le déplacement, avant tout
const ATTENTE_MAX_S := 10.0     # au plus, si le temps d'image ne se calme pas
const CALMES := 3               # fenêtres d'une demi-seconde de suite à moins de 5 % d'écart : c'est calme
const BASE_S := 2.0             # tout allumé
const ETEINT_S := 1.5           # une chose éteinte
const RALLUME_S := 1.0          # la même rallumée
const POSE_S := 0.4             # images jetées après chaque changement
const IMAGES_MIN := 5           # même si l'image est très lente (serveur sans carte graphique)
## Comptés depuis la carte ouverte (l'ouverture elle-même a sa limite à part).
const MESURE_MAX_S := 330.0     # au-delà, plus de nouvelle mesure : on écrit et on ferme
const ARRET_S := 420.0          # tout s'arrête, même bloqué
const OUVERTURE_MAX_S := 300.0  # la carte n'est pas ouverte au bout de ce temps : tout s'arrête
const ARRET_TOTAL_S := 480.0    # depuis le lancement, ouverture comprise : tout s'arrête quoi qu'il arrive

## Écart toléré entre « rallumé » et « tout allumé » avant de dire que la mesure ne vaut rien.
const ECART_PART := 0.15
const ECART_MIN_MS := 0.5

var _sortie := ""
var _version := "?"
var _fichier_lisible := ""
var _brut: FileAccess
var _debut_us := 0
var _mesure_max_s := MESURE_MAX_S
var _arret_s := ARRET_S
var _ouverture_max_s := OUVERTURE_MAX_S
var _arret_total_s := ARRET_TOTAL_S
var _ouverte_us := 0            # quand la carte a fini de s'ouvrir ; 0 : pas encore
var _places_voulues: Array = []  # --places=depart,cour ; vide : toutes
var _banc := 1
var _repetitions := 1           # banc 2 : chaque chose éteinte deux fois, en alternant
var _eteint_s := ETEINT_S
var _rallume_s := RALLUME_S
var _pose_s := POSE_S
var _dernier_allume := {}       # place -> la dernière mesure tout allumé
var _uni: StandardMaterial3D
var _cam_jeu: Camera3D          # celle du jeu, pour la course
var _cam_du_banc := true        # faux : la caméra du jeu suit le héros (course)
var _figer_ennemis := true      # faux : les ennemis du combat se battent
## La charge de Windows hors du jeu, lue dans le fichier qu'écrit charge.ps1 (--charge=).
const CHARGE_CALME := 15.0      # % du processeur pris par les autres : c'est calme
const CHARGE_DERANGE := 25.0    # au-delà, la mesure est « dérangée » et refaite une fois
var _charge_fichier := ""
var _charge_depart := "?"
var _charge_max := -1.0
var _derangees := 0
var _refaites := 0
var _photos := false
## --rapide (serveur sans carte graphique, deux secondes par image) : moins d'images par mesure.
var _images_min := IMAGES_MIN
var _images_pose := 2
var _images_ouverture := 30
var _cam: Camera3D
var _joueur: Node3D
var _vp: RID
var _eteint: Array = []         # [objet, propriété, valeur] réaffirmés pendant la mesure
var _resultats := {}            # place -> {base, choses: {id: ligne}, fin}
var _entete: Array[String] = []
var _remarques: Array[String] = []
var _gpu_vu := false
var _depuis_le_lancement := false
var _fini := false
var _garde: Thread
var _garde_stop := false
var _fichiers_avant: Array = []


func _initialize() -> void:
	_debut_us = Time.get_ticks_usec()
	_lire_arguments()
	_garde = Thread.new()
	_garde.start(_garder)
	_lancer.call_deferred()


func _finalize() -> void:
	_garde_stop = true
	if _garde != null and _garde.is_started():
		_garde.wait_to_finish()


func _lire_arguments() -> void:
	_sortie = OS.get_user_data_dir().path_join("banc_image")
	for mot: String in OS.get_cmdline_user_args():
		if mot.begins_with("--sortie="):
			_sortie = mot.trim_prefix("--sortie=")
		elif mot.begins_with("--version="):
			_version = mot.trim_prefix("--version=")
		elif mot.begins_with("--duree-max="):
			# Serveur : une seule limite, comptée depuis le lancement, ouverture comprise.
			_arret_s = float(mot.trim_prefix("--duree-max="))
			_ouverture_max_s = _arret_s
			_arret_total_s = _arret_s
			_mesure_max_s = _arret_s - (ARRET_S - MESURE_MAX_S)
			_depuis_le_lancement = true
		elif mot == "--banc=2":
			_banc = 2
			_repetitions = 2
			_eteint_s = 1.0
			_rallume_s = 0.8
			_pose_s = 0.25
		elif mot == "--banc=3":
			_banc = 3
		elif mot.begins_with("--charge="):
			_charge_fichier = mot.trim_prefix("--charge=")
		elif mot.begins_with("--charge-depart="):
			_charge_depart = mot.trim_prefix("--charge-depart=")
		elif mot.begins_with("--places="):
			_places_voulues = Array(mot.trim_prefix("--places=").split(",", false))
		elif mot == "--photos":
			_photos = true
		elif mot == "--rapide":
			_images_min = 2
			_images_pose = 1
			_images_ouverture = 3
	if _version == "?":
		_version = str(ProjectSettings.get_setting("application/config/version", "?"))


## Fil à part : si le jeu se bloque (ouverture, boucle), il ferme tout : « _ouverture_max_s » pour
## ouvrir la carte, puis « _arret_s » depuis la carte ouverte.
func _garder() -> void:
	while not _garde_stop:
		OS.delay_msec(250)
		var ouverte := _ouverte_us > 0
		var total := _secondes_du_lancement()
		if total > _arret_total_s or (not ouverte and total > _ouverture_max_s) or (ouverte and _secondes() > _arret_s):
			printerr("BANC arrêt de sûreté au bout de %d s (%s), le jeu est fermé" % [int(total),
					"carte ouverte" if ouverte else "carte pas encore ouverte"])
			OS.kill(OS.get_process_id())
			return


## Plus de nouvelle mesure : 5 min 30 après la carte ouverte, ou 30 s avant l'arrêt total.
func _temps_ecoule() -> bool:
	return _secondes() > _mesure_max_s or _secondes_du_lancement() > _arret_total_s - 30.0


func _secondes_du_lancement() -> float:
	return (Time.get_ticks_usec() - _debut_us) / 1000000.0


## Le compte des durées : depuis la carte ouverte (depuis le lancement avec --duree-max).
func _secondes() -> float:
	var depuis := _debut_us if _depuis_le_lancement or _ouverte_us == 0 else _ouverte_us
	return (Time.get_ticks_usec() - depuis) / 1000000.0


# ---------------------------------------------------------------------------
# Déroulement
# ---------------------------------------------------------------------------

func _lancer() -> void:
	DirAccess.make_dir_recursive_absolute(_sortie)
	var heure := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")
	var base := _sortie.path_join("banc%d_%s_%s" % [_banc, _version.validate_filename(), heure])
	_fichier_lisible = base + ".txt"
	_brut = FileAccess.open(base + "_brut.jsonl", FileAccess.WRITE)
	if _brut == null:
		printerr("BANC impossible d'écrire dans %s" % _sortie)
		quit(2)
		return
	_fichiers_avant = _fichiers_user()
	_couper_ce_qui_ecrit()
	if not "--petite" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	_sans_limite()
	AudioServer.set_bus_mute(0, true)
	seed(7)
	_noter("depart", {"version": _version, "banc": VERSION_BANC, "arguments": OS.get_cmdline_args()})
	var t := Time.get_ticks_msec()
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
		if _echap():
			_finir("Échap pendant le chargement")
			return
	await _images(_images_ouverture)
	var ouverture_s := (Time.get_ticks_msec() - t) / 1000.0
	_ouverte_us = Time.get_ticks_usec()
	_couper_ce_qui_ecrit()
	_vp = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	_preparer_la_carte()
	_ecrire_entete(ouverture_s)
	_noter("carte_ouverte", {"ouverture_s": ouverture_s, "fenetre": _taille()})
	_inventaire()
	await _attendre_windows(45.0)
	if _fini:
		return
	if _banc == 2:
		var eglise := current_scene.find_child("EgliseNoire", true, false)
		if eglise == null or eglise.find_child("Coque", true, false) == null:
			_remarques.append("ARRÊT : la coque de l'église noire n'est pas là (%s) : la version installée n'est pas la bonne, rien n'est mesuré." % (
				"pas d'église" if eglise == null else "église sans coque"))
			_finir("coque de l'église absente")
			return
		_noter("coque", {"eglise": str(current_scene.get_path_to(eglise))})
	if _banc == 3:
		await _banc_3()
		_finir("fini")
		return
	var choses := _choses() if _banc == 1 else _choses_2()
	for place: Dictionary in PLACES:
		if _fini:
			return
		if _banc == 2 and not place["id"] in PLACES_BANC_2:
			continue
		if not _places_voulues.is_empty() and not place["id"] in _places_voulues:
			_remarques.append("%s : pas demandé (--places)" % place["nom"])
			continue
		if _temps_ecoule():
			_remarques.append("%s : pas mesuré, temps écoulé (%d s)" % [place["nom"], int(_secondes())])
			_noter("saute", {"place": place["id"], "pourquoi": "temps écoulé"})
			continue
		await _mesurer_la_place(place, choses)
	# Banc 2 : s'il reste du temps, une course de vingt secondes puis un combat de dix secondes.
	if _banc == 2 and not _fini:
		_resultats["banc3"] = {"courses": [], "combat": []}
		if not _temps_ecoule():
			var r := await _course(1, 20.0)
			if not _fini and not r.is_empty():
				_resultats["banc3"]["courses"].append(r)
				_noter("course", r)
				_ecrire_lisible()
		else:
			_remarques.append("course : pas mesurée, temps écoulé")
		if not _fini and not _temps_ecoule():
			await _combat([16], 2.0, 10.0)
		elif not _fini:
			_remarques.append("combat : pas mesuré, temps écoulé")
	_finir("fini")


func _mesurer_la_place(place: Dictionary, choses: Array) -> void:
	var id: String = place["id"]
	_resultats[id] = {"nom": place["nom"], "choses": {}}
	await _aller(place)
	if _fini:
		return
	var base := await _mesurer_net(BASE_S)
	if _fini:
		return
	_resultats[id]["base"] = base
	_dernier_allume[id] = base
	_noter("base", {"place": id, "mesure": base})
	if _photos:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(_sortie.path_join("vue_%s.jpg" % id), 0.85)
	_ecrire_lisible()
	for chose: Dictionary in (choses if _banc == 2 else _a_mesurer(place, choses)):
		if _fini:
			return
		if _temps_ecoule():
			_resultats[id]["choses"][chose["id"]] = {"nom": chose["nom"], "saute": "temps écoulé"}
			continue
		await _mesurer_une_chose(id, chose, base)
	if _fini:
		return
	await _attendre_le_calme(4.0)
	var fin := await _mesurer_net(BASE_S * 0.75)
	_resultats[id]["fin"] = fin
	_noter("base_fin", {"place": id, "mesure": fin})
	_ecrire_lisible()


func _mesurer_une_chose(place: String, chose: Dictionary, base: Dictionary) -> void:
	var ligne := {"nom": chose["nom"]}
	_resultats[place]["choses"][chose["id"]] = ligne
	var cibles: Array = chose["collecte"].call()
	if cibles.is_empty():
		ligne["saute"] = chose.get("absent", "absent dans cette version")
		_noter("absent", {"place": place, "chose": chose["id"], "pourquoi": ligne["saute"]})
		_ecrire_lisible()
		return
	ligne["objets"] = cibles.size()
	# Allumé, éteint, allumé, éteint, allumé : chaque gain se compte contre les deux mesures allumées
	# qui l'entourent, et l'écart entre les deux gains dit ce que vaut la mesure.
	var allumes: Array = [_dernier_allume.get(place, base)]
	var eteints: Array = []
	for i in _repetitions:
		var avant := _eteindre(cibles)
		await _poser()
		eteints.append(await _mesurer_net(_eteint_s))
		_rallumer(avant)
		if _fini:
			return
		await _poser()
		allumes.append(await _mesurer_net(_rallume_s))
		if _fini:
			return
	_dernier_allume[place] = allumes[-1]
	var eteint: Dictionary = eteints[0]
	var rallume: Dictionary = allumes[-1]
	ligne["eteint"] = eteint
	ligne["rallume"] = rallume
	ligne["eteints"] = eteints
	ligne["allumes"] = allumes.slice(1)
	for k: String in ["image", "dessin", "carte"]:
		var gains: Array[float] = []
		for i in eteints.size():
			gains.append((allumes[i][k]["mediane"] + allumes[i + 1][k]["mediane"]) / 2.0 - eteints[i][k]["mediane"])
		var somme := 0.0
		for g in gains:
			somme += g
		ligne["gain_" + k] = somme / gains.size()
		ligne["gains_" + k] = gains
		ligne["ecart_" + k] = gains.max() - gains.min() if gains.size() > 1 else -1.0
	ligne["gain_appels"] = base["appels"] - eteint["appels"]
	ligne["gain_triangles"] = base["triangles"] - eteint["triangles"]
	ligne["gain_appels_ombres"] = base["appels_ombres"] - eteint["appels_ombres"]
	ligne["valable"] = _valable(allumes[0], rallume)
	ligne["eteint_vraiment"] = eteint["appels"] != base["appels"] or eteint["triangles"] != base["triangles"] \
			or eteint["appels_ombres"] != base["appels_ombres"] or chose.get("sans_dessin", false)
	_noter("chose", {"place": place, "chose": chose["id"], "objets": cibles.size(), "eteint": eteint, "rallume": rallume,
		"gain_image_ms": ligne["gain_image"], "gain_dessin_ms": ligne["gain_dessin"], "gain_carte_ms": ligne["gain_carte"],
		"valable": ligne["valable"], "eteint_vraiment": ligne["eteint_vraiment"], "eteints": eteints, "allumes": allumes.slice(1),
		"gains_carte_ms": ligne["gains_carte"], "gains_image_ms": ligne["gains_image"]})
	_ecrire_lisible()


## Ce que le rallumage rend, comparé au départ : vide si c'est pareil, sinon pourquoi c'est douteux.
func _valable(base: Dictionary, rallume: Dictionary) -> String:
	var pourquoi: Array[String] = []
	for k: String in ["image", "carte"]:
		var a: float = base[k]["mediane"]
		var b: float = rallume[k]["mediane"]
		if a > 0.0 and absf(a - b) > maxf(a * ECART_PART, ECART_MIN_MS):
			pourquoi.append("%s %.2f ms au lieu de %.2f" % [k, b, a])
	if base["appels"] > 0 and absf(rallume["appels"] - base["appels"]) > maxf(base["appels"] * 0.02, 2.0):
		pourquoi.append("appels %d au lieu de %d" % [rallume["appels"], base["appels"]])
	return ", ".join(pourquoi)


func _a_mesurer(place: Dictionary, choses: Array) -> Array:
	if place.get("tout", false):
		return choses
	var gains := {}
	for p: String in _resultats:
		for c: String in _resultats[p]["choses"]:
			var l: Dictionary = _resultats[p]["choses"][c]
			if l.has("gain_image"):
				gains[c] = maxf(gains.get(c, 0.0), maxf(l["gain_image"], l["gain_carte"]))
	var ordre := gains.keys()
	ordre.sort_custom(func(a: String, b: String) -> bool: return gains[a] > gains[b])
	var voulues: Array = ordre.slice(0, PLUS_GROSSES)
	for c: String in place.get("propres", []):
		if not c in voulues:
			voulues.append(c)
	return choses.filter(func(c: Dictionary) -> bool: return c["id"] in voulues)


func _aller(place: Dictionary) -> void:
	var sol := _sol(place["joueur"])
	# Hauteurs comptées depuis le sol : le relief n'est pas le même d'une version à l'autre.
	var cam: Vector3 = place["cam"]
	cam.y += maxf(_sol(cam).y, sol.y)
	var vise: Vector3 = place["vise"]
	vise.y += sol.y
	if is_instance_valid(_joueur):
		_joueur.global_position = sol + Vector3.UP * 0.3
		_joueur.set("velocity", Vector3.ZERO)
	_cam.look_at_from_position(cam, vise)
	_cam.make_current()
	_figer()
	_noter("aller", {"place": place["id"], "joueur": sol, "camera": cam, "vise": vise})
	await _attendre_le_calme(place.get("attente_max_s", ATTENTE_MAX_S))
	_figer()
	_noter("calme", {"place": place["id"]})


## Attendre que le temps d'image se calme : ce qui se charge autour, les matières à préparer.
func _attendre_le_calme(maxi: float) -> void:
	var t0 := _secondes()
	var avant := -1.0
	var calmes := 0
	while _secondes() - t0 < maxi:
		var m := await _mesurer(0.5, _images_min + 1, false)
		if _fini:
			return
		var ici: float = m["image"]["mediane"]
		if _secondes() - t0 >= ATTENTE_MIN_S and avant > 0.0 and absf(ici - avant) <= maxf(avant * 0.05, 0.2):
			calmes += 1
			if calmes >= CALMES:
				break
		else:
			calmes = 0
		avant = ici
	_noter("attente", {"secondes": snappedf(_secondes() - t0, 0.1), "calme": calmes >= CALMES})


# ---------------------------------------------------------------------------
# Banc 3 : la course et le combat
# ---------------------------------------------------------------------------

func _banc_3() -> void:
	_resultats["banc3"] = {"courses": [], "combat": []}
	for i in COURSES:
		if _fini or _temps_ecoule():
			break
		var r := await _course(i + 1)
		if _fini:
			return
		_resultats["banc3"]["courses"].append(r)
		_noter("course", r)
		_ecrire_lisible()
	if not _fini and not _temps_ecoule():
		await _combat()


## Le héros suit le grand chemin à sa vitesse de course, la caméra du jeu derrière lui. Son script
## est arrêté (il ne tomberait pas, ne s'arrêterait pas) : c'est le banc qui le déplace.
func _course(numero: int, duree_max := 0.0) -> Dictionary:
	var vitesse := 7.0
	if is_instance_valid(_joueur) and float(_joueur.get("vitesse") if _joueur.get("vitesse") != null else 0.0) > 0.5:
		vitesse = float(_joueur.get("vitesse"))
	var longueur := 0.0
	for i in COURSE.size() - 1:
		longueur += (COURSE[i + 1] as Vector2).distance_to(COURSE[i])
	_cam_du_banc = _cam_jeu == null
	if _cam_jeu != null:
		_cam_jeu.make_current()
	var mode_avant := _joueur.process_mode
	_joueur.process_mode = Node.PROCESS_MODE_DISABLED
	var fait := [0.0]
	_poser_sur_le_chemin(0.0)
	_noter("course_depart", {"numero": numero, "vitesse_m_s": vitesse, "longueur_m": snappedf(longueur, 0.1), "camera": "jeu" if _cam_jeu != null else "banc"})
	await _attendre_le_calme(ATTENTE_MAX_S)
	var avancer := func(dt: float) -> void:
		fait[0] = minf(fait[0] + vitesse * dt, longueur)
		_poser_sur_le_chemin(fait[0])
	var duree := longueur / vitesse if duree_max <= 0.0 else minf(longueur / vitesse, duree_max)
	var m := await _mesurer(duree, -1, true, avancer)
	_joueur.process_mode = mode_avant
	_cam_du_banc = true
	_cam.make_current()
	if _fini:
		return {}
	m["numero"] = numero
	m["metres"] = snappedf(fait[0], 0.1)
	m["vitesse_m_s"] = vitesse
	return m


func _poser_sur_le_chemin(distance: float) -> void:
	var reste := distance
	for i in COURSE.size() - 1:
		var a: Vector2 = COURSE[i]
		var b: Vector2 = COURSE[i + 1]
		var d := a.distance_to(b)
		if reste <= d or i == COURSE.size() - 2:
			var p := a.lerp(b, clampf(reste / d, 0.0, 1.0))
			var sol := _sol(Vector3(p.x, 0.0, p.y))
			_joueur.global_position = sol + Vector3.UP * 0.05  # sans le tourner : la caméra garde son cap
			return
		reste -= d


## Des squelettes autour du héros immobile (immortel), qui se battent pour de vrai, par paliers.
func _combat(paliers: Array = COMBAT_PALIERS, pose_s := COMBAT_POSE_S, mesure_s := COMBAT_MESURE_S) -> void:
	var place: Dictionary = PLACES[0]
	_figer_ennemis = false
	await _aller(place)
	if _fini:
		return
	var base := await _mesurer(2.0)
	if _fini:
		return
	_resultats["banc3"]["combat_base"] = base
	_noter("combat_base", {"mesure": base})
	var scene := load("res://scenes/ennemi.tscn") as PackedScene
	if scene == null:
		_remarques.append("combat : res://scenes/ennemi.tscn absent dans cette version")
		return
	var poses: Array = []
	var centre := _joueur.global_position
	for palier: int in paliers:
		if _fini or _temps_ecoule():
			break
		while poses.size() < palier:
			var i := poses.size()
			var e: Node3D = scene.instantiate()
			if "id_pnj" in e:
				e.set("id_pnj", COMBAT_IDS[i % COMBAT_IDS.size()])
			var angle := TAU * i / 32.0 + 0.1 * (i / 8)
			current_scene.add_child(e)
			e.global_position = _sol(centre + Vector3(cos(angle), 0.0, sin(angle)) * (7.0 + (i % 3) * 2.5)) + Vector3.UP * 0.3
			poses.append(e)
		_noter("combat_palier", {"poses": poses.size()})
		await _mesurer(pose_s, -1, false)
		var m := await _mesurer(mesure_s)
		if _fini:
			return
		m["poses"] = palier
		m["vivants"] = poses.filter(func(e) -> bool: return is_instance_valid(e) and e.is_inside_tree()).size()
		_resultats["banc3"]["combat"].append(m)
		_noter("combat", m)
		_ecrire_lisible()
	for e in poses:
		if is_instance_valid(e):
			e.queue_free()
	_figer_ennemis = true


func _lisible_3(t: Array[String]) -> void:
	var r: Dictionary = _resultats.get("banc3", {})
	t.append("== Course : le grand chemin, du départ à la grande porte du château, caméra du jeu")
	var images := []
	for c: Dictionary in r.get("courses", []):
		images.append(c["image"]["mediane"])
		t.append("   passage %d : %.0f m à %.1f m/s ; image %.2f ms (95 %% sous %.2f, pire %.2f), %d images au-delà de 33 ms et %d au-delà de 50 ms sur %d ; carte %.2f ms, processeur %.2f ms ; scripts %.2f ms, envoi %.2f ms, reste %.2f ms ; %d appels, %d triangles" % [
			c["numero"], c["metres"], c["vitesse_m_s"], c["image"]["mediane"], c["image"]["p95"], c["image"]["pire"],
			c["image"]["plus_de_33ms"], c["image"]["plus_de_50ms"], c["n"], c["carte"]["mediane"], c["dessin"]["mediane"],
			c["scripts"]["mediane"], c["envoi"]["mediane"], c["reste"]["mediane"], c["appels"], c["triangles"]])
	if images.size() > 1:
		t.append("   écart entre les passages : %.2f ms d'image (médiane)" % (images.max() - images.min()))
	t.append("")
	t.append("== Combat : des squelettes autour du héros immobile et immortel, au départ, caméra du banc")
	if r.has("combat_base"):
		var b: Dictionary = r["combat_base"]
		t.append("   sans ennemi : image %.2f ms, carte %.2f ms, scripts %.2f ms, reste %.2f ms" % [b["image"]["mediane"], b["carte"]["mediane"], b["scripts"]["mediane"], b["reste"]["mediane"]])
		for c: Dictionary in r.get("combat", []):
			t.append("   %d posés (%d encore là) : image %.2f ms (%+.2f ; 95 %% sous %.2f, pire %.2f, %d au-delà de 33 ms), carte %.2f ms (%+.2f), scripts %.2f ms (%+.2f), physique et reste %.2f ms (%+.2f) ; %d appels" % [
				c["poses"], c["vivants"], c["image"]["mediane"], c["image"]["mediane"] - b["image"]["mediane"], c["image"]["p95"], c["image"]["pire"],
				c["image"]["plus_de_33ms"], c["carte"]["mediane"], c["carte"]["mediane"] - b["carte"]["mediane"],
				c["scripts"]["mediane"], c["scripts"]["mediane"] - b["scripts"]["mediane"], c["reste"]["mediane"], c["reste"]["mediane"] - b["reste"]["mediane"], c["appels"]])
	t.append("")


func _poser() -> void:
	await _mesurer(_pose_s, _images_pose, false)


# ---------------------------------------------------------------------------
# Mesure
# ---------------------------------------------------------------------------

## Une fenêtre de mesure : au moins « duree » secondes et « mini » images.
func _mesurer(duree: float, images_min := -1, garder := true, chaque := Callable()) -> Dictionary:
	if images_min < 0:
		images_min = _images_min
	var images: Array[float] = []
	var dessin: Array[float] = []
	var carte: Array[float] = []
	# Les trois temps de chaque image, à l'horloge : scripts (du début de l'image au dessin), envoi du
	# dessin, puis le reste (physique, attente de la carte graphique, échange des images).
	var scripts: Array[float] = []
	var envoi: Array[float] = []
	var reste: Array[float] = []
	var bornes := [0, 0]  # début et fin du dessin de la dernière image
	var au_dessin := func() -> void: bornes[0] = Time.get_ticks_usec()
	var apres_dessin := func() -> void: bornes[1] = Time.get_ticks_usec()
	if garder:
		RenderingServer.frame_pre_draw.connect(au_dessin)
		RenderingServer.frame_post_draw.connect(apres_dessin)
	var sommes := {}
	var t0 := Time.get_ticks_usec()
	var unix0 := Time.get_unix_time_from_system()
	var avant := t0
	var n := 0
	while true:
		await process_frame
		var maintenant := Time.get_ticks_usec()
		if _echap():
			if garder:
				RenderingServer.frame_pre_draw.disconnect(au_dessin)
				RenderingServer.frame_post_draw.disconnect(apres_dessin)
			_finir("Échap")
			return {}
		if garder and bornes[0] > avant and bornes[1] >= bornes[0] and n > 0:
			scripts.append((bornes[0] - avant) / 1000.0)
			envoi.append((bornes[1] - bornes[0]) / 1000.0)
			reste.append((maintenant - bornes[1]) / 1000.0)
		if n % 10 == 0:
			_reaffirmer()
		n += 1
		images.append((maintenant - avant) / 1000.0)
		if chaque.is_valid():
			chaque.call((maintenant - avant) / 1000000.0)
		avant = maintenant
		if garder:
			dessin.append(RenderingServer.viewport_get_measured_render_time_cpu(_vp) + RenderingServer.get_frame_setup_time_cpu())
			var g := RenderingServer.viewport_get_measured_render_time_gpu(_vp)
			carte.append(g)
			_gpu_vu = _gpu_vu or g > 0.0
			_ajouter(sommes, "appels", root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
			_ajouter(sommes, "triangles", root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
			_ajouter(sommes, "objets", root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_OBJECTS_IN_FRAME))
			_ajouter(sommes, "appels_ombres", root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
			_ajouter(sommes, "triangles_ombres", root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
			_ajouter(sommes, "appels_tout", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
			# Les moniteurs du moteur : le PIRE temps de la seconde passée, pas celui de cette image.
			_ajouter(sommes, "scripts_pire_s_ms", Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
			_ajouter(sommes, "physique_pire_s_ms", Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		if (maintenant - t0) / 1000000.0 >= duree and n >= images_min:
			break
	if garder:
		RenderingServer.frame_pre_draw.disconnect(au_dessin)
		RenderingServer.frame_post_draw.disconnect(apres_dessin)
	var m := {"n": n, "image": _stats(images)}
	if not garder:
		return m
	m["dessin"] = _stats(dessin)
	m["carte"] = _stats(carte)
	m["scripts"] = _stats(scripts)
	m["envoi"] = _stats(envoi)
	m["reste"] = _stats(reste)
	var charge := _charge(unix0, Time.get_unix_time_from_system())
	if not charge.is_empty():
		m["charge"] = charge
		_charge_max = maxf(_charge_max, charge["autres"])
		m["derangee"] = charge["autres"] > CHARGE_DERANGE
	for k: String in sommes:
		m[k] = roundi(sommes[k] / n) if not k.ends_with("_ms") else snappedf(sommes[k] / n, 0.01)
	m["ennemis"] = get_nodes_in_group("ennemis").size()
	return m


## Une mesure, refaite une fois si un autre programme prenait trop de processeur pendant ce temps-là.
func _mesurer_net(duree: float) -> Dictionary:
	var m := await _mesurer(duree)
	if _fini or not m.get("derangee", false):
		return m
	_derangees += 1
	_noter("derangee", {"charge": m["charge"], "refaite": true})
	var m2 := await _mesurer(duree)
	if _fini:
		return m2
	_refaites += 1
	m2["refaite"] = true
	if m2.get("derangee", false):
		_derangees += 1
	return m2


## La charge hors du jeu entre deux instants (secondes Unix) : moyenne des lignes de charge.ps1.
## Vide sans fichier. autres = processeur total moins celui du jeu ; carte : « -1 » si Windows ne la donne pas.
func _charge(de: float, a: float) -> Dictionary:
	if _charge_fichier == "":
		return {}
	var f := FileAccess.open(_charge_fichier, FileAccess.READ)
	if f == null:
		return {}
	var autres: Array[float] = []
	var cartes: Array[float] = []
	var derniere := PackedStringArray()
	while not f.eof_reached():
		var l := f.get_line().split(";")
		if l.size() < 5 or not l[0].is_valid_int():
			continue
		derniere = l
		var t := int(l[0]) / 1000.0
		if t < de - 0.5 or t > a + 0.5:
			continue
		autres.append(maxf(l[1].to_float() - l[2].to_float(), 0.0))
		if l[3].is_valid_float() and l[4].is_valid_float():
			cartes.append(maxf(l[3].to_float() - l[4].to_float(), 0.0))
	f.close()
	if autres.is_empty() and derniere.size() >= 5:  # mesure plus courte qu'une ligne : la dernière lue
		autres.append(maxf(derniere[1].to_float() - derniere[2].to_float(), 0.0))
		if derniere[3].is_valid_float() and derniere[4].is_valid_float():
			cartes.append(maxf(derniere[3].to_float() - derniere[4].to_float(), 0.0))
	if autres.is_empty():
		return {}
	var r := {"autres": snappedf(_moyenne(autres), 0.1), "lignes": autres.size()}
	r["carte_autres"] = snappedf(_moyenne(cartes), 0.1) if not cartes.is_empty() else -1.0
	return r


func _moyenne(v: Array[float]) -> float:
	var s := 0.0
	for x in v:
		s += x
	return s / maxf(v.size(), 1.0)


## Carte ouverte : attendre que les autres programmes laissent le processeur (10 s de suite sous
## 15 %), « maxi » secondes au plus, sans dépasser l'arrêt de sûreté.
func _attendre_windows(maxi: float) -> void:
	if _charge_fichier == "":
		return
	var t0 := _secondes()
	var calmes := 0
	var derniere := -1.0
	while _secondes() - t0 < maxi and not _temps_ecoule() and not _fini:
		var m := await _mesurer(1.0, 1, false)
		if _fini:
			return
		var c := _charge(Time.get_unix_time_from_system() - 1.5, Time.get_unix_time_from_system())
		if c.is_empty():
			continue
		derniere = c["autres"]
		calmes = calmes + 1 if derniere < CHARGE_CALME else 0
		if calmes >= 10:
			break
	_charge_ouverte = "%.0f %% %s (au bout de %d s)" % [derniere, "calme" if calmes >= 10 else "DÉRANGÉ", int(_secondes() - t0)]
	_noter("calme_windows", {"autres": derniere, "calme": calmes >= 10, "secondes": snappedf(_secondes() - t0, 0.1)})


var _charge_ouverte := "?"


func _ajouter(sommes: Dictionary, cle: String, valeur: float) -> void:
	sommes[cle] = sommes.get(cle, 0.0) + valeur


func _stats(v: Array[float]) -> Dictionary:
	if v.is_empty():
		return {"mediane": 0.0, "pire": 0.0, "moyenne": 0.0}
	var tri := v.duplicate()
	tri.sort()
	var somme := 0.0
	for x in v:
		somme += x
	var mediane: float = tri[tri.size() / 2] if tri.size() % 2 == 1 else (tri[tri.size() / 2 - 1] + tri[tri.size() / 2]) / 2.0
	var au_dela_33 := 0
	var au_dela_50 := 0
	for x in v:
		au_dela_33 += int(x > 33.4)
		au_dela_50 += int(x > 50.0)
	return {"mediane": snappedf(mediane, 0.001), "pire": snappedf(tri[-1], 0.001), "moyenne": snappedf(somme / v.size(), 0.001),
		"p95": snappedf(tri[mini(tri.size() - 1, int(tri.size() * 0.95))], 0.001), "plus_de_33ms": au_dela_33, "plus_de_50ms": au_dela_50}


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _echap() -> bool:
	return not _fini and Input.is_physical_key_pressed(KEY_ESCAPE)


# ---------------------------------------------------------------------------
# La carte : préparer, figer, éteindre
# ---------------------------------------------------------------------------

## Ce qui pourrait lire ou écrire une sauvegarde ou un réglage du joueur, coupé.
## (Le lanceur donne aussi --nouvelle-partie et, sous Windows, un dossier de données neuf.)
func _couper_ce_qui_ecrit() -> void:
	var sauvegarde := root.get_node_or_null("Sauvegarde")
	if sauvegarde != null:
		sauvegarde.set("_automatique", false)  # comme --nouvelle-partie : ouvrir la carte ne lit ni n'écrit la partie
		sauvegarde.set("actif", false)
		sauvegarde.set("chemin_carnet", "")
	var sons := root.get_node_or_null("Sons")
	if sons != null:
		sons.set("chemin_reglages", "")
	for c: Array in [["res://scripts/reglages_image.gd", "chemin_reglages"], ["res://scripts/petites_fenetres.gd", "fichier"],
			["res://scripts/accueil.gd", "chemin_choix"], ["res://scripts/terminal_test.gd", "fichier_chat"]]:
		if ResourceLoader.exists(c[0]):
			var s: Script = load(c[0])
			s.set(c[1], "")
	if ResourceLoader.exists("res://scripts/horloge_du_monde.gd"):
		var horloge: Script = load("res://scripts/horloge_du_monde.gd")
		horloge.set("imposee", -1)  # arrêtée : aucun événement ne vient pendant la mesure


func _sans_limite() -> void:
	if DisplayServer.get_name() != "headless" and DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if Engine.max_fps != 0:
		Engine.max_fps = 0
	if OS.low_processor_usage_mode:
		OS.low_processor_usage_mode = false


func _preparer_la_carte() -> void:
	var carte := current_scene
	_joueur = carte.get_node_or_null("Player")
	var joueur_global := root.get_node_or_null("Joueur")
	var personnage: Variant = joueur_global.get("personnage") if joueur_global != null else null
	if personnage is Object:
		personnage.set("immortel", true)
	var jeu_cam := root.get_camera_3d()
	_cam_jeu = jeu_cam
	_cam = Camera3D.new()
	_cam.name = "CameraDuBanc"
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if jeu_cam != null:
		_cam.fov = jeu_cam.fov
		_cam.far = jeu_cam.far
		_cam.near = jeu_cam.near
		_cam.attributes = jeu_cam.attributes
		_cam.environment = jeu_cam.environment
		_cam.cull_mask = jeu_cam.cull_mask
	carte.add_child(_cam)
	_cam.make_current()
	_figer()


## Rien ne bouge d'un passage à l'autre : ni vagues, ni ennemis, ni événements.
func _figer() -> void:
	var carte := current_scene
	for nom: String in ["Vagues", "HorlogeDuMonde"]:
		var n := carte.get_node_or_null(nom)
		if n != null:
			n.process_mode = Node.PROCESS_MODE_DISABLED
	if _figer_ennemis:
		for e in get_nodes_in_group("ennemis"):
			e.process_mode = Node.PROCESS_MODE_DISABLED
	if _cam_du_banc and not _cam.current:
		_cam.make_current()
	_sans_limite()


## [objet, propriété, valeur éteinte] -> [objet, propriété, valeur d'avant]
func _eteindre(cibles: Array) -> Array:
	var avant := []
	for c: Array in cibles:
		if is_instance_valid(c[0]):
			avant.append([c[0], c[1], c[0].get(c[1])])
			c[0].set(c[1], c[2])
	_eteint = cibles
	return avant


func _rallumer(avant: Array) -> void:
	_eteint = []
	avant.reverse()
	for c: Array in avant:
		if is_instance_valid(c[0]):
			c[0].set(c[1], c[2])


## Ce qui se rallume tout seul (les lampes à ombre, le pays qui se montre) est réteint.
func _reaffirmer() -> void:
	for c: Array in _eteint:
		if is_instance_valid(c[0]) and c[0].get(c[1]) != c[2]:
			c[0].set(c[1], c[2])
	if _cam_du_banc and _cam != null and not _cam.current:
		_cam.make_current()


# ---------------------------------------------------------------------------
# Les choses : chacune rend la liste de ce qu'il faut changer pour l'enlever
# ---------------------------------------------------------------------------

func _choses() -> Array:
	return [
		{"id": "ombres_soleil", "nom": "ombres du soleil", "collecte": _ombres_soleil, "absent": "aucun soleil à ombre"},
		{"id": "ombres_lampes", "nom": "ombres des lampes", "collecte": _ombres_lampes, "absent": "aucune lampe à ombre"},
		{"id": "muraille", "nom": "muraille", "collecte": _par_chemins.bind(["Essais/Muraille"], ["res://scripts/muraille.gd"])},
		{"id": "phare", "nom": "phare", "collecte": _phare},
		{"id": "eglise", "nom": "église noire", "collecte": _par_chemins.bind(["EgliseNoire"], ["res://scripts/lieux/eglise/eglise.gd"])},
		{"id": "terres_du_nord", "nom": "terres du Nord", "collecte": _par_chemins.bind(["PaysDuNord"], ["res://scripts/monde/pays_voisin.gd"])},
		{"id": "chateau", "nom": "château et sa cour", "collecte": _par_chemins.bind(["Chateau", "CourChateauNord"], [])},
		{"id": "arbres", "nom": "arbres (et rochers de la lande)", "collecte": _arbres},
		{"id": "herbe", "nom": "herbe", "collecte": _herbe},
		{"id": "brume_effets", "nom": "brume et effets", "collecte": _brume_effets},
		{"id": "personnages", "nom": "personnages", "collecte": _personnages},
		{"id": "interface", "nom": "interface", "collecte": _interface},
	]


## Banc 2 : les réglages de l'image, un par un, au départ et à l'église. L'image à moitié de sa
## définition en dernier, pour comprendre seulement (on ne baissera pas celle du joueur).
func _choses_2() -> Array:
	return [
		{"id": "msaa", "nom": "anticrénelage MSAA", "sans_dessin": true, "collecte": _lissage.bind("msaa_3d", Viewport.MSAA_DISABLED), "absent": "MSAA déjà éteint"},
		{"id": "fxaa", "nom": "anticrénelage FXAA", "sans_dessin": true, "collecte": _lissage.bind("screen_space_aa", Viewport.SCREEN_SPACE_AA_DISABLED), "absent": "FXAA déjà éteint"},
		{"id": "ciel", "nom": "ciel (une couleur à la place)", "sans_dessin": true, "collecte": _ciel, "absent": "pas de ciel dessiné"},
		{"id": "sol_uni", "nom": "matière du sol et des chemins (unie à la place)", "sans_dessin": true, "collecte": _sol_matiere.bind(true)},
		{"id": "brume", "nom": "brume (volumes et nappes)", "collecte": _brume},
		{"id": "lueur", "nom": "lueur de l'image (glow)", "sans_dessin": true, "collecte": _environnement.bind("glow_enabled", false), "absent": "lueur déjà éteinte"},
		{"id": "lueurs_posees", "nom": "lueurs posées dans le décor", "collecte": _lueurs_posees, "absent": "aucune lueur posée"},
		{"id": "brouillard", "nom": "brouillard de l'environnement", "sans_dessin": true, "collecte": _environnement.bind("fog_enabled", false), "absent": "brouillard déjà éteint"},
		{"id": "couleurs", "nom": "corrections de couleur", "sans_dessin": true, "collecte": _environnement.bind("adjustment_enabled", false), "absent": "corrections déjà éteintes"},
		{"id": "tonemap", "nom": "courbe de tons (linéaire à la place)", "sans_dessin": true, "collecte": _environnement.bind("tonemap_mode", Environment.TONE_MAPPER_LINEAR), "absent": "déjà linéaire"},
		{"id": "reflets_ciel", "nom": "reflets du ciel sur les matières", "sans_dessin": true, "collecte": _environnement.bind("reflected_light_source", Environment.REFLECTION_SOURCE_DISABLED), "absent": "déjà sans reflets"},
		{"id": "ambiante_ciel", "nom": "lumière ambiante prise au ciel (une couleur à la place)", "sans_dessin": true, "collecte": _ambiante, "absent": "l'ambiante ne vient pas du ciel"},
		{"id": "filtre_ombres", "nom": "filtre des ombres (ombres dures à la place)", "sans_dessin": true, "collecte": _filtre_ombres, "absent": "ombres déjà dures"},
		{"id": "eau", "nom": "eau", "collecte": _eau, "absent": "aucune eau trouvée"},
		{"id": "echelle_05", "nom": "image à 50 % de sa définition (pour comprendre seulement)", "sans_dessin": true, "collecte": _echelle.bind(0.5)},
	]


func _brume() -> Array:
	var motif := RegEx.create_from_string("(?i)(brume|brouillard|nuee|nuée|fog|mist)")
	var noeuds := _tous("FogVolume")
	noeuds.append_array(_tous("Node3D").filter(func(n) -> bool: return n.is_visible_in_tree() and motif.search(n.name) != null))
	var r := []
	for n: Node in _au_plus_haut(noeuds):
		r.append([n, "visible", false])
	r.append_array(_environnement("volumetric_fog_enabled", false))
	return r


func _lueurs_posees() -> Array:
	var motif := RegEx.create_from_string("(?i)^(lueur|halo|glow)")
	var noeuds := _tous("Node3D").filter(func(n) -> bool: return n.is_visible_in_tree() and motif.search(n.name) != null)
	var r := []
	for n: Node in _au_plus_haut(noeuds):
		r.append([n, "visible", false])
	return r


func _ambiante() -> Array:
	var r := []
	for env: Environment in _environnements():
		if env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY or (env.ambient_light_source == Environment.AMBIENT_SOURCE_BG and env.background_mode == Environment.BG_SKY):
			r.append([env, "ambient_light_source", Environment.AMBIENT_SOURCE_COLOR])
	return r


## Le filtre des ombres n'est pas une propriété d'un nœud : un petit objet le porte.
class FiltreOmbres:
	extends RefCounted
	var directionnel := 0
	var positionnel := 0
	var qualite := -1:
		set(v):
			qualite = v
			RenderingServer.directional_soft_shadow_filter_set_quality(directionnel if v < 0 else v)
			RenderingServer.positional_soft_shadow_filter_set_quality(positionnel if v < 0 else v)


var _filtre: FiltreOmbres


## Ce que vaut le filtre maintenant : celui des réglages, ou celui que l'ambiance a posé.
func _filtre_ombres() -> Array:
	if _filtre == null:
		_filtre = FiltreOmbres.new()
		_filtre.directionnel = int(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality"))
		_filtre.positionnel = int(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality"))
		var ambiance := current_scene.get_node_or_null("Essais/Ambiance")
		if ambiance != null and ambiance.get("reglages") is Dictionary and ambiance.get("_ombres_avant") is Dictionary \
				and not (ambiance.get("_ombres_avant") as Dictionary).is_empty():
			var reglages: Dictionary = ambiance.get("reglages")
			var r: Dictionary = (ambiance.get("_ombres_avant") as Dictionary).duplicate()
			var choisi: String = str(ambiance.get_script().get("ombres_choisies")) if ambiance.get_script() != null else ""
			var loin: Dictionary = reglages.get("ombres_au_loin", {})
			var id: String = choisi if choisi != "" else str(loin.get("depart", ""))
			for choix: Dictionary in loin.get("choix", []):
				if choix.get("id", "") == id:
					r.merge(choix, true)
			_filtre.directionnel = int(r.get("douceur", _filtre.directionnel))
		_noter("filtre_ombres", {"directionnel": _filtre.directionnel, "positionnel": _filtre.positionnel})
	if _filtre.directionnel == RenderingServer.SHADOW_QUALITY_HARD and _filtre.positionnel == RenderingServer.SHADOW_QUALITY_HARD:
		return []
	return [[_filtre, "qualite", RenderingServer.SHADOW_QUALITY_HARD]]


func _echelle(part: float) -> Array:
	return [[root, "scaling_3d_scale", root.scaling_3d_scale * part]]


func _lissage(propriete: String, eteint: int) -> Array:
	return [[root, propriete, eteint]] if int(root.get(propriete)) != eteint else []


func _environnements() -> Array:
	var r := []
	for we: WorldEnvironment in _tous("WorldEnvironment"):
		if we.environment != null and not we.environment in r:
			r.append(we.environment)
	if _cam.environment != null and not _cam.environment in r:
		r.append(_cam.environment)
	return r


func _environnement(propriete: String, eteint: Variant) -> Array:
	var r := []
	for env: Environment in _environnements():
		if env.get(propriete) != eteint:
			r.append([env, propriete, eteint])
	return r


func _ciel() -> Array:
	var r := []
	for env: Environment in _environnements():
		if env.background_mode == Environment.BG_SKY:
			r.append([env, "background_color", Color(0.25, 0.3, 0.4)])
			r.append([env, "background_mode", Environment.BG_COLOR])
	return r


func _lampes() -> Array:
	var r := []
	for l: Light3D in _tous("OmniLight3D") + _tous("SpotLight3D"):
		if l.visible:
			r.append([l, "visible", false])
	return r


func _matiere_unie() -> StandardMaterial3D:
	if _uni == null:
		_uni = StandardMaterial3D.new()
		_uni.albedo_color = Color(0.5, 0.5, 0.5)
		_uni.roughness = 1.0
	return _uni


## Toutes les géométries visibles, sauf le héros et ce qui est sous lui.
func _geometries() -> Array:
	return _tous("GeometryInstance3D").filter(func(g) -> bool:
		return g.is_visible_in_tree() and not (is_instance_valid(_joueur) and _joueur.is_ancestor_of(g)))


func _matieres_unies() -> Array:
	var r := []
	var uni := _matiere_unie()
	for g: GeometryInstance3D in _geometries():
		if g is MeshInstance3D or g is MultiMeshInstance3D or g is CSGShape3D:
			r.append([g, "material_override", uni])
	return r


## Les chemins des shaders d'une géométrie (matière posée dessus, par surface, ou du maillage).
func _shaders_de(g: GeometryInstance3D) -> Array:
	var matieres := [g.material_override]
	var maillage: Mesh = null
	if g is MeshInstance3D:
		maillage = (g as MeshInstance3D).mesh
		for i in (g as MeshInstance3D).get_surface_override_material_count():
			matieres.append((g as MeshInstance3D).get_surface_override_material(i))
	elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
		maillage = (g as MultiMeshInstance3D).multimesh.mesh
	if maillage != null:
		for i in maillage.get_surface_count():
			matieres.append(maillage.surface_get_material(i))
	var r := []
	for m in matieres:
		if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
			r.append((m as ShaderMaterial).shader.resource_path)
	return r


var _motif_herbe := RegEx.create_from_string("(?i)(herbe|grass)")


func _sous_herbe(n: Node) -> bool:
	while n != null and n != current_scene:
		if _motif_herbe.search(n.name) != null:
			return true
		n = n.get_parent()
	return false


## Le sol : le terrain de la carte, et ce qui est peint avec une matière de sol (lande, chemins).
func _sol_matiere(unie: bool) -> Array:
	var terrain := current_scene.get_node_or_null("Terrain")
	var r := []
	for g: GeometryInstance3D in _geometries():
		if _sous_herbe(g):
			continue
		var du_terrain := terrain != null and terrain.is_ancestor_of(g)
		var peint := _shaders_de(g).any(func(c: String) -> bool: return c in SHADERS_SOL)
		if du_terrain or peint:
			r.append([g, "material_override", _matiere_unie()] if unie else [g, "visible", false])
	return r


func _eau() -> Array:
	var motif := RegEx.create_from_string("(?i)^(eau|lac|water|mer|ocean|riviere|rivière)")
	var r := []
	for g: GeometryInstance3D in _geometries():
		if motif.search(g.name) != null or _shaders_de(g).any(func(c: String) -> bool: return c in SHADERS_EAU):
			r.append([g, "visible", false])
	return r


## Tout ce qui est en 3D, caché (les scripts tournent encore) : il reste le ciel, l'environnement et l'interface.
func _tout_sauf_le_ciel() -> Array:
	var r := []
	for n in current_scene.get_children():
		if n is Node3D and n != _cam and n.visible and not (n is DirectionalLight3D):
			r.append([n, "visible", false])
	return r


func _cacher(n: Node) -> Array:
	var r := []
	if n is Node3D or n is CanvasItem:
		r.append([n, "visible", false])
	r.append([n, "process_mode", Node.PROCESS_MODE_DISABLED])
	return r


func _tous(classe: String) -> Array:
	return current_scene.find_children("*", classe, true, false)


func _visibles(classe: String) -> Array:
	return _tous(classe).filter(func(n) -> bool: return n.is_visible_in_tree())


## Garde seulement le plus haut de chaque branche, et jamais le héros ni la caméra du banc.
func _au_plus_haut(noeuds: Array) -> Array:
	var r := []
	for n: Node in noeuds:
		if n == _joueur or n == _cam or (is_instance_valid(_joueur) and (_joueur.is_ancestor_of(n) or n.is_ancestor_of(_joueur))):
			continue
		if n.is_ancestor_of(_cam):
			continue
		var dessous := false
		for m: Node in noeuds:
			if m != n and m.is_ancestor_of(n):
				dessous = true
				break
		if not dessous and not n in r:
			r.append(n)
	return r


func _par_script(chemins: Array) -> Array:
	var r := []
	if chemins.is_empty():
		return r
	for n: Node in current_scene.find_children("*", "Node", true, false):
		var s: Script = n.get_script()
		if s != null and s.resource_path in chemins:
			r.append(n)
	return r


func _par_chemins(noms: Array, scripts: Array) -> Array:
	var noeuds := _par_script(scripts)
	for nom: String in noms:
		var n := current_scene.get_node_or_null(nom)
		if n == null and not "/" in nom:
			n = current_scene.find_child(nom, true, false)
		if n != null:
			noeuds.append(n)
	var r := []
	for n: Node in _au_plus_haut(noeuds):
		r.append_array(_cacher(n))
	return r


func _ombres_soleil() -> Array:
	var r := []
	for l: DirectionalLight3D in _visibles("DirectionalLight3D"):
		if l.shadow_enabled:
			r.append([l, "shadow_enabled", false])
	return r


func _ombres_lampes() -> Array:
	var r := []
	var une := false
	for l: Light3D in _tous("OmniLight3D") + _tous("SpotLight3D"):
		r.append([l, "shadow_enabled", false])
		une = une or (l.shadow_enabled and l.is_visible_in_tree())
	return r if une else []


func _phare() -> Array:
	var noeuds := get_nodes_in_group(&"histoire_phare")
	var n := current_scene.find_child("Phare", true, false)
	if n != null:
		noeuds.append(n)
	var r := []
	for m: Node in _au_plus_haut(noeuds):
		r.append_array(_cacher(m))
	return r


func _arbres() -> Array:
	var noeuds := []
	for nom: String in ["Essais/Nature", "ForestFar", "DecorsForest"]:
		var n := current_scene.get_node_or_null(nom)
		if n != null:
			noeuds.append(n)
	var motif := RegEx.create_from_string("(?i)(arbre|tree|sapin|forest|foret|forêt)")
	for n: Node in _tous("GeometryInstance3D"):
		if motif.search(n.name) != null:
			noeuds.append(n)
	var r := []
	for n: Node in _au_plus_haut(noeuds):
		r.append_array(_cacher(n))
	return r


func _herbe() -> Array:
	var motif := RegEx.create_from_string("(?i)(herbe|grass)")
	var noeuds := _tous("Node3D").filter(func(n: Node) -> bool: return motif.search(n.name) != null)
	var r := []
	for n: Node in _au_plus_haut(noeuds):
		r.append([n, "visible", false])
	return r


func _brume_effets() -> Array:
	var motif := RegEx.create_from_string("(?i)(brume|brouillard|fumee|fumée|nuee|nuée|fog|mist)")
	var noeuds := _tous("GPUParticles3D") + _tous("CPUParticles3D") + _tous("FogVolume")
	noeuds.append_array(_tous("Node3D").filter(func(n: Node) -> bool: return motif.search(n.name) != null))
	var r := []
	for n: Node in _au_plus_haut(noeuds):
		r.append([n, "visible", false])
	for we: WorldEnvironment in _tous("WorldEnvironment"):
		var env := we.environment
		if env != null:
			for p: String in ["fog_enabled", "volumetric_fog_enabled", "glow_enabled"]:
				if env.get(p):
					r.append([env, p, false])
	if _cam.environment != null:
		for p: String in ["fog_enabled", "volumetric_fog_enabled", "glow_enabled"]:
			if _cam.environment.get(p):
				r.append([_cam.environment, p, false])
	return r


func _personnages() -> Array:
	var noeuds := []
	for g: StringName in [&"pnj", &"pnj_amicaux", &"ennemis"]:
		for n in get_nodes_in_group(g):
			if current_scene.is_ancestor_of(n):
				noeuds.append(n)
	noeuds.append_array(_tous("CharacterBody3D"))
	var r := []
	for n: Node in _au_plus_haut(noeuds):
		r.append_array(_cacher(n))
	return r


func _interface() -> Array:
	var r := []
	for c: CanvasLayer in _tous("CanvasLayer"):
		if c.visible:
			r.append([c, "visible", false])
	for c: Control in _tous("Control"):
		if c.get_parent() is Node3D or c.get_parent() == current_scene:
			if c.visible:
				r.append([c, "visible", false])
	for v: SubViewport in _tous("SubViewport"):
		if v.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			r.append([v, "render_target_update_mode", SubViewport.UPDATE_DISABLED])
	return r


# ---------------------------------------------------------------------------
# Écrire
# ---------------------------------------------------------------------------

func _noter(quoi: String, valeurs: Dictionary) -> void:
	valeurs["quoi"] = quoi
	valeurs["t_s"] = snappedf(_secondes_du_lancement(), 0.01)
	var ligne := JSON.stringify(valeurs)
	if _brut != null:
		_brut.store_line(ligne)
		_brut.flush()
	print("BANC %s" % ligne.left(400))
	var debug := root.get_node_or_null("Debug")
	if debug != null and debug.has_method("noter"):
		debug.noter("banc", "%s %s" % [quoi, ligne.left(300)])


func _taille() -> Vector2i:
	return root.size


func _ecrire_entete(ouverture_s: float) -> void:
	_entete = [
		"Banc d'image de la carte d'essai (banc %d)" % VERSION_BANC,
		"Version mesurée : %s" % _version,
		"Date : %s" % Time.get_datetime_string_from_system(false, true),
		"Carte graphique : %s (%s), %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor(),
			RenderingServer.get_video_adapter_api_version()],
		"Rendu : %s, pilote %s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name()],
		"Fenêtre : %d x %d (3D à %d %%), vsync %s, images par seconde %s" % [_taille().x, _taille().y, roundi(root.scaling_3d_scale * 100.0),
			"coupée" if DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED else "ALLUMÉE", "sans limite" if Engine.max_fps == 0 else str(Engine.max_fps)],
		"Ouverture de la carte : %.1f s ; données du jeu : %s" % [ouverture_s, OS.get_user_data_dir()],
		"Lissage : MSAA %s, FXAA %s, TAA %s ; échelle 3D %.2f (mode %d)" % [["éteint", "x2", "x4", "x8"][clampi(root.msaa_3d, 0, 3)],
			"allumé" if root.screen_space_aa != Viewport.SCREEN_SPACE_AA_DISABLED else "éteint", "allumé" if root.use_taa else "éteint",
			root.scaling_3d_scale, root.scaling_3d_mode],
		"Banc %d : %s" % [_banc, "la course et le combat" if _banc == 3 else "chaque chose éteinte une fois" if _repetitions == 1 else "chaque chose éteinte %d fois en alternant avec allumé" % _repetitions],
	]
	_noter("entete", {"lignes": _entete})


func _ms(x: float) -> String:
	return "%s%.2f ms" % ["-" if x >= 0.0 else "+", absf(x)]


func _ecrire_lisible() -> void:
	var t: Array[String] = []
	t.append_array(_entete)
	t.append("Charge de Windows hors du jeu : avant le jeu %s ; carte ouverte %s ; la plus haute pendant les mesures %s ; %d mesure(s) dérangée(s) (plus de %d %%), %d refaite(s)" % [
		_charge_depart, _charge_ouverte, "%.0f %%" % _charge_max if _charge_max >= 0.0 else "non lue", _derangees, int(CHARGE_DERANGE), _refaites])
	if not _gpu_vu:
		t.append("ATTENTION : la carte graphique ne donne aucun temps dans ce rendu (0 ms partout) ; seul le temps d'image total compte.")
	t.append("Temps : « image » = temps total d'une image (ce qui compte pour le joueur), « processeur » = préparation du dessin,")
	t.append("« carte » = carte graphique. Médianes. « - » : on gagne en l'enlevant. Une ligne marquée DOUTEUSE ne vaut rien.")
	t.append("")
	var ou_resume := t.size()
	var tous := []
	for p: String in _resultats:
		var r: Dictionary = _resultats[p]
		if not r.has("base"):
			continue
		var b: Dictionary = r["base"]
		t.append("== %s : image %.2f ms (pire %.2f), processeur %.2f ms, carte %.2f ms (pire %.2f) ; %d appels, %d triangles" % [
			r["nom"], b["image"]["mediane"], b["image"]["pire"], b["dessin"]["mediane"], b["carte"]["mediane"], b["carte"]["pire"],
			b["appels"], b["triangles"]])
		t.append("   une image, à l'horloge (médianes) : scripts %.2f ms, envoi du dessin %.2f ms, reste (physique, attente de la carte, échange) %.2f ms ; pire de la seconde selon le moteur : scripts %.2f ms, physique %.2f ms" % [
			b["scripts"]["mediane"], b["envoi"]["mediane"], b["reste"]["mediane"], b["scripts_pire_s_ms"], b["physique_pire_s_ms"]])
		var ids: Array = r["choses"].keys()
		ids.sort_custom(func(a: String, c: String) -> bool:
			return _gain(r["choses"][a]) > _gain(r["choses"][c]))
		for c: String in ids:
			var l: Dictionary = r["choses"][c]
			if l.has("saute"):
				t.append("   %s : pas mesuré, %s" % [l["nom"], l["saute"]])
				continue
			var ligne := "   on enlève %s : %s (carte), %s (processeur), %s par image (pire image %.2f ms) ; appels %+d, triangles %+d, ombres %+d" % [
				l["nom"], _ms(l["gain_carte"]), _ms(l["gain_dessin"]), _ms(l["gain_image"]), l["eteint"]["image"]["pire"],
				-l["gain_appels"], -l["gain_triangles"], -l["gain_appels_ombres"]]
			if l.get("ecart_carte", -1.0) >= 0.0:
				ligne += " ; écart entre les deux passages : carte %.2f ms, image %.2f ms" % [l["ecart_carte"], l["ecart_image"]]
				if absf(l["gain_carte"]) <= l["ecart_carte"] and absf(l["gain_image"]) <= l["ecart_image"]:
					ligne += "  PAS DE CONCLUSION (gain sous l'écart)"
			var derange := (l.get("eteints", []) as Array).any(func(x) -> bool: return x.get("derangee", false)) \
					or (l.get("allumes", []) as Array).any(func(x) -> bool: return x.get("derangee", false))
			if derange:
				ligne += "  DÉRANGÉE (un autre programme prenait le processeur)"
			if l["valable"] != "":
				ligne += "  DOUTEUSE, rallumé : " + l["valable"]
			if not l["eteint_vraiment"]:
				ligne += "  RIEN N'A CHANGÉ AU DESSIN"
			t.append(ligne)
			tous.append([_gain(l), "%s, %s : %s par image, %s (carte)%s" % [r["nom"], l["nom"], _ms(l["gain_image"]), _ms(l["gain_carte"]),
				"  DOUTEUSE" if l["valable"] != "" else ""]])
		var demi: Dictionary = r["choses"].get("echelle_05", {})
		if demi.has("gain_carte") and b["carte"]["mediane"] > 0.0:
			var part: float = demi["gain_carte"] / (b["carte"]["mediane"] * 0.75)
			t.append("   points à peindre : à 50 %% (un quart des points), la carte gagne %.2f ms sur %.2f ; si tout suivait le nombre de points, elle gagnerait %.2f : environ %d %% du temps de la carte suit le nombre de points." % [
				demi["gain_carte"], b["carte"]["mediane"], b["carte"]["mediane"] * 0.75, roundi(clampf(part, -1.0, 2.0) * 100.0)])
		if r.has("fin"):
			var f: Dictionary = r["fin"]
			var ecart: float = f["image"]["mediane"] - b["image"]["mediane"]
			t.append("   tout rallumé à la fin : image %.2f ms (%s), carte %.2f ms, %d appels%s" % [f["image"]["mediane"],
				"%+.2f ms" % ecart, f["carte"]["mediane"], f["appels"],
				"  DÉRIVE : les mesures de cet endroit sont douteuses" if absf(ecart) > maxf(b["image"]["mediane"] * ECART_PART, ECART_MIN_MS) else ""])
		t.append("")
	tous.sort_custom(func(a: Array, c: Array) -> bool: return a[0] > c[0])
	var tete: Array[String] = ["-- Du plus gros gain au plus petit, tous endroits --"]
	for x: Array in tous:
		tete.append("   " + x[1])
	tete.append("")
	if _resultats.has("banc3"):
		_lisible_3(t)
	var ou := mini(ou_resume, t.size())
	for i in tete.size():
		t.insert(ou + i, tete[i])
	if not _remarques.is_empty():
		t.append("-- Remarques --")
		t.append_array(_remarques)
	var f := FileAccess.open(_fichier_lisible, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(t) + "\n")
		f.close()


func _gain(l: Dictionary) -> float:
	return maxf(l.get("gain_image", -INF), l.get("gain_carte", -INF))


func _inventaire() -> void:
	var carte := current_scene
	var haut := {}
	for parent: Node in [carte, carte.get_node_or_null("Essais")]:
		if parent == null:
			continue
		for n in parent.get_children():
			haut[str(carte.get_path_to(n))] = {
				"geometries": n.find_children("*", "GeometryInstance3D", true, false).size(),
				"lumieres": n.find_children("*", "Light3D", true, false).size(),
				"particules": n.find_children("*", "GPUParticles3D", true, false).size() + n.find_children("*", "CPUParticles3D", true, false).size(),
				"position": n.global_position if n is Node3D else null,
			}
	var lampes_ombre := (_tous("OmniLight3D") + _tous("SpotLight3D")).filter(func(l: Light3D) -> bool: return l.shadow_enabled).size()
	var choses := {}
	for c: Dictionary in _choses():
		choses[c["id"]] = c["collecte"].call().size()
	_noter("inventaire", {"haut": haut, "noeuds": Performance.get_monitor(Performance.OBJECT_NODE_COUNT), "lampes_a_ombre": lampes_ombre,
		"choses": choses, "ennemis": get_nodes_in_group("ennemis").size(),
		"phare": _position_de(carte.find_child("Phare", true, false)), "eglise": _position_de(carte.find_child("EgliseNoire", true, false)),
		"pays": _position_de(carte.find_child("PaysDuNord", true, false)), "depart": _position_de(_joueur)})


func _sol(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 80.0, p.z), Vector3(p.x, -40.0, p.z))
	q.collision_mask = 1
	if is_instance_valid(_joueur) and _joueur is CollisionObject3D:
		q.exclude = [(_joueur as CollisionObject3D).get_rid()]
	var h: Dictionary = (current_scene as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
	return h["position"] if h else Vector3(p.x, 0.0, p.z)


func _position_de(n) -> Variant:
	return n.global_position if n is Node3D else null


func _fichiers_user() -> Array:
	var r := []
	var pile := ["user://"]
	while not pile.is_empty() and r.size() < 2000:
		var d: String = pile.pop_back()
		for f in DirAccess.get_files_at(d):
			r.append(d.path_join(f))
		for s in DirAccess.get_directories_at(d):
			pile.append(d.path_join(s))
	return r


func _finir(pourquoi: String) -> void:
	if _fini:
		return
	_fini = true
	if not _eteint.is_empty():
		_eteint = []
	var nouveaux := _fichiers_user().filter(func(f: String) -> bool: return not f in _fichiers_avant)
	var suspects := nouveaux.filter(func(f: String) -> bool:
		var nom := f.get_file()
		return nom.begins_with("sauvegarde") or nom.ends_with(".cfg") or nom.begins_with("petites_fenetres"))
	_remarques.append("Fin : %s, %d s après le lancement, dont %d s de mesure après la carte ouverte." % [pourquoi,
		int(_secondes_du_lancement()), int(_secondes()) if _ouverte_us > 0 else 0])
	_remarques.append("Fichiers nouveaux dans les données du jeu : %d (journaux compris) ; sauvegarde ou réglage écrit : %s" % [
		nouveaux.size(), ", ".join(suspects) if not suspects.is_empty() else "aucun"])
	_noter("fin", {"pourquoi": pourquoi, "nouveaux": nouveaux, "sauvegarde_ou_reglage": suspects, "gpu_mesure": _gpu_vu})
	_ecrire_lisible()
	print("BANC résultat : %s" % ProjectSettings.globalize_path(_fichier_lisible))
	if _brut != null:
		_brut.close()
		_brut = null
	quit(0)
