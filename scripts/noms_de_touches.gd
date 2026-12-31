extends RefCounted
## =============================================================================
## noms_de_touches.gd — Ce qui est écrit sur la touche de ce clavier
## =============================================================================
## Un texte qui parle d'une touche ne l'écrit jamais lui-même : il la nomme, et le jeu la lit
## dans ses réglages. W d'un clavier anglais est Z chez nous, et un sort change de case.
##     NomsDeTouches.dans("Avance : {avancer}. Esquive : {sort:dash}", barre)
## {avancer pas_gauche} : des actions de project.godot ; {sort:dash} : la touche de sa case ;
## {cle:H} : une touche nommée par sa place sur un clavier anglais.

const INCONNUE := "?"
## Les touches qui ne portent pas une lettre, écrites comme sur un clavier suisse ou français.
const EN_FRANCAIS := {KEY_SPACE: "Espace", KEY_ESCAPE: "Échap", KEY_SHIFT: "Maj", KEY_TAB: "Tab",
	KEY_ENTER: "Entrée", KEY_BACKSPACE: "Retour arrière", KEY_CTRL: "Ctrl", KEY_ALT: "Alt",
	KEY_LEFT: "Flèche gauche", KEY_RIGHT: "Flèche droite", KEY_UP: "Flèche haut", KEY_DOWN: "Flèche bas",
	KEY_DELETE: "Suppr", KEY_INSERT: "Inser", KEY_HOME: "Début", KEY_END: "Fin",
	KEY_PAGEUP: "Page haut", KEY_PAGEDOWN: "Page bas", KEY_CAPSLOCK: "Verr. maj"}
const SOURIS := {MOUSE_BUTTON_MIDDLE: "Clic milieu", MOUSE_BUTTON_XBUTTON1: "Souris 4",
	MOUSE_BUTTON_XBUTTON2: "Souris 5"}

## Les touches que le chat retire aux actions pendant qu'on y écrit (terminal_test.gd), {action: évènements} : ce sont
## toujours celles du joueur. Sans elles, un texte récrit pendant ce temps disait « Marche : ? », et le gardait.
static var gardees_par_le_chat := {}

static var _citation := RegEx.create_from_string("\\{(?:(sort|cle):)?([\\w ]+)\\}")


## [param texte] avec ses touches ; [param barre] : les sorts du héros, une case chacun.
static func dans(texte: String, barre: Array) -> String:
	for citation in _citation.search_all(texte):
		var nom := citation.get_string(2)
		var genre := citation.get_string(1)
		if genre == "" and not Array(nom.split(" ", false)).any(InputMap.has_action):
			continue  # {niveau}, {avec} : un autre texte à trous, pas une touche
		texte = texte.replace(citation.get_string(), du_sort(nom, barre) if genre == "sort"
			else de_la_place(nom) if genre == "cle" else des_actions(nom.split(" ", false)))
	return texte


static func du_sort(id: String, barre: Array) -> String:
	var case := barre.find(id)
	return de_la_case(case) if case >= 0 else INCONNUE


## La touche de la case [param case] (0 : la première) de la barre de sorts.
static func de_la_case(case: int) -> String:
	return des_actions(["sort_%d" % (case + 1)]) if case < 9 else INCONNUE


static func de_la_place(nom: String) -> String:
	return lettre(OS.find_keycode_from_string(nom))


static func des_actions(actions: Array) -> String:
	var noms: PackedStringArray = []
	for action: String in actions:
		if not InputMap.has_action(action):
			continue
		for evenement in gardees_par_le_chat.get(StringName(action), InputMap.action_get_events(action)):
			if evenement is InputEventKey or evenement is InputEventMouseButton:
				noms.append(de_l_evenement(evenement))
				break
	return " ".join(noms) if not noms.is_empty() else INCONNUE


## Une touche (Alt, Ctrl et sa place) ou un bouton de souris, tel que le joueur le lit.
static func de_l_evenement(evenement: InputEvent) -> String:
	if evenement is InputEventMouseButton:
		return SOURIS.get(int(evenement.button_index), "Souris %d" % evenement.button_index)
	if evenement is InputEventKey:
		return ("Ctrl " if evenement.ctrl_pressed else "") + ("Alt " if evenement.alt_pressed else "") \
			+ lettre(evenement.physical_keycode if evenement.physical_keycode != KEY_NONE else evenement.keycode)
	return INCONNUE


static func lettre(physique: Key) -> String:
	if physique in EN_FRANCAIS:
		return EN_FRANCAIS[physique]
	var code := physique if DisplayServer.get_name() == "headless" else DisplayServer.keyboard_get_keycode_from_physical(physique)
	return OS.get_keycode_string(code)
