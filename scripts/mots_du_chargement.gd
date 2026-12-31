extends RefCounted
## =============================================================================
## mots_du_chargement.gd — Ce que disent les écrans de chargement
## =============================================================================
## Un écran de chargement dit ce qui se passe, et quelque chose y bouge : le texte change à
## chaque étape et une barre avance. L'accueil pendant la lecture de la carte (accueil.gd),
## l'écran noir quand elle s'installe (prechauffage.gd), le tunnel du train (voyage.gd).
## Les mots : bdd/data/mots_du_chargement.json. Chaque texte nouveau va au journal
## (catégorie « chargement ») par noter().

const CHEMIN := "res://scripts/bdd/data/mots_du_chargement.json"

static var _mots := {}
static var _dernier := ""


static func mots() -> Dictionary:
	if _mots.is_empty():
		var lu = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
		_mots = lu if lu is Dictionary else {}
	return _mots


static func dire(cle: String, valeurs := []) -> String:
	var texte := String(mots().get(cle, cle))
	return texte % valeurs if not valeurs.is_empty() else texte


## L'accueil, pendant que la carte se lit : [param part] de 0 à 1.
static func lecture(part: float) -> String:
	return dire("lecture", [roundi(clampf(part, 0.0, 1.0) * 100.0)]) + "\n\n" + dire("lecture_aide")


## Une ligne au journal quand le texte change d'étape (pas à chaque pour cent).
static func noter(journal: Node, ou: String, texte: String) -> void:
	var etape := texte.get_slice("\n", 0).rstrip("0123456789 %")
	if journal == null or etape == _dernier:
		return
	_dernier = etape
	journal.noter("chargement", "%s : %s" % [ou, texte.replace("\n\n", " ").replace("\n", " ")])
