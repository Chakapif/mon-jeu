extends CanvasLayer
## =============================================================================
## ecran_bilan.gd — La partie est finie : ce qu'on a tenu, et le record
## =============================================================================
## Montré par vagues_chateau.gd à la mort, au château tombé et à la victoire.
## À la mort, le jeu continue derrière : les squelettes dansent. À la victoire, il
## est en pause.
##
## On clique et on tape sans arrêt pendant un combat : rien ne répond pendant
## ATTENTE_S, et Entrée ne compte qu'après CALME_S sans rien toucher, comme devant
## les cartes (ecran_choix.gd). Aucune autre touche ne passe.

const EcranChoix := preload("res://scripts/ecran_choix.gd")
const Assaut := preload("res://scripts/assaut.gd")
const OR := Color(1.0, 0.82, 0.35)
const ROUGE := Color(1.0, 0.45, 0.4)
const GRIS := Color(0.78, 0.78, 0.8)
const OMBRE_MORT := 0.55
const OMBRE_VICTOIRE := 0.75
const PALEUR := 0.4
const LARGEUR := 900.0

var _action := Callable()
var _ouvert_depuis := 0.0
var _calme := 0.0
var _fond: ColorRect
var _bouton: Button


func _init() -> void:
	name = "EcranBilan"
	layer = 55
	process_mode = Node.PROCESS_MODE_ALWAYS


## [param bilan] : {"victoire", "vague", "tues", "temps_s", "cause", "genre", "autour",
## "essai", "cethiel_battu", "foule"}. [param record] : le précédent, {} si aucun.
## [param action] : appelée une fois, quand l'écran se ferme.
func montrer(bilan: Dictionary, record: Dictionary, moquerie: String, action: Callable) -> void:
	_action = action
	_ouvert_depuis = 0.0
	_calme = 0.0
	_construire(bilan, record, moquerie)
	if bilan["victoire"]:
		get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func est_ouvert() -> bool:
	return _action.is_valid()


## Tout ce qui est écrit (tests).
func texte() -> String:
	var lignes := PackedStringArray()
	for etiquette: Label in _fond.find_children("*", "Label", true, false):
		lignes.append(etiquette.text)
	return "\n".join(lignes)


func _process(delta: float) -> void:
	if not est_ouvert():
		return
	_ouvert_depuis += delta
	_calme = 0.0 if Input.is_anything_pressed() else _calme + delta
	var pret := _ouvert_depuis >= EcranChoix.ATTENTE_S
	_bouton.mouse_filter = Control.MOUSE_FILTER_STOP if pret else Control.MOUSE_FILTER_IGNORE
	_bouton.modulate.a = 1.0 if pret else PALEUR


# Avant tout le monde : ni menu, ni coup, ni carte derrière cet écran.
func _input(evenement: InputEvent) -> void:
	if not est_ouvert() or not evenement is InputEventKey:
		return
	var touche := evenement as InputEventKey
	var calme := _calme
	if touche.pressed:
		_calme = 0.0
	var entree := touche.pressed and not touche.echo and touche.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]
	if entree and _ouvert_depuis >= EcranChoix.ATTENTE_S and calme >= EcranChoix.CALME_S:
		get_node("/root/Debug").noter("choix", "bilan refermé par Entrée")
		_fermer()
	elif entree:
		get_node("/root/Debug").noter("choix", "Entrée sans effet sur le bilan : ouvert depuis %.1f s, calme %.1f s" % [
			_ouvert_depuis, calme])
	get_viewport().set_input_as_handled()


func _fermer() -> void:
	if not est_ouvert():
		return
	var action := _action
	_action = Callable()
	_fond.visible = false
	get_tree().paused = false
	action.call()


# --- Les lignes ------------------------------------------------------------------

static func duree(secondes: float) -> String:
	var total := roundi(secondes)
	if total < 60:
		return "%d s" % total
	if total < 3600:
		return "%d min %02d" % [total / 60, total % 60]
	return "%d h %02d" % [total / 3600, total % 3600 / 60]


static func _cause(bilan: Dictionary) -> String:
	if bilan.get("phrase", "") != "":
		return bilan["phrase"]
	if bilan["genre"] == "chateau":
		return "%s. %s." % [Assaut.mot("tombe"), Assaut.mot("partie_finie")]
	if bilan["genre"] == "foule":
		return "Tué par : " + Assaut.mot("foule") % bilan["autour"]
	var dit: String = bilan["cause"] if bilan["cause"] != "" else "on ne sait pas quoi"
	if bilan["autour"] > 1:
		dit += Assaut.mot("autour") % bilan["autour"]
	return "Tué par : " + dit


func _construire(bilan: Dictionary, record: Dictionary, moquerie: String) -> void:
	_fond = ColorRect.new()
	_fond.color = Color(0.0, 0.0, 0.0, OMBRE_VICTOIRE if bilan["victoire"] else OMBRE_MORT)
	_fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_fond)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fond.add_child(centre)
	var colonne := VBoxContainer.new()
	colonne.custom_minimum_size.x = LARGEUR
	colonne.add_theme_constant_override("separation", 14)
	centre.add_child(colonne)

	if bilan["victoire"]:
		_ligne(colonne, "VICTOIRE", 60, OR)
	else:
		_ligne(colonne, Assaut.mot("titre") % bilan["vague"] if bilan["vague"] > 0 else Assaut.mot("avant_la_premiere"), 60, Color.WHITE)
		_ligne(colonne, _cause(bilan), 28, ROUGE)
	var chiffres := ["Ennemis tués : %d" % bilan["tues"], "Temps : %s" % duree(bilan["temps_s"])]
	if bilan["foule"] > 0:
		chiffres.append("Meilleur coup de foule : %d" % bilan["foule"])
	_ligne(colonne, "   ·   ".join(chiffres), 24, Color.WHITE)
	if bilan["cethiel_battu"] > 0:
		_ligne(colonne, Assaut.reglages()["mots"].get("boss_vaincu", "Cethiel vaincu") + (" %d fois" % bilan["cethiel_battu"] if bilan["cethiel_battu"] > 1 else ""), 24, OR)
	if bilan["essai"]:
		_ligne(colonne, "Partie d'essai : pas de record", 22, GRIS)
	elif Assaut.bat(bilan, record):
		_ligne(colonne, "Nouveau record !", 30, OR)
	if not record.is_empty() and (bilan["essai"] or not Assaut.bat(bilan, record)):
		var ancien := Assaut.mot("record") % [record["vague"], record["tues"], duree(record["temps_s"])]
		if int(record.get("foule", 0)) > 0:
			ancien += "   ·   Coup de foule : %d" % record["foule"]
		_ligne(colonne, ancien, 22, GRIS)
	_ligne(colonne, "« %s »" % moquerie, 24, Color.WHITE)

	_bouton = Button.new()
	_bouton.name = "Action"
	_bouton.text = "Continuer" if bilan["victoire"] else "Recommencer"
	_bouton.focus_mode = Control.FOCUS_NONE
	_bouton.mouse_filter = Control.MOUSE_FILTER_IGNORE  # voir _process
	_bouton.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bouton.custom_minimum_size = Vector2(260, 54)
	_bouton.add_theme_font_size_override("font_size", 26)
	for etat in [["normal", OR, 2], ["hover", Color.WHITE, 3], ["pressed", Color.WHITE, 3]]:
		var cadre := StyleBoxFlat.new()
		cadre.bg_color = EcranChoix.FOND_CARTE
		cadre.border_color = etat[1]
		cadre.set_border_width_all(etat[2])
		cadre.set_corner_radius_all(8)
		_bouton.add_theme_stylebox_override(etat[0], cadre)
	_bouton.pressed.connect(_fermer)
	colonne.add_child(_bouton)


func _ligne(parent: Control, contenu: String, taille: int, couleur: Color) -> void:
	var etiquette := Label.new()
	etiquette.text = contenu
	etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiquette.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	etiquette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	etiquette.add_theme_font_size_override("font_size", taille)
	etiquette.add_theme_color_override("font_color", couleur)
	etiquette.add_theme_constant_override("outline_size", 6)
	etiquette.add_theme_color_override("font_outline_color", Color.BLACK)
	parent.add_child(etiquette)
