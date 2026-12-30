extends Node
## =============================================================================
## vol_combat_vif.gd — Piloter au regard : planeur, vol de combat, et sa descente
## =============================================================================
## Enfant de vol_plane.gd, qui garde le vol et le dash. Système « vol_combat_vif »
## (carte d'essai) ; éteint, les règles d'avant.
##
## Le regard seul suffit, sans tenir « avancer » :
##   - vers le bas, on pique et l'on prend de la vitesse ;
##   - vers le haut, on remonte en la dépensant ;
##   - entre les deux, une zone neutre, plus large en vol de combat pour viser un peu
##     plus haut ou plus bas sans changer de hauteur ;
##   - clic gauche maintenu, on regarde autour sans dévier ; relâché, la vue revient.
## « avancer » va un peu plus vite, « reculer » freine et redresse, « sauter » monte et
## « descendre » descend. Une touche l'emporte sur un regard contraire. En planeur, deux
## appuis brefs sur « sauter » ferment la voile : voir double_appui().
##
## Jamais de hauteur gratuite : le planeur ne monte qu'avec la vitesse gagnée en piquant
## (_echanger() dans vol_plane.gd). En vol de combat, on monte sans elle, moins vite,
## comme avec « sauter » depuis toujours, et jamais plus haut que là où cette touche, tenue
## depuis le début du combat, l'aurait mené. Valeurs : « vif » dans bdd/data/vol.json.

const SYSTEME := "vol_combat_vif"
const DASH := "dash"
const MONTER := "monter"
const PIQUER := "piquer"
const FERMER := "fermer"
## Vitesse à laquelle la vue revient après avoir regardé autour (degrés par seconde).
const RETOUR_DE_LA_VUE := 150.0

## Ce que le planeur a déjà appris au joueur : son rappel ne revient plus de la partie.
static var _appris := {}

## Vitesse à plat en vol de combat (m/s) : elle garde ce que donne un piqué.
var allure := 0.0

var _joueur: CharacterBody3D
var _fiche: Dictionary
var _normale := 0.0   # allure sans piqué
var _libre := 0.0     # montée et descente aux touches
var _depart := 0.0    # hauteur au début du combat
var _temps := 0.0     # secondes de combat
var _pique := false   # à cette image, il pique : la descente donne de la vitesse
var _bilan := {}
var _regard := 0.0          # celui qui pilote, en degrés au-dessus de l'horizon
var _regarde_autour := false
var _presse := false        # « sauter » est tenue
var _appui_neuf := false    # et vient de l'être, à cette image
var _appuis := 0            # appuis brefs de suite sur « sauter » ; -1 : autre chose
var _tenu := 0.0            # secondes de l'appui en cours
var _calme := 0.0           # secondes sans y toucher
var _rappel: Label
var _rappels := {}    # geste -> son texte, tant qu'il n'a pas servi
var _rappel_reste := 0.0
var _expliques := 0    # fois, pendant ce vol
# Le planeur :
var _ordinaire := 0.0        # sa chute ordinaire (m/s)
var _normale_planeur := 0.0  # sa vitesse ordinaire, le long de la trajectoire (m/s)
var _vitesse_planeur := 0.0  # celle du moment : elle garde ce que donne un piqué
var _pente := 0.0            # degrés de la trajectoire sous l'horizon ; négatif, il monte
var _piquant := false        # à cette image, il pique : la descente donne de la vitesse
var _pique_planeur := {}     # le piqué en cours, pour le journal ; vide sinon


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


## [param calque] : celui du compte à rebours, sous lequel se place le rappel.
func installer(joueur: CharacterBody3D, calque: CanvasLayer, fiche: Dictionary) -> void:
	name = "VolCombatVif"
	_joueur = joueur
	_fiche = fiche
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


# --- Le regard et les touches, pour tous les vols -----------------------------------

## Une image de plus, avant tout le reste : les appuis, puis le regard.
func lire(delta: float) -> void:
	# Compté ici, une seule fois par appui, même tombé entre deux images : un appui compté
	# deux fois fermerait la voile, ou empêcherait de la fermer.
	var tenue := Input.is_action_pressed("sauter")
	_appui_neuf = not _presse and (tenue or Input.is_action_just_pressed("sauter"))
	_presse = tenue
	var rig: Node3D = _joueur.camera_rig
	var degres := rad_to_deg(rig.pitch_pivot.rotation.x)
	if rig.clic_gauche and not rig.tourne_le_heros():
		_regarde_autour = true
		return
	if _regarde_autour and not rig.en_rotation():
		degres = move_toward(degres, _regard, RETOUR_DE_LA_VUE * delta)
		rig.pitch_pivot.rotation.x = deg_to_rad(degres)
		_regarde_autour = degres != _regard
		return
	_regarde_autour = false
	_regard = degres


# 1 : tout droit ; -1 : en arrière.
func _avance() -> float:
	return _joueur.direction_demandee().dot(_joueur.devant())


## Vrai quand « reculer » est tenu : il freine et redresse.
func freine() -> bool:
	return _avance() < -0.5


## Vrai quand « avancer » est tenu.
func accelere() -> bool:
	return _avance() > 0.5


## Ce que « avancer » et « reculer » font à la vitesse à plat du planeur.
func facteur_des_touches() -> float:
	return float(_fiche["facteur_freine"]) if freine() else float(_fiche["facteur_avance"]) if accelere() else 1.0


## De -1 (plein piqué) à 1 (pleine remontée), d'après les touches puis le regard. [param zone] :
## ses quatre angles, « zone_planeur » ou « zone_combat ».
func demande(zone: String) -> float:
	var touches := Input.get_axis("descendre", "sauter")
	if touches > 0.0:
		return 1.0
	var vue := _demande_du_regard(_fiche[zone])
	return minf(-float(_fiche["part_descendre"]), vue) if touches < 0.0 else vue


func _demande_du_regard(angles: Dictionary) -> float:
	if freine():
		return 0.0
	var pique := inverse_lerp(angles["pique"], angles["pique_plein"], -_regard)
	if pique > 0.0:
		return -minf(pique, 1.0)
	return clampf(inverse_lerp(angles["montee"], angles["montee_pleine"], _regard), 0.0, 1.0)


# --- Le planeur ordinaire ---------------------------------------------------------

## [param reglages] : ceux du vol en cours (vol.json et ce qu'y change ce qui le lance).
func commencer_le_planeur(reglages: Dictionary) -> void:
	_expliques = 0
	_appuis = -1
	_calme = 0.0
	_ordinaire = float(reglages["chute_par_seconde"])
	_normale_planeur = Vector2(float(reglages["vitesse_plane"]), _ordinaire).length()
	_vitesse_planeur = _normale_planeur
	_pente = _pente_ordinaire()
	_pique_planeur = {}
	_piquant = false
	var gestes := [PIQUER, MONTER].filter(func(geste: String) -> bool: return not _appris.has(geste))
	if not gestes.is_empty():
		gestes.append(FERMER)
	_rappeler(gestes, INF)


func finir_le_planeur() -> void:
	_finir_le_pique("vol fini")
	_oublier_le_rappel()


# --- Le piqué du planeur ----------------------------------------------------------
# La trajectoire suit la pente demandée ; la vitesse le long d'elle s'échange contre la
# hauteur. Valeurs : « pique_planeur » dans le bloc « vif » de vol.json.

## La vitesse voulue à cette image. [param devant] : le cap, à plat ; [param chute] : la
## descente ordinaire, négative, « avancer » compris ; [param actuelle] : celle d'avant.
func vitesse_du_planeur(devant: Vector3, chute: float, actuelle: Vector3, delta: float, a_plat_avant: float,
		acceleration: float) -> Vector3:
	var fiche: Dictionary = _fiche["pique_planeur"]
	var part := demande("zone_planeur")
	var ordinaire := _pente_ordinaire()
	var voulue := ordinaire
	if part < 0.0:
		voulue = lerpf(ordinaire, float(fiche["angle_plein_degres"]), -part)
	elif part > 0.0:
		# Il ne monte qu'avec son élan, de moins en moins raide quand il s'épuise.
		voulue = lerpf(ordinaire, -float(fiche["angle_montee_degres"]),
			part * clampf(reserve_du_planeur() / float(fiche["reserve_douce_m"]), 0.0, 1.0))
	_pente = move_toward(_pente, voulue, float(fiche["bascule_degres_par_s"]) * delta)
	_piquant = _pente > ordinaire + 0.5 and part < 0.0
	var pente := deg_to_rad(_pente)
	# À plat, il descend juste de sa chute ordinaire : « avancer » y ajoute la sienne.
	var verticale := -_vitesse_planeur * sin(pente) + (chute + _ordinaire)
	var bascule := not is_equal_approx(_pente, ordinaire)
	var a_plat := move_toward(a_plat_avant, _vitesse_planeur * cos(pente) * facteur_des_touches(),
		maxf(acceleration, float(fiche["reactivite"]) if bascule else 0.0) * delta)
	var souplesse: float = _joueur.gravite
	if bascule or actuelle.y < verticale:
		souplesse = float(fiche["reactivite"])
	return Vector3(devant.x * a_plat, move_toward(actuelle.y, verticale, souplesse * delta), devant.z * a_plat)


# La pente de la descente ordinaire à la vitesse du moment (degrés sous l'horizon).
func _pente_ordinaire() -> float:
	return rad_to_deg(asin(clampf(_ordinaire / maxf(_vitesse_planeur, 0.01), 0.0, 1.0)))


## Après le déplacement : piquer donne de la vitesse, remonter en coûte. [param montee] :
## mètres gagnés à cette image ; [param chute] : ceux qu'il aurait perdus en planant
## (positif) ; [param bilan] : celui du vol, pour le journal.
func echanger_en_planant(montee: float, chute: float, delta: float, bilan: Dictionary, reglages: Dictionary) -> void:
	var fiche: Dictionary = _fiche["pique_planeur"]
	var poids: float = 2.0 * _joueur.gravite * float(fiche["gain"])
	var carre := _vitesse_planeur * _vitesse_planeur
	var en_plus := -montee - chute
	if montee > 0.001:
		carre -= poids * montee / float(reglages["part_regagnee"])
		bilan["remonte"] += montee
	elif _piquant and en_plus > 0.0:
		carre += poids * en_plus
		bilan["pique"] += en_plus
	_vitesse_planeur = clampf(sqrt(maxf(carre, 0.0)), _normale_planeur, maxf(_normale_planeur, float(fiche["vitesse_max"])))
	if not _piquant:
		_vitesse_planeur = move_toward(_vitesse_planeur, _normale_planeur, float(reglages["ralentissement_plane"]) * delta)
	if freine():
		_vitesse_planeur = move_toward(_vitesse_planeur, _normale_planeur, float(_fiche["frein"]) * delta)
	suivre_le_planeur(montee, chute)
	_noter_le_pique(delta)


## Les mètres que la vitesse gagnée permet encore de remonter.
func reserve_du_planeur() -> float:
	return float(_fiche["part_regagnee"]) * maxf(_vitesse_planeur * _vitesse_planeur - _normale_planeur * _normale_planeur, 0.0) \
		/ (2.0 * _joueur.gravite * float(_fiche["pique_planeur"]["gain"]))


## La jauge du planeur : 0 à la vitesse ordinaire, 1 au plus vite d'un piqué.
func jauge_du_planeur() -> float:
	return clampf(inverse_lerp(_normale_planeur, float(_fiche["pique_planeur"]["vitesse_max"]), _vitesse_planeur), 0.0, 1.0)


## De -1 (pleine remontée) à 1 (plein piqué) : où en est la pente, pour pencher le corps.
func pente_du_planeur() -> float:
	var fiche: Dictionary = _fiche["pique_planeur"]
	var ordinaire := _pente_ordinaire()
	if _pente >= ordinaire:
		return clampf(inverse_lerp(ordinaire, float(fiche["angle_plein_degres"]), _pente), 0.0, 1.0)
	return -clampf(inverse_lerp(ordinaire, -float(fiche["angle_montee_degres"]), _pente), 0.0, 1.0)


# Une ligne au début et à la fin de chaque piqué, et une par seconde entre les deux.
func _noter_le_pique(delta: float) -> void:
	if not _piquant:
		_finir_le_pique("redressé")
		return
	var touche := "descendre" if Input.is_action_pressed("descendre") else "aucune"
	if _pique_planeur.is_empty():
		_pique_planeur = {"temps": 0.0, "ligne": 0.0, "haut": _joueur.global_position.y, "vite": _vitesse_planeur}
		_noter("piqué commencé en %s : regard %.0f°, touche %s, %.0f m/s, hauteur %.1f m, jauge %.0f %%" % [
			_lieu(), _regard, touche, _vitesse_planeur, _joueur.global_position.y, jauge_du_planeur() * 100.0])
	_pique_planeur["temps"] += delta
	_pique_planeur["vite"] = maxf(_pique_planeur["vite"], _vitesse_planeur)
	if _pique_planeur["temps"] - _pique_planeur["ligne"] >= float(_fiche["pique_planeur"]["journal_s"]):
		_pique_planeur["ligne"] = _pique_planeur["temps"]
		_noter("piqué, %.0f s : regard %.0f°, pente %.0f°, touche %s, %.0f m/s, hauteur %.1f m, jauge %.0f %%" % [
			_pique_planeur["temps"], _regard, _pente, touche, _vitesse_planeur, _joueur.global_position.y, jauge_du_planeur() * 100.0])


func _finir_le_pique(pourquoi: String) -> void:
	if _pique_planeur.is_empty():
		return
	_noter("piqué fini (%s) en %s : %.1f s, %.1f m descendus, jusqu'à %.0f m/s, hauteur %.1f m, jauge %.0f %%" % [
		pourquoi, _lieu(), _pique_planeur["temps"], _pique_planeur["haut"] - _joueur.global_position.y,
		_pique_planeur["vite"], _joueur.global_position.y, jauge_du_planeur() * 100.0])
	_pique_planeur = {}


func _lieu() -> String:
	return get_node("/root/Debug").lieu(_joueur.global_position)


## Après chaque image de planeur. [param montee] : mètres gagnés ; [param chute] : ceux
## qu'il aurait perdus en planant.
func suivre_le_planeur(montee: float, chute: float) -> void:
	if montee > 0.01:
		_apprendre(MONTER)
	elif montee < -2.0 * chute and demande("zone_planeur") < 0.0:
		_apprendre(PIQUER)


func _apprendre(geste: String) -> void:
	_appris[geste] = true
	servir(geste)
	if _appris.has(MONTER) and _appris.has(PIQUER):
		servir(FERMER)


## Vrai une fois, après exactement deux appuis brefs sur « sauter », sans y toucher juste
## avant ni juste après. Tenir la touche, ou la presser plusieurs fois pour monter, n'en
## est donc jamais un.
func double_appui(delta: float) -> bool:
	var temps: Dictionary = _fiche["double_appui"]
	if _appui_neuf:
		if _appuis == 0:
			_appuis = 1 if _calme >= float(temps["calme_s"]) else -1
		elif _appuis > 0:
			_appuis += 1
		_tenu = 0.0
	if Input.is_action_pressed("sauter"):
		_tenu += delta
		_calme = 0.0
		if _tenu > float(temps["bref_s"]) or _appuis > 2:
			_appuis = -1
		return false
	_calme += delta
	if _appuis == 2 and _calme >= float(temps["entre_s"]):
		_appuis = 0
		return true
	if _appuis == 1 and _calme > float(temps["entre_s"]) or _appuis < 0 and _calme >= float(temps["calme_s"]):
		_appuis = 0
	return false


## La touche « sauter » ne peut pas le faire monter : on lui dit pourquoi, au plus
## « explications_par_vol » fois. [param raison] : « sans_elan » ou « plus_de_montee ».
func expliquer(raison: String) -> void:
	if not _appui_neuf or _expliques >= int(_fiche["explications_par_vol"]):
		return
	_expliques += 1
	_joueur.get_node("Ciblage").message(_fiche[raison])
	_noter("« sauter » sans effet : %s" % _fiche[raison])


# --- Le vol de combat -------------------------------------------------------------

func commencer(reglages: Dictionary) -> void:
	_expliques = 0
	_normale = reglages["vitesse_combat"]
	_libre = reglages["vitesse_verticale_combat"]
	allure = _normale
	_depart = _joueur.global_position.y
	_temps = 0.0
	_pique = false
	_bilan = {"pique": 0.0, "remonte": 0.0, "vite": _normale, "dashs": 0}
	_rappeler([PIQUER, MONTER, DASH] if _case_du_dash() >= 0 else [PIQUER, MONTER], float(_fiche["rappel_s"]))


func finir() -> void:
	_oublier_le_rappel()
	_noter("vol de combat de %.1f s : piqué %.0f m, monté %.0f m, jusqu'à %.0f m/s, %d dash(s)" % [
		_temps, _bilan["pique"], _bilan["remonte"], _bilan["vite"], _bilan["dashs"]])


## Une image de plus, dash compris.
func passer(delta: float) -> void:
	_temps += delta


## La vitesse voulue à cette image. [param touches] : la direction demandée, à plat ;
## [param actuelle] : la vitesse de l'image d'avant.
func vitesse(touches: Vector3, actuelle: Vector3, delta: float) -> Vector3:
	var part := demande("zone_combat")
	_pique = part < 0.0 and _demande_du_regard(_fiche["zone_combat"]) < 0.0
	var voulue := 0.0
	if _pique:
		voulue = float(_fiche["chute_pique"]) * part
	elif part < 0.0:
		voulue = -_libre  # la touche seule : une descente tranquille, comme avant
	elif part > 0.0:
		# La réserve se dépense de plus en plus doucement : pas de décrochage.
		voulue = minf(float(_fiche["montee_max"]) * part, _libre + sqrt(2.0 * _joueur.gravite * _reserve()))
	var verticale := voulue
	# Les touches répondent d'un coup, comme avant ; un piqué se prend et se redresse.
	if maxf(absf(voulue), absf(actuelle.y)) > _libre + 0.01:
		verticale = move_toward(actuelle.y, voulue, float(_fiche["reactivite"]) * delta)
	verticale = minf(verticale, maxf((_depart + _libre * _temps - _joueur.global_position.y) / delta, 0.0))
	var plat := _a_plat(touches, voulue)
	return Vector3(plat.x, verticale, plat.z)


# Sans touche de course, il file devant lui autant qu'il pique ou qu'il monte au regard, et
# tant qu'il lui reste de l'élan. Lancé, « reculer » le freine d'abord ; il recule ensuite.
func _a_plat(touches: Vector3, voulue: float) -> Vector3:
	if touches == Vector3.ZERO:
		var aux_touches := Input.get_axis("descendre", "sauter") != 0.0 and not _pique
		var au_regard := 0.0 if aux_touches else minf(absf(voulue) / _libre, 1.0)
		return _joueur.devant() * allure * maxf(au_regard, minf(jauge() * 4.0, 1.0))
	if freine() and jauge() > 0.0:
		return _joueur.devant() * allure
	return touches * (minf(allure * float(_fiche["facteur_avance"]), float(_fiche["vitesse_max"])) if accelere() else allure)


# Les mètres que la vitesse en trop permet encore de monter.
func _reserve() -> float:
	return float(_fiche["part_regagnee"]) * maxf(allure * allure - _normale * _normale, 0.0) \
		/ (2.0 * _joueur.gravite)


## Pour un vol dont le nez suit lui-même le regard (soldat/pilotage_avion.gd) : dit s'il descend.
func descendre(oui: bool) -> void:
	_pique = oui


## Après le déplacement : piquer donne de la vitesse, monter en coûte.
func echanger(montee: float, delta: float) -> void:
	var carre := allure * allure
	if montee > 0.001:
		carre -= 2.0 * _joueur.gravite * montee / float(_fiche["part_regagnee"])
		_bilan["remonte"] += montee
		servir(MONTER)
	elif montee < -0.001:
		if _pique:
			carre -= 2.0 * _joueur.gravite * montee
			_bilan["pique"] -= montee
		servir(PIQUER)
	allure = clampf(sqrt(maxf(carre, 0.0)), _normale, float(_fiche["vitesse_max"]))
	if freine():
		allure = move_toward(allure, _normale, float(_fiche["frein"]) * delta)
	elif not _pique:
		allure = move_toward(allure, _normale, float(_fiche["ralentissement"]) * delta)
	_bilan["vite"] = maxf(_bilan["vite"], allure)


## Dans la descente qui suit le combat : sa vitesse verticale s'il pique (négative), sinon 0.
## On n'y remonte pas.
func pique_en_descente() -> float:
	var part := minf(demande("zone_combat"), 0.0)
	_pique = part < 0.0
	return float(_fiche["chute_pique"]) * part


## La vitesse gagnée : 0 à l'allure normale, 1 au plus vite.
func jauge() -> float:
	return clampf(inverse_lerp(_normale, float(_fiche["vitesse_max"]), allure), 0.0, 1.0)


## De combien le corps se penche en plus (radians) : le nez suit la trajectoire. [param chute] :
## la descente ordinaire (m/s), qui ne penche pas.
func penche(chute: float) -> float:
	var verticale := _joueur.velocity.y
	if verticale < 0.0:
		return deg_to_rad(_fiche["penche_pique_degres"]) * clampf((-verticale - chute) / float(_fiche["chute_pique"]), 0.0, 1.0)
	return -deg_to_rad(_fiche["penche_montee_degres"]) * minf(verticale / float(_fiche["montee_max"]), 1.0)


func compter_un_dash() -> void:
	_bilan["dashs"] = _bilan.get("dashs", 0) + 1
	servir(DASH)


# --- Le rappel des touches --------------------------------------------------------

# [param secondes] : INF, il reste jusqu'à ce que chaque geste ait servi.
func _rappeler(gestes: Array, secondes: float) -> void:
	var textes := {
		PIQUER: "Piquer : regarder en bas, ou %s" % _touche("descendre"),
		MONTER: "Monter : regarder en haut, ou %s" % _touche("sauter"),
		FERMER: "Fermer la voile : %s deux fois" % _touche("sauter"),
		DASH: "Dash : %d" % (_case_du_dash() + 1)}
	_rappels = {}
	for geste: String in gestes:
		_rappels[geste] = textes[geste]
	_rappel_reste = secondes
	_ecrire_le_rappel()
	if not _rappels.is_empty():
		_noter("touches rappelées : %s" % _rappel.text)


func _oublier_le_rappel() -> void:
	_rappels.clear()
	_ecrire_le_rappel()


func _case_du_dash() -> int:
	return get_node("/root/Joueur").personnage.sorts.obtenir_barre().find(DASH)


## [param geste] a servi : son rappel s'efface.
func servir(geste: String) -> void:
	if _rappels.erase(geste):
		_ecrire_le_rappel()


# « Fermer la voile » va sur une deuxième ligne : plus large, le rappel couvrirait le suivi
# des quêtes.
func _ecrire_le_rappel() -> void:
	_rappel.text = "   ·   ".join(_rappels.values()).replace("   ·   Fermer", "\nFermer")
	_rappel.visible = not _rappels.is_empty()


func _process(delta: float) -> void:
	if _rappels.is_empty():
		return
	_rappel_reste -= delta
	if _rappel_reste <= 0.0:
		_oublier_le_rappel()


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
