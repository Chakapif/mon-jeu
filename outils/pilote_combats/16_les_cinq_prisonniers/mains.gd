extends RefCounted
## =============================================================================
## mains.gd — Les mains d'un joueur : touches et souris, rien d'autre
## =============================================================================
## Pour les modules de combats des quêtes 16 et 17 (le combat final). Elles ne font que ce
## qu'un joueur fait : tenir et lâcher des touches, cliquer, glisser la souris bouton droit
## tenu pour tourner le héros et la vue. Elles ne lisent que pour savoir quoi envoyer (la
## touche d'une action, la case d'un sort dans la barre, où est un ennemi à l'écran).
##     var mains := Mains.new(pilote)     # pilote : outils/pilote_alpha.gd
##     mains.tic()                        # au début de chaque image physique
##     mains.courir(vers)                 # W, S, Q, E : huit directions, sans tourner
##     mains.tourner_vers_cap(cap)        # bouton droit tenu, la souris glisse
##     mains.lancer("blocage")            # la touche de sa case (1 à 9)
##     mains.designer(ennemi)             # clic droit bref sur lui, à l'écran
##     mains.lacher_tout()
## Chaque geste qui compte (sort, parade, dash, saut, clic) a sa ligne au journal du pilote.

const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const DEPLACEMENTS := ["avancer", "reculer", "pas_gauche", "pas_droite"]
const TOLERANCE_RAD := 0.06
const TOUR_MAX_RAD_S := 14.0     # un coup de souris : vite, mais pas d'un coup
const IMAGES_D_APPUI := 3        # un appui ne compte qu'à l'image d'après : gardé trois images

var pilote: Object
var _tenues := {}                # action -> tenue
var _a_lacher := {}              # action -> images avant de la lâcher
var _file: Array[Callable] = []  # un clic se fait en plusieurs images : une étape par image
var _droit_tenu := false
var _droit_glisse := 0.0         # pixels glissés depuis l'appui
var _cap_voulu := INF
var _gestes := 0
const TABS_AVANT_LE_CLIC := 4
var _tabs := 0                   # Tab pressés sans trouver l'ennemi voulu


func _init(le_pilote: Object) -> void:
	pilote = le_pilote
	var journal: Node = joueur().get_node_or_null("/root/Debug")
	if journal != null and journal.has_signal("ligne_notee"):
		journal.ligne_notee.connect(func(ligne: String) -> void:
			if ligne.contains("refus"):
				_dernier_refus = ligne)


func joueur() -> CharacterBody3D:
	return pilote._joueur


func combat() -> Node:
	return joueur().get_node("CombatJoueur")


func noter(texte: String) -> void:
	pilote._noter("combat final : " + texte)


## Au début de chaque image : les appuis finis sont lâchés, le clic en cours avance d'un pas,
## la vue continue de tourner vers le cap voulu.
func tic(delta: float) -> void:
	livrer()  # ce qu'un module aurait envoyé à l'image d'avant sans le livrer
	_verifier_les_sorts()
	_descendre_du_dragon(delta)
	for action: String in _a_lacher.keys():
		_a_lacher[action] -= 1
		if _a_lacher[action] <= 0:
			_a_lacher.erase(action)
			tenir(action, false)
	if not _file.is_empty():
		var pas: Callable = _file.pop_front()
		pas.call()
		return
	_tourner(delta)


func occupees() -> bool:
	return not _file.is_empty()


## À la fin de chaque pas de physique : les touches qui viennent d'être envoyées arrivent au jeu
## maintenant. Godot les garde sinon jusqu'à l'image suivante, plusieurs pas plus tard quand le
## jeu est accéléré.
static var livre_a_chaque_pas := true


func livrer() -> void:
	if livre_a_chaque_pas:
		Input.flush_buffered_events()


# --- Touches -------------------------------------------------------------------------

func _code(action: String) -> int:
	for evenement in InputMap.action_get_events(action):
		if evenement is InputEventKey:
			var touche := evenement as InputEventKey
			return touche.physical_keycode if touche.physical_keycode != KEY_NONE else touche.keycode
	return KEY_NONE


func tenir(action: String, tenue: bool) -> void:
	if bool(_tenues.get(action, false)) == tenue:
		return
	var code := _code(action)
	if code == KEY_NONE:
		return
	_tenues[action] = tenue
	pilote._touche(code, tenue)


func touches_tenues() -> String:
	var tenues: Array = []
	for action: String in _tenues:
		if _tenues[action]:
			tenues.append(action)
	return ",".join(tenues) if not tenues.is_empty() else "aucune"


func tenue(action: String) -> bool:
	return bool(_tenues.get(action, false))


## Un appui bref ; faux si la touche est encore tenue d'un appui d'avant.
func appuyer(action: String) -> bool:
	if "_appuis" in pilote:
		pilote._appuis += 1
	if tenue(action):
		return false
	tenir(action, true)
	_a_lacher[action] = IMAGES_D_APPUI
	return true


## Pour vivres_10_13.gd (le sac, une potion), qui a les mêmes noms que mains_10_13.gd.
func taper(action: String) -> void:
	appuyer(action)


func _hud() -> Node:
	return pilote._hud()


## Un clic bref sur ce point de l'écran, avec ce bouton : une case du sac.
func clic_ecran(ecran: Vector2, bouton: MouseButton) -> void:
	if _droit_tenu:
		_lacher_le_droit()
		_file.append(func() -> void: pass)
	_file.append(func() -> void: _glisser(Vector2.ZERO, ecran))
	_file.append(func() -> void: _bouton(bouton, true, ecran))
	_file.append(func() -> void: _bouton(bouton, false, ecran))
	_gestes += 1


func sauter() -> bool:
	if not appuyer("sauter"):
		return false
	_gestes += 1
	noter("saute en %s" % _ici())
	return true


## Ce sort est dans une case de sa barre.
func a_sort(sort: String) -> bool:
	return pilote._personnage().sorts.obtenir_barre().find(sort) in range(9)


## La touche de la case de ce sort. Faux s'il n'est pas dans la barre, recharge encore ou si la
## touche vient d'être pressée : comme un joueur qui voit la case grise.
func lancer(sort: String) -> bool:
	var barre: Array = pilote._personnage().sorts.obtenir_barre()
	var case := barre.find(sort)
	if case < 0 or case >= 9:
		return false
	if combat().recharge_restante(sort) > 0.0:
		return false
	# Un tir en cours : le jeu garde la touche et fait partir le dash à la fin du geste, tourné
	# ailleurs, parfois vers un trou (045205). Il attend, et le demande s'il le faut encore.
	if sort in ESQUIVES and combat().en_action() and not combat().incante():
		return false
	if not appuyer("sort_%d" % (case + 1)):
		return false
	_gestes += 1
	_verifs.append({"sort": sort, "case": case, "dans": IMAGES_DE_VERIF})
	return true


## Une touche de sort pressée a-t-elle fait quelque chose, quelques images plus tard ? Le
## journal ne garde que ce qui part, et, au plus toutes les deux secondes, pourquoi rien.
const IMAGES_DE_VERIF := 6
const ESQUIVES := ["dash", "roulade"]
var _verifs: Array[Dictionary] = []
var partis := 0
var sans_effet := 0
var _sans_effet_note := -INF
var _dernier_refus := ""   # ce que le jeu a répondu à la dernière touche refusée (son journal)


func _verifier_les_sorts() -> void:
	for v: Dictionary in _verifs.duplicate():
		v["dans"] -= 1
		if v["dans"] > 0:
			continue
		_verifs.erase(v)
		var c := combat()
		var sort: String = v["sort"]
		if c.recharge_restante(sort) > 0.0 or c.en_action() or c.bouclier_leve():
			partis += 1
			noter("touche %d (%s) : parti en %s" % [v["case"] + 1, sort, _ici()])
			continue
		sans_effet += 1
		if pilote._temps - _sans_effet_note < 2.0:
			continue
		_sans_effet_note = pilote._temps
		noter("touche %d (%s) : rien (%d fois) | %s" % [v["case"] + 1, sort, sans_effet, _pourquoi_rien(v["case"])])


func _pourquoi_rien(case: int) -> String:
	var c := combat()
	var cible: Node = cible_actuelle()
	var hud: Node = pilote._hud() if pilote.has_method("_hud") else null
	var dans_hud := "?"
	if hud != null and hud.get("emplacements_sorts") != null:
		var cases: Array = hud.emplacements_sorts
		dans_hud = "%d cases" % cases.size()
		if case < cases.size() and cases[case].sort_actuel is Dictionary:
			dans_hud += ", case = " + str(cases[case].sort_actuel.get("id", "vide"))
	var focus: Control = joueur().get_viewport().gui_get_focus_owner()
	return "%s | cible %s | mana %d | hud %s | focus %s | tenues %s | droit tenu %s" % [
		_dernier_refus if _dernier_refus != "" else "aucun refus au journal",
		cible.name if is_instance_valid(cible) else "aucune", int(c.stats.mana_courante),
		dans_hud, focus.name if focus != null else "aucun", touches_tenues(), _droit_tenu]


## Les touches voulues à cette image (un pilote qui « lâche tout, puis appuie » à chaque image) :
## vouloir() les note, appliquer() tient celles-là et lâche les autres de la liste, une seule
## fois par image : pas d'appui ni de relâchement en trop.
var _voulues := {}


func vouloir(action: String) -> void:
	_voulues[action] = true


func voulue(action: String) -> bool:
	return _voulues.has(action)


func appliquer(gerees: Array) -> void:
	for action: String in gerees:
		if not _a_lacher.has(action):
			tenir(action, _voulues.has(action))
	_voulues.clear()


## W, S, Q, E : la plus proche des huit directions, par rapport au cap ; zéro : tout lâché.
func courir(vers: Vector3) -> void:
	var plat := Vector3(vers.x, 0.0, vers.z)
	if plat.length() < 0.01:
		arreter()
		return
	plat = _de_cote(plat)
	var devant: Vector3 = joueur().devant()
	var droite := devant.cross(Vector3.UP)
	courir_huitieme(posmod(roundi(atan2(plat.dot(droite), plat.dot(devant)) / (PI / 4.0)), 8))


# Il court depuis une seconde et demie sans faire un demi-mètre (un corps du décor dans un couloir, un
# coin) et personne ne se bat : un pas de côté d'une seconde, d'un bord puis de l'autre, et il dit où.
const COINCE_S := 1.5
const COTE_S := 0.9
var _pousse_ou := Vector3.INF
var _pousse_a := 0.0
var _pousse_vu := -100.0
var _cote_a := -100.0
var _cote := 1.2


func _de_cote(plat: Vector3) -> Vector3:
	var t := Engine.get_physics_frames() / 60.0
	var ici := joueur().global_position
	if t - _cote_a < COTE_S:
		_pousse_vu = t
		return plat.rotated(Vector3.UP, _cote)
	if t - _pousse_vu > 0.2 or _pousse_ou == Vector3.INF or ici.distance_to(_pousse_ou) > 0.5:
		_pousse_ou = ici
		_pousse_a = t
	_pousse_vu = t
	if t - _pousse_a < COINCE_S or not pilote.has_method("_ennemi_eveille") or pilote._ennemi_eveille(15.0) != null or ici.y > 300.0:
		return plat
	var devant_lui: String = pilote._obstacle_vers(ici + plat.normalized() * 2.0)
	if devant_lui.count("rien à") >= 2:
		_pousse_a = t  # rien devant : étourdi, emporté, au bord d'une île… ce n'est pas un obstacle
		return plat
	_cote = -_cote
	_cote_a = t
	_pousse_ou = Vector3.INF
	var dit := "PAS DE CÔTÉ | %s | en %s | à %s | devant : %s" % [pilote.get("_cle_en_cours"), str(ici.snappedf(0.01)),
		"gauche" if _cote > 0.0 else "droite", devant_lui]
	print(dit)
	pilote._noter(dit)
	return plat.rotated(Vector3.UP, _cote)


## Le sens, dans le monde, du huitième [param h] : 0 devant (W), 2 à droite (E), 4 derrière
## (S), 6 à gauche (Q), les autres entre deux (deux touches).
func sens(h: int) -> Vector3:
	var devant: Vector3 = joueur().devant()
	devant = Vector3(devant.x, 0.0, devant.z).normalized()
	var droite := devant.cross(Vector3.UP)
	var angle := h * PI / 4.0
	return devant * cos(angle) + droite * sin(angle)


func courir_huitieme(h: int) -> void:
	h = posmod(h, 8)
	tenir("avancer", h in [7, 0, 1])
	tenir("reculer", h in [3, 4, 5])
	tenir("pas_droite", h in [1, 2, 3])
	tenir("pas_gauche", h in [5, 6, 7])


func arreter() -> void:
	for action: String in DEPLACEMENTS:
		tenir(action, false)


func en_mouvement() -> bool:
	return DEPLACEMENTS.any(func(a: String) -> bool: return tenue(a))


# --- Souris ----------------------------------------------------------------------------

func _centre() -> Vector2:
	return joueur().get_viewport().get_visible_rect().size / 2.0


func _bouton(bouton: MouseButton, enfonce: bool, ou: Vector2) -> void:
	var clic := InputEventMouseButton.new()
	clic.button_index = bouton
	clic.pressed = enfonce
	clic.position = ou
	clic.global_position = ou
	clic.button_mask = MOUSE_BUTTON_MASK_RIGHT if enfonce and bouton == MOUSE_BUTTON_RIGHT else 0
	_envoyer(clic)


## Faux : comme avant, par la fenêtre (pour comparer, mesure_quete_16.gd).
static var souris_a_l_echelle := true


# Godot prend un geste de souris pour des points de la fenêtre et le met à l'échelle du jeu
# (1280 sur 720). Sans écran, la fenêtre fait 64 points : un glissé tournait le héros vingt fois
# trop et un clic tombait hors de l'image. Les points du jeu sont donc mis à l'échelle de la
# fenêtre d'abord. Par Input, pas par la vue : la caméra lâche un bouton qu'Input ne sait pas tenu.
func _envoyer(evenement: InputEvent) -> void:
	if souris_a_l_echelle:
		evenement = evenement.xformed_by(joueur().get_tree().root.get_final_transform())
	Input.parse_input_event(evenement)


func _glisser(relatif: Vector2, ou: Vector2) -> void:
	var mouvement := InputEventMouseMotion.new()
	mouvement.relative = relatif
	mouvement.position = ou
	mouvement.global_position = ou
	mouvement.button_mask = MOUSE_BUTTON_MASK_RIGHT if _droit_tenu else 0
	_envoyer(mouvement)


## Le cap que le héros doit prendre ; la souris glisse, bouton droit tenu, jusqu'à lui.
func tourner_vers_cap(cap: float) -> void:
	_cap_voulu = cap


func tourner_vers(point: Vector3) -> void:
	var vers := point - joueur().global_position
	if Vector2(vers.x, vers.z).length() > 0.3:
		_cap_voulu = atan2(vers.x, vers.z)


func cap_atteint() -> bool:
	return _cap_voulu == INF or absf(angle_difference(joueur().cap, _cap_voulu)) <= TOLERANCE_RAD


# Bouton droit tenu, comme un joueur qui garde la main sur la souris : il n'est lâché que
# pour un clic, ou à la fin. Jamais lâché sans avoir glissé : ce serait un clic bref, qui
# prendrait ou perdrait une cible.
func cap_voulu_texte() -> String:
	return "aucun" if _cap_voulu == INF else "%.2f" % _cap_voulu


func _tourner(delta: float) -> void:
	if _cap_voulu == INF:
		return
	var ecart := angle_difference(joueur().cap, _cap_voulu)
	if not _droit_tenu:
		if absf(ecart) <= TOLERANCE_RAD:
			return
		_droit_tenu = true
		_droit_glisse = 0.0
		_bouton(MOUSE_BUTTON_RIGHT, true, _centre())
		return  # l'appui d'abord, le glissé à l'image suivante
	var seuil := float(Catalogue.reglage("souris_seuil_rotation_px"))
	if absf(ecart) <= TOLERANCE_RAD and _droit_glisse > seuil:
		return
	var rig: Node = joueur().camera_rig
	var sensibilite: float = maxf(float(rig.get("sensibilite")), 0.0001)
	var pas := clampf(ecart, -TOUR_MAX_RAD_S * delta, TOUR_MAX_RAD_S * delta)
	var pixels := -pas / sensibilite
	if _droit_glisse <= seuil:
		pixels += (signf(pixels) if pixels != 0.0 else 1.0) * (seuil + 1.0)  # le début d'un glissé ne tourne rien
	_droit_glisse += absf(pixels)
	_glisser(Vector2(pixels, 0.0), _centre())


## La main quitte la souris : plus de cap voulu, bouton droit lâché. Pour ce qui se conduit au
## clavier : un cap gardé d'avant se battrait contre les touches.
func lacher_la_souris() -> void:
	_cap_voulu = INF
	if _file.is_empty():
		_lacher_le_droit()


func _lacher_le_droit() -> void:
	if not _droit_tenu:
		return
	_droit_tenu = false
	_bouton(MOUSE_BUTTON_RIGHT, false, _centre())


## Un clic droit bref sur lui, là où il est à l'écran : il est désigné et l'arme le vise.
## Faux s'il n'est pas à l'écran.
func designer(cible: Node3D) -> bool:
	if not is_instance_valid(cible) or occupees():
		return false
	if cible_actuelle() == cible:
		_tabs = 0
		return true
	# Tab d'abord, comme un joueur au clavier ; s'il ne le trouve pas, un clic droit sur lui.
	if _tabs < TABS_AVANT_LE_CLIC and Catalogue.systeme_actif("ciblage_tab"):
		if not appuyer("cible_suivante"):
			return false
		_tabs += 1
		_gestes += 1
		noter("Tab : cherche %s (%d)" % [cible.name, _tabs])
		return true
	_tabs = 0
	var camera := joueur().get_viewport().get_camera_3d()
	if camera == null:
		return false
	var haut = cible.get("hauteur_visee")
	var point: Vector3 = cible.global_position + Vector3.UP * (float(haut) * 0.6 if haut != null else 1.0)
	if camera.is_position_behind(point):
		return false
	var ecran := camera.unproject_position(point)
	if not joueur().get_viewport().get_visible_rect().has_point(ecran):
		return false
	return _cliquer_droit(ecran, "désigne %s" % cible.name)


func cible_actuelle() -> Node3D:
	var ciblage := joueur().get_node_or_null("Ciblage")
	return ciblage.cible_actuelle() if ciblage != null else null


## Ce que le script de l'étape en cours garde sous ce nom (histoire.gd tient ses scripts par
## étape) : un nœud du jeu, lu, jamais touché ; null s'il n'y est pas ou plus.
func du_script_d_etape(propriete: String) -> Node:
	var histoire: Object = pilote._histoire
	if not is_instance_valid(histoire) or not (histoire.get("_scripts") is Dictionary):
		return null
	var fait: Variant = histoire._scripts.get(histoire.deroulement.cle_de_l_etape())
	if not (fait is Object) or not is_instance_valid(fait):
		return null
	var valeur: Variant = (fait as Object).get(propriete)
	if not is_instance_valid(valeur) or not valeur is Node:
		return null  # validité d'abord : « is » sur un nœud libéré est une erreur
	return valeur if (valeur as Node).is_inside_tree() else null


## Un clic droit bref dans le ciel : plus de cible.
func perdre_la_cible() -> void:
	if occupees():
		return
	var ecran := Vector2(_centre().x, 4.0)
	_cliquer_droit(ecran, "clic dans le vide : plus de cible")


## Faux : son dragon est sous le curseur (il change de forme, le joueur le voit), et ce clic
## l'aurait fait monter dessus en plein combat.
func _cliquer_droit(ecran: Vector2, pourquoi: String) -> bool:
	if _dragon_sous(ecran):
		noter("%s : pas de clic, son dragon est devant" % pourquoi)
		return false
	var etait_tenu := _droit_tenu
	if etait_tenu:
		_lacher_le_droit()
		_file.append(func() -> void: pass)  # une image entre le glissé et le clic
	_file.append(func() -> void: _glisser(Vector2.ZERO, ecran))
	_file.append(func() -> void:
		if _dragon_sous(ecran):  # il bouge : il est passé devant depuis
			_file.clear()
			noter("clic retenu : son dragon est passé devant")
			return
		_bouton(MOUSE_BUTTON_RIGHT, true, ecran))
	_file.append(func() -> void: _bouton(MOUSE_BUTTON_RIGHT, false, ecran))
	_gestes += 1
	noter("%s (clic droit en %.0f, %.0f)" % [pourquoi, ecran.x, ecran.y])
	return true


# --- Son dragon --------------------------------------------------------------------------

## Le dragon né de l'œuf suit le héros jusque dans l'arène. En selle, ni parade, ni esquive, ni
## potion : le héros y est resté 140 s, et il est mort avec trente potions (051168).
const AUTOUR_DU_CLIC := [Vector2.ZERO, Vector2(30, 0), Vector2(-30, 0), Vector2(0, 30), Vector2(0, -30)]
const REDEMANDE_S := 2.0
var _en_selle_s := 0.0


func _dragon() -> Node3D:
	return joueur().get_tree().get_first_node_in_group("dragon_allie") as Node3D


func _dragon_sous(ecran: Vector2) -> bool:
	var dragon := _dragon()
	return dragon != null and dragon.a_portee() and AUTOUR_DU_CLIC.any(func(ecart: Vector2) -> bool:
		return ToucheFouiller.sous(joueur(), ecran + ecart) == dragon)


# F : le dragon se pose, le héros met pied à terre. Pas au-dessus du vide.
func _descendre_du_dragon(delta: float) -> void:
	var dragon := _dragon()
	if dragon == null or not dragon.en_selle:
		_en_selle_s = 0.0
		return
	_en_selle_s += delta
	if _en_selle_s < 0.8 or not _sol_dessous():
		return
	if fouiller():
		_en_selle_s = 0.8 - REDEMANDE_S
		noter("en selle en plein combat : il descend de son dragon")


func _sol_dessous() -> bool:
	var ici := joueur().global_position
	return not joueur().get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		ici + Vector3.UP, ici + Vector3.DOWN * 30.0, 1, [joueur().get_rid()])).is_empty()


func fouiller() -> bool:
	if not appuyer("fouiller"):
		return false
	_gestes += 1
	noter("touche F en %s" % _ici())
	return true


func lacher_tout() -> void:
	for action: String in _tenues.keys():
		tenir(action, false)
	_a_lacher.clear()
	_file.clear()
	_lacher_le_droit()
	_cap_voulu = INF


func gestes() -> int:
	return _gestes


func _ici() -> String:
	var p := joueur().global_position
	return "(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]
