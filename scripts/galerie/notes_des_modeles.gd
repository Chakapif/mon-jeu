extends RefCounted
## =============================================================================
## notes_des_modeles.gd — Les notes que le joueur donne aux modèles, à part de toute partie
## =============================================================================
## Un seul fichier, user://notes_des_modeles.json. Aucune sauvegarde ne le connaît : recommencer,
## mourir, effacer ses parties ou changer de version n'y touche pas.
##   {"version": 1, "graine": 123, "notes": {nom: {"note": 7, "quand": 1798…}}, "passes": {nom: 1798…},
##    "vues": {quête de l'histoire: 1798…}, "ou": {"famille": "Bêtes", "filtre": 1}}
## « vues » : les quêtes finies au moins une fois ; un boss rencontré le reste, même la partie effacée.
## « ou » : ce qu'il regardait, pour rouvrir au même endroit.
## « nom » est le nom stable du modèle (modeles_a_noter.gd), jamais sa place dans la liste. Un nom
## que la liste ne connaît pas (paquet absent, modèle retiré) garde sa note.
## « graine » est tirée une fois : elle donne à chaque joueur son propre ordre.
##
## Écriture sûre : à côté d'abord, relu, puis mis à la place ; l'ancien reste en « .secours ». Deux jeux
## ouverts ensemble : on relit avant d'écrire, et pour chaque modèle la réponse la plus récente gagne.

const VERSION := 1
const SECOURS := ".secours"
const NOTE_MAX := 9

## Un test le déplace.
static var chemin := "user://notes_des_modeles.json"

var graine := 0
var notes := {}
var passes := {}
var vues := {}
var ou := {}
var erreur := ""      # pourquoi la dernière écriture a raté


func _init() -> void:
	var lu := _lire()
	graine = int(lu.get("graine", 0))
	notes = lu.get("notes", {})
	passes = lu.get("passes", {})
	vues = lu.get("vues", {})
	ou = lu.get("ou", {})
	if graine == 0:
		graine = randi_range(1, 0x7fffffff)


## La note de ce modèle, -1 s'il n'en a pas.
func note(nom: String) -> int:
	return int(notes[nom]["note"]) if notes.has(nom) else -1


## Écrit tout de suite. Faux si le disque a refusé : la note reste en mémoire, la suivante la réécrira.
func noter(nom: String, valeur: int) -> bool:
	notes[nom] = {"note": clampi(valeur, 0, NOTE_MAX), "quand": _maintenant()}
	passes.erase(nom)
	return _ecrire()


func passer(nom: String) -> bool:
	if notes.has(nom):
		return true
	passes[nom] = _maintenant()
	return _ecrire()


## Retient les quêtes finies. N'écrit que s'il y en a une neuve.
func voir(quetes: Array) -> void:
	var neuves := quetes.filter(func(q: String) -> bool: return not vues.has(q))
	for quete: String in neuves:
		vues[quete] = _maintenant()
	if not neuves.is_empty():
		_ecrire()


func retenir_ou(famille: String, filtre: int) -> void:
	if ou.get("famille") != famille or int(ou.get("filtre", -1)) != filtre:
		ou = {"famille": famille, "filtre": filtre}
		_ecrire()


static func _maintenant() -> float:
	return snappedf(Time.get_unix_time_from_system(), 0.001)


# --- Le fichier --------------------------------------------------------------------------------

# Le fichier, sinon son secours. Un fichier illisible est gardé à côté, jamais écrasé.
static func _lire() -> Dictionary:
	for ou: String in [chemin, chemin + SECOURS]:
		if not FileAccess.file_exists(ou):
			continue
		var lu := _comprendre(FileAccess.get_file_as_string(ou))
		if not lu.is_empty():
			return lu
		DirAccess.rename_absolute(ou, "%s.illisible-%d" % [ou, int(Time.get_unix_time_from_system())])
	return {}


# Vide si ce n'est pas un fichier de notes ; ne garde que les lignes bien formées.
static func _comprendre(texte: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(texte) != OK or not json.data is Dictionary or not json.data.get("notes") is Dictionary:
		return {}
	var bonnes := {}
	for nom: String in json.data["notes"]:
		var fiche = json.data["notes"][nom]
		if fiche is Dictionary and _nombre(fiche.get("note")) and fiche["note"] >= 0 and fiche["note"] <= NOTE_MAX:
			bonnes[nom] = {"note": int(fiche["note"]), "quand": float(fiche["quand"]) if _nombre(fiche.get("quand")) else 0.0}
	var place = json.data.get("ou")
	return {"graine": int(json.data["graine"]) if _nombre(json.data.get("graine")) else 0, "notes": bonnes,
		"passes": _dates(json.data.get("passes")), "vues": _dates(json.data.get("vues")),
		"ou": {"famille": str(place.get("famille", "")), "filtre": int(place["filtre"])} if place is Dictionary and _nombre(place.get("filtre")) else {}}


static func _dates(lues: Variant) -> Dictionary:
	var bonnes := {}
	if lues is Dictionary:
		for nom: String in lues:
			if _nombre(lues[nom]):
				bonnes[nom] = float(lues[nom])
	return bonnes


static func _nombre(valeur: Variant) -> bool:
	return valeur is float or valeur is int


func _ecrire() -> bool:
	_reunir(_lire())
	var texte := JSON.stringify({"version": VERSION, "graine": graine, "notes": notes, "passes": passes, "vues": vues, "ou": ou}, "\t")
	erreur = _poser(texte)
	return erreur == ""


func _reunir(autre: Dictionary) -> void:
	if autre.is_empty():
		return
	if autre["graine"] != 0:
		graine = autre["graine"]
	for nom: String in autre["notes"]:
		if not notes.has(nom) or notes[nom]["quand"] < autre["notes"][nom]["quand"]:
			notes[nom] = autre["notes"][nom]
	for nom: String in autre["passes"]:
		if not notes.has(nom):
			passes[nom] = autre["passes"][nom]
	vues.merge(autre["vues"])


static func _poser(texte: String) -> String:
	var a_cote := chemin + ".tmp"
	var fichier := FileAccess.open(a_cote, FileAccess.WRITE)
	if fichier == null:
		return "impossible d'écrire (%s)" % error_string(FileAccess.get_open_error())
	fichier.store_string(texte)
	fichier.close()
	if FileAccess.get_file_as_string(a_cote) != texte:  # disque plein
		DirAccess.remove_absolute(a_cote)
		return "écriture incomplète, disque plein ?"
	if FileAccess.file_exists(chemin):
		DirAccess.copy_absolute(chemin, chemin + SECOURS)
	var fait := DirAccess.rename_absolute(a_cote, chemin)
	return "" if fait == OK else "impossible de mettre à la place (%s)" % error_string(fait)
