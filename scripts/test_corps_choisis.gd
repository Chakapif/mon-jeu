extends SceneTree
## =============================================================================
## test_corps_choisis.gd — Un corps choisi ne se perd pas à la réunion des branches
## =============================================================================
##   godot --headless --path . -s res://scripts/test_corps_choisis.gd
## Un corps neuf tient à trois lignes : systemes.json, essai/systemes.json et
## systemes_reserves.json. Qu'une seule se perde, et l'ancien corps revient sans une
## erreur (c'est arrivé à Cethiel le 29/12). Un corps choisi s'ajoute à CORPS.

const DONNEES := "res://scripts/bdd/data/"
## système -> scènes ou fichiers qui doivent exister avec lui
const CORPS := {
	"cethiel_resculpte": ["res://scenes/boss_dragon_resculpte.tscn", "res://assets/dragons/cethiel/boss_resculpte.glb"],
	"gardiens_realistes": [],
	"roi_dechu": [],
}

var _echecs := 0


func _initialize() -> void:
	var commun := _json("systemes.json")
	var essai := _json("essai/systemes.json")
	var reserves := _json("systemes_reserves.json")
	print("\n-- Les corps choisis --")
	for nom: String in CORPS:
		_verifier(commun.get(nom) == false, "%s : dans systemes.json, éteint" % nom)
		_verifier(essai.get(nom) == true, "%s : dans essai/systemes.json, allumé" % nom)
		_verifier("essai" in reserves.get(nom, []), "%s : dans systemes_reserves.json, pour « essai »" % nom)
		for chemin: String in CORPS[nom]:
			_verifier(FileAccess.file_exists(chemin), "%s : %s" % [nom, chemin.get_file()])
	print("\n-- Aucune ligne orpheline --")
	var orphelins: Array[String] = []
	for table: Dictionary in [essai, reserves]:
		for nom: String in table:
			if not nom.begins_with("_") and not "." in nom and not commun.has(nom):
				orphelins.append(nom)
	_verifier(orphelins.is_empty(), "tout système d'une carte est aussi dans systemes.json %s" % ["" if orphelins.is_empty() else orphelins])
	print("\nÉCHECS : %d" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _json(fichier: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DONNEES + fichier))
