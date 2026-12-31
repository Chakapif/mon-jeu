extends Node3D
## =============================================================================
## repli.gd — « Baissez la herse ! » : le repli annoncé, compté, puis la herse descend seule
## =============================================================================
## Le mur va tomber : un cor sonne, un des nôtres (crieur.gd) appelle au repli devant la porte du second mur, et
## nos hommes y courent. On lit combien de temps il reste. Puis il crie « Baissez la herse ! », on entend la
## chaîne du treuil, et elle tombe, que le héros soit rentré ou non. Personne ne la lâche à sa place, et
## elle ne remonte qu'à l'aube.
## Réglages : « repli » dans nuit.json. Choix provisoire.

const Crieur := preload("res://scripts/grand_siege/crieur.gd")

var nuit: Node3D
var annonce := false          # le repli est crié
var crieur: Node3D

var _regles: Dictionary
var _reste := 0.0             # s avant que la herse tombe
var _ordre := false           # « Baissez la herse ! » est crié
var _fini := false
var _rentre := false          # le crieur est passé dessous
var _parti := false           # et il monte à la salle
var _calque := CanvasLayer.new()
var _sous_titre := Label.new()
var _phrase := ""
var _phrase_dure := 0.0


func _ready() -> void:
	name = "Repli"
	_regles = nuit.reglages["repli"]
	crieur = Crieur.new()
	crieur.name = "Crieur"
	crieur.nuit = nuit
	crieur.place = _la(_regles["crieur"])
	var salle: Array = nuit.reglages["defenseurs"]["salle"]
	crieur.a_la_salle = Vector3(salle[0], salle[1], salle[2] - 2.0)
	add_child(crieur)
	_calque.layer = 5
	add_child(_calque)
	_sous_titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sous_titre.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_sous_titre.offset_left = -420.0
	_sous_titre.offset_right = 420.0
	_sous_titre.offset_top = -250.0
	_sous_titre.offset_bottom = -180.0
	_sous_titre.add_theme_font_size_override("font_size", 24)
	_sous_titre.add_theme_color_override("font_color", Color(1.0, 0.93, 0.78))
	_sous_titre.add_theme_color_override("font_outline_color", Color.BLACK)
	_sous_titre.add_theme_constant_override("outline_size", 7)
	_sous_titre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sous_titre.visible = false
	_calque.add_child(_sous_titre)


func _la(p: Array) -> Vector3:
	return Vector3(p[0], p[1], p[2])


## Ce qui se lit en bas de l'écran, ou "".
func sous_titre() -> String:
	return _sous_titre.text if _sous_titre.visible else ""


## Secondes avant que la herse tombe ; INF si rien n'est annoncé, 0 quand c'est fait.
func reste() -> float:
	return INF if not annonce else 0.0 if _fini else _reste


## Le mur tombe dans [param dans_s] secondes, ou vient de tomber : on se replie.
func annoncer(dans_s: float) -> void:
	if annonce:
		return
	annonce = true
	_reste = dans_s + float(_regles["apres_le_mur_s"])
	_crier(_regles["dits"]["repli"], float(_regles["cri_s"]))
	nuit.son("cor_du_repli")
	nuit.noter("le crieur appelle au repli : la herse tombe dans %.0f s" % _reste)
	for homme: Node3D in nuit.defenseurs:
		homme.se_replier()


## Un essai part de plus loin dans la nuit : le repli est déjà passé, rien ne se crie.
func passer() -> void:
	annonce = true
	_ordre = true
	_fini = true
	_rentre = true
	_reste = 0.0


func _process(delta: float) -> void:
	_dire(delta)


func pas(delta: float) -> void:
	if not annonce or _parti:
		return
	_reste -= delta
	if not _rentre and _reste <= float(_regles["rentre_avant_s"]):
		_rentre = true
		crieur.courir_a(_la(_regles["derriere"]))
	if _reste <= -float(_regles["cri_s"]):
		_parti = true
		crieur.courir_a(crieur.a_la_salle)
	if _fini:
		return
	if not _ordre and _reste <= float(_regles["ordre_avant_s"]):
		_ordre = true
		_crier(_regles["dits"]["herse"], float(_regles["cri_s"]))
		nuit.son("chaine_du_treuil", nuit.suite.herse.cible.global_position)
		nuit.noter("le crieur : « %s »" % _regles["dits"]["herse"])
	if _reste <= 0.0:
		_fini = true
		var lui: Node3D = nuit.heros()
		if lui != null and lui.global_position.z < nuit.suite.herse.cible.global_position.z:
			nuit.noter("le héros est resté dehors, en %s" % lui.global_position.snappedf(0.1))
		if nuit.suite.herse.peut_tomber():
			nuit.suite.herse.lacher()


func _crier(phrase: String, duree: float) -> void:
	_phrase = phrase
	_phrase_dure = duree
	crieur.crier(phrase, duree)


# Vrai si ce qu'il crie se lit déjà au-dessus de lui : ses paroles se voient à travers les murs (crieur.gd).
func _se_lit_sur_lui() -> bool:
	var camera := get_viewport().get_camera_3d()
	return camera != null and camera.is_position_in_frustum(crieur.global_position + Vector3.UP * 2.35)


# Le sous-titre : ce qu'il crie, si on ne le voit pas, et le temps qui reste tant que la herse est levée.
func _dire(delta: float) -> void:
	_phrase_dure = maxf(_phrase_dure - delta, 0.0)
	var lignes := PackedStringArray()
	if _phrase_dure > 0.0 and not _se_lit_sur_lui():
		lignes.append(_phrase)
	if annonce and not _ordre and (lignes.is_empty() or _phrase_dure < float(_regles["cri_s"]) - 1.0):
		lignes.append(str(_regles["dits"]["compte"]) % ceili(_reste))
	_sous_titre.text = "\n".join(lignes)
	_sous_titre.visible = not lignes.is_empty() and nuit.en_cours()


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_PAUSED:
		_calque.visible = false
	elif quoi == NOTIFICATION_UNPAUSED:
		_calque.visible = true
