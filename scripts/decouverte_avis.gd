extends RefCounted
## =============================================================================
## decouverte_avis.gd — Ce que le testeur a pensé, dans un seul fichier à renvoyer
## =============================================================================
##   mon-avis.txt      lisible, récrit après chaque chapitre
##   a-envoyer.zip     mon-avis.txt et les journaux de ces parties
## Les deux restent sur son ordinateur : rien ici n'ouvre de connexion. Dans les journaux
## du zip, son dossier personnel et son nom d'utilisateur sont remplacés.

const Partie := preload("res://scripts/partie_decouverte.gd")
const TEXTE := "mon-avis.txt"
const ZIP := "a-envoyer.zip"
const JOURNAUX := "user://logs"
const JOURNAUX_MAX := 80 << 20  # octets, avant compression
const NOTES := {"super": "super", "moyen": "moyen", "pas_bien": "pas bien"}
const CARTE := {"oui": "oui", "non": "non", "a_revoir": "à revoir"}
const CHOIX := {"va": "ça me va", "changer": "à changer"}

var _decouverte: Node


func _init(decouverte: Node) -> void:
	_decouverte = decouverte


func texte() -> String:
	var avancee: Dictionary = _decouverte.avancee
	var lignes: PackedStringArray = ["MON AVIS SUR LE JEU",
		"Écrit le %s" % Time.get_datetime_string_from_system(false, true),
		"Carte graphique : %s" % RenderingServer.get_video_adapter_name(),
		"Fenêtre : %s" % DisplayServer.window_get_size(), ""]
	for c: Dictionary in _decouverte.chapitres:
		var qui := func(etat: String) -> Array: return c["etapes"].filter(
			func(e: Dictionary) -> bool: return _decouverte.etat_de(c["id"], e["id"]) == etat)
		var passees: Array = qui.call("passé")
		lignes.append("== %s" % c["nom"])
		lignes.append("Étapes faites : %d sur %d. Morts : %d." % [qui.call("fait").size(), c["etapes"].size(), int(avancee["morts"].get(c["id"], 0))])
		if not passees.is_empty():
			lignes.append("Étapes passées : " + ", ".join(passees.map(func(e: Dictionary) -> String: return e["id"])))
		var donne: Dictionary = avancee["avis"].get(c["id"], {})
		lignes.append("Avis : " + NOTES.get(donne.get("note", ""), "pas donné"))
		lignes.append("Sur Jeanzantest : " + CARTE.get(donne.get("carte", ""), "pas répondu"))
		for choix: Dictionary in c["choix"]:
			var issue := str(int(choix["issue"]))
			lignes.append("  #%s, %s : %s" % [issue, choix["quoi"], CHOIX.get(donne.get("choix", {}).get(issue, ""), "pas répondu")])
		if str(donne.get("texte", "")) != "":
			lignes.append("Commentaire : " + str(donne["texte"]))
		if donne.get("bug", false):
			lignes.append("A RENCONTRÉ UN BUG dans ce chapitre.")
		lignes.append("")
	lignes.append("== Dans l'histoire")
	lignes.append(avancee["histoire"] if avancee["histoire"] != "" else "rien d'écrit")
	return "\n".join(lignes)


func ecrire() -> bool:
	var fichier := FileAccess.open(Partie.chemin(TEXTE), FileAccess.WRITE)
	if fichier == null:
		push_warning("decouverte_avis.gd : avis pas écrit, %s (%s)" % [Partie.chemin(TEXTE), error_string(FileAccess.get_open_error())])
		return false
	fichier.store_string(texte().replace("\n", "\r\n"))  # lisible aussi dans l'ancien Bloc-notes
	return true


## Fabrique le fichier à renvoyer. Renvoie son chemin sur l'ordinateur, "" si c'est raté.
func preparer() -> String:
	if not ecrire():
		return ""
	var chemin := ProjectSettings.globalize_path(Partie.chemin(ZIP))
	var zip := ZIPPacker.new()
	if zip.open(chemin) != OK:
		return ""
	_ranger(zip, TEXTE, texte())
	var reste := JOURNAUX_MAX
	for nom: String in _journaux():
		var contenu := FileAccess.get_file_as_string(JOURNAUX.path_join(nom))
		reste -= contenu.length()
		if reste < 0:
			break
		_ranger(zip, "journaux/" + nom, _sans_nom(contenu))
	zip.close()
	return chemin


# Ceux des lancements où la découverte a été ouverte, les plus récents d'abord. Une longue
# partie tient en plusieurs fichiers de même date : « _2 », « _3 ». Le nom porte la date.
func _journaux() -> Array:
	var tous := Array(DirAccess.get_files_at(JOURNAUX)).filter(func(nom: String) -> bool: return nom.begins_with("partie_"))
	var dates := {}
	for nom: String in tous:
		if "[decouverte] ouverte" in FileAccess.get_file_as_string(JOURNAUX.path_join(nom)):
			dates[nom.left("partie_AAAAMMJJ_HHMMSS".length())] = true
	tous = tous.filter(func(nom: String) -> bool: return dates.has(nom.left("partie_AAAAMMJJ_HHMMSS".length())))
	tous.sort()
	tous.reverse()
	return tous


static func _ranger(zip: ZIPPacker, nom: String, contenu: String) -> void:
	zip.start_file(nom)
	zip.write_file(contenu.to_utf8_buffer())
	zip.close_file()


# « C:\Users\nom\AppData » dit qui il est.
static func _sans_nom(contenu: String) -> String:
	for variable: String in ["USERPROFILE", "HOME"]:
		var dossier := OS.get_environment(variable)
		if dossier.length() > 3:
			contenu = contenu.replace(dossier, "~").replace(dossier.replace("\\", "/"), "~")
	return contenu
