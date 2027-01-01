extends Node
## =============================================================================
## exemplaires.gd — Autoload "Exemplaires" : un numéro et une fiche par objet
## =============================================================================
## Le jeu compte des objets : « 2 × epee:rare:25 ». Ici, chacun a son numéro
## (#104), qui ne sert qu'une fois, et sa fiche : où il est, d'où il vient, tout
## ce qui lui est arrivé. Seulement ce qui ne s'empile pas ; les potions, le bois
## et les pièces restent comptés.
##
## LA RÈGLE : les quantités du jeu font foi. Ce module les lit et ne les change
## jamais. S'il se trompe, un numéro est perdu, pas une épée.
##
## Il s'aligne sur elles à trois moments, où le jeu est toujours d'accord avec
## lui-même :
##   - noter() : un mouvement vient de se faire (appelé par Debug.noter_objet) ;
##   - la partie vient de s'écrire : ce qui n'a pas été noté est rattrapé ;
##   - une carte s'ouvre (main.gd).
## Un objet absent d'un lieu et de trop dans un autre a changé de place. Deux
## objets de même clé sont pareils pour le jeu : le plus ancien part d'abord.
##
## À côté de la partie, et écrits avec elle :
##   sauvegarde_objets.json         les objets que le joueur a encore
##   sauvegarde_objets_finis.jsonl  les autres, une ligne chacun
## Effacés ou abîmés, ils ne coûtent aucun objet : tous reçoivent un nouveau
## numéro. Lecture : outils/lire_partie.py objet 104
##
## Système "numeros_d_objets" (systemes.json), avec ou sans --debug.
##
## POUR LE RESTE DU JEU : ne lire que numero_porte(), numeros() et fiche(). Les
## numéros pourront ainsi passer dans la sauvegarde (forge, armes uniques) sans
## que ceux qui appellent changent.

const SYSTEME := "numeros_d_objets"
const VERSION := 1
const PORTE := "porté/"            ## suivi de l'emplacement : "porté/anneau_1"
const ETAPES_MAX := 40
const PREMIERES := 5               # toujours gardées ; ensuite, les dernières
const FINIES_MAX := 1000           # en mémoire, si la partie ne s'enregistre pas
const FINIS_MAX_OCTETS := 4 << 20  # au-delà, l'archive repart à zéro, l'ancienne à côté
## Une sauvegarde abîmée peut annoncer un milliard d'épées.
const PAREILS_MAX := 200

var _actif := false
var _carte := ""
var _dernier := 0
var _fiches := {}            # clé d'objet -> ses fiches, de la plus ancienne à la plus récente
var _finies: Array = []      # sorties du jeu, à archiver à la prochaine écriture
var _textes := {}            # numéro -> sa fiche en JSON : seules celles qui changent se réécrivent
var _annonces := {}          # clé -> ["perdu", suite] : noté juste avant de se faire
var _seuls := {}             # identifiant d'objet -> vrai s'il ne s'empile pas
var _a_ecrire := false
var _sur_disque := false     # faux : la partie ne s'enregistre pas, le registre non plus

var _sauvegarde: Node
var _joueur: Node


# Pas dans _ready : une carte lancée seule, sans l'accueil, appelle ouvrir() avant.
func _enter_tree() -> void:
	_sauvegarde = get_node("/root/Sauvegarde")
	_joueur = get_node("/root/Joueur")
	_sauvegarde.partie_ecrite.connect(_sur_partie_ecrite)
	_sauvegarde.partie_perdue.connect(_sur_partie_perdue)


# --- Pour le reste du jeu ----------------------------------------------------------

## Le numéro de l'objet porté à cet emplacement ("arme", "anneau_1"). 0 : aucun.
func numero_porte(emplacement: String) -> int:
	var trouves := numeros("", PORTE + emplacement)
	return 0 if trouves.is_empty() else trouves[0]


## Les numéros des objets de cette clé ("" : toutes) dans ce lieu ("" : partout) :
## "sac", "coffre", "sol", "marchand", "voleur", ou PORTE + emplacement.
func numeros(cle := "", lieu := "") -> Array:
	var trouves: Array = []
	for fiches: Array in ([_fiches.get(cle, [])] if cle != "" else _fiches.values()):
		for une: Dictionary in fiches:
			if lieu == "" or une["lieu"] == lieu:
				trouves.append(une["numero"])
	return trouves


## La fiche de cet objet, même s'il n'existe plus. {} si ce numéro est inconnu.
##   numero, cle, lieu ("" : il n'est plus au joueur),
##   histoire : [{date, quoi, lieu, detail, ou}], coupees : étapes oubliées
func fiche(numero: int) -> Dictionary:
	for fiches: Array in _fiches.values() + [_finies]:
		for une: Dictionary in fiches:
			if une["numero"] == numero:
				return une.duplicate(true)
	return _chercher_dans_l_archive(numero)


## Un mouvement vient de se faire : [param quoi] ("ramassé", "vendu"...) de cette
## clé. Renvoie les numéros concernés. « perdu » se dit juste avant de se faire : ce
## sera la raison du prochain changement. Les autres (« protégé de la vente ») ne
## déplacent rien, il n'y a rien à retenir.
func noter(quoi: String, cle: String, detail := "") -> Array:
	if not _actif or not _a_un_numero(cle):
		return []
	var concernes := _accorder(cle, _places().get(cle, {}), quoi, detail)
	if concernes.is_empty() and quoi == "perdu":
		_annonces[cle] = [quoi, detail]
	return concernes


## Le même objet vient de changer de clé (enchanté) : il garde son numéro et son
## histoire. À appeler une fois le jeu d'accord. Renvoie son numéro, 0 s'il n'en a pas.
func transformer(ancienne: String, nouvelle: String, lieu: String, quoi: String, detail := "") -> int:
	if not _actif:
		return 0
	for une: Dictionary in _fiches.get(ancienne, []):
		if une["lieu"] != lieu:
			continue
		_fiches[ancienne].erase(une)
		if _fiches[ancienne].is_empty():
			_fiches.erase(ancienne)
		une["cle"] = nouvelle
		_fiches.get_or_add(nouvelle, []).append(une)
		_ajouter_etape(une, quoi, lieu, detail)
		_a_ecrire = true
		return une["numero"]
	return 0


# --- La carte ------------------------------------------------------------------------

## Appelé par main.gd, la partie relue.
func ouvrir(carte: String) -> void:
	_actif = Catalogue.systeme_actif(SYSTEME)
	_seuls.clear()
	if not _actif or carte != _carte:
		_annonces.clear()
	if not _actif or _sauvegarde.actif or carte != _carte:
		_vider()
	_carte = carte
	_sur_disque = _sauvegarde.actif
	if not _actif:
		return
	if _sur_disque:
		_lire(_fichier())
		if _sauvegarde.mort_en_quittant and _sauvegarde.tout_perdu():  # le combat final quitté : perdue à la relecture
			_tout_perdre()
	_tout_accorder("à l'ouverture de la carte")


## Appelé par main.gd quand la carte se ferme, la partie écrite : le Joueur va
## être vidé, ses objets n'ont pas bougé pour autant.
func fermer() -> void:
	_actif = false


func _sur_partie_ecrite() -> void:
	if not _actif:
		return
	_tout_accorder("sans être noté")
	if _a_ecrire and _sur_disque:
		_ecrire()


# Le Joueur a encore ses objets jusqu'à la carte suivante : d'ici là, plus rien ne se suit.
func _sur_partie_perdue() -> void:
	if not _actif:
		return
	_tout_perdre()
	if _sur_disque:
		_ecrire()
	_actif = false


# Sauf ce qui est au coffre. Ce que donne la partie neuve aura d'autres numéros.
func _tout_perdre() -> void:
	for fiches: Array in _fiches.values():
		for une: Dictionary in fiches.duplicate():
			if une["lieu"] != "coffre":
				_terminer(une, "perdu", "partie perdue")
	_annonces.clear()


func _vider() -> void:
	_dernier = 0
	_fiches = {}
	_finies = []
	_textes = {}
	_a_ecrire = false


# --- S'aligner sur le jeu -----------------------------------------------------------

func _tout_accorder(detail: String) -> void:
	var places := _places()
	for cle: String in places.merged(_fiches):
		_accorder(cle, places.get(cle, {}), "", detail)
	_annonces.clear()


# Ce que le jeu compte : clé -> {lieu: nombre}.
func _places() -> Dictionary:
	var vues := {}
	var compter := func(cle: String, lieu: String, nombre: int) -> void:
		if _a_un_numero(cle):
			var ici: Dictionary = vues.get_or_add(cle, {})
			ici[lieu] = mini(ici.get(lieu, 0) + nombre, PAREILS_MAX)
	var porte: Dictionary = _joueur.personnage.equipement.vers_dictionnaire()
	for emplacement: String in porte:
		compter.call(porte[emplacement], PORTE + emplacement, 1)
	for lieu: String in ["sac", "coffre"]:
		var contenu: Dictionary = (_joueur.inventaire if lieu == "sac" else _sauvegarde.coffre).vers_dictionnaire()
		for cle: String in contenu:
			compter.call(cle, lieu, contenu[cle])
	for pile: Dictionary in _sauvegarde.au_sol + _sauvegarde.visite.get("garde", {}).get("au_sol", []):
		compter.call(pile["cle"], "sol", pile["quantite"])
	for vente: Dictionary in _joueur.marchand.rachats:
		compter.call(vente["cle"], "marchand", vente["quantite"])
	if _joueur.larcin.cle != "":
		compter.call(_joueur.larcin.cle, "voleur", _joueur.larcin.quantite)
	return vues


# Un objet disparu du catalogue garde le numéro qu'il a.
func _a_un_numero(cle: String) -> bool:
	var id := cle.get_slice(":", 0)
	if not _seuls.has(id):
		var objet := Catalogue.obtenir_objet(id)
		_seuls[id] = not objet.is_empty() and int(objet.get("pile_max", 1)) <= 1
	return _seuls[id] or _fiches.has(cle)


# Les fiches de cette clé, remises d'accord avec [param places] (lieu -> nombre).
# Renvoie les numéros qui ont bougé.
func _accorder(cle: String, places: Dictionary, quoi: String, detail: String) -> Array:
	var restent: Array = _fiches.get(cle, [])
	var manque := places.duplicate()
	var partent: Array = []
	for i in range(restent.size() - 1, -1, -1):  # à lieu égal, les récents restent
		var lieu: String = restent[i]["lieu"]
		if manque.get(lieu, 0) > 0:
			manque[lieu] -= 1
		else:
			partent.push_front(restent[i])
	var bouges: Array = []
	if partent.is_empty() and manque.values().all(func(n: int) -> bool: return n == 0):
		return bouges
	if quoi == "" and _annonces.has(cle):
		quoi = _annonces[cle][0]
		detail = _annonces[cle][1]
	_annonces.erase(cle)
	_a_ecrire = true
	for lieu: String in manque:
		for n in manque[lieu]:
			var une: Dictionary = {} if partent.is_empty() else partent.pop_front()
			if une.is_empty():
				_dernier += 1
				une = {"numero": _dernier, "cle": cle, "lieu": "", "histoire": [], "coupees": 0}
				_fiches.get_or_add(cle, []).append(une)
				_ajouter_etape(une, quoi if quoi != "" else "déjà là", lieu, detail)
			else:
				_ajouter_etape(une, quoi if quoi != "" else "déplacé", lieu, detail)
			bouges.append(une["numero"])
	for une: Dictionary in partent:
		_terminer(une, quoi if quoi != "" else "disparu", detail)
		bouges.append(une["numero"])
	return bouges


func _terminer(une: Dictionary, quoi: String, detail: String) -> void:
	_ajouter_etape(une, quoi, "", detail)
	_fiches[une["cle"]].erase(une)
	if _fiches[une["cle"]].is_empty():
		_fiches.erase(une["cle"])
	_finies.append(une)
	if _finies.size() > FINIES_MAX:
		_finies.pop_front()
	_a_ecrire = true


func _ajouter_etape(une: Dictionary, quoi: String, lieu: String, detail: String) -> void:
	une["lieu"] = lieu
	var etape := {"date": Time.get_datetime_string_from_system(false, true), "quoi": quoi, "lieu": lieu}
	if detail != "":
		etape["detail"] = detail
	var corps := get_tree().get_first_node_in_group("joueur") as Node3D
	if corps != null:
		var p := corps.global_position.snappedf(0.1) + Vector3.ZERO  # jamais « -0.0 »
		etape["ou"] = [p.x, p.y, p.z]
	une["histoire"].append(etape)
	if une["histoire"].size() > ETAPES_MAX:
		une["histoire"].remove_at(PREMIERES)
		une["coupees"] += 1
	_textes.erase(une["numero"])


# --- Les fichiers --------------------------------------------------------------------

func _fichier() -> String:
	return _sauvegarde.chemin.get_basename() + "_objets.json"


func _archive() -> String:
	return _sauvegarde.chemin.get_basename() + "_objets_finis.jsonl"


# Celles qui existent, la plus récente d'abord.
func _archives() -> Array:
	return [_archive(), _archive() + ".ancien"].filter(FileAccess.file_exists)


# Une fiche abîmée est ignorée : son objet recevra un nouveau numéro.
func _lire(fichier: String) -> void:
	var lu = _json(fichier)
	if lu == null or not lu.get("objets") is Array:
		if FileAccess.file_exists(fichier):
			push_warning("exemplaires.gd : %s abîmé, mis de côté ; les objets reçoivent de nouveaux numéros" % fichier)
			DirAccess.rename_absolute(fichier, fichier + ".abime")
		# Les numéros perdus ne doivent pas resservir : on repart au millier suivant,
		# avec au moins 500 numéros de marge. L'archive retient d'où.
		var neuf := _archives().is_empty() and not FileAccess.file_exists(fichier + ".abime")
		if not neuf:
			_dernier = ((_dernier_de_l_archive() + 500) / 1000 + 1) * 1000
		var repere := {"numero": _dernier, "cle": "", "lieu": "", "histoire": [], "coupees": 0}
		_ajouter_etape(repere, "registre commencé" if neuf else "registre perdu, les numéros repartent d'ici", "", "")
		_finies.append(repere)
		_a_ecrire = true
		return
	_dernier = _entier(lu.get("dernier"))
	var vus := {}
	for une in lu["objets"]:
		if not une is Dictionary or not une.get("cle") is String or not une.get("lieu") is String \
				or not une.get("histoire") is Array or _entier(une.get("numero")) <= 0 \
				or vus.has(_entier(une["numero"])) \
				or not une["histoire"].all(func(etape) -> bool: return etape is Dictionary):
			continue
		var numero := _entier(une["numero"])
		vus[numero] = true
		_dernier = maxi(_dernier, numero)
		# La sauvegarde a refait sa clé (une tendance en plus) : c'est toujours le même objet.
		var cle: String = _sauvegarde.cles_refaites.get(une["cle"], une["cle"])
		var lue := {"numero": numero, "cle": cle, "lieu": une["lieu"],
			"histoire": une["histoire"], "coupees": _entier(une.get("coupees"))}
		_fiches.get_or_add(cle, []).append(lue)
		if cle != une["cle"]:
			_ajouter_etape(lue, "mis à jour", une["lieu"], "avant : " + une["cle"])
			_a_ecrire = true
	for fiches: Array in _fiches.values():
		fiches.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["numero"] < b["numero"])


func _ecrire() -> void:
	if _sauvegarde._partie_reelle_interdite():
		return
	if not _finies.is_empty():
		var archive := _archive()
		var suite := FileAccess.open(archive, FileAccess.READ_WRITE if FileAccess.file_exists(archive) else FileAccess.WRITE)
		if suite == null:
			push_warning("exemplaires.gd : %s non écrit" % archive)
			return
		suite.seek_end()
		for une: Dictionary in _finies:
			suite.store_line(JSON.stringify(une, "", false))
		var trop := suite.get_length() > FINIS_MAX_OCTETS
		suite.close()
		_finies = []
		if trop:
			DirAccess.rename_absolute(archive, archive + ".ancien")
	var objets := PackedStringArray()
	for fiches: Array in _fiches.values():
		for une: Dictionary in fiches:
			if not _textes.has(une["numero"]):
				_textes[une["numero"]] = JSON.stringify(une, "", false)
			objets.append(_textes[une["numero"]])
	# D'abord à côté : un arrêt en pleine écriture laisse l'ancien entier.
	var fichier := _fichier()
	var sortie := FileAccess.open(fichier + ".tmp", FileAccess.WRITE)
	if sortie != null:
		sortie.store_string("{\"version\":%d,\"dernier\":%d,\"objets\":[%s]}" % [VERSION, _dernier, ",".join(objets)])
		var erreur := sortie.get_error()
		sortie.close()
		if erreur == OK and DirAccess.rename_absolute(fichier + ".tmp", fichier) == OK:
			_a_ecrire = false
			return
	push_warning("exemplaires.gd : %s non écrit" % fichier)


func _chercher_dans_l_archive(numero: int) -> Dictionary:
	if not _sur_disque:
		return {}
	for fichier: String in _archives():
		for ligne in FileAccess.get_file_as_string(fichier).split("\n", false):
			var une = JSON.parse_string(ligne) if ligne.contains("\"numero\":%d," % numero) else null
			if une is Dictionary and _entier(une.get("numero")) == numero:
				une["numero"] = numero
				return une
	return {}


func _dernier_de_l_archive() -> int:
	var plus_grand := 0
	for fichier: String in _archives():
		for ligne in FileAccess.get_file_as_string(fichier).split("\n", false):
			plus_grand = maxi(plus_grand, ligne.get_slice("\"numero\":", 1).get_slice(",", 0).to_int())
	return plus_grand


# Le dictionnaire de ce fichier, null s'il manque ou s'il est abîmé.
func _json(fichier: String) -> Variant:
	if not FileAccess.file_exists(fichier):
		return null
	var analyseur := JSON.new()  # sans erreur moteur sur un fichier abîmé
	var texte := FileAccess.get_file_as_string(fichier)
	return analyseur.data if analyseur.parse(texte) == OK and analyseur.data is Dictionary else null


static func _entier(valeur) -> int:
	return int(valeur) if (valeur is float or valeur is int) and valeur >= 0 and valeur < 1 << 53 else 0
