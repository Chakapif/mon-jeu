extends RefCounted
## =============================================================================
## reponses.gd — Ce qu'on répond sur la carte des châteaux, une ligne par réponse, rien d'effacé
## =============================================================================
## user://reponses_des_modeles.jsonl : ajouts seulement. La galerie le lit et refait ses notes, qui dépendent les
## unes des autres ; elle n'y écrit jamais. Aucune sauvegarde du jeu ne le connaît : recommencer, mourir ou changer
## de version n'y touche pas. Une ligne :
##   {"heure": "2027-01-02T21:05:10+01:00", "envoi": unique, "rangee": "trones", "id", "identifiant",
##    "note": 0 à 9, "sur": 9, "mieux_que": identifiant, "moins_bien_que": identifiant, "commentaire": ""}
## « note », « mieux_que » et « moins_bien_que » n'y sont que s'ils ont été donnés.
## Si le disque refuse, la ligne attend en mémoire et repart avec la suivante ; « erreur » dit pourquoi.

const NOTE_MAX := 9

## Un test le déplace.
static var chemin := "user://reponses_des_modeles.jsonl"

var erreur := ""
var _dernieres := {}                   # identifiant -> {"note": dernière ou -1, "commentaire": dernier}
var _attente := PackedStringArray()


func _init() -> void:
	if not FileAccess.file_exists(chemin):
		return
	for ligne in FileAccess.get_file_as_string(chemin).split("\n", false):
		var analyseur := JSON.new()    # sans erreur du moteur sur une ligne coupée
		if analyseur.parse(ligne) == OK and analyseur.data is Dictionary and analyseur.data.has("identifiant"):
			_retenir(analyseur.data)


## Sa dernière note pour ce modèle, -1 s'il n'en a pas donné.
func note(identifiant: String) -> int:
	return _dernieres.get(identifiant, {}).get("note", -1)


func commentaire(identifiant: String) -> String:
	return _dernieres.get(identifiant, {}).get("commentaire", "")


## Écrit tout de suite. [param dit] : « note », « mieux_que », « moins_bien_que » ou « commentaire ». Faux si le disque a refusé.
func repondre(fiche: Dictionary, dit: Dictionary) -> bool:
	var ligne := {"heure": _maintenant(), "envoi": Crypto.new().generate_random_bytes(16).hex_encode(), "rangee": fiche["rangee"],
		"id": str(fiche["id"]), "identifiant": str(fiche.get("identifiant", fiche["id"])), "commentaire": ""}
	ligne.merge(dit, true)
	if ligne.has("note"):
		ligne["note"] = clampi(ligne["note"], 0, NOTE_MAX)
		ligne["sur"] = NOTE_MAX
	_retenir(ligne)
	_attente.append(JSON.stringify(ligne))
	return _ecrire()


func _retenir(ligne: Dictionary) -> void:
	var sien: Dictionary = _dernieres.get_or_add(str(ligne["identifiant"]), {"note": -1, "commentaire": ""})
	if ligne.get("note") is float or ligne.get("note") is int:
		sien["note"] = int(ligne["note"])
	if str(ligne.get("commentaire", "")) != "":
		sien["commentaire"] = str(ligne["commentaire"])


func _ecrire() -> bool:
	var fichier := FileAccess.open(chemin, FileAccess.READ_WRITE if FileAccess.file_exists(chemin) else FileAccess.WRITE_READ)
	if fichier == null:
		erreur = error_string(FileAccess.get_open_error())
		return false
	var fin := fichier.get_length()
	var coupee := false
	if fin > 0:  # le jeu s'est arrêté au milieu d'une ligne : la nôtre commence à la suivante
		fichier.seek(fin - 1)
		coupee = fichier.get_8() != 10
	fichier.seek_end()
	fichier.store_string(("\n" if coupee else "") + "\n".join(_attente) + "\n")
	fichier.flush()
	erreur = "" if fichier.get_error() == OK else error_string(fichier.get_error())
	if erreur != "":
		return false
	_attente.clear()
	return true


static func _maintenant() -> String:
	var biais: int = Time.get_time_zone_from_system()["bias"]
	return Time.get_datetime_string_from_unix_time(int(Time.get_unix_time_from_system()) + biais * 60) \
		+ "%s%02d:%02d" % ["-" if biais < 0 else "+", absi(biais) / 60, absi(biais) % 60]
