extends RefCounted
## =============================================================================
## histoire_du_compte.gd — Ce qui survit d'un héros à l'autre : le mur des noms
## =============================================================================
## Système « histoire ». Écrit dans le « compte » de la sauvegarde (sauvegarde.gd),
## avec le coffre et les fantômes : la mort qui efface la partie ne l'efface pas.
##   compte["histoire"] = {"mur": [{"nom", "quoi", "quete", "manche"}]}
##   quoi : "heros" (tombé), "roland", "maelle"… (gravé par l'histoire).
## Lu par deroulement.gd : {precedent} dans une phrase, et les conditions
## {"compte:precedent": true} (un héros est déjà tombé).

const CLE := "histoire"
const NOM_PAR_DEFAUT := "Héros"


static func actif() -> bool:
	return Catalogue.systeme_actif("histoire")


static func mur(compte: Dictionary) -> Array:
	var garde: Variant = compte.get(CLE, {})
	var lu: Variant = garde.get("mur", []) if garde is Dictionary else []
	return (lu if lu is Array else []).filter(func(ligne: Variant) -> bool:
		return ligne is Dictionary and ligne.get("nom") is String)


static func graver(compte: Dictionary, nom: String, quoi := "heros", quete := 0, manche := 0) -> void:
	var garde: Variant = compte.get(CLE, {})
	if not garde is Dictionary:
		garde = {}
	var lignes := mur(compte)
	lignes.append({"nom": nom, "quoi": quoi, "quete": quete, "manche": manche})
	garde["mur"] = lignes
	compte[CLE] = garde


## Le nom du dernier héros tombé, "" s'il n'en est pas tombé, ou s'il n'avait que le
## nom de tout le monde (choix provisoire : on ne dit pas « Héros »).
static func precedent(compte: Dictionary) -> String:
	var lignes := mur(compte).filter(func(ligne: Dictionary) -> bool: return ligne.get("quoi") == "heros")
	if lignes.is_empty():
		return ""
	var nom: String = lignes[-1]["nom"]
	return "" if nom == NOM_PAR_DEFAUT else nom


## Un fait du compte : il survit au héros (« fin_vue » : l'histoire a été finie une fois).
static func noter(compte: Dictionary, cle: String, valeur: Variant = true) -> void:
	var garde: Variant = compte.get(CLE, {})
	if not garde is Dictionary:
		garde = {}
	var faits: Variant = garde.get("faits", {})
	if not faits is Dictionary:
		faits = {}
	faits[cle] = valeur
	garde["faits"] = faits
	compte[CLE] = garde


static func valeur(compte: Dictionary, cle: String) -> Variant:
	var garde: Variant = compte.get(CLE, {})
	var faits: Variant = garde.get("faits", {}) if garde is Dictionary else {}
	return faits.get(cle) if faits is Dictionary else null


static func sait(compte: Dictionary, cle: String) -> bool:
	var v: Variant = valeur(compte, cle)
	return typeof(v) != TYPE_NIL and not (v is bool and v == false)


static func heros_tombes(compte: Dictionary) -> int:
	return mur(compte).filter(func(ligne: Dictionary) -> bool: return ligne.get("quoi") == "heros").size()


## À la mort qui fait tout perdre (sauvegarde.gd, juste avant la partie neuve) : le
## héros est gravé sur le mur. [param joueur] : l'autoload Joueur, encore intact.
static func retenir(compte: Dictionary, joueur, manche := 0) -> void:
	if not actif():
		return
	var quete := 0
	var Deroulement: GDScript = load("res://scripts/histoire/deroulement.gd")
	var en_cours: Dictionary = Deroulement.new(joueur).quete_en_cours()
	if not en_cours.is_empty():
		quete = int(en_cours["numero"])
	graver(compte, joueur.personnage.obtenir_nom(), "heros", quete, manche)
	if joueur is Node and joueur.is_inside_tree():
		joueur.get_node("/root/Debug").noter("histoire", "mort : %s, gravé sur le mur, quête %d, manche %d, %d noms" % [
			joueur.personnage.obtenir_nom(), quete, manche, mur(compte).size()])
