extends RefCounted
## =============================================================================
## conversations.gd — Les onglets du chat et leurs messages
## =============================================================================
## Gardés dans un fichier à part, hors de la partie : ni la mort ni « tout
## remettre à zéro » n'y touchent. L'onglet 0 (« onglet 1 » à l'écran) est celui
## de l'assistant : toujours là, toujours premier. Les autres sont privés : leurs
## messages ne sont écrits que dans ce fichier.

const MOI := "moi"
const CLAUDE := "claude"
const JEU := "jeu"
const MESSAGES_GARDES := 500  # par onglet
const LONGUEUR_NOM := 24

var chemin: String  # "" : rien n'est gardé
## Chaque onglet : {"nom", "non_lu", "messages": [{"t", "auteur", "texte", "capture"}]}
var onglets: Array[Dictionary] = []
var courant := 0

var _a_ecrire := false


func _init(fichier: String) -> void:
	chemin = fichier
	_lire()
	if onglets.is_empty():
		creer()
	courant = clampi(courant, 0, onglets.size() - 1)


## Ajoute un onglet vide au bout et renvoie sa place.
func creer() -> int:
	var noms := onglets.map(func(o: Dictionary) -> String: return o["nom"])
	var numero := onglets.size() + 1
	while "Onglet %d" % numero in noms:
		numero += 1
	onglets.append({"nom": "Onglet %d" % numero, "non_lu": false, "messages": []})
	_a_ecrire = true
	return onglets.size() - 1


func fermer(place: int) -> void:
	if place <= 0 or place >= onglets.size():
		return
	onglets.remove_at(place)
	if courant >= place:
		courant -= 1
	_a_ecrire = true


func renommer(place: int, nom: String) -> void:
	nom = nom.strip_edges().left(LONGUEUR_NOM)
	if nom != "":
		onglets[place]["nom"] = nom
		_a_ecrire = true


## Renvoie false si l'onglet 1 devait bouger.
func deplacer(de: int, vers: int) -> bool:
	if de <= 0 or vers <= 0 or maxi(de, vers) >= onglets.size():
		return false
	var onglet := onglets[de]
	onglets.remove_at(de)
	onglets.insert(vers, onglet)
	_a_ecrire = true
	return true


func choisir(place: int) -> void:
	courant = place
	onglets[place]["non_lu"] = false
	_a_ecrire = true


## Renvoie le message ajouté. Les plus anciens partent.
func ajouter(place: int, auteur: String, texte: String, capture := false) -> Dictionary:
	var message := {"t": int(Time.get_unix_time_from_system()), "auteur": auteur, "texte": texte, "capture": capture}
	var messages: Array = onglets[place]["messages"]
	messages.append(message)
	if messages.size() > MESSAGES_GARDES:
		messages.pop_front()
	if place != courant:
		onglets[place]["non_lu"] = true
	_a_ecrire = true
	return message


## Ce que le joueur a tapé en dernier dans l'onglet affiché ("" : rien).
func derniere_saisie() -> String:
	var messages: Array = onglets[courant]["messages"]
	for i in range(messages.size() - 1, -1, -1):
		if messages[i]["auteur"] == MOI:
			return ("/p " if messages[i]["capture"] else "") + messages[i]["texte"]
	return ""


## Écrit s'il y a du nouveau. À côté puis renommé : jamais de fichier à moitié.
func ecrire() -> void:
	if not _a_ecrire or chemin == "":
		return
	_a_ecrire = false
	var fichier := FileAccess.open(chemin + ".tmp", FileAccess.WRITE)
	if fichier == null:
		push_warning("Chat non gardé : %s" % error_string(FileAccess.get_open_error()))
		return
	fichier.store_string(JSON.stringify({"courant": courant, "onglets": onglets}))
	fichier.close()
	DirAccess.rename_absolute(chemin + ".tmp", chemin)


func _lire() -> void:
	if chemin == "" or not FileAccess.file_exists(chemin):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(chemin)) != OK or not json.data is Dictionary \
			or not json.data.get("onglets") is Array:
		DirAccess.rename_absolute(chemin, chemin + ".illisible")  # gardé pour le relire à la main
		return
	for lu in json.data["onglets"]:
		if not lu is Dictionary:
			continue
		var messages := []
		if lu.get("messages") is Array:
			for m in lu["messages"].slice(-MESSAGES_GARDES):
				if m is Dictionary and m.get("texte") is String:
					messages.append({"t": int(m.get("t", 0)), "auteur": str(m.get("auteur", JEU)),
						"texte": m["texte"], "capture": m.get("capture", false) == true})
		onglets.append({"nom": str(lu.get("nom", "Onglet")).left(LONGUEUR_NOM),
			"non_lu": lu.get("non_lu", false) == true, "messages": messages})
	courant = int(json.data.get("courant", 0))
