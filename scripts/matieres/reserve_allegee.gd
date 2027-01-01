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
## vrai écran par outils/fluidite/empreintes.sh. Un nom absent ou changé ne casse rien : Godot fait alors comme avant. Une fiche déjà
## là, pleine ou vide, n'est jamais touchée, et rien ne s'efface. Une autre version de Godot que celle du relevé : on ne fait rien.

const LISTE := "res://scripts/bdd/data/matieres_empreintes.json"
const ENTETE := "GLSC"
const FORMAT := 3
const GENRES := 4  # couleur, couleur en nombre, profondeur, profondeur en nombre

static var dossier := "user://shader_cache/SceneShaderGLES3"  # un test met le sien
static var _tache := -1
static var _etat := {}
static var _prete := false


## À l'accueil, une fois par lancement, dans un autre fil : écrire mille petits fichiers arrêterait l'image.
static func alleger() -> void:
	if _prete or _tache >= 0:
		return
	if not FileAccess.file_exists(LISTE):
		_prete = true
		return
	_tache = WorkerThreadPool.add_task(_alleger, false, "fiches vides des matières")


static func _alleger() -> void:
	var debut := Time.get_ticks_msec()
	var lu = JSON.parse_string(FileAccess.get_file_as_string(LISTE))
	var ici: String = Engine.get_version_info()["string"]
	if not lu is Dictionary or lu.get("godot", "") != ici:
		_etat = {"refus": "relevé fait pour %s, ici %s" % [lu.get("godot", "?") if lu is Dictionary else "?", ici]}
		return
	_etat = poser(lu["empreintes"])
	_etat["ms"] = Time.get_ticks_msec() - debut


## Vrai quand les fiches sont posées, ou qu'il n'y en a pas à poser. Le dit au journal, une fois.
static func prete(journal: Node) -> bool:
	if _tache >= 0 and WorkerThreadPool.is_task_completed(_tache):
		attendre(journal)
	return _prete


## Avant la première matière d'une carte : rien à attendre d'ordinaire.
static func attendre(journal: Node) -> void:
	if _tache < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_tache)
	_tache = -1
	_prete = true
	journal.noter("matieres", "réserve de Godot laissée telle quelle : " + _etat["refus"] if _etat.has("refus") else
		"réserve de Godot : %d matières de la liste déjà là, %d fiches vides posées, %d ms dans un autre fil" % [_etat["la"], _etat["posees"], _etat["ms"]])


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


static func fiche_vide() -> PackedByteArray:
	var octets := ENTETE.to_ascii_buffer()
	for nombre in [FORMAT, GENRES] + range(GENRES).map(func(_i: int) -> int: return 0):
		var place := octets.size()
		octets.resize(place + 4)
		octets.encode_u32(place, nombre)
	return octets
