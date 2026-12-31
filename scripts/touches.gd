extends Node
## =============================================================================
## touches.gd — Les touches du joueur (autoload « Touches »)
## =============================================================================
## Les actions sont celles d'InputMap (project.godot) : le jeu ne lit plus une touche lui-même,
## il demande l'action. Ici, ce que le joueur a changé : chargé au démarrage, posé dans InputMap,
## écrit dans son fichier à lui (touches.json, « fichier »), à part de la partie : la mort du
## héros, une nouvelle partie ou une vieille sauvegarde n'y touchent pas. Seules les actions
## changées y sont écrites : une nouvelle version garde les siennes, et donne les nouvelles.
## Un fichier abîmé, ou une ligne abîmée, remet celles d'origine, sans planter.
## Une touche se retient par sa place (physical_keycode) : le nom affiché est celui du clavier
## du joueur (noms_de_touches.gd). Un bouton de souris aussi, sauf ceux de la caméra et du tir.
## Les thèmes et les contextes (« avec ») de l'onglet Touches : touches.json. Un thème
## « montre_si » est une surprise : caché, et jamais nommé, tant que le joueur ne l'a pas trouvé. Deux actions
## d'un même contexte ne peuvent pas partager une touche sans que le menu le dise.

signal changees(action: String)

const NomsDeTouches := preload("res://scripts/noms_de_touches.gd")
const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")

const REGLAGES := "res://scripts/bdd/data/touches.json"
const VERSION := 1

var reglages: Dictionary = {}
var chemin := "user://touches.cfg"
## Le joueur a déjà eu en main ce que montre un thème « montre_si » (ex. « arme »).
var vus: Dictionary = {}
## Les surprises pas encore trouvées dont le joueur a pris la touche : elles en ont reçu une
## libre, en silence (rien au journal, que le joueur peut lire). Dites quand elles se montrent.
var relogees: Dictionary = {}
## Celles qui viennent de se montrer avec une autre touche : la page le dit, une fois.
var a_dire: Array[String] = []


func _ready() -> void:
	reglages = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
	reglages["themes"] = VersionJoueurs.themes_des_touches(reglages["themes"])  # version des joueurs seulement
	chemin = reglages["fichier"]
	charger()


func _noter(message: String) -> void:
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("touches", message)


# --- Les thèmes ------------------------------------------------------------------------

func themes() -> Array:
	return reglages["themes"]


## Ce que voit le joueur dans l'onglet : sans « montre_si », ou s'il l'a déjà vu.
func themes_montres() -> Array:
	return themes().filter(func(t: Dictionary) -> bool: return not t.has("montre_si") or vus.get(t["montre_si"], false))


## Une surprise (« montre_si ») que le joueur n'a pas encore trouvée : sa ligne ne se montre
## nulle part, et rien ne la nomme, pas même un conflit.
func cachee(action: String) -> bool:
	for theme: Dictionary in themes():
		if theme.has("montre_si") and theme["actions"].any(func(a: Array) -> bool: return a[0] == action):
			return not vus.get(theme["montre_si"], false)
	return false


func ligne(action: String) -> Dictionary:
	for theme: Dictionary in themes():
		for a: Array in theme["actions"]:
			if a[0] == action:
				return {"action": action, "nom": a[1], "theme": theme["titre"],
					"avec": a[2] if a.size() > 2 else theme["avec"]}
	return {}


func toutes() -> PackedStringArray:
	var liste: PackedStringArray = []
	for theme: Dictionary in themes():
		for a: Array in theme["actions"]:
			liste.append(a[0])
	return liste


# --- Les évènements --------------------------------------------------------------------

func origine(action: String) -> Array:
	var reglage: Variant = ProjectSettings.get_setting("input/" + action)
	return (reglage["events"] as Array).duplicate() if reglage is Dictionary else []


func evenements(action: String) -> Array:
	return InputMap.action_get_events(action) if InputMap.has_action(action) else []


func d_origine(action: String) -> bool:
	return _ecrire(evenements(action)) == _ecrire(origine(action))


## Ce qu'on peut prendre d'un appui : une touche (sa place, Alt et Ctrl) ou un bouton de souris.
## null : rien à prendre (modificateur seul, bouton de la caméra, relâchement).
func depuis_appui(appui: InputEvent, action := "") -> InputEvent:
	if appui is InputEventKey and appui.pressed and not appui.echo:
		var place: Key = appui.physical_keycode if appui.physical_keycode != KEY_NONE else appui.keycode
		if place in [KEY_ALT, KEY_CTRL, KEY_META, KEY_NONE]:
			return null
		var touche := InputEventKey.new()
		touche.physical_keycode = place
		touche.alt_pressed = appui.alt_pressed
		touche.ctrl_pressed = appui.ctrl_pressed
		return touche
	if appui is InputEventMouseButton and appui.pressed:
		if not prend_la_souris(action) or int(appui.button_index) in reglages["souris_interdites"]:
			return null
		var bouton := InputEventMouseButton.new()
		bouton.button_index = appui.button_index
		return bouton
	return null


## Un bouton de souris (milieu, côtés) peut-il servir à [param action] ?
func prend_la_souris(action: String) -> bool:
	return not action in reglages["clavier_seul"]


func meme(a: InputEvent, b: InputEvent) -> bool:
	return _un(a) == _un(b)


## Les actions d'un même contexte que [param action] qui ont déjà [param evenement].
func conflits(action: String, evenement: InputEvent) -> PackedStringArray:
	var avec: Array = ligne(action).get("avec", [])
	var trouves: PackedStringArray = []
	for autre in toutes():
		if autre == action or not (ligne(autre)["avec"] as Array).any(func(c: String) -> bool: return c in avec):
			continue
		if evenements(autre).any(func(e: InputEvent) -> bool: return meme(e, evenement)):
			trouves.append(autre)
	return trouves


# --- Changer ---------------------------------------------------------------------------

## [param action] prend [param evenement], et lui seul. Les conflits sont au menu de les dire.
func changer(action: String, evenement: InputEvent, pourquoi := "menu") -> void:
	var avant := nom(action)
	_poser(action, [evenement])
	_faire_ceder(action)
	_noter("%s (%s) : %s → %s (%s)" % [ligne(action).get("nom", action), action, avant, nom(action), pourquoi])
	sauver()
	changees.emit(action)


## [param action] prend [param evenement] ; [param autre], qui l'avait, prend les touches
## qu'avait [param action].
func echanger(action: String, autre: String, evenement: InputEvent) -> void:
	var siennes := evenements(action).duplicate()
	var avant := [nom(action), nom(autre)]
	_poser(action, [evenement])
	var reste := evenements(autre).filter(func(e: InputEvent) -> bool: return not meme(e, evenement))
	_poser(autre, reste + siennes.filter(func(e: InputEvent) -> bool: return not meme(e, evenement)))
	_faire_ceder(action)
	_faire_ceder(autre)
	_noter("échange : %s %s → %s ; %s %s → %s" % [action, avant[0], nom(action), autre, avant[1], nom(autre)])
	sauver()
	changees.emit(action)
	changees.emit(autre)


func remettre(action: String) -> void:
	var avant := nom(action)
	_poser(action, origine(action))
	_faire_ceder(action)
	_noter("%s remise d'origine : %s → %s" % [action, avant, nom(action)])
	sauver()
	changees.emit(action)


func remettre_tout() -> void:
	var changes: PackedStringArray = []
	for action in toutes():
		if not d_origine(action):
			if not cachee(action):  # une surprise relogée revient aussi, sans être nommée
				changes.append("%s %s → %s" % [action, nom(action), _noms(origine(action))])
			_poser(action, origine(action))
	relogees.clear()
	_noter("toutes remises d'origine : %s" % ("; ".join(changes) if not changes.is_empty() else "aucune n'était changée"))
	sauver()
	changees.emit("")


func _poser(action: String, liste: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	InputMap.action_erase_events(action)
	for e: InputEvent in liste:
		InputMap.action_add_event(action, e)


## Le joueur a eu en main ce que montre un thème : il le voit désormais au menu.
func voir(quoi: String) -> void:
	if vus.get(quoi, false):
		return
	vus[quoi] = true
	_noter("thème « %s » montré au menu : le joueur l'a trouvé" % quoi)
	for action: String in relogees.keys():
		if not cachee(action):
			relogees.erase(action)
			a_dire.append(action)
			_noter("%s (%s) se montre avec %s : sa touche d'avant était prise" % [ligne(action)["nom"], action, nom(action)])
	sauver()


## Les surprises pas encore trouvées qui tiennent une touche de [param action] la lui cèdent :
## elles gardent leurs autres touches, ou en reçoivent une libre. Rien au journal.
func _faire_ceder(action: String) -> void:
	for e: InputEvent in evenements(action):
		for autre in conflits(action, e):
			if not cachee(autre):
				continue
			var reste := evenements(autre).filter(func(x: InputEvent) -> bool: return not meme(x, e))
			if reste.is_empty():
				var libre := _une_libre(autre)
				if libre != null:
					reste = [libre]
			_poser(autre, reste)
			relogees[autre] = true


## Une touche de « libres » (touches.json) que personne du même contexte que [param action] n'a.
func _une_libre(action: String) -> InputEvent:
	for code: Variant in reglages["libres"]:
		var touche := InputEventKey.new()
		touche.physical_keycode = int(code) as Key
		if conflits(action, touche).is_empty():
			return touche
	return null


func _noms(liste: Array) -> String:
	var noms: PackedStringArray = []
	for e: InputEvent in liste:
		noms.append(nom_de(e))
	return " ou ".join(noms) if not noms.is_empty() else "—"


# --- Les noms --------------------------------------------------------------------------

## Le nom de chaque touche de [param action], sur ce clavier : « G ou 2 ».
func nom(action: String) -> String:
	var noms: PackedStringArray = []
	for e: InputEvent in evenements(action):
		noms.append(nom_de(e))
	return " ou ".join(noms) if not noms.is_empty() else "—"


func nom_de(e: InputEvent) -> String:
	return NomsDeTouches.de_l_evenement(e)


# --- Le fichier ------------------------------------------------------------------------

func sauver() -> void:
	var fichier := ConfigFile.new()
	fichier.set_value("touches", "version", VERSION)
	var changes := 0
	for action in toutes():
		# Vide : le chat les a retirées le temps d'écrire (terminal_test.gd), rien à garder.
		if not d_origine(action) and not evenements(action).is_empty():
			fichier.set_value("actions", action, _ecrire(evenements(action)))
			changes += 0 if cachee(action) else 1
	for quoi: String in vus:
		fichier.set_value("vus", quoi, vus[quoi])
	for action: String in relogees:
		fichier.set_value("relogees", action, true)
	fichier.set_value("touches", "a_dire", a_dire)
	var erreur := fichier.save(chemin)
	_noter("écrites dans %s : %d changée%s%s" % [chemin, changes, "s" if changes > 1 else "",
		"" if erreur == OK else " — ÉCHEC %s" % error_string(erreur)])


## Pose dans InputMap les touches du fichier. Sans fichier, ou abîmé : celles d'origine.
func charger() -> void:
	for action in toutes():
		_poser(action, origine(action))
	vus = {}
	relogees = {}
	a_dire.clear()
	if not FileAccess.file_exists(chemin):
		_noter("aucun fichier %s : touches d'origine" % chemin)
		return
	var fichier := ConfigFile.new()
	var erreur := fichier.load(chemin)
	if erreur == OK and not fichier.has_section_key("touches", "version"):
		erreur = ERR_FILE_CORRUPT
	if erreur != OK:
		_noter("fichier %s abîmé (%s) : touches d'origine, il sera réécrit au prochain changement" % [chemin, error_string(erreur)])
		return
	# Les surprises trouvées d'abord : celles qui ne le sont pas ne sont jamais nommées.
	if fichier.has_section("vus"):
		for quoi in fichier.get_section_keys("vus"):
			if fichier.get_value("vus", quoi) is bool:
				vus[quoi] = fichier.get_value("vus", quoi)
	var prises: PackedStringArray = []
	var ecartees: PackedStringArray = []
	if fichier.has_section("actions"):
		for action in fichier.get_section_keys("actions"):
			var lues := _lire(fichier.get_value("actions", action), action)
			if not InputMap.has_action(action) or not action in toutes():
				ecartees.append("%s (action inconnue de cette version)" % action)
			elif lues.is_empty():
				if not cachee(action):
					ecartees.append("%s (abîmée : celle d'origine)" % action)
			else:
				_poser(action, lues)
				if not cachee(action):
					prises.append("%s %s" % [action, nom(action)])
	if fichier.has_section("relogees"):
		for action in fichier.get_section_keys("relogees"):
			if action in toutes():
				relogees[action] = true
	var dites: Variant = fichier.get_value("touches", "a_dire", [])
	if dites is Array:
		a_dire.assign((dites as Array).filter(func(a: Variant) -> bool: return a is String and a in toutes()))
	_noter("lues dans %s (version %s) : %s%s ; vus : %s" % [chemin, str(fichier.get_value("touches", "version", "?")),
		"; ".join(prises) if not prises.is_empty() else "aucune changée",
		"" if ecartees.is_empty() else " ; écartées : " + ", ".join(ecartees), ", ".join(vus.keys()) if not vus.is_empty() else "rien"])


func _un(e: InputEvent) -> Dictionary:
	if e is InputEventKey:
		return {"touche": int(e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode),
			"alt": e.alt_pressed, "ctrl": e.ctrl_pressed}
	if e is InputEventMouseButton:
		return {"souris": int(e.button_index)}
	return {"autre": e.as_text()}


func _ecrire(liste: Array) -> Array:
	return liste.map(_un)


## La liste lue, ou vide si une seule de ses touches est abîmée.
func _lire(valeur: Variant, action: String) -> Array:
	if not valeur is Array or (valeur as Array).is_empty():
		return []
	var liste: Array = []
	for d: Variant in valeur:
		if not d is Dictionary:
			return []
		if d.get("touche") is int and int(d["touche"]) > 0 and d.get("alt", false) is bool and d.get("ctrl", false) is bool:
			var touche := InputEventKey.new()
			touche.physical_keycode = int(d["touche"]) as Key
			touche.alt_pressed = d.get("alt", false)
			touche.ctrl_pressed = d.get("ctrl", false)
			liste.append(touche)
		elif d.get("souris") is int and not int(d["souris"]) in reglages["souris_interdites"] and int(d["souris"]) > 0 \
				and prend_la_souris(action):
			var bouton := InputEventMouseButton.new()
			bouton.button_index = int(d["souris"]) as MouseButton
			liste.append(bouton)
		else:
			return []
	return liste
