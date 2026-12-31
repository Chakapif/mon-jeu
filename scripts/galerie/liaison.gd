extends Node
## =============================================================================
## liaison.gd — Parler à la galerie locale : ses sujets, ses fichiers, les choix
## =============================================================================
## La galerie tourne à côté du jeu, sur la même machine. Elle garde la seule liste des
## sujets et des choix : ici, on lit et on demande, rien n'est gardé.
## L'adresse n'est pas un réglage : toujours cette machine-ci, jamais Internet. Un fichier
## se demande par le chemin que la galerie a donné, et seulement s'il en a la forme.
## (HTTPRequest de Godot. Il marche de Windows vers la galerie sans rien copier.)
## Une réponse qui n'a pas pu partir attend dans user://, puis repart (renvoyer()). Elle
## porte un numéro d'envoi : la galerie ne compte qu'une fois le même envoi.

const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const ICI := "http://127.0.0.1:%d"
const CHEMINS := "^/(vignette/[a-z0-9-]+|modele/[a-z0-9-]+/[0-9]|image/[a-z0-9-]+/[0-9]/[0-9])\\?v=[0-9]+$"
const ATTENTE_S := 4.0
const ATTENTE_FICHIER_S := 30.0

## Un test écoute ailleurs, et garde ailleurs.
static var port := 8737
static var en_attente := "user://galerie_en_attente.json"

var _forme := RegEx.create_from_string(CHEMINS)
var _renvoi := false
var appels := 0  # demandes faites au réseau


## Les sujets, dans l'ordre de la page web ; null si la galerie ne répond pas.
func sujets() -> Variant:
	return _liste(await _demander("/api/sujets", ATTENTE_S))


## Écrit un choix ou un commentaire. {"sujets": la liste à jour} ou {"erreur": pourquoi} ;
## avec « garde » : elle n'a pas pu partir, elle repartira.
func repondre(reponse: Dictionary) -> Dictionary:
	var envoi := reponse.duplicate(true)
	if not envoi.has("envoi"):
		envoi["envoi"] = "jeu-%08x%08x" % [randi(), randi()]
	var recu := await _demander("/api/reponse", ATTENTE_S, envoi)
	var liste = _liste(recu)
	if liste != null:
		return {"sujets": liste}
	if recu["code"] != 400:
		_garder(envoi)
		_noter("réponse gardée dans %s : %s, n° %s, %s (envoi %s, code %d)" % [en_attente, envoi.get("sujet"),
			envoi.get("candidat"), envoi.get("reponse"), envoi["envoi"], recu["code"]])
		return {"erreur": "la galerie ne répond pas", "garde": true}
	var dit = JSON.parse_string(recu["corps"].get_string_from_utf8())
	return {"erreur": str(dit["erreur"]) if dit is Dictionary and dit.has("erreur") else "refusé"}


## Renvoie ce qui attend, dans l'ordre. Rend les réponses arrivées. Un refus ne se renvoie
## pas : la galerie le garde de son côté.
func renvoyer() -> Array:
	if _renvoi:
		return []
	_renvoi = true
	var faits := {}   # numéro d'envoi -> vrai s'il est arrivé
	for envoi: Dictionary in attente():
		var recu := await _demander("/api/reponse", ATTENTE_S, envoi)
		if recu["code"] != 200 and recu["code"] != 400:
			_noter("réponses gardées : la galerie ne répond toujours pas (code %d), elles attendent" % recu["code"])
			break  # toujours éteinte : la suite attend aussi
		faits[envoi["envoi"]] = recu["code"] == 200
		_noter("réponse gardée, renvoyée : %s, %s (envoi %s) : %s" % [envoi.get("sujet"), envoi.get("reponse"), envoi["envoi"],
			"arrivée" if recu["code"] == 200 else "refusée, la galerie la garde dans ses refus"])
	var partis := attente().filter(func(envoi: Dictionary) -> bool: return faits.get(envoi["envoi"], false))
	_ecrire_l_attente(attente().filter(func(envoi: Dictionary) -> bool: return not faits.has(envoi["envoi"])))
	_renvoi = false
	return partis


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("galerie", texte)


## Ce qui n'est pas encore parti.
static func attente() -> Array:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(en_attente)) if FileAccess.file_exists(en_attente) else null
	return lu.filter(func(envoi: Variant) -> bool: return envoi is Dictionary and envoi.has("envoi")) if lu is Array else []


static func _garder(envoi: Dictionary) -> void:
	var toutes := attente()
	if not toutes.any(func(autre: Dictionary) -> bool: return autre["envoi"] == envoi["envoi"]):
		toutes.append(envoi)
	_ecrire_l_attente(toutes)


static func _ecrire_l_attente(toutes: Array) -> void:
	var fichier_attente := FileAccess.open(en_attente, FileAccess.WRITE)
	if fichier_attente != null:
		fichier_attente.store_string(JSON.stringify(toutes))


## Le contenu d'un modèle ou d'une image ; vide s'il manque.
func fichier(chemin: String) -> PackedByteArray:
	if _forme.search(chemin) == null:
		return PackedByteArray()
	var recu := await _demander(chemin, ATTENTE_FICHIER_S)
	return recu["corps"] if recu["code"] == 200 else PackedByteArray()


## L'image de ces octets, ou null. La galerie rend du JPEG, ou le fichier tel quel : son
## début dit lequel.
static func lire_l_image(octets: PackedByteArray) -> Image:
	var image := Image.new()
	var lue := ERR_INVALID_DATA
	if octets.slice(0, 2) == PackedByteArray([0xff, 0xd8]):
		lue = image.load_jpg_from_buffer(octets)
	elif octets.slice(1, 4) == "PNG".to_ascii_buffer():
		lue = image.load_png_from_buffer(octets)
	elif octets.slice(0, 4) == "RIFF".to_ascii_buffer():
		lue = image.load_webp_from_buffer(octets)
	return image if lue == OK else null


func _liste(recu: Dictionary) -> Variant:
	if recu["code"] != 200:
		return null
	var lu = JSON.parse_string(recu["corps"].get_string_from_utf8())
	return lu if lu is Array else null


func _demander(chemin: String, attente: float, envoi := {}) -> Dictionary:
	if VersionJoueurs.actif():  # rien chez les joueurs, même vers leur propre machine
		return {"code": 0, "corps": PackedByteArray()}
	appels += 1
	var demande := HTTPRequest.new()
	demande.timeout = attente
	demande.use_threads = true
	demande.max_redirects = 0
	demande.accept_gzip = false
	add_child(demande)
	var adresse := ICI % port + chemin
	var parti := demande.request(adresse) if envoi.is_empty() else demande.request(adresse,
		["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(envoi))
	var recu := {"code": 0, "corps": PackedByteArray()}
	if parti == OK:
		var fin: Array = await demande.request_completed
		if fin[0] == HTTPRequest.RESULT_SUCCESS:
			recu = {"code": fin[1], "corps": fin[3]}
	demande.queue_free()
	return recu
