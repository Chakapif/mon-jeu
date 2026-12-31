extends SceneTree
## =============================================================================
## test_combats_des_quetes.gd — Aucun combat d'une quête ne se passe sans se battre
## =============================================================================
##   godot --headless --path . -s res://scripts/test_combats_des_quetes.gd
## Lit toutes les fiches de l'histoire, les neuves aussi. Une étape de combat : « battre »,
## « tenir », une « cible », une vague provoquée, ou un script qui fait naître des ennemis. Pour
## chacune :
##   - elle finit par une preuve de combat (PREUVES : une mort, une vague tenue, un lieu gagné) ;
##     un script qui fait naître des ennemis le dit lui-même, dans « combat » de son étape ;
##   - ni repère de secours, ni arriver au bon endroit, ni une vague qui s'en va d'elle-même
##     ne la passe.
## Code 1 si échec. En jeu, le pilote compte les morts de chaque étape (outils/pilote_alpha.gd).

const Recit := preload("res://scripts/histoire/recit.gd")
const Deroulement := preload("res://scripts/histoire/deroulement.gd")
const Joueur := preload("res://scripts/joueur.gd")
## Ce qui prouve un combat, dans « quand »…
const SIGNAUX := ["lieu_gagne", "garm_vaincu", "dragon_tue", "siege_tenu"]
## … ou dans l'exemple de la ligne attendue.
const PREUVES := ["mort : ", "abattu", "vague \\d+ finie", "vague \\d+ sur \\d+ tenue", "gagné", "la nuit est tenue",
	"mort du dragon", "étape FIN"]
## Un duel qui commence n'est pas un combat gagné : l'étape d'après, elle, attend la fin.
const DEBUTS := ["étape DUEL"]
## Une fiche dit dans « combat » qu'il n'y a rien à gagner ici : la scène d'avant ou d'après s'en charge.
const PAS_ENCORE := ["aucun à gagner", "commence ici"]
const NAISSANCES := ["Apparition.creer(", "_vagues.lancer(", "vagues.lancer("]

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _fait_naitre(etape: Dictionary) -> bool:
	var chemin := str(etape.get("script", ""))
	if chemin == "" or not FileAccess.file_exists(chemin):
		return false
	var code := FileAccess.get_file_as_string(chemin)
	return NAISSANCES.any(func(n: String) -> bool: return code.contains(n))


func _est_un_combat(etape: Dictionary) -> bool:
	return str(etape["type"]) in ["battre", "tenir"] or etape.has("cible") or etape.has("provoque") or _fait_naitre(etape)


# Ce qui prouve le combat de cette étape, "" si rien.
func _preuve(etape: Dictionary) -> String:
	if str(etape.get("combat", "")) != "":
		return "dit par la fiche : %s" % etape["combat"]
	var quand: Variant = etape.get("quand", [])
	for voulu: Variant in (quand if quand is Array else [quand]):
		if str(voulu).get_slice(":", 0) in SIGNAUX:
			return "signal %s" % voulu
	var exemple := str(etape.get("exemple", "")) + " " + str(etape.get("trace", "")).replace("\\d+", "1").replace("\\", "")
	for preuve: String in PREUVES:
		if RegEx.create_from_string(preuve).search(exemple) != null:
			return "ligne « %s »" % preuve
	for debut: String in DEBUTS:
		if exemple.contains(debut):
			return "« %s » : le combat commence, l'étape d'après attend sa fin" % debut
	if etape.has("cible") and str(etape["type"]) != "script":
		return "la mort de sa cible"
	return ""


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	var combats := 0
	for fiche: Dictionary in Recit.quetes(Recit.DOSSIER):
		for n: int in fiche["etapes"].size():
			var etape: Dictionary = fiche["etapes"][n]
			if not _est_un_combat(etape):
				continue
			combats += 1
			var la := "%s/%s" % [fiche["id"], etape["id"]]
			var preuve := _preuve(etape)
			_verifier(preuve != "", "%s : finit par une preuve de combat (%s)" % [la, preuve if preuve != "" else "aucune"])
			if PAS_ENCORE.any(func(p: String) -> bool: return str(etape.get("combat", "")).begins_with(p)):
				continue
			var reste := _reste_sans_se_battre("%d%s" % [fiche["numero"], fiche["suite"]], n)
			_verifier(reste == "", "%s : ne se passe pas sans se battre%s" % [la, "" if reste == "" else ", passée par : " + reste])
	_verifier(combats >= 15, "%d étapes de combat lues" % combats)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Amène l'histoire à l'étape [param n] de la quête [param numero], essaie tout ce qui n'est pas un
# combat, et renvoie ce qui l'a fait passer ("" : rien).
func _reste_sans_se_battre(numero: String, n: int) -> String:
	var joueur = Joueur.new()
	var d := Deroulement.new(joueur)
	d.lire_compte = func() -> Dictionary: return {}
	d.preparer(numero)
	for i in n:
		var avant := d.etape_en_cours()
		if avant["type"] == "choisir":
			d.choisir(str(avant["options"][0]["id"]))
		else:
			d.finir_etape(str(avant["id"]))
	var etape := d.etape_en_cours()
	var cle := d.cle_de_l_etape()
	var passee := ""
	if not d.secours(etape).is_empty():
		passee = "un repère de secours"
	if passee == "" and etape.get("lieu") is Array:
		for i in maxi(int(etape.get("quantite", 1)), 1):
			d.sur_position(Vector3(etape["lieu"][0], etape["lieu"][1], etape["lieu"][2]), "essai")
		if d.cle_de_l_etape() != cle or d.compte_de_l_etape() > 0:
			passee = "arriver sur place"
	if passee == "":
		for i in maxi(int(etape.get("quantite", 1)), 1):
			d.sur_trace("[vagues] vague %d venue seule : 9 ennemis" % (i + 1))
			d.sur_trace("[vagues] elle s'en va : elle a fait ce qu'elle voulait")
			d.sur_trace("[vagues] vague %d finie en 83 s : 9 ennemis" % (i + 1))
		if d.cle_de_l_etape() != cle or d.compte_de_l_etape() > 0:
			passee = "une vague qui s'en va d'elle-même"
	joueur.free()
	return passee
