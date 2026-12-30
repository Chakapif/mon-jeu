extends RefCounted
## Contrôle d'une entrée de données d'après son JSON Schema (dossier schemas/).
##
## Seule la partie de la norme dont les données ont besoin est lue : "type",
## "required", "properties", "additionalProperties" (false, ou la règle des autres champs),
## "items", "enum".
## ("x-reference" est lu par catalogue.gd.) Les champs qui commencent par "_"
## sont des notes.

const TYPES := {
	"string": "un texte", "integer": "un nombre entier", "number": "un nombre",
	"boolean": "true ou false", "array": "une liste", "object": "un objet { }", "null": "null",
}


## Retire de [param entree] les champs facultatifs abîmés et ajoute les défauts
## à [param messages]. Renvoie false si l'entrée est inutilisable.
static func controler(entree: Dictionary, schema: Dictionary, champ: String, messages: Array) -> bool:
	var utilisable := true
	var requis: Array = schema.get("required", [])
	var proprietes: Dictionary = schema.get("properties", {})
	for cle in requis:
		if not entree.has(cle):
			messages.append("le champ « %s%s » manque" % [champ, cle])
			utilisable = false
	for cle in entree.keys():
		if String(cle).begins_with("_") or String(cle).begins_with("$"):
			continue
		if not proprietes.has(cle):
			var autres = schema.get("additionalProperties", true)
			if autres is Dictionary:
				if not _valeur_valide(entree[cle], autres, champ + cle, messages):
					entree.erase(cle)
			elif not autres:
				messages.append("champ inconnu « %s%s »" % [champ, cle])
			continue
		if not _valeur_valide(entree[cle], proprietes[cle], champ + cle, messages):
			if cle in requis:
				utilisable = false
			else:
				entree.erase(cle)
	return utilisable


static func _valeur_valide(valeur, schema: Dictionary, champ: String, messages: Array) -> bool:
	var attendus = schema.get("type")
	if attendus != null:
		if typeof(attendus) != TYPE_ARRAY:
			attendus = [attendus]
		if not attendus.any(func(t: String) -> bool: return _est_de_type(valeur, t)):
			messages.append("le champ « %s » doit être %s (lu : %s)" % [champ, TYPES[attendus[0]], JSON.stringify(valeur)])
			return false
	if schema.has("enum") and not valeur in schema["enum"]:
		messages.append("le champ « %s » doit valoir l'une de ces valeurs : %s (lu : %s)" % [champ, ", ".join(schema["enum"]), JSON.stringify(valeur)])
		return false
	if typeof(valeur) == TYPE_DICTIONARY:
		return controler(valeur, schema, champ + ".", messages)
	if typeof(valeur) == TYPE_ARRAY and schema.has("items"):
		for element in valeur:
			if not _valeur_valide(element, schema["items"], champ + "[]", messages):
				return false
	return true


static func _est_de_type(valeur, type: String) -> bool:
	match type:
		"string": return typeof(valeur) == TYPE_STRING
		"number": return typeof(valeur) in [TYPE_FLOAT, TYPE_INT]
		"integer": return typeof(valeur) in [TYPE_FLOAT, TYPE_INT] and valeur == floor(valeur)
		"boolean": return typeof(valeur) == TYPE_BOOL
		"array": return typeof(valeur) == TYPE_ARRAY
		"object": return typeof(valeur) == TYPE_DICTIONARY
		"null": return valeur == null
	return false


## Découpe la première liste de [param texte] en objets { }, pour les lire un par
## un quand le fichier entier ne se lit pas. Renvoie [[texte, ligne], ...].
static func decouper(texte: String) -> Array:
	var morceaux: Array = []
	var profondeur := 0
	var debut := 0
	var ligne := 1
	var ligne_debut := 1
	var dans_texte := false
	var i := texte.find("[")
	if i < 0:
		return morceaux
	ligne += texte.substr(0, i).count("\n")
	while i < texte.length():
		var c := texte[i]
		if c == "\n":
			ligne += 1
			dans_texte = false  # un texte JSON ne passe jamais à la ligne
		elif dans_texte:
			if c == "\\":
				i += 1
			elif c == "\"":
				dans_texte = false
		elif c == "\"":
			dans_texte = true
		elif c == "{":
			if profondeur == 0:
				debut = i
				ligne_debut = ligne
			profondeur += 1
		elif c == "}" and profondeur > 0:
			profondeur -= 1
			if profondeur == 0:
				morceaux.append([texte.substr(debut, i - debut + 1), ligne_debut])
		i += 1
	if profondeur > 0:
		morceaux.append([texte.substr(debut), ligne_debut])
	return morceaux
