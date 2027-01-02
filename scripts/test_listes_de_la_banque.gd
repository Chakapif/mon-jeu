extends SceneTree
## =============================================================================
## test_listes_de_la_banque.gd — Les deux listes fabriquées sont celles des outils
## =============================================================================
## assets/CATALOGUE.md (outils/catalogue_assets.py) et outils/banque/LISTE.md
## (outils/banque/lister.py) laissent des lignes de côté : outils/banque/lignes_sautees.py.
## Corrigées à la main, ou refaites par un autre outil, elles les reprendraient. Chaque mot est
## comparé par son empreinte ; l'échec donne le fichier et la ligne, pas le mot.
##   godot --headless --path . -s res://scripts/test_listes_de_la_banque.gd

const LISTES := {"res://assets/CATALOGUE.md": 1000, "res://outils/banque/LISTE.md": 600}  # lignes au moins
const TEMOIN := "mot-temoin"
const EMPREINTES := "res://outils/banque/lignes_sautees.json"
## Un chemin, un nom de fichier ou un mot : le chemin entier, puis chacun de ses morceaux.
static var _mots := RegEx.create_from_string("[\\p{L}0-9_.-]+(/[\\p{L}0-9_.-]+)*")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


# Les numéros des lignes qui portent un mot des empreintes.
func _lignes_de_trop(texte: String, empreintes: Array) -> Array:
	var de_trop := []
	var connus := {}
	var numero := 0
	for ligne in texte.to_lower().split("\n"):
		numero += 1
		for trouve in _mots.search_all(ligne):
			var morceaux := trouve.get_string().split("/")
			var a_voir := Array(morceaux)
			for n in range(2, morceaux.size() + 1):
				a_voir.append("/".join(morceaux.slice(0, n)))
			for mot: String in a_voir:
				if not connus.has(mot):
					connus[mot] = mot.sha256_text() in empreintes
				if connus[mot] and numero not in de_trop:
					de_trop.append(numero)
	return de_trop


func _lancer() -> void:
	print("\n-- Ce que le contrôle reconnaît --")
	var essai := [TEMOIN.sha256_text(), ("dossier/" + TEMOIN).sha256_text()]
	for phrase: String in ["### `%s`" % TEMOIN, "| `dossier/%s` | images |" % TEMOIN, "| x | https://site/s/%s/ |" % TEMOIN]:
		_verifier(_lignes_de_trop("rien\n" + phrase, essai) == [2], "« %s » serait refusé" % phrase)
	_verifier(_lignes_de_trop("rien\ndossier/autre", essai).is_empty(), "une ligne ordinaire est permise")

	print("\n-- Les deux listes --")
	var empreintes: Array = JSON.parse_string(FileAccess.get_file_as_string(EMPREINTES))["empreintes"]
	_verifier(not empreintes.is_empty(), "%d empreintes lues" % empreintes.size())
	for chemin: String in LISTES:
		var texte := FileAccess.get_file_as_string(chemin)
		_verifier(texte.count("\n") >= LISTES[chemin], "%s est relue (%d lignes)" % [chemin.trim_prefix("res://"), texte.count("\n")])
		var de_trop := _lignes_de_trop(texte, empreintes)
		_verifier(de_trop.is_empty(), "aucune ligne que l'outil laisse de côté %s" % [de_trop])

	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
