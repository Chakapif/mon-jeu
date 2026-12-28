extends CanvasLayer
## =============================================================================
## coup_de_foule.gd — Dix ennemis d'un coup : le jeu retient son souffle
## =============================================================================
## Posé par vagues_chateau.gd. Reçoit chaque coup porté à un ennemi par le groupe
## « impact » (ennemi.gd) et compte les ennemis différents touchés presque ensemble.
## Un grand nombre, un ralenti très court, et parfois un mot de Luthien.
## Réglages : assauts.json, plaisirs, « coup_de_foule ».
##
## Le ralenti passe par Engine.time_scale. Tout le jeu ralentit pareil : ni dégâts,
## ni recharge n'y gagnent. Il se compte en temps réel, et s'arrête avec la pause.

const Assaut := preload("res://scripts/assaut.gd")
const OR := Color(1.0, 0.82, 0.35)
const NOMBRE_S := 0.8
const PHRASE_S := 2.5

var _assaut: Assaut
var _ultime := Callable()    # vrai pendant un coup ultime
var _fiche := {}
var _touches := {}           # identifiant de l'ennemi -> secondes depuis le coup
var _repos := 0.0
var _ralenti := 0.0          # secondes réelles restantes
var _compte := 0             # le coup de foule qui grossit encore
var _ultime_compte := false  # ce coup ultime a déjà eu le sien
var _reste_nombre := 0.0
var _reste_phrase := 0.0
var _nombre: Label
var _mots: Label
var _phrase: Label


func _init(assaut: Assaut, ultime: Callable) -> void:
	name = "CoupDeFoule"
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS  # la pause doit rendre sa vitesse au jeu
	_assaut = assaut
	_ultime = ultime
	_fiche = Assaut.reglages()["plaisirs"]["coup_de_foule"]


func _ready() -> void:
	var colonne := VBoxContainer.new()
	colonne.set_anchors_preset(Control.PRESET_FULL_RECT)
	colonne.anchor_top = 0.12
	colonne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(colonne)
	_nombre = _texte(colonne, 96, OR)
	_mots = _texte(colonne, 30, OR)
	_phrase = _texte(colonne, 24, Color.WHITE)
	if _fiche["actif"]:
		add_to_group("impact")
	else:
		set_process(false)


func _exit_tree() -> void:
	_finir_le_ralenti()


## Un ennemi vient d'être blessé (ennemi.gd).
func sur_coup(ennemi: Node3D) -> void:
	if _fiche["actif"]:
		_touches[ennemi.get_instance_id()] = 0.0


## Ce qui est écrit (tests).
func texte() -> String:
	return "\n".join([_nombre, _mots, _phrase].map(func(l: Label) -> String: return l.text if l.visible else "")).strip_edges()


func _process(delta: float) -> void:
	var reelles := delta / maxf(Engine.time_scale, 0.01)
	if _ralenti > 0.0:
		_ralenti -= reelles
		if _ralenti <= 0.0 or get_tree().paused:
			_finir_le_ralenti()
	if get_tree().paused:
		return
	_repos = maxf(_repos - reelles, 0.0)
	if not _ultime.call():
		_ultime_compte = false
	for ennemi in _touches.keys():
		_touches[ennemi] += reelles
		if _touches[ennemi] > float(_fiche["fenetre_s"]):
			_touches.erase(ennemi)
	_compter()
	_effacer(reelles)


func _compter() -> void:
	if _compte > 0:  # d'autres tombent encore dans le même coup : le nombre grossit
		if _touches.size() > _compte:
			_afficher(_touches.size())
		elif _touches.is_empty():
			_compte = 0
	elif _touches.size() >= int(_fiche["des"]) and _repos <= 0.0 and not _ultime_compte:
		_ultime_compte = _ultime.call()
		_repos = float(_fiche["repos_s"])
		_afficher(_touches.size())
		_ralentir()
		if randi() % int(_fiche["phrase_une_fois_sur"]) == 0:
			_phrase.text = Assaut.phrase("coup_de_foule", {"nombre": _compte})
			_reste_phrase = PHRASE_S


func _afficher(combien: int) -> void:
	_compte = combien
	_nombre.text = str(combien)
	_mots.text = "COUP DE FOULE"
	_reste_nombre = NOMBRE_S
	_assaut.meilleure_foule = maxi(_assaut.meilleure_foule, combien)


# Un test, ou un autre effet, a pu changer la vitesse du jeu : on n'y touche pas.
func _ralentir() -> void:
	if Engine.time_scale == 1.0:
		Engine.time_scale = float(_fiche["ralenti"])
		_ralenti = float(_fiche["duree_reelle_s"])


func _finir_le_ralenti() -> void:
	if _ralenti != 0.0:
		_ralenti = 0.0
		Engine.time_scale = 1.0


func _effacer(secondes: float) -> void:
	_reste_nombre = maxf(_reste_nombre - secondes, 0.0)
	_reste_phrase = maxf(_reste_phrase - secondes, 0.0)
	_nombre.visible = _reste_nombre > 0.0
	_mots.visible = _nombre.visible
	_phrase.visible = _reste_phrase > 0.0
	var part := _reste_nombre / NOMBRE_S
	_nombre.modulate.a = part
	_mots.modulate.a = part
	_nombre.pivot_offset = _nombre.size / 2.0
	_nombre.scale = Vector2.ONE * (1.35 - 0.35 * part)


func _texte(parent: Control, taille: int, couleur: Color) -> Label:
	var etiquette := Label.new()
	etiquette.visible = false
	etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiquette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	etiquette.add_theme_font_size_override("font_size", taille)
	etiquette.add_theme_color_override("font_color", couleur)
	etiquette.add_theme_constant_override("outline_size", 10)
	etiquette.add_theme_color_override("font_outline_color", Color.BLACK)
	parent.add_child(etiquette)
	return etiquette
