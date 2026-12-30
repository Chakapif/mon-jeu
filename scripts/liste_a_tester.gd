extends Node
## =============================================================================
## liste_a_tester.gd — Ce qu'il y a à tester, et ce qui l'est déjà
## =============================================================================
## Elle ne montre rien : panneau_essais.gd l'affiche. Avec --terminal, les lignes
## sont celles de messages/a_tester.jsonl, relu chaque seconde : on peut les changer
## pendant la partie. Une ligne du fichier par essai :
##   {"id": "coffre", "texte": "Ouvre ton coffre", "trace": "\\[butin\\] .*coffre"}
##   {"fiche": "tour_ouverte"}   le nom, la trace, le lieu et la commande viennent de la fiche
## « lieu » ([x, y, z]) et « commande » (« /dragons 1 ») donnent un bouton à la ligne : il
## déplace le héros, puis lance la commande par le registre (commandes_terminal.gd), et
## par rien d'autre. Une commande que le jeu ne connaît pas est refusée.
## "trace" : l'évènement qui coche la ligne, cherché dans ce que le journal de partie
## note (Debug.ligne_notee). "coche": true ou false, coché d'office ou à refaire.
## Sans --terminal, les lignes sont les fiches jouables (fiches_essais.gd) dont le
## système est allumé sur la carte ouverte. Une carte à part a sa propre liste, la même avec ou
## sans --terminal : data/mondes/<carte>/a_tester.jsonl (les lieux des autres n'y existent pas). Éteint avec F1 pour comparer, il garde sa
## fiche ; allumé avec F1, il la fait venir.
##
## Ce qui est coché est écrit dans a_tester_etat.json, par le jeu seulement. La porte
## de l'assistant passe par lire(), ajouter(), cocher(), retirer() et remplacer() ;
## toutes renvoient {"ok", "texte", "donnees"}.
## Aucun système de Godot ne fait cela ; le fichier suit la forme de reponses.jsonl.

signal change

const Fiches := preload("res://scripts/fiches_essais.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const Aide := preload("res://scripts/aide_commandes.gd")
const DOSSIER := "user://messages"
const FICHIER := DOSSIER + "/a_tester.jsonl"
const ETAT := DOSSIER + "/a_tester_etat.json"
const ETAT_FICHES := DOSSIER + "/fiches_essais_etat.json"
const INTERVALLE := 1.0  # s entre deux lectures
const BORD := 2000.0     # m : au-delà, ce n'est pas un lieu
const GARDES := 200      # états retenus pour des lignes qui ne sont plus dans la liste

const PAR_LE_JOURNAL := "par le journal"
const AU_CLIC := "au clic"
const PAR_L_ASSISTANT := "par l'assistant"

## Faux : la liste suit les fiches d'essai. Un test le change.
static var par_le_fichier := OS.get_cmdline_user_args().has("--terminal")

## Dans l'ordre : {"id", "texte", "fiche", "trace", "commande", "lieu"} ; lieu : [x, y, z], ou [].
var lignes: Array[Dictionary] = []
## Ce qui n'a pas pu être lu, en clair.
var erreurs: Array[String] = []

var _fiches := {}       # id -> fiche
var _allumes: Array = []  # systèmes allumés par les données de la carte
var _lignes_du_fichier: Array[Dictionary] = []  # {"id", "brut"}, les illisibles aussi
var _source = null      # le contenu déjà lu
var _traces := {}       # id -> RegEx
var _etats := {}        # id -> {"coche", "heure", "facon", "preuve", "demande"}
var _ecrit := ""


func _ready() -> void:
	name = "ListeATester"
	process_mode = PROCESS_MODE_ALWAYS  # le chat ouvert met le jeu en pause
	add_to_group("liste_a_tester")
	var carte: String = get_node("/root/Sauvegarde").carte
	_allumes = Fiches.systemes_allumes(carte)
	for fiche in Fiches.lire(carte):
		_fiches[fiche["id"]] = fiche
	_lire_etats()
	relire()
	get_node("/root/Debug").ligne_notee.connect(_sur_ligne_notee)
	var minuterie := Timer.new()
	minuterie.wait_time = INTERVALLE
	minuterie.autostart = true
	minuterie.timeout.connect(relire)
	add_child(minuterie)


## La fiche d'essai d'une ligne, {} si elle n'en a pas.
func fiche_de(ligne: Dictionary) -> Dictionary:
	return _fiches.get(ligne["fiche"], {})


func est_cochee(id: String) -> bool:
	return _etats.get(id, {}).get("coche", false)


## Le clic du joueur sur la case.
func cliquer(id: String) -> void:
	_marquer(id, not est_cochee(id), AU_CLIC)
	_enregistrer()


## Relit la source si elle a changé.
func relire() -> void:
	var source := _lire_la_source()
	if source == _source:
		return
	_source = source
	lignes.clear()
	erreurs.clear()
	_traces.clear()
	_lignes_du_fichier.clear()
	var numero := 0
	for brut in source.split("\n"):
		numero += 1
		brut = brut.strip_edges()
		if brut != "":
			_lignes_du_fichier.append({"id": _ajouter_la_ligne(brut, numero), "brut": brut})
	for id in _etats:
		if not _est_dans_la_liste(id):
			_etats[id].erase("demande")
	_enregistrer()


func _est_dans_la_liste(id: String) -> bool:
	return lignes.any(func(ligne: Dictionary) -> bool: return ligne["id"] == id)


func _lire_la_source() -> String:
	var a_elle := "%s%s/a_tester.jsonl" % [Fiches.DONNEES + Monde.PREFIXE, Monde.ouvert]
	if Monde.ouvert != "" and FileAccess.file_exists(a_elle):
		return FileAccess.get_file_as_string(a_elle)
	if par_le_fichier:
		var fichier := FileAccess.open(FICHIER, FileAccess.READ)
		if fichier != null:
			return fichier.get_as_text()
		# Pris par un autre programme : on garde ce qu'on avait.
		return _source if _source != null and FileAccess.file_exists(FICHIER) else ""
	var jouables := _fiches.values().filter(func(f: Dictionary) -> bool:
		return f["etat"] == "jouable" and _est_la(f["systeme"]))
	return "\n".join(jouables.map(func(f: Dictionary) -> String: return JSON.stringify({"fiche": f["id"]})))


func _est_la(systeme: String) -> bool:
	return systeme == "" or systeme in _allumes or Catalogue.systeme_actif(systeme)


# Renvoie l'identifiant de la ligne, "" si elle est ignorée.
func _ajouter_la_ligne(brut: String, numero: int) -> String:
	var json := JSON.new()
	if json.parse(brut) != OK or not json.data is Dictionary:
		erreurs.append("ligne %d : JSON illisible" % numero)
		return ""
	var ligne := _comprendre(json.data)
	if ligne["texte"] == "":
		erreurs.append("ligne %d : ni « texte », ni fiche connue" % numero)
		return ""
	var id: String = ligne["id"]
	if _est_dans_la_liste(id):
		erreurs.append("ligne %d : « %s » est déjà dans la liste" % [numero, id])
		return ""
	if ligne["fiche"] != "" and fiche_de(ligne).is_empty():
		erreurs.append("ligne %d : fiche inconnue, « %s »" % [numero, ligne["fiche"]])
	if json.data.get("lieu") != null and _lieu(json.data["lieu"]).is_empty():
		erreurs.append("ligne %d : « lieu » s'écrit [x, y, z]" % numero)
	if ligne["commande"] != "" and not commande_connue(ligne["commande"]):
		erreurs.append("ligne %d : commande inconnue, « %s »" % [numero, ligne["commande"]])
		ligne["commande"] = ""
	if ligne["trace"] != "":
		var trace := RegEx.create_from_string(ligne["trace"], false)
		if trace.is_valid():
			_traces[id] = trace
		else:
			erreurs.append("ligne %d : « trace » n'est pas une expression valable" % numero)
	lignes.append(ligne)
	_suivre_la_demande(id, json.data.get("coche"))
	return id


# Ce qui manque vient de la fiche. Une valeur vide compte comme absente.
func _comprendre(brute: Dictionary) -> Dictionary:
	var ligne := {}
	for cle in ["id", "texte", "fiche", "trace", "commande"]:
		ligne[cle] = str(brute[cle]).strip_edges() if brute.get(cle) != null else ""
	var fiche := fiche_de(ligne)
	if ligne["texte"] == "":
		ligne["texte"] = str(fiche.get("nom", ""))
	if ligne["trace"] == "":
		ligne["trace"] = str(fiche.get("trace", ""))
	if ligne["commande"] == "":
		ligne["commande"] = str(fiche.get("commande", ""))
	ligne["lieu"] = _lieu(brute.get("lieu"))
	if ligne["lieu"].is_empty():
		ligne["lieu"] = _lieu(fiche.get("lieu"))
	for nom in [ligne["fiche"], ligne["texte"]]:
		if ligne["id"] == "":
			ligne["id"] = nom
	ligne["id"] = _en_un_mot(ligne["id"])
	return ligne


# [x, y, z], ou « x y z » écrit à la porte. [] : ce n'est pas un lieu.
static func _lieu(voulu: Variant) -> Array:
	if voulu is String:
		var nombres := Array(voulu.replace(",", " ").split(" ", false))
		if not nombres.all(func(n: String) -> bool: return n.is_valid_float()):
			return []
		voulu = nombres.map(func(n: String) -> float: return float(n))
	if not voulu is Array or voulu.size() != 3 or not voulu.all(func(n: Variant) -> bool:
			return (n is float or n is int) and is_finite(n) and absf(n) <= BORD):
		return []
	return voulu


## Vrai si [param ligne] commence par « / » et une commande déclarée par le jeu.
static func commande_connue(ligne: String) -> bool:
	return ligne.begins_with("/") and ligne.get_slice(" ", 0).substr(1) in Aide.noms()


# Pour se relire dans le journal.
func _en_un_mot(texte: String) -> String:
	return RegEx.create_from_string("[^a-z0-9]+").sub(texte.to_lower(), "_", true).left(40)


# « coche » du fichier n'agit que lorsqu'il change : le clic du joueur, venu après,
# n'est pas défait à la lecture suivante.
func _suivre_la_demande(id: String, demande) -> void:
	if not demande is bool:
		if _etats.has(id):
			_etats[id].erase("demande")
		return
	if _etats.get(id, {}).get("demande") == demande:
		return
	if demande != est_cochee(id):
		_marquer(id, demande, PAR_L_ASSISTANT)
	if not _etats.has(id):
		_etats[id] = {"coche": false}
	_etats[id]["demande"] = demande


# --- Cocher ------------------------------------------------------------------

func _sur_ligne_notee(texte: String) -> void:
	if texte.begins_with("[essai]") or not is_inside_tree():
		return  # les nôtres, ou la carte qui se ferme
	var cochees := false
	for id: String in _traces:
		# Décochée à la main : l'évènement ne prouvait rien, il ne la recoche pas.
		if est_cochee(id) or _etats.get(id, {}).get("facon") == AU_CLIC or _traces[id].search(texte) == null:
			continue
		_marquer(id, true, PAR_LE_JOURNAL, texte)
		cochees = true
	if cochees:
		_enregistrer()


func _marquer(id: String, coche: bool, facon: String, preuve := "") -> void:
	var etat := {"coche": coche, "facon": facon, "heure": Time.get_datetime_string_from_system(false, true)}
	if preuve != "":
		etat["preuve"] = preuve
	if _etats.get(id, {}).has("demande"):
		etat["demande"] = _etats[id]["demande"]
	_etats[id] = etat
	var fiche := ""
	for ligne in lignes:
		if ligne["id"] == id and not fiche_de(ligne).is_empty():
			fiche = ", fiche " + ligne["fiche"]
	get_node("/root/Debug").noter("essai", "%s : %s, %s%s, à %s" % [
		"coché" if coche else "décoché", id, facon, fiche, etat["heure"].get_slice(" ", 1)])


# --- L'état, gardé d'un lancement à l'autre ------------------------------------

func _chemin_etat() -> String:
	return ETAT if par_le_fichier else ETAT_FICHES


func _lire_etats() -> void:
	if not FileAccess.file_exists(_chemin_etat()):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(_chemin_etat())) != OK or not json.data is Dictionary:
		return  # abîmé : rien n'est coché, et il sera récrit
	var vus := {}
	if json.data.get("gardes") is Dictionary:
		vus = json.data["gardes"]
	if json.data.get("lignes") is Array:
		for ligne in json.data["lignes"]:
			if ligne is Dictionary:
				vus[str(ligne.get("id", ""))] = ligne
	for id in vus:
		if not vus[id] is Dictionary or not vus[id].get("coche") is bool:
			continue
		_etats[id] = {"coche": vus[id]["coche"]}
		for cle in ["heure", "facon", "preuve"]:
			if vus[id].get(cle) is String:
				_etats[id][cle] = vus[id][cle]
		if vus[id].get("demande") is bool:
			_etats[id]["demande"] = vus[id]["demande"]


# Après tout changement : le fichier, puis l'écran.
func _enregistrer() -> void:
	var gardes := _etats.duplicate()
	for ligne in lignes:
		gardes.erase(ligne["id"])
	for id in gardes.keys().slice(0, maxi(gardes.size() - GARDES, 0)):
		gardes.erase(id)
		_etats.erase(id)
	var contenu := JSON.stringify({"lignes": _montrer(), "erreurs": erreurs, "gardes": gardes}, "\t", false)
	if contenu != _ecrit:
		_ecrit = contenu
		_ecrire(_chemin_etat(), contenu)
	change.emit()


# À côté puis renommé : un arrêt brutal ne laisse pas un fichier coupé.
func _ecrire(chemin: String, contenu: String) -> bool:
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	var fichier := FileAccess.open(chemin + ".tmp", FileAccess.WRITE)
	if fichier == null:
		push_warning("liste_a_tester.gd : %s non écrit" % chemin)
		return false
	fichier.store_string(contenu)
	fichier.close()
	return DirAccess.rename_absolute(chemin + ".tmp", chemin) == OK


func _montrer() -> Array:
	return lignes.map(func(ligne: Dictionary) -> Dictionary:
		var montree := ligne.duplicate()
		for cle in ["commande", "lieu"]:
			if montree[cle].is_empty():
				montree.erase(cle)  # une ligne sans bouton garde sa forme
		montree["coche"] = false
		montree.merge(_etats.get(ligne["id"], {}), true)
		return montree)


# --- Pour la porte de l'assistant ----------------------------------------------

func lire() -> Dictionary:
	var faites := lignes.filter(func(l: Dictionary) -> bool: return est_cochee(l["id"])).size()
	return _reponse(true, "%d essais sur %d faits" % [faites, lignes.size()],
		{"lignes": _montrer(), "erreurs": erreurs.duplicate()})


## [param ligne] : comme dans le fichier. Un identifiant déjà là remplace sa ligne.
func ajouter(ligne: Dictionary) -> Dictionary:
	var refus := _refus([ligne])
	if refus != "":
		return _reponse(false, refus)
	return _changer(func(textes: Array[Dictionary]) -> void:
		var nouvelle := _en_texte(ligne)
		for i in textes.size():
			if textes[i]["id"] == nouvelle["id"]:
				textes[i] = nouvelle
				return
		textes.append(nouvelle))


func cocher(id: String, coche: bool) -> Dictionary:
	relire()
	id = _en_un_mot(id)
	if not _est_dans_la_liste(id):
		return _inconnue(id)
	if est_cochee(id) != coche:
		_marquer(id, coche, PAR_L_ASSISTANT)
		_enregistrer()
	return lire()


func retirer(id: String) -> Dictionary:
	var refus := _refus([])
	if refus != "":
		return _reponse(false, refus)
	relire()
	id = _en_un_mot(id)
	if not _est_dans_la_liste(id):
		return _inconnue(id)
	_etats.erase(id)
	return _changer(func(textes: Array[Dictionary]) -> void:
		textes.assign(textes.filter(func(t: Dictionary) -> bool: return t["id"] != id)))


## Rien n'est changé si une seule des lignes ne convient pas.
func remplacer(nouvelles: Array) -> Dictionary:
	var refus := _refus(nouvelles)
	if refus != "":
		return _reponse(false, refus)
	return _changer(func(textes: Array[Dictionary]) -> void: textes.assign(nouvelles.map(_en_texte)))


func _refus(nouvelles: Array) -> String:
	if not par_le_fichier:
		return "Sans --terminal, la liste suit les fiches d'essai"
	for ligne in nouvelles:
		if not ligne is Dictionary or _comprendre(ligne)["texte"] == "":
			return "Il faut un « texte », ou une « fiche » connue : %s" % [ligne]
		if str(ligne.get("commande", "")) != "" and not commande_connue(str(ligne["commande"])):
			return "Commande inconnue : %s (/aide liste les commandes)" % ligne["commande"]
		if ligne.get("lieu") != null and str(ligne["lieu"]) != "" and _lieu(ligne["lieu"]).is_empty():
			return "« lieu » s'écrit « x y z », en mètres : %s" % ligne["lieu"]
	return ""


# Un « coche » redemandé ici s'applique, même si le fichier le disait déjà.
func _en_texte(ligne: Dictionary) -> Dictionary:
	var propre := {}
	for cle: String in ["id", "texte", "fiche", "trace", "commande", "lieu", "coche"]:
		if ligne.get(cle) != null and str(ligne[cle]) != "":
			propre[cle] = ligne[cle]
	var id: String = _comprendre(ligne)["id"]
	if propre.has("coche") and _etats.has(id):
		_etats[id].erase("demande")
	return {"id": id, "brut": JSON.stringify(propre, "", false)}


# Récrit le fichier. [param geste] change les lignes.
func _changer(geste: Callable) -> Dictionary:
	relire()  # ce que le coordinateur vient d'écrire n'est pas perdu
	var textes := _lignes_du_fichier.duplicate()
	geste.call(textes)
	if not _ecrire(FICHIER, "".join(textes.map(func(t: Dictionary) -> String: return t["brut"] + "\n"))):
		return _reponse(false, "Fichier non écrit : " + FICHIER)
	_source = null
	relire()
	return lire()


func _inconnue(id: String) -> Dictionary:
	return _reponse(false, "Pas dans la liste : %s. Il y a : %s" % [id,
		", ".join(lignes.map(func(l: Dictionary) -> String: return l["id"]))])


func _reponse(ok: bool, texte: String, donnees := {}) -> Dictionary:
	return {"ok": ok, "texte": texte, "donnees": donnees}
