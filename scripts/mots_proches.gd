extends RefCounted
## mots_proches.gd — Reconnaître un mot malgré les accents et les fautes de frappe.

const PRESQUE_PAREIL := 0.8   # une faute de frappe, sans aucun doute
const RESSEMBLANCE_MIN := 0.5
const ACCENTS := {"é": "e", "è": "e", "ê": "e", "ë": "e", "à": "a", "â": "a", "ô": "o", "î": "i", "ï": "i",
	"û": "u", "ù": "u", "ç": "c", "'": " ", "’": " ", "-": " ", "_": " "}


## En minuscules, sans accent. [param mot_seul] : garde « _ » et « - » (noms de commandes).
static func simple(texte: String, mot_seul := false) -> String:
	texte = texte.strip_edges().to_lower()
	for signe: String in ACCENTS:
		if not mot_seul or signe not in ["-", "_"]:
			texte = texte.replace(signe, ACCENTS[signe])
	return texte


## De 0 à 1.
static func ressemblance(un: String, autre: String) -> float:
	# Deux lettres inversées (« utli ») : similarity(), qui compare des paires, n'y voit rien.
	return 1.0 if _lettres(un) == _lettres(autre) else un.similarity(autre)


static func _lettres(mot: String) -> Array:
	var lettres := Array(mot.split(""))
	lettres.sort()
	return lettres
