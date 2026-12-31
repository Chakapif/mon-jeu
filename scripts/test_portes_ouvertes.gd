extends SceneTree
## =============================================================================
## test_portes_ouvertes.gd — Aucune porte du jeu ne mène à un monde vide ou absent
## =============================================================================
##   godot --headless --path . -s res://scripts/test_portes_ouvertes.gd
## Sur la carte d'essai : les portes de la cour (quête 12, puis 14), les étapes de l'histoire, le
## sorcier des lieux vivants, la liste « À tester ». Un monde absent n'est pas dans mondes.json, a
## son système éteint, ou n'a pas sa scène ; un monde vide le dit (« vide » : true). Code 1 si échec.

const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const SCENES := "res://scripts/bdd/data/essai/histoire/acte3/scenes.json"
const SORCIER := "res://scripts/bdd/data/lieux_vivants/sorcier.json"
const A_TESTER := "res://scripts/bdd/data/a_tester.json"
## Trois portes ouvertes après la quête 14 n'ont pas encore leur monde. À vider quand elles seront réglées.
const EN_ATTENTE := ["foret_de_cedres", "passeur", "ile_de_l_immortel"]

var _nb := 0
var _echecs := 0
var _mondes := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)


func _lire(chemin: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(chemin))


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	_mondes = PassageMonde.mondes()
	for porte: Dictionary in _lire(SCENES)["visiteur"]["portails"]:
		_mene_quelque_part("la porte « %s » de la cour" % porte["id"], str(porte["monde"]))
	for fiche: Dictionary in Recit.quetes(Recit.DOSSIER):
		for etape: Dictionary in fiche["etapes"]:
			if etape.has("monde") and not etape.get("retiree", false):
				_mene_quelque_part("l'étape %s/%s" % [fiche["id"], etape["id"]], str(etape["monde"]))
	for monde: String in _lire(SORCIER)["mondes"]:
		_mene_quelque_part("le portail du sorcier", monde)
	var motif := RegEx.create_from_string("\"/monde ([a-z_]+)")
	for trouve: RegExMatch in motif.search_all(FileAccess.get_file_as_string(A_TESTER)):
		_mene_quelque_part("la liste « À tester »", trouve.get_string(1))
	_verifier(_nb >= 10, "tout a été vérifié : %d" % _nb)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _mene_quelque_part(quoi: String, monde: String) -> void:
	var fiche: Variant = _mondes.get(monde)
	var la: bool = fiche is Dictionary and ResourceLoader.exists(str(fiche.get("scene", "")))
	if not la and monde in EN_ATTENTE:
		print("  [EN ATTENTE] %s : « %s » n'a pas encore son monde" % [quoi, monde])
		return
	_verifier(la and not fiche.get("vide", false), "%s mène à « %s »%s" % [quoi, monde, "" if la else ", absent"])
