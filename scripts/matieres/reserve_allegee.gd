extends RefCounted
## =============================================================================
## reserve_allegee.gd — Godot ne fabrique plus les versions d'une matière dont personne ne se sert
## =============================================================================
## À la naissance d'une matière, Godot 4.8 fabrique d'office quatre versions « par défaut » (shader_gles3.cpp,
## « _initialize_version »), que le jeu ne dessine jamais, puis celles qu'il lui faut : plus de la moitié de l'attente pour
## rien. Mais s'il trouve la matière dans sa réserve sur le disque (user://shader_cache), il prend ce qu'il y a et ne
## fabrique ensuite que ce qui manque. On lui pose donc d'avance, pour chaque matière du jeu, une fiche de réserve vide, à son
## format : « GLSC », 3, le nombre de genres, et zéro version pour chacun.
##
## Le nom d'une fiche est l'empreinte du texte de la matière : la liste (data/matieres_empreintes.json) est relevée sur un
## vrai écran par outils/fluidite/relever_empreintes.gd. Un nom absent ou changé ne casse rien : Godot fait alors comme avant.
## Fait maison : Godot 4.8 n'a aucun réglage pour éviter ces versions (projet, « rendering/shader_compiler/shader_cache »).
##
## PRUDENCE, on écrit chez Godot :
##   - une fiche déjà là, pleine ou vide, n'est jamais remplacée ;
##   - elle s'éteint dans data/matieres.json, « fiches_vides » ;
##   - elle s'éteint seule, avec une ligne au journal, si Godot n'est pas celui du relevé, si une de ses propres fiches n'a pas
##     l'en-tête attendu, ou si le dernier jeu lancé avec des fiches neuves n'a pas ouvert sa carte jusqu'au bout. Dans ce
##     dernier cas, nos fiches encore vides (ces octets-là et rien d'autre) sont retirées : Godot repart comme avant.

const LISTE := "res://scripts/bdd/data/matieres_empreintes.json"
const REGLAGES := "res://scripts/bdd/data/matieres.json"
const ENTETE := "GLSC"
const FORMAT := 3
const GENRES := 4  # couleur, couleur en nombre, profondeur, profondeur en nombre

## Un test met les siens.
static var dossier := "user://shader_cache/SceneShaderGLES3"
static var chemin_suivi := "user://fiches_vides.cfg"
static var chemin_liste := LISTE
static var _tache := -1
static var _etat := {}


## À l'accueil, une fois par lancement, dans un autre fil : écrire des centaines de petits fichiers arrêterait l'image.
static func alleger() -> void:
	if _tache < 0 and _etat.is_empty():
		_tache = WorkerThreadPool.add_task(func() -> void: _etat = faire(Engine.get_version_info()["string"]), false, "fiches vides des matières")


## Le travail, sans rien attendre. Renvoie {"refus"} ou {"la", "posees", "ms"}.
static func faire(godot: String) -> Dictionary:
	var debut := Time.get_ticks_msec()
	var reglages = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
	if not reglages is Dictionary or not reglages.get("fiches_vides", false):
		return {"refus": "éteintes dans matieres.json"}
	var suivi := ConfigFile.new()
	suivi.load(chemin_suivi)  # absent : jamais posées
	if suivi.get_value("fiches", "eteintes", "") == godot:
		return {"refus": "éteintes sur ce PC depuis un lancement qui n'a pas abouti"}
	if suivi.get_value("fiches", "en_cours", false):
		suivi.set_value("fiches", "eteintes", godot)
		suivi.set_value("fiches", "en_cours", false)
		suivi.save(chemin_suivi)
		return {"refus": "le dernier lancement avec des fiches neuves n'a pas ouvert sa carte : %d fiches vides retirées, éteintes sur ce PC" % retirer()}
	var liste = JSON.parse_string(FileAccess.get_file_as_string(chemin_liste)) if FileAccess.file_exists(chemin_liste) else null
	if not liste is Dictionary or liste.get("godot", "") != godot:
		return {"refus": "relevé fait pour %s, ici %s" % [liste.get("godot", "?") if liste is Dictionary else "rien", godot]}
	var doute := _format_inattendu()
	if doute != "":
		return {"refus": doute}
	var etat := poser(liste["empreintes"])
	if etat["posees"] > 0:
		suivi.set_value("fiches", "en_cours", true)
		suivi.save(chemin_suivi)
	etat["ms"] = Time.get_ticks_msec() - debut
	return etat


## Avant la première matière d'une carte ou d'un menu. Faux : pas encore fini.
static func prete() -> bool:
	return _tache < 0 or WorkerThreadPool.is_task_completed(_tache)


static func attendre(journal: Node) -> void:
	if _tache < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_tache)
	_tache = -1
	journal.noter("matieres", "fiches vides : non, " + _etat["refus"] if _etat.has("refus") else
		"fiches vides : %d posées, %d matières avaient déjà la leur, %d ms dans un autre fil" % [_etat["posees"], _etat["la"], _etat["ms"]])


## La carte est ouverte, dessinée et rendue au joueur : les fiches de ce lancement sont bonnes.
static func tout_va_bien(journal: Node) -> void:
	var suivi := ConfigFile.new()
	if suivi.load(chemin_suivi) == OK and suivi.get_value("fiches", "en_cours", false):
		suivi.set_value("fiches", "en_cours", false)
		suivi.save(chemin_suivi)
		journal.noter("matieres", "fiches vides : la carte s'est ouverte avec elles, on les garde")


# Une fiche écrite par Godot lui-même sur ce PC a-t-elle bien l'en-tête qu'on imite ? "" si oui, ou s'il n'y en a pas encore.
static func _format_inattendu() -> String:
	var attendu := fiche_vide().slice(0, 12)
	for base in DirAccess.get_directories_at(dossier):
		for nom in DirAccess.get_files_at(dossier.path_join(base)):
			var f := FileAccess.open(dossier.path_join(base).path_join(nom), FileAccess.READ)
			if f != null and f.get_length() > attendu.size() * 3:
				return "" if f.get_buffer(attendu.size()) == attendu else "la réserve de ce Godot n'a pas le format attendu"
	return ""


## {"la" : celles qui ont déjà leur fiche, pleine ou vide, "posees" : les nouvelles}.
static func poser(empreintes: Array) -> Dictionary:
	var etat := {"la": 0, "posees": 0}
	var vide := fiche_vide()
	for base in DirAccess.get_directories_at(dossier):  # une par carte graphique, pilote et réglage de Godot
		var la := {}
		for nom in DirAccess.get_files_at(dossier.path_join(base)):
			la[nom] = true
		for empreinte: String in empreintes:
			if la.has(empreinte + ".cache"):
				etat["la"] += 1
				continue
			var f := FileAccess.open(dossier.path_join(base).path_join(empreinte + ".cache"), FileAccess.WRITE)
			if f != null:
				f.store_buffer(vide)
				etat["posees"] += 1
	return etat


## Retire nos fiches encore vides, et elles seules. Renvoie leur nombre.
static func retirer() -> int:
	var retirees := 0
	var vide := fiche_vide()
	for base in DirAccess.get_directories_at(dossier):
		for nom in DirAccess.get_files_at(dossier.path_join(base)):
			var chemin := dossier.path_join(base).path_join(nom)
			if FileAccess.get_file_as_bytes(chemin) == vide and DirAccess.remove_absolute(chemin) == OK:
				retirees += 1
	return retirees


static func fiche_vide() -> PackedByteArray:
	var octets := ENTETE.to_ascii_buffer()
	for nombre: int in [FORMAT, GENRES] + range(GENRES).map(func(_i: int) -> int: return 0):
		var place := octets.size()
		octets.resize(place + 4)
		octets.encode_u32(place, nombre)
	return octets
