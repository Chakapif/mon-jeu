extends Node
## =============================================================================
## debug_combat.gd — Le journal de combat : chaque coup, chaque point de vie
## =============================================================================
## Module de debug.gd (--debug). Un fichier par partie, combat_<date>.jsonl, à côté
## du fichier de partie et à la même horloge, un évènement par ligne :
##   {"t":12.35,"quoi":"coup","de":"squelette_hache#42","a":"joueur","avec":"coup",
##    "brut":120,"pris":85,"vie":915,"max":1000}
##   {"t":14.1,"quoi":"vie","a":"joueur","par":"potion_soin","change":60,...}
## Pour un même personnage, « vie » vaut toujours la précédente moins « pris », ou
## plus « change » : outils/lire_partie.py le vérifie. Format : README_debug.md.
##
## La vie vient d'un seul endroit, le signal pv_change de Personnage : aucun point
## ne se perd, même si le coup ne s'est pas annoncé (« origine inconnue »).
## Écrit une fois par image, jamais coupé en plusieurs fichiers. Rester dans le feu
## touche le joueur à chaque image : ces coups se réunissent (Serie), une ligne par
## seconde avec leur nombre et leur total.

const INCONNUE := "origine inconnue"
const REPOS := "repos"
const REPOS_S := 5.0        # il rend 5 points par seconde : une ligne pour tous
const REPOS_COUPE_S := 1.0  # sans nouveau point : le repos est fini
const VIDAGE_S := 1.0       # ce qu'un arrêt brutal peut faire perdre
const SERIE_S := 1.0        # des coups sans arrêt : une ligne pour tous
const SERIE_COUPE_S := 0.2  # sans nouveau coup : ce n'est plus sans arrêt
const AVANT_LA_MORT_S := 10.0  # les coups cités quand le joueur meurt


## Un personnage dont on suit la vie.
class Suivi:
	var noeud: Node  # null : le joueur
	var personnage: Personnage
	var pv := 0
	var maximum := 0
	var niveau := 0
	var neuf := -1  # image où il est arrivé : qui le crée règle encore sa vie


## Des coups sans arrêt de la même source sur le joueur. Le premier est déjà écrit.
class Serie:
	var ligne := {}     # les suivants, réunis ; vide : rien n'attend
	var ouverte := 0.0  # secondes de jeu depuis sa dernière ligne écrite
	var muette := 0.0   # et depuis son dernier coup


var chemin := ""

var _fichier: FileAccess
var _attente: Array[Dictionary] = []  # les lignes de cette image
var _depuis_le_vidage := 0.0
var _a_vider := false
var _carte := ""
var _series := {}         # [de, avec, evite] -> Serie
var _vie_des_series := 0  # la vie après le dernier coup réuni

var _joueur: Suivi
var _attaque := {}  # annoncée, pas encore reçue : {de, avec, image}
var _coup := {}     # la ligne du coup que le joueur est en train de recevoir
var _soin := {}     # annoncé : {personnage, par, image}
var _repos := {}    # ligne ouverte, tant que le joueur se repose
var _repos_ouvert := 0.0  # secondes de jeu depuis son premier point
var _repos_muet := 0.0    # et depuis le dernier
var _derniers := []  # les coups reçus : [heure, de, avec, pris], AVANT_LA_MORT_S au plus
var _blesses := {}  # ennemi -> sa ligne, pour y écrire ce que le sort voulait retirer

@onready var _debug: Node = get_node("/root/Debug")
@onready var _journal: Node = _debug.module("log")


func _ready() -> void:
	if _journal == null:
		set_process(false)
		return
	chemin = _journal.chemin_a_cote("combat_", ".jsonl")
	_fichier = FileAccess.open(chemin, FileAccess.WRITE)
	# Déferré : l'autoload Joueur arrive après Debug.
	_suivre_le_joueur.call_deferred()


func _exit_tree() -> void:
	_finir_le_repos()
	tout_ecrire()
	_fichier = null


## Plus rien n'attend : ce qui se passe avant l'appel est dans le fichier.
func tout_ecrire() -> void:
	_ecrire()
	_ecrire_les_series()


func _process(delta: float) -> void:
	_suivre_le_joueur()
	var carte: String = get_node("/root/Sauvegarde").carte
	if carte != _carte:
		_carte = carte
		noter({"quoi": "carte", "nom": carte,
			"combat_fini_apres_s": Catalogue.reglage("combat_fini_apres_s")})
	if not _repos.is_empty():
		_repos_ouvert += delta
		_repos_muet += delta
		if _repos_ouvert >= REPOS_S or _repos_muet > REPOS_COUPE_S:
			_finir_le_repos()
	_coup = {}
	_blesses.clear()
	for serie: Serie in _series.values():
		serie.ouverte += delta
		serie.muette += delta
	_ecrire()
	_finir_les_series()
	_depuis_le_vidage += delta
	if _a_vider and _depuis_le_vidage >= VIDAGE_S:
		_depuis_le_vidage = 0.0
		_a_vider = false
		_fichier.flush()


# --- Qui on suit ----------------------------------------------------------------

func _suivre_le_joueur() -> void:
	var personnage: Personnage = get_node("/root/Joueur").personnage
	if _joueur == null or _joueur.personnage != personnage:
		_joueur = _brancher(null, personnage)
	if not get_node("/root/Joueur").coup_donne.is_connected(_sur_coup_donne):
		get_node("/root/Joueur").coup_donne.connect(_sur_coup_donne)


## Appelé par debug_ennemis.gd pour chaque ennemi.
func suivre(ennemi: Node) -> void:
	_brancher(ennemi, ennemi.personnage).neuf = Engine.get_process_frames()
	if ennemi.has_signal("coup_donne") and ennemi.attaque.is_empty():
		ennemi.coup_donne.connect(annoncer_attaque.bind(ennemi, "coup"))


func _brancher(noeud: Node, personnage: Personnage) -> Suivi:
	var suivi := Suivi.new()
	suivi.noeud = noeud
	suivi.personnage = personnage
	_retenir(suivi)
	personnage.pv_change.connect(_sur_pv.bind(suivi).unbind(2))
	return suivi


func _retenir(suivi: Suivi) -> void:
	suivi.pv = suivi.personnage.obtenir_pv()
	suivi.maximum = suivi.personnage.obtenir_pv_max()
	suivi.niveau = suivi.personnage.obtenir_niveau()


func _nom(suivi: Suivi) -> String:
	return "joueur" if suivi.noeud == null else _debug.id_de(suivi.noeud)


# --- Ce que le jeu annonce ------------------------------------------------------

## Voir Debug.annoncer_attaque().
func annoncer_attaque(qui, nom: String) -> void:
	if _joueur != null and _soin.get("personnage") == _joueur.personnage:
		_soin = {}  # le soin annoncé est passé : ce qui suit est un coup
	_attaque = {"de": qui if qui is String else _debug.id_de(qui), "avec": nom,
		"image": Engine.get_physics_frames()}


## Voir Debug.annoncer_soin().
func annoncer_soin(personnage: Personnage, par: String) -> void:
	_soin = {"personnage": personnage, "par": par, "image": Engine.get_physics_frames()}


## Voir Debug.noter_coup_recu(). La ligne est complétée si la vie descend.
func noter_coup_recu(brut: int) -> void:
	if not _joueur.personnage.est_vivant():
		return
	_finir_le_repos()
	_coup = _ligne_de_coup(_joueur, brut, 0)
	_attente.append(_coup)
	if _debug.module("sorts") != null:
		_debug.module("sorts").toucher(_coup["de"], _coup["avec"])


## Voir Debug.noter_parade().
func noter_parade() -> void:
	if not _coup.is_empty():
		_coup["evite"] = "bouclier"
		_coup = {}


# Le signal coup_donne de l'autoload Joueur (coup_donne.gd) : la blessure est déjà
# notée, il manque ce que le coup voulait retirer. Un coup qui n'a rien retiré a
# aussi sa ligne.
func _sur_coup_donne(cible: Node3D, sort: String, voulu: int, _pris: int, evite: String, critique: bool) -> void:
	if _blesses.has(cible):
		_blesses[cible]["brut"] = voulu
		if critique:
			_blesses[cible]["critique"] = true
		_blesses.erase(cible)
	elif evite != "" and cible.get("personnage") != null:
		noter({"quoi": "coup", "de": "joueur", "a": _debug.id_de(cible),
			"avec": sort if sort != "?" else INCONNUE, "brut": voulu, "pris": 0, "evite": evite,
			"vie": cible.personnage.obtenir_pv(), "max": cible.personnage.obtenir_pv_max()})


# --- La vie a changé ------------------------------------------------------------

# La vie se relit : un signal peut en cacher un autre, ou se répéter (ennemi.gd).
func _sur_pv(suivi: Suivi) -> void:
	var ecart := suivi.personnage.obtenir_pv() - suivi.pv
	var maximum_avant := suivi.maximum
	var monte := suivi.personnage.obtenir_niveau() != suivi.niveau
	_retenir(suivi)
	if ecart == 0 or suivi.neuf >= 0 and Engine.get_process_frames() - suivi.neuf <= 1 \
			and _debug.coup_en_cours() == "?":
		return
	var par := ""
	if _soin.get("personnage") == suivi.personnage and _soin["image"] == Engine.get_physics_frames():
		par = _soin["par"]
	var joueur := suivi == _joueur
	# Sa vie vient de suivre le niveau du héros, et le même coup de zone l'atteint.
	if ecart < 0 and not joueur and suivi.maximum == maximum_avant and _debug.coup_en_cours() != "?":
		par = ""
	if ecart < 0 and joueur and not _coup.is_empty():
		_coup["pris"] = -ecart
		_etat(_coup, suivi)
		_retenir_le_coup(_coup)
		_coup = {}
	elif ecart < 0 and par == "" and suivi.maximum >= maximum_avant and not suivi.personnage.change_d_equipement:
		if joueur:
			_finir_le_repos()
		var ligne := _ligne_de_coup(suivi, -ecart, -ecart)
		_etat(ligne, suivi)
		_attente.append(ligne)
		if joueur:
			_retenir_le_coup(ligne)
			if _debug.module("sorts") != null:
				_debug.module("sorts").toucher(ligne["de"], ligne["avec"])
		else:
			_blesses[suivi.noeud] = ligne
	else:
		if par == "":
			par = "équipement" if suivi.personnage.change_d_equipement else "niveau" if monte else INCONNUE
		_noter_la_vie(suivi, ecart, par)


# Les coups des dernières secondes, pour dire à la mort ce qui l'a amenée :
#   [combat] tué par dragon_boss#3, charge : 265 points ; en (…), niveau 12, vague 3 ;
#     en 10 s : 420 points, dragon_boss#3 charge 265, squelette_hache#7 coup 155
func _retenir_le_coup(coup: Dictionary) -> void:
	_derniers.append([coup["t"], coup["de"], coup["avec"], coup["pris"]])
	while float(coup["t"]) - float(_derniers[0][0]) > AVANT_LA_MORT_S:
		_derniers.pop_front()
	if not coup.has("mortel"):
		return
	var total := 0
	var sources := {}
	for recu: Array in _derniers:
		var source := "%s %s" % [recu[1], recu[2]]
		sources[source] = sources.get(source, 0) + int(recu[3])
		total += int(recu[3])
	_derniers.clear()
	var noms := sources.keys()
	noms.sort_custom(func(a: String, b: String) -> bool: return sources[a] > sources[b])
	var corps := get_tree().get_first_node_in_group("joueur") as Node3D
	var vagues := get_tree().get_first_node_in_group("vagues")
	_debug.noter("combat", "tué par %s, %s : %d points ; %sniveau %d%s ; en %d s : %d points, %s" % [
		coup["de"], coup["avec"], coup["pris"],
		"" if corps == null else "en %s, " % _debug.lieu(corps.global_position), _joueur.niveau,
		"" if vagues == null or int(vagues.get("numero")) <= 0 else ", vague %d" % int(vagues.get("numero")),
		int(AVANT_LA_MORT_S), total,
		", ".join(noms.map(func(nom: String) -> String: return "%s %d" % [nom, sources[nom]]))])


func _ligne_de_coup(suivi: Suivi, brut: int, pris: int) -> Dictionary:
	var de := "?"
	var avec := INCONNUE
	if suivi == _joueur:
		if _attaque.get("image", -1) == Engine.get_physics_frames():
			de = _attaque["de"]
			avec = _attaque["avec"]
		_attaque = {}
	elif _debug.coup_en_cours() != "?":
		de = "joueur"
		avec = _debug.coup_en_cours()
	var ligne := {"t": 0.0, "quoi": "coup", "de": de, "a": _nom(suivi), "avec": avec,
		"brut": brut, "pris": pris}
	_etat(ligne, suivi)
	return ligne


func _etat(ligne: Dictionary, suivi: Suivi) -> void:
	ligne["t"] = _journal.temps()
	ligne["vie"] = suivi.pv
	ligne["max"] = suivi.maximum
	if suivi.pv <= 0:
		ligne["mortel"] = true


func _noter_la_vie(suivi: Suivi, change: int, par: String) -> void:
	var ligne := {"t": 0.0, "quoi": "vie", "a": _nom(suivi), "par": par, "change": change}
	if suivi == _joueur:
		if par == REPOS and not _repos.is_empty():
			_repos["change"] += change
			_etat(_repos, suivi)
			_repos_muet = 0.0
			return
		_finir_le_repos()
	_etat(ligne, suivi)
	if par == REPOS:
		ligne["depuis"] = ligne["t"]
		_repos = ligne
		_repos_ouvert = 0.0
		_repos_muet = 0.0
		return
	_attente.append(ligne)


func _finir_le_repos() -> void:
	if not _repos.is_empty():
		_attente.append(_repos)
		_repos = {}


# --- Le fichier -----------------------------------------------------------------

## Une ligne de plus, à l'heure qu'il est.
func noter(evenement: Dictionary) -> void:
	var ligne := {"t": _journal.temps()}
	ligne.merge(evenement)
	_attente.append(ligne)


func _ecrire() -> void:
	if _attente.is_empty() or _fichier == null:
		_attente.clear()
		return
	for ligne in _attente:
		if ligne["quoi"] == "coup" and ligne["pris"] == 0 and not ligne.has("evite"):
			ligne["evite"] = "immortel" if _joueur.personnage.immortel else "invincible"
		if ligne.get("a") == "joueur" and ligne.has("vie") or ligne["quoi"] == "carte":
			if _reunir(ligne):
				continue
			_ecrire_les_series()  # avant ce qui suit : la vie se lit dans l'ordre
		_ecrire_la_ligne(ligne)
	_attente.clear()


func _ecrire_la_ligne(ligne: Dictionary) -> void:
	for champ: String in ligne:
		if ligne[champ] is float:
			ligne[champ] = snappedf(ligne[champ], 0.001)
	_fichier.store_line(JSON.stringify(ligne, "", false))
	if _debug.module("boss") != null:
		_debug.module("boss").compter(ligne)
	if ligne["quoi"] == "coup":
		_debug.ligne_notee.emit(_en_clair(ligne))
	_a_vider = true


# Vrai si ce coup attend avec ceux de sa série. Le premier d'une série et le coup
# mortel s'écrivent tout de suite ; une source inconnue n'est jamais « la même ».
func _reunir(coup: Dictionary) -> bool:
	if coup["quoi"] != "coup" or coup["de"] == "?" or coup.has("mortel"):
		return false
	var source := [coup["de"], coup["avec"], coup.get("evite", "")]
	if not _series.has(source):
		_series[source] = Serie.new()
		return false
	var serie: Serie = _series[source]
	serie.muette = 0.0
	_vie_des_series = coup["vie"]
	if serie.ligne.is_empty():
		serie.ligne = coup
		coup["depuis"] = coup["t"]
		coup["coups"] = 1
		return true
	for champ: String in ["brut", "pris"]:
		serie.ligne[champ] += coup[champ]
	for champ: String in ["t", "vie", "max"]:
		serie.ligne[champ] = coup[champ]
	serie.ligne["coups"] += 1
	return true


func _finir_les_series() -> void:
	if _series.values().any(func(s: Serie) -> bool:
			return not s.ligne.is_empty() and (s.ouverte >= SERIE_S or s.muette > SERIE_COUPE_S)):
		_ecrire_les_series()
	for source: Array in _series.keys():
		if _series[source].muette > SERIE_COUPE_S:
			_series.erase(source)


# Toutes à la fois : leurs coups sont mêlés. La vie de chaque ligne se recompte, pour
# que chacune suive la précédente et que la dernière donne la vraie.
func _ecrire_les_series() -> void:
	if _fichier == null:
		return
	var vie := _vie_des_series
	for serie: Serie in _series.values():
		vie += serie.ligne.get("pris", 0)
	for serie: Serie in _series.values():
		if serie.ligne.is_empty():
			continue
		vie -= serie.ligne["pris"]
		serie.ligne["vie"] = vie
		if serie.ligne["coups"] == 1:
			serie.ligne.erase("coups")
			serie.ligne.erase("depuis")
		_ecrire_la_ligne(serie.ligne)
		serie.ligne = {}
		serie.ouverte = 0.0


# Le même texte que en_clair() dans outils/lire_partie.py : le champ « trace » d'une
# fiche d'essai se cherche dans l'un et dans l'autre.
func _en_clair(coup: Dictionary) -> String:
	return "[DEGATS] %s -> %s : %s %d%s, pris %d%s, vie %d/%d%s%s" % [coup["de"], coup["a"], coup["avec"],
		coup["brut"], " critique" if coup.has("critique") else "", coup["pris"], " (%s)" % coup["evite"] if coup.has("evite") else "",
		coup["vie"], coup["max"], ", en %d coups" % coup["coups"] if coup.has("coups") else "",
		", MORT" if coup.has("mortel") else ""]
