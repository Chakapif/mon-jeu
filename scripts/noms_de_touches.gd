extends RefCounted
## =============================================================================
## noms_de_touches.gd — Ce qui est écrit sur la touche de ce clavier
## =============================================================================
## Un texte qui parle d'une touche ne l'écrit jamais lui-même : il la nomme, et le jeu la lit
## dans ses réglages. W d'un clavier anglais est Z chez nous, et un sort change de case.
##     NomsDeTouches.dans("Avance : {avancer}. Esquive : {sort:dash}", barre)
## {avancer pas_gauche} : des actions de project.godot ; {sort:dash} : sa case dans la barre ;
## {cle:H} : une touche nommée par sa place sur un clavier anglais.

const INCONNUE := "?"

static var _citation := RegEx.create_from_string("\\{(?:(sort|cle):)?([\\w ]+)\\}")


## [param texte] avec ses touches ; [param barre] : les sorts du héros, une case chacun.
static func dans(texte: String, barre: Array) -> String:
	for citation in _citation.search_all(texte):
		var nom := citation.get_string(2)
		var genre := citation.get_string(1)
		texte = texte.replace(citation.get_string(), du_sort(nom, barre) if genre == "sort"
			else de_la_place(nom) if genre == "cle" else des_actions(nom.split(" ", false)))
	return texte


static func du_sort(id: String, barre: Array) -> String:
	var case := barre.find(id)
	return str(case + 1) if case >= 0 else INCONNUE


static func de_la_place(nom: String) -> String:
	return lettre(OS.find_keycode_from_string(nom))


static func des_actions(actions: Array) -> String:
	var noms: PackedStringArray = []
	for action: String in actions:
		if not InputMap.has_action(action):
			continue
		for evenement in InputMap.action_get_events(action):
			if evenement is InputEventKey:
				noms.append(("Alt " if evenement.alt_pressed else "")
					+ lettre(evenement.physical_keycode if evenement.physical_keycode != KEY_NONE else evenement.keycode))
				break
	return " ".join(noms) if not noms.is_empty() else INCONNUE


static func lettre(physique: Key) -> String:
	if physique in [KEY_SPACE, KEY_ESCAPE]:
		return "Espace" if physique == KEY_SPACE else "Échap"
	var code := physique if DisplayServer.get_name() == "headless" else DisplayServer.keyboard_get_keycode_from_physical(physique)
	return OS.get_keycode_string(code)
