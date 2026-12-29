extends Node
## =============================================================================
## liaison.gd — Parler à la galerie locale : ses sujets, ses fichiers, les choix
## =============================================================================
## La galerie tourne à côté du jeu, sur la même machine. Elle garde la seule liste des
## sujets et des choix : ici, on lit et on demande, rien n'est gardé.
## L'adresse n'est pas un réglage : toujours cette machine-ci, jamais Internet. Un fichier
## se demande par le chemin que la galerie a donné, et seulement s'il en a la forme.
## (HTTPRequest de Godot. Il marche de Windows vers la galerie sans rien copier.)

const ICI := "http://127.0.0.1:%d"
const CHEMINS := "^/(vignette/[a-z0-9-]+|modele/[a-z0-9-]+/[0-9]|image/[a-z0-9-]+/[0-9]/[0-9])\\?v=[0-9]+$"
const ATTENTE_S := 4.0
const ATTENTE_FICHIER_S := 30.0

## Un test écoute ailleurs.
static var port := 8737

var _forme := RegEx.create_from_string(CHEMINS)


## Les sujets, dans l'ordre de la page web ; null si la galerie ne répond pas.
func sujets() -> Variant:
	return _liste(await _demander("/api/sujets", ATTENTE_S))


## Écrit un choix ou un commentaire. {"sujets": la liste à jour} ou {"erreur": pourquoi}.
func repondre(reponse: Dictionary) -> Dictionary:
	var recu := await _demander("/api/reponse", ATTENTE_S, reponse)
	var liste = _liste(recu)
	if liste != null:
		return {"sujets": liste}
	var dit = JSON.parse_string(recu["corps"].get_string_from_utf8()) if recu["code"] == 400 else null
	return {"erreur": str(dit["erreur"]) if dit is Dictionary and dit.has("erreur") else "la galerie ne répond pas"}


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
