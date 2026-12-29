extends Node
## =============================================================================
## vol_combat_vif.gd — Vol de combat : piloter au regard, et le rappel des touches
## =============================================================================
## Enfant de vol_plane.gd, qui garde le vol et le dash. Système « vol_combat_vif »
## (carte d'essai) ; éteint, le vol de combat d'avant.
##
## Seulement pendant les secondes de vol de combat, et seulement en avançant :
##   - regarder vers le bas fait piquer, et l'on prend de la vitesse ;
##   - regarder vers le haut fait monter, au moins aussi vite qu'avec « sauter », et
##     bien plus vite tant qu'il reste de la vitesse à dépenser ;
##   - entre les deux, une zone neutre : on vise un peu plus haut ou plus bas sans
##     changer de hauteur.
## Les touches « sauter » et « descendre » marchent comme avant, et l'emportent sur un
## regard contraire. Jamais plus haut que là où « sauter », tenu depuis le début du
## combat, l'aurait mené. Valeurs : « vif » dans bdd/data/vol.json.

const SYSTEME := "vol_combat_vif"
const DASH := "dash"
const MONTER := "monter"
const PIQUER := "piquer"

## Vitesse à plat quand il avance (m/s) : elle garde ce que donne un piqué.
var allure := 0.0

var _joueur: CharacterBody3D
var _fiche: Dictionary
var _normale := 0.0   # allure sans piqué
var _libre := 0.0     # montée et descente aux touches
var _depart := 0.0    # hauteur au début du combat
var _temps := 0.0     # secondes de combat
var _au_regard := false  # le regard décide de la hauteur à cette image
var _bilan := {}
var _rappel: Label
var _rappels := {}    # geste -> son texte, tant qu'il n'a pas servi
var _rappel_reste := 0.0


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


## [param calque] : celui du compte à rebours, sous lequel se place le rappel.
func installer(joueur: CharacterBody3D, calque: CanvasLayer) -> void:
	name = "VolCombatVif"
	_joueur = joueur
	_rappel = Label.new()
	_rappel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_rappel.offset_top = 182.0
	_rappel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rappel.add_theme_font_size_override("font_size", 18)
	_rappel.add_theme_constant_override("outline_size", 5)
	_rappel.add_theme_color_override("font_outline_color", Color.BLACK)
	_rappel.modulate.a = 0.8
	_rappel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rappel.visible = false
	calque.add_child(_rappel)


func commencer(reglages: Dictionary) -> void:
	_fiche = reglages["vif"]
	_normale = reglages["vitesse_combat"]
	_libre = reglages["vitesse_verticale_combat"]
	allure = _normale
	_depart = _joueur.global_position.y
	_temps = 0.0
	_au_regard = false
	_bilan = {"pique": 0.0, "remonte": 0.0, "vite": _normale, "dashs": 0}
	_rappeler_les_touches()


func finir() -> void:
	_rappels.clear()
	_rappel.visible = false
	_noter("vol de combat de %.1f s : piqué %.0f m et remonté %.0f m au regard, jusqu'à %.0f m/s, %d dash(s)" % [
		_temps, _bilan["pique"], _bilan["remonte"], _bilan["vite"], _bilan["dashs"]])


## Une image de plus, dash compris.
func passer(delta: float) -> void:
	_temps += delta


## La vitesse voulue à cette image. [param touches] : la direction demandée, à plat ;
## [param actuelle] : la vitesse de l'image d'avant.
func vitesse(touches: Vector3, actuelle: Vector3, delta: float) -> Vector3:
	var aux_touches := Input.get_axis("descendre", "sauter") * _libre
	var voulue := 0.0
	if touches.dot(_joueur.devant()) >= 0.5:
		voulue = _verticale_du_regard(rad_to_deg(_joueur.camera_rig.pitch_pivot.rotation.x))
	_au_regard = voulue != 0.0
	if aux_touches != 0.0 and (signf(voulue) != signf(aux_touches) or absf(aux_touches) >= absf(voulue)):
		voulue = aux_touches
		_au_regard = false
	var verticale := voulue
	# Les touches répondent d'un coup, comme avant ; un piqué se prend et se redresse.
	if _au_regard or absf(actuelle.y) > _libre + 0.01:
		verticale = move_toward(actuelle.y, voulue, float(_fiche["reactivite"]) * delta)
	verticale = minf(verticale, maxf((_depart + _libre * _temps - _joueur.global_position.y) / delta, 0.0))
	return Vector3(touches.x * allure, verticale, touches.z * allure)


# De combien monter (m/s) d'après le regard, en degrés au-dessus de l'horizon.
func _verticale_du_regard(degres: float) -> float:
	var pique := inverse_lerp(_fiche["angle_pique"], _fiche["angle_pique_plein"], -degres)
	if pique > 0.0:
		return -float(_fiche["chute_pique"]) * minf(pique, 1.0)
	var montee := minf(inverse_lerp(_fiche["angle_montee"], _fiche["angle_montee_pleine"], degres), 1.0)
	if montee <= 0.0:
		return 0.0
	# La réserve se dépense de plus en plus doucement : pas de décrochage.
	return minf(float(_fiche["montee_max"]) * montee, _libre + sqrt(2.0 * _joueur.gravite * _reserve()))


# Les mètres que la vitesse en trop permet encore de monter.
func _reserve() -> float:
	return float(_fiche["part_regagnee"]) * maxf(allure * allure - _normale * _normale, 0.0) \
		/ (2.0 * _joueur.gravite)


## Après le déplacement : piquer au regard donne de la vitesse, monter en coûte.
func echanger(montee: float, avance: bool, delta: float) -> void:
	var carre := allure * allure
	if montee > 0.001:
		carre -= 2.0 * _joueur.gravite * montee / float(_fiche["part_regagnee"])
		if _au_regard:
			_bilan["remonte"] += montee
			servir(MONTER)
	elif _au_regard and montee < -0.001:
		carre -= 2.0 * _joueur.gravite * montee
		_bilan["pique"] -= montee
		servir(PIQUER)
	allure = clampf(sqrt(maxf(carre, 0.0)), _normale, float(_fiche["vitesse_max"]))
	if not avance:
		allure = move_toward(allure, _normale, float(_fiche["frein"]) * delta)
	elif not _au_regard:
		allure = move_toward(allure, _normale, float(_fiche["ralentissement"]) * delta)
	_bilan["vite"] = maxf(_bilan["vite"], allure)
	if Input.is_action_pressed("sauter"):
		servir(MONTER)
	if Input.is_action_pressed("descendre"):
		servir(PIQUER)


## La vitesse gagnée : 0 à l'allure normale, 1 au plus vite.
func jauge() -> float:
	return clampf(inverse_lerp(_normale, float(_fiche["vitesse_max"]), allure), 0.0, 1.0)


## De combien le corps se penche en plus (radians) : le nez suit la trajectoire.
func penche() -> float:
	var verticale := _joueur.velocity.y
	if verticale < 0.0:
		return deg_to_rad(_fiche["penche_pique_degres"]) * minf(-verticale / float(_fiche["chute_pique"]), 1.0)
	return -deg_to_rad(_fiche["penche_montee_degres"]) * minf(verticale / float(_fiche["montee_max"]), 1.0)


func compter_un_dash() -> void:
	_bilan["dashs"] = _bilan.get("dashs", 0) + 1
	servir(DASH)


# --- Le rappel des touches --------------------------------------------------------

func _rappeler_les_touches() -> void:
	_rappels = {
		MONTER: "Monter : %s, ou avancer en regardant en haut" % _touche("sauter"),
		PIQUER: "Piquer : %s, ou avancer en regardant en bas" % _touche("descendre")}
	var case: int = get_node("/root/Joueur").personnage.sorts.obtenir_barre().find(DASH)
	if case >= 0:
		_rappels[DASH] = "Dash : %d" % (case + 1)
	_rappel_reste = _fiche["rappel_s"]
	_ecrire_le_rappel()
	_noter("touches rappelées : %s" % _rappel.text)


## [param geste] a servi : son rappel s'efface.
func servir(geste: String) -> void:
	if _rappels.erase(geste):
		_ecrire_le_rappel()


func _ecrire_le_rappel() -> void:
	_rappel.text = "   ·   ".join(_rappels.values())
	_rappel.visible = not _rappels.is_empty()


func _process(delta: float) -> void:
	if _rappels.is_empty():
		return
	_rappel_reste -= delta
	if _rappel_reste <= 0.0:
		_rappels.clear()
		_ecrire_le_rappel()


# La touche réglée par le joueur, écrite comme sur son clavier.
func _touche(action: String) -> String:
	for evenement in InputMap.action_get_events(action):
		if evenement is InputEventKey:
			var code: Key = evenement.keycode
			if code == KEY_NONE:
				code = evenement.physical_keycode
				if DisplayServer.get_name() != "headless":
					code = DisplayServer.keyboard_get_keycode_from_physical(code)
			return "Espace" if code == KEY_SPACE else OS.get_keycode_string(code)
	return "?"


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("vol", message)
