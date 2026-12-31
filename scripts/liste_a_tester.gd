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
## « carte » dit pour quelle carte est la ligne ("grand_siege") ; rien d'écrit : la carte d'essai.
## « retour » : la commande qui défait la première ; une fois lancée, le bouton devient « Revenir ».
## « remettre » : les commandes lancées avant tout le reste, pour un boss déjà battu dans la partie
## (« /lieu orages orage » le remet debout) ; de la ligne, sinon de sa fiche.
## Sur une carte où ce fichier n'a aucune ligne, la liste est celle livrée avec le jeu, data/a_tester.json, la même pour
## tout le monde : une par carte, refaite à chaque version, contrôlée par controler().
## Une carte où elle est éteinte montre les fiches jouables (fiches_essais.gd) dont le
## système est allumé sur la carte ouverte. Éteint avec F1 pour comparer, il garde sa
## fiche ; allumé avec F1, il la fait venir.
##
## Ce qui est coché est écrit chez le joueur, un fichier par sorte de liste (ETATS), par
## le jeu seulement. La porte
## de l'assistant passe par lire(), ajouter(), cocher(), retirer() et remplacer() ;
## toutes renvoient {"ok", "texte", "donnees"}.
## Aucun système de Godot ne fait cela ; le fichier suit la forme de reponses.jsonl.

signal change

const Fiches := preload("res://scripts/fiches_essais.gd")
const Aide := preload("res://scripts/aide_commandes.gd")
const Cartes := preload("res://scripts/cartes.gd")
const DOSSIER := "user://messages"
const FICHIER := DOSSIER + "/a_tester.jsonl"
const ETAT := DOSSIER + "/a_tester_etat.json"
const ETAT_FICHES := DOSSIER + "/fiches_essais_etat.json"
const ETAT_LIVREE := DOSSIER + "/a_tester_livree_etat.json"
const ETAT_PREMIERS_PAS := DOSSIER + "/premiers_pas_etat.json"
const CLES_LIVREES := ["id", "texte", "fiche", "trace", "commande", "lieu", "retour", "remettre", "au_clic", "sans_bouton"]
const TEXTE_MAX := 60       # deux lignes à l'écran
const CARTE_D_OFFICE := "essai"  # celle d'une ligne locale qui n'en nomme pas
const LOCALE := "locale"    # messages/a_tester.jsonl
const LIVREE := "livrée"    # data/a_tester.json
const FICHES := "fiches"    # le catalogue des fiches d'essai
const PREMIERS_PAS := "premiers pas"  # data/premiers_pas.json (premiers_pas.gd)
const ETATS := {LOCALE: ETAT, LIVREE: ETAT_LIVREE, FICHES: ETAT_FICHES, PREMIERS_PAS: ETAT_PREMIERS_PAS}
const INTERVALLE := 1.0  # s entre deux lectures
const BORD := 2000.0     # m : au-delà, ce n'est pas un lieu
const GARDES := 200      # états retenus pour des lignes qui ne sont plus dans la liste

const PAR_LE_JOURNAL := "par le journal"
const AU_CLIC := "au clic"
const PAR_L_ASSISTANT := "par l'assistant"
## L'avis du joueur sur une ligne (panneau_essais.gd, ✓ et ✗). Une ligne cochée sans avis, d'avant
## les deux boutons ou cochée par le journal, compte comme ✓.
const VA := "ok"
const VA_PAS := "non"

## Vrai : le fichier local compte, et la porte peut le changer. Un test le change.
static var par_le_fichier := OS.get_cmdline_user_args().has("--terminal")
## La liste livrée avec le jeu. Un test la change ; "" : aucune.
static var livree := "res://scripts/bdd/data/a_tester.json"

## Ce qui n'a rien à faire dans une liste publique : chemins, adresses.
static var _prive := RegEx.create_from_string("(?i)/home/|/mnt/|[a-z]:\\\\|user://|https?://|@")

## Dans l'ordre : {"id", "texte", "fiche", "trace", "commande", "lieu"} ; lieu : [x, y, z], ou [].
var lignes: Array[Dictionary] = []
## LOCALE, LIVREE ou FICHES : d'où viennent les lignes en ce moment.
var sorte := ""
## Vrai : les fiches, même si la carte a une liste livrée (panneau_essais.gd, F2).
var catalogue := false
## Ce qui n'a pas pu être lu, en clair.
var erreurs: Array[String] = []

var _carte := ""
var _livrees: Array = []  # les lignes livrées pour cette carte
var _local = null         # le fichier local, tel que lu
var _d_ici := PackedStringArray()   # ses lignes pour cette carte ; "" à la place des autres
var _d_ailleurs := PackedStringArray()  # celles des autres cartes, gardées telles quelles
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
	_carte = get_node("/root/Sauvegarde").carte
	_lire_les_fiches()
	_livrees = _lignes_livrees()
	relire()
	get_node("/root/Debug").ligne_notee.connect(_sur_ligne_notee)
	var minuterie := Timer.new()
	minuterie.wait_time = INTERVALLE
	minuterie.autostart = true
	minuterie.timeout.connect(relire)
	add_child(minuterie)


func _lire_les_fiches() -> void:
	_allumes = Fiches.systemes_allumes(_carte)
	for fiche in Fiches.lire(_carte):
		_fiches[fiche["id"]] = fiche


func _lignes_livrees() -> Array:
	return lire_la_livree()["listes"][_carte]["lignes"] if est_allumee(_carte) else []


## La fiche d'essai d'une ligne, {} si elle n'en a pas.
func fiche_de(ligne: Dictionary) -> Dictionary:
	return _fiches.get(ligne["fiche"], {})


func est_cochee(id: String) -> bool:
	return _etats.get(id, {}).get("coche", false)


## Le clic du joueur sur la case.
func cliquer(id: String) -> void:
	_marquer(id, not est_cochee(id), AU_CLIC)
	_enregistrer()


## VA, VA_PAS, ou "" : rien de dit.
func avis_de(id: String) -> String:
	var etat: Dictionary = _etats.get(id, {})
	return etat.get("avis", VA if etat.get("coche", false) else "")


## Le joueur dit que [param id] va (VA), ne va pas (VA_PAS), ou retire son avis (""). La ligne est
## cochée dans les deux premiers cas : elle a été essayée, et le journal ne la change plus.
func donner_avis(id: String, avis: String) -> void:
	_marquer(id, avis != "", AU_CLIC)
	if avis != "":
		_etats[id]["avis"] = avis
	var ligne: Dictionary = {}
	for l in lignes:
		if l["id"] == id:
			ligne = l
	get_node("/root/Debug").noter("avis", "%s, %s, « %s », carte %s%s" % [
		{VA: "✓ ça va", VA_PAS: "✗ ça ne va pas"}.get(avis, "retiré"), id, ligne.get("texte", ""), _carte, _ou_est_le_heros()])
	_enregistrer()


func _ou_est_le_heros() -> String:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros == null:
		return ""
	var p := heros.global_position
	return ", en (%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]


## Ce que le jeu apporte lui-même, {} s'il n'y a rien ou si c'est illisible.
static func lire_la_livree() -> Dictionary:
	if livree == "" or not FileAccess.file_exists(livree):
		return {}
	var lue: Variant = JSON.parse_string(FileAccess.get_file_as_string(livree))
	return lue if lue is Dictionary else {}


## Les fautes de la liste livrée, en clair ; vide si tout va bien. [param cartes] : les seules
## qui peuvent en avoir une. [param fiches] : les fiches d'essai, par identifiant.
static func controler(donnees: Dictionary, cartes: Array, fiches: Dictionary) -> Array:
	var fautes: Array = []
	if str(donnees.get("version", "")) == "":
		fautes.append("« version » : à quelle version du jeu va cette liste ?")
	for carte: String in donnees.get("listes", {}):
		var liste: Dictionary = donnees["listes"][carte]
		if carte not in cartes:
			fautes.append("« %s » : pas de liste pour cette carte (%s)" % [carte, ", ".join(cartes)])
		if not liste.get("allumee") is bool or not liste.get("lignes") is Array:
			fautes.append("« %s » : il faut « allumee » (true ou false) et « lignes »" % carte)
			continue
		var vus := []
		for ligne: Variant in liste["lignes"]:
			if not ligne is Dictionary or str(ligne.get("id", "")) == "":
				fautes.append("%s : une ligne sans « id » : %s" % [carte, ligne])
				continue
			var ou := "%s, « %s »" % [carte, ligne["id"]]
			if ligne["id"] in vus:
				fautes.append(ou + " : deux fois")
			vus.append(ligne["id"])
			for cle: String in ligne:
				if cle not in CLES_LIVREES:
					fautes.append("%s : « %s » n'existe pas (%s)" % [ou, cle, ", ".join(CLES_LIVREES)])
			if str(ligne.get("texte", "")).length() not in range(10, TEXTE_MAX + 1):
				fautes.append("%s : « texte » de 10 à %d signes" % [ou, TEXTE_MAX])
			if _prive.search(str(ligne)) != null:
				fautes.append(ou + " : un chemin ou une adresse, à enlever : cette liste est publique")
			if ligne.has("fiche") and not fiches.has(ligne["fiche"]):
				fautes.append("%s : fiche inconnue, « %s »" % [ou, ligne["fiche"]])
			# Ce que la ligne ne dit pas vient de sa fiche.
			var fiche: Dictionary = fiches.get(ligne.get("fiche", ""), {})
			var commande := str(ligne.get("commande", fiche.get("commande", "")))
			var lieu: Variant = ligne.get("lieu", fiche.get("lieu"))
			var trace := str(ligne.get("trace", fiche.get("trace", "")))
			if ligne.has("retour") and not commande_connue(str(ligne["retour"])):
				fautes.append("%s : « retour », commande inconnue, « %s »" % [ou, ligne["retour"]])
			for remise: Variant in ligne.get("remettre", fiche.get("remettre", [])):
				if not commande_connue(str(remise)):
					fautes.append("%s : « remettre », commande inconnue, « %s »" % [ou, remise])
			if commande != "" and not commande_connue(commande):
				fautes.append("%s : commande inconnue, « %s »" % [ou, commande])
			if lieu != null and _lieu(lieu).is_empty():
				fautes.append(ou + " : « lieu » s'écrit [x, y, z]")
			if commande == "" and lieu == null and not ligne.get("sans_bouton", false) and not fiche.has("sans_bouton"):
				fautes.append(ou + " : « commande » ou « lieu » pour son bouton, sinon \"sans_bouton\": true")
			if not ligne.get("au_clic", false) and (trace == "" or not RegEx.create_from_string(trace, false).is_valid()):
				fautes.append(ou + " : une « trace » du journal la coche, sinon \"au_clic\": true")
	return fautes


## Vrai si la liste de [param carte] est allumée dans data/a_tester.json.
static func est_allumee(carte: String) -> bool:
	return lire_la_livree().get("listes", {}).get(carte, {}).get("allumee", false)


## Vrai si la liste se montre d'office ; le catalogue des fiches attend F2.
func est_a_tester() -> bool:
	return sorte != FICHES


func _quelle_sorte() -> String:
	if par_le_fichier and not "".join(_d_ici).is_empty():
		return LOCALE
	if not _livrees.is_empty():
		return FICHES if catalogue else LIVREE
	return LOCALE if par_le_fichier and _d_ailleurs.is_empty() else FICHES


# Le fichier local, partagé entre cette carte et les autres. Une ligne illisible va à la
# carte d'office, qui la signale.
func _lire_le_fichier() -> void:
	var texte := ""
	if par_le_fichier and FileAccess.file_exists(FICHIER):
		var fichier := FileAccess.open(FICHIER, FileAccess.READ)
		if fichier == null:
			return  # pris par un autre programme : on garde ce qu'on avait
		texte = fichier.get_as_text()
	if _local is String and texte == _local:
		return
	_local = texte
	_d_ici.clear()
	_d_ailleurs.clear()
	for brut in texte.split("\n"):
		brut = brut.strip_edges()
		if brut == "" or _carte_de(brut) == _carte:
			_d_ici.append(brut)
		else:
			_d_ici.append("")
			_d_ailleurs.append(brut)


static func _carte_de(brut: String) -> String:
	var json := JSON.new()
	if json.parse(brut) != OK or not json.data is Dictionary:
		return CARTE_D_OFFICE
	var nom := str(json.data.get("carte", ""))
	return nom if nom in Cartes.CARTES else CARTE_D_OFFICE


## Relit la source si elle a changé.
func relire() -> void:
	_lire_le_fichier()
	if _quelle_sorte() != sorte:
		# La porte ajoute une ligne à la liste livrée : ce qui était coché le reste.
		var voulue := _quelle_sorte()
		var avant := _etats.duplicate() if sorte == LIVREE and voulue == LOCALE else {}
		sorte = voulue
		_source = null
		_etats.clear()
		_ecrit = ""
		_lire_etats()
		_etats.merge(avant)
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
	if sorte == LIVREE:
		return "\n".join(_livrees.map(func(l: Variant) -> String: return JSON.stringify(l, "", false)))
	if sorte == LOCALE:
		return "\n".join(_d_ici)
	var jouables := _fiches.values().filter(func(f: Dictionary) -> bool:
		return f["etat"] == "jouable" and _est_la(f["systeme"]) and (par_le_fichier or not f.get("surprise", false)))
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
	if ligne["retour"] != "" and not commande_connue(ligne["retour"]):
		erreurs.append("ligne %d : « retour », commande inconnue, « %s »" % [numero, ligne["retour"]])
		ligne["retour"] = ""
	for remise: String in ligne["remettre"].duplicate():
		if not commande_connue(remise):
			erreurs.append("ligne %d : « remettre », commande inconnue, « %s »" % [numero, remise])
			ligne["remettre"].erase(remise)
	if str(json.data.get("carte", CARTE_D_OFFICE)) not in Cartes.CARTES:
		erreurs.append("ligne %d : « carte » inconnue, « %s »" % [numero, json.data["carte"]])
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
	for cle in ["id", "texte", "fiche", "trace", "commande", "retour"]:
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
	var remises: Variant = brute.get("remettre", fiche.get("remettre", []))
	ligne["remettre"] = []
	if remises is Array:
		for remise: Variant in remises:
			if str(remise).strip_edges() != "":
				ligne["remettre"].append(str(remise).strip_edges())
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
	if texte.begins_with("[essai]") or texte.begins_with("[avis]") or not is_inside_tree():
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
	return ETATS[sorte]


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
		if vus[id]["coche"] and vus[id].get("avis") in [VA, VA_PAS]:
			_etats[id]["avis"] = vus[id]["avis"]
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
		for cle in ["commande", "lieu", "retour", "remettre"]:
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
		if str(ligne.get("retour", "")) != "" and not commande_connue(str(ligne["retour"])):
			return "Commande inconnue : %s (/aide liste les commandes)" % ligne["retour"]
		if ligne.get("lieu") != null and str(ligne["lieu"]) != "" and _lieu(ligne["lieu"]).is_empty():
			return "« lieu » s'écrit « x y z », en mètres : %s" % ligne["lieu"]
	return ""


# Un « coche » redemandé ici s'applique, même si le fichier le disait déjà.
func _en_texte(ligne: Dictionary) -> Dictionary:
	var propre := {}
	for cle: String in ["id", "texte", "fiche", "trace", "commande", "lieu", "retour", "coche"]:
		if ligne.get(cle) != null and str(ligne[cle]) != "":
			propre[cle] = ligne[cle]
	if _carte != CARTE_D_OFFICE:
		propre["carte"] = _carte
	var id: String = _comprendre(ligne)["id"]
	if propre.has("coche") and _etats.has(id):
		_etats[id].erase("demande")
	return {"id": id, "brut": JSON.stringify(propre, "", false)}


# Récrit le fichier. [param geste] change les lignes de cette carte ; celles des autres
# restent. Si la carte montrait la liste livrée, ses lignes viennent avec.
func _changer(geste: Callable) -> Dictionary:
	relire()  # ce que le coordinateur vient d'écrire n'est pas perdu
	var textes: Array[Dictionary] = []
	textes.assign(_lignes_du_fichier if sorte == LOCALE else _livrees.map(_en_texte))
	geste.call(textes)
	var bruts := Array(_d_ailleurs) + textes.map(func(t: Dictionary) -> String: return t["brut"])
	if not _ecrire(FICHIER, "".join(bruts.map(func(b: String) -> String: return b + "\n"))):
		return _reponse(false, "Fichier non écrit : " + FICHIER)
	_source = null
	relire()
	return lire()


func _inconnue(id: String) -> Dictionary:
	return _reponse(false, "Pas dans la liste : %s. Il y a : %s" % [id,
		", ".join(lignes.map(func(l: Dictionary) -> String: return l["id"]))])


func _reponse(ok: bool, texte: String, donnees := {}) -> Dictionary:
	return {"ok": ok, "texte": texte, "donnees": donnees}
