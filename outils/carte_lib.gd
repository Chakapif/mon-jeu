extends RefCounted
## Ce qui est commun à la génération de la carte et à son contrôle :
## les fichiers dont elle dépend, et la somme de contrôle.
## Chargement : `const CarteLib = preload("res://outils/carte_lib.gd")`

const IMAGE := "res://assets/carte/carte_monde.png"
const CHECKSUM := "res://outils/carte_checksum.json"

## Tout ce qui se voit sur la carte vient de ces fichiers (et d'eux seuls).
const ENTREES := [
	"res://outils/terrain_source.csv",
	"res://outils/terrain_modifications.json",
	"res://scenes/chateau.tscn",
	"res://scenes/decors.tscn",
	"res://scenes/decors_forest.tscn",
	"res://scenes/decors_collines.tscn",
	"res://scenes/forest_far.tscn",
]


## Empreinte d'un fichier. Pour un fichier texte, les fins de ligne Windows
## (CRLF) sont ignorées : la même carte reste « à jour » sous Windows et Linux.
static func empreinte(chemin: String) -> String:
	var octets := FileAccess.get_file_as_bytes(chemin)
	if octets.is_empty():
		return ""
	var contexte := HashingContext.new()
	contexte.start(HashingContext.HASH_SHA256)
	if chemin.get_extension() == "png":
		contexte.update(octets)
	else:
		contexte.update(octets.get_string_from_utf8().replace("\r", "").to_utf8_buffer())
	return contexte.finish().hex_encode()


static func sommes_actuelles(entrees: Array = ENTREES, image := IMAGE) -> Dictionary:
	var sommes := {}
	for chemin in entrees + [image]:
		sommes[chemin] = empreinte(chemin)
	return sommes


## Liste des fichiers qui ne correspondent plus à la dernière génération.
## Vide = la carte est à jour.
static func perimes(chemin_checksum := CHECKSUM, entrees: Array = ENTREES, image := IMAGE) -> PackedStringArray:
	var connues = JSON.parse_string(FileAccess.get_file_as_string(chemin_checksum))
	if not (connues is Dictionary):
		return PackedStringArray([chemin_checksum])
	var liste := PackedStringArray()
	var actuelles := sommes_actuelles(entrees, image)
	for chemin in actuelles:
		if actuelles[chemin] == "" or actuelles[chemin] != connues.get(chemin, ""):
			liste.append(chemin)
	return liste
