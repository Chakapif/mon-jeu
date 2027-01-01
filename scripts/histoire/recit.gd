extends RefCounted
## =============================================================================
## recit.gd — Les fiches de l'histoire, lues dans les données
## =============================================================================
## Une quête par fichier : scripts/bdd/data/essai/histoire/NN_nom.json (NN : son
## numéro, deux chiffres), ou NNb_nom.json : une quête glissée après la NN, sans renuméroter
## les suivantes (« 10 bis »). personnages.json : qui est qui, et ce que chacun dit
## selon la mémoire du monde. Mode d'emploi : LISEZMOI.md du même dossier.
## Rien ici ne change la partie : on lit, on vérifie, on rend.

const DOSSIER := "res://scripts/bdd/data/essai/histoire"
const PERSONNAGES := "personnages.json"
const OUVERTURE := "a_l_ouverture.json"
## Les vrais signaux du jeu (ecoute_du_jeu.gd) qu'attend « quand » : "nom" ou "nom:sujet".
const EVENEMENTS := ["ennemi_mort", "lieu_gagne", "garm_vaincu", "dragon_tue", "vague_finie",
	"carte_ouverte", "siege_tenu"]
const TYPES := ["aller", "parler", "tenir", "battre", "porter", "choisir", "quete", "script", "attendre"]

const SUITES := {"b": "bis", "c": "ter"}

static var _quetes: Array = []
static var _personnages := {}
static var _dossier_lu := ""


## Les quêtes, rangées dans l'ordre où elles se jouent (« rang » : le numéro, puis la lettre). [param dossier] : un autre dossier (tests).
static func quetes(dossier := DOSSIER) -> Array:
	_lire(dossier)
	return _quetes


static func quete(id: String, dossier := DOSSIER) -> Dictionary:
	for fiche: Dictionary in quetes(dossier):
		if fiche["id"] == id:
			return fiche
	return {}


## Les étapes qu'on joue : sans les « retiree », qui ne gardent que leur rang (deroulement.gd).
static func etapes_jouees(fiche: Dictionary) -> Array:
	return fiche["etapes"].filter(func(e: Dictionary) -> bool: return not e.get("retiree", false))


## La quête [param numero] ; celle qui a une lettre n'est pas la sienne : voir trouver().
static func par_numero(numero: int, dossier := DOSSIER) -> Dictionary:
	return trouver(str(numero), dossier)


## La quête que nomme [param dite] : « 10 », « 10b » ou « 10 bis » ; {} si elle n'existe pas.
static func trouver(dite: String, dossier := DOSSIER) -> Dictionary:
	for fiche: Dictionary in quetes(dossier):
		if dite.strip_edges().to_lower() in ["%d%s" % [fiche["numero"], fiche["suite"]], dite_de(fiche)]:
			return fiche
	return {}


## Son numéro tel qu'on le dit : « 10 », « 10 bis ». Pour l'écran et le journal.
static func dite_de(fiche: Dictionary) -> String:
	var suite := str(fiche.get("suite", ""))
	return str(int(fiche.get("numero", 0))) + (" " + str(SUITES.get(suite, suite)) if suite != "" else "")


## La quête juste avant [param fiche], {} pour la première.
static func precedente(fiche: Dictionary, dossier := DOSSIER) -> Dictionary:
	var avant := {}
	for autre: Dictionary in quetes(dossier):
		if autre["rang"] < fiche["rang"]:
			avant = autre
	return avant


## {"maelle": {"pnj": "pnj_villageoise", "nom": "Maëlle", "repliques": [...]}, ...}
static func personnages(dossier := DOSSIER) -> Dictionary:
	_lire(dossier)
	return _personnages


## Le personnage de l'histoire derrière ce PNJ ("" s'il n'en est pas un).
static func qui_est(id_pnj: String, dossier := DOSSIER) -> String:
	for qui: String in personnages(dossier):
		if personnages(dossier)[qui].get("pnj", "") == id_pnj:
			return qui
	return ""


static func pnj_de(qui: String, dossier := DOSSIER) -> String:
	return str(personnages(dossier).get(qui, {}).get("pnj", qui))


static func nom_de(qui: String, dossier := DOSSIER) -> String:
	return str(personnages(dossier).get(qui, {}).get("nom", qui))


## Ce qui se lance à chaque ouverture de carte : [{"script", "si"}] (a_l_ouverture.json).
static func a_l_ouverture(dossier := DOSSIER) -> Array:
	var lu: Variant = _json(dossier.path_join(OUVERTURE))
	var liste: Variant = lu.get("scripts", []) if lu is Dictionary else []
	return (liste if liste is Array else []).filter(func(e: Variant) -> bool: return e is Dictionary and e.has("script"))


## Les catégories du journal qu'aucun chemin du jeu n'écrit encore sur cette carte (secours.json) :
## une étape qui les attend a son repère de secours. Ôter la catégorie quand le chemin existe.
## [param quoi] « cartes » : les cartes où aucun chemin du jeu ne mène encore.
static func ecrites_ailleurs(dossier := DOSSIER, quoi := "ailleurs") -> Array:
	var lu: Variant = _json(dossier.path_join("secours.json"))
	var liste: Variant = lu.get(quoi, []) if lu is Dictionary else []
	return liste if liste is Array else []


static func oublier() -> void:
	_dossier_lu = ""
	_quetes = []
	_personnages = {}


## Les fautes des fiches, en clair ; vide si tout va bien.
static func fautes(dossier := DOSSIER) -> Array[String]:
	var resultat: Array[String] = []
	var numeros := {}
	for fiche: Dictionary in quetes(dossier):
		var ou := "%s" % fiche["id"]
		for champ in ["titre", "lieu", "etapes", "passe"]:
			if not fiche.has(champ):
				resultat.append("%s : il manque « %s »" % [ou, champ])
		if numeros.has(fiche["rang"]):
			resultat.append("%s : numéro %s déjà pris" % [ou, dite_de(fiche)])
		numeros[fiche["rang"]] = true
		for decor: Variant in fiche.get("decor", []):
			var chemin := str(decor.get("scene", decor.get("script", ""))) if decor is Dictionary else ""
			if not ResourceLoader.exists(chemin):
				resultat.append("%s : décor introuvable « %s » (« scene » ou « script »)" % [ou, chemin])
		var dons: Variant = fiche.get("donne", {})
		for don: Variant in (dons if dons is Array else [dons]):
			if not don is Dictionary or not don.get("si", {}) is Dictionary:
				resultat.append("%s : « donne » est {\"objet\" ou \"emplacement\", \"rarete\", \"si\"}, ou une liste de ceux-là" % ou)
		var etapes: Array = fiche.get("etapes", [])
		if etapes.is_empty():
			resultat.append("%s : aucune étape" % ou)
		for etape: Dictionary in etapes:
			var la := "%s/%s" % [ou, etape.get("id", "?")]
			if not etape.get("type", "") in TYPES:
				resultat.append("%s : type inconnu « %s »" % [la, etape.get("type", "")])
			if str(etape.get("journal", "")) == "":
				resultat.append("%s : il manque la phrase du journal" % la)
			elif str(etape["journal"]).length() > 100:
				resultat.append("%s : phrase du journal trop longue" % la)
			var a_dire: Array = etape.get("phrases", []) + etape.get("phrases_fin", []) + etape.get("pas_encore", [])
			for option: Dictionary in etape.get("options", []):
				a_dire.append_array(option.get("phrases", []))
			for phrase in a_dire:
				if not phrase is Dictionary or not phrase.has("texte") or not phrase.has("voix"):
					resultat.append("%s : une phrase s'écrit {\"qui\", \"texte\", \"voix\"}" % la)
			match etape.get("type", ""):
				"aller":
					if not etape.has("lieu") and not etape.has("carte") and not etape.has("trace"):
						resultat.append("%s : « lieu » [x, y, z], « carte » ou « trace »" % la)
				"parler", "porter":
					if str(etape.get("qui", "")) == "":
						resultat.append("%s : à qui parler (« qui »)" % la)
				"tenir", "battre", "attendre":
					if not etape.has("trace") and not etape.has("cible") and not etape.has("quand"):
						resultat.append("%s : « quand », « cible » ou « trace »" % la)
				"quete":
					if str(etape.get("quete", "")) == "":
						resultat.append("%s : quelle quête (« quete »)" % la)
				"choisir":
					if etape.get("options", []).size() < 2:
						resultat.append("%s : deux « options » au moins" % la)
				"script":
					if not ResourceLoader.exists(str(etape.get("script", ""))):
						resultat.append("%s : script introuvable" % la)
			for avec_quand: Dictionary in [etape] + etape.get("options", []):
				var quand: Variant = avec_quand.get("quand", [])
				for voulu: Variant in (quand if quand is Array else [quand]):
					if not str(voulu).get_slice(":", 0) in EVENEMENTS:
						resultat.append("%s : « quand » inconnu, « %s »" % [la, voulu])
			for avec_trace: Dictionary in [etape] + etape.get("options", []):
				if not avec_trace.has("trace"):
					continue
				var motif := RegEx.create_from_string(str(avec_trace["trace"]), false)
				if not motif.is_valid():
					resultat.append("%s : « trace » n'est pas une expression valable" % la)
				elif motif.search(str(avec_trace.get("exemple", ""))) == null:
					resultat.append("%s : « exemple » (une ligne du journal que « trace » reconnaît) manque ou ne convient pas" % la)
	return resultat


static func _lire(dossier: String) -> void:
	if _dossier_lu == dossier:
		return
	_dossier_lu = dossier
	_quetes = []
	_personnages = {}
	var lu: Variant = _json(dossier.path_join(PERSONNAGES))
	if lu is Dictionary:
		for qui: String in lu:
			if not qui.begins_with("_") and lu[qui] is Dictionary:
				_personnages[qui] = lu[qui]
	var fichiers := Array(DirAccess.get_files_at(dossier))
	fichiers.sort()
	var nom := RegEx.create_from_string("^(\\d\\d)([b-z]?)_.*\\.json$")
	for fichier: String in fichiers:
		var lu_du_nom := nom.search(fichier)
		if lu_du_nom == null:
			continue
		var fiche: Variant = _json(dossier.path_join(fichier))
		if not fiche is Dictionary:
			push_warning("recit.gd : fiche illisible : %s" % fichier)
			continue
		fiche["id"] = str(fiche.get("id", fichier.get_basename()))
		fiche["numero"] = int(fiche.get("numero", int(lu_du_nom.get_string(1))))
		fiche["suite"] = lu_du_nom.get_string(2)
		fiche["rang"] = "%03d%s" % [fiche["numero"], fiche["suite"]]
		_quetes.append(fiche)
	_quetes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["rang"] < b["rang"])


static func _json(chemin: String) -> Variant:
	if not FileAccess.file_exists(chemin):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(chemin))
