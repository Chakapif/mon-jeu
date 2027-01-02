extends RefCounted
## =============================================================================
## assaut.gd — Les vagues de Luthien : où en est la partie, et ce que vaut une vague
## =============================================================================
## Système « assauts » (Jeanzantest). Les chiffres sont dans bdd/data/assauts.json,
## les phrases dans bdd/data/luthien.json. Le déroulé est dans vagues_chateau.gd, la
## force des coups dans danger_des_vagues.gd.
##
## Une autre carte a ses propres vagues sans rien changer ici : dans son dossier de données,
## assauts.json (ou assauts_lieu.json, assauts_ennemis.json...) ne contient que les clés
## qu'elle remplace, chacune en entier.
##
## Aucun numéro de vague n'est écrit ici. Les premières vagues sont dans la table
## « vagues » ; au-delà, la formule « sans_fin » les calcule. La même graine redonne
## toujours la même foule : quitter puis revenir ne change rien.

signal change

const SYSTEME := "assauts"
const QUETE := "quete_vagues"
## Système : trois équipements blancs au début d'une partie (reveil.gd).
const REVEIL := "reveil_blanc"
const A_FAIRE := "a_faire"
const FAIT := "fait"
## Le gardien d'un coin attend, marche sur le château, ou est battu (epreuves.gd).
const AU_COIN := "au_coin"
const EN_ROUTE := "en_route"
const VAINCU := "vaincu"
const CHEMIN_EPREUVES := "res://scripts/epreuves.gd"
const CADEAUX_MAX := 4  # un par coin
const CHEMIN := "res://scripts/bdd/data/assauts.json"
const CHEMIN_TEXTES := "res://scripts/bdd/data/luthien.json"
const VAGUE_MAX := 100000  # au-delà, une sauvegarde est abîmée
const REPARATIONS_MAX := 40  # pareil : le prix sortirait des nombres permis

const _UNITES := ["", "un", "deux", "trois", "quatre", "cinq", "six", "sept", "huit", "neuf", "dix",
	"onze", "douze", "treize", "quatorze", "quinze", "seize", "dix-sept", "dix-huit", "dix-neuf"]
const _DIZAINES := ["", "dix", "vingt", "trente", "quarante", "cinquante", "soixante", "soixante", "quatre-vingt", "quatre-vingt"]

static var _lus := {}
static var _phrases := {}
static var _edition := -1  # voir _suivre_la_carte
static var _fichiers := PackedStringArray()
static var _derniere_dite := {}  # clé -> rang de la dernière phrase

## La vague en cours, ou celle qu'on s'apprête à jouer.
var prochaine := 1
## Vie du château, de 0 à 1.
var vie := 1.0
## Les crans du prix chez Gaspard (reparation_du_chateau.gd).
var reparations := 0
## Luthien a été atteinte : pas de récompense pour cette vague.
var atteinte := false
var temps_s := 0.0
var tues := 0
## La dernière vague est battue. Jamais vrai quand les vagues sont sans fin.
var gagnee := false
## Une commande d'essai a servi : pas de record.
var essai := false
var meilleure_foule := 0
var cethiel_battu := 0
## La foule en route, pour reprendre une partie quittée (vagues_chateau.gd).
var foule := {}
## Le choix du réveil : A_FAIRE, FAIT, ou "" pour une partie d'avant lui (reveil.gd).
var reveil := ""
## Le coin ouvert, {} si aucun : {"rang", "temps_s" depuis l'ouverture, "etat", "x" et "z" du
## gardien, "vie" de 0 à 1}. Jamais dans « foule », qui refuse tout intrus (epreuves.gd).
var epreuve := {}
## Ce que des gardiens battus ont laissé, et que personne n'a pris (epreuves.gd) : une ligne
## par gardien, {"rang", "cles" : une par classe, "x" et "z" où c'est posé}.
var offrandes := []
## Les vagues repoussées dont Luthien garde encore le cadeau : la suivante est partie avant
## qu'on aille la voir (recompense_quete.gd les donne).
var cadeaux_dus := 0

var _graine := 0


# --- Les données -----------------------------------------------------------------

static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func reglages() -> Dictionary:
	_suivre_la_carte()
	if _lus.is_empty():
		_lus = Catalogue.reglages_de_la_carte(CHEMIN)
	return _lus


static func textes() -> Dictionary:
	_suivre_la_carte()
	if _phrases.is_empty():
		_phrases = _lire(reglages()["luthien"].get("textes", CHEMIN_TEXTES))
	return _phrases


## Un mot du jeu qui change avec la carte (assauts.json, « mots ») : « Le château est tombé ».
static func mot(cle: String) -> String:
	return reglages()["mots"][cle]


# Une autre carte vient de s'ouvrir. Si elle n'a pas de vagues à elle, rien n'est relu.
static func _suivre_la_carte() -> void:
	if _edition == Catalogue.edition:
		return
	_edition = Catalogue.edition
	var fichiers := Catalogue.fichiers_de_la_carte(CHEMIN)
	if fichiers != _fichiers:
		_fichiers = fichiers
		_lus = {}
		_phrases = {}


static func _lire(chemin: String) -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	if lu is Dictionary:
		return lu
	push_error("assaut.gd : %s illisible" % chemin)
	return {}


# --- Une vague -------------------------------------------------------------------

## Le numéro de la dernière vague ; 0 : sans fin.
static func derniere() -> int:
	return int(reglages()["derniere_vague"])


## Combien de vagues sont écrites à la main.
static func ecrites() -> int:
	return reglages()["vagues"].size()


## La ligne de la table « boss », {} si ce n'est pas une vague de boss. Après la
## dernière ligne, les deux dernières reviennent à tour de rôle.
static func boss_de(numero: int) -> Dictionary:
	var table: Dictionary = reglages()["boss"]
	if table.has(str(numero)):
		return table[str(numero)]
	var numeros := table.keys().map(func(cle: String) -> int: return int(cle))
	numeros.sort()
	if numeros.size() < 2 or numero < numeros[-1]:
		return {}
	var pas: int = numeros[-1] - numeros[-2]
	if (numero - numeros[-1]) % pas != 0:
		return {}
	return table[str(numeros[-2 if ((numero - numeros[-1]) / pas) % 2 == 1 else -1])]


## Les groupes de la vague : [{"route", "apres_s", "recul_m", "ennemis": {id: nombre}}].
static func composition(numero: int, graine: int) -> Array:
	var boss := boss_de(numero)
	if boss.get("genre", "") == "cethiel":
		return []
	if boss.get("genre", "") == "gardiens":
		return _descente_des_gardiens(boss, numero, graine)
	if numero > ecrites():
		return _calculer(numero, graine)
	var fiche = reglages()["vagues"][str(numero)]
	if fiche is Array:  # des groupes déjà faits à la main (essais)
		return fiche.duplicate(true)
	var ennemis: Array[String] = []
	for id: String in fiche["ennemis"]:
		_ajouter(ennemis, id, int(fiche["ennemis"][id]))
	var groupes := _en_groupes(ennemis)
	_espacer(groupes, float(fiche["duree_s"]) / maxi(groupes.size() - 1, 1))
	return groupes


static func _ajouter(liste: Array[String], id: String, combien: int) -> void:
	for i in combien:
		liste.append(id)


# À chaque départ, un petit groupe par route. Les ennemis sont servis en diagonale, une
# route et un départ plus loin à chaque fois : ceux d'une même sorte ne sont jamais tous
# sur le même chemin. Le premier de la liste, une Brute, vient au dernier départ.
static func _en_groupes(ennemis: Array[String]) -> Array:
	var routes: Array = reglages()["groupes"]["routes"]
	var departs := ceili(ennemis.size() / float(routes.size() * int(reglages()["groupes"]["taille_max"])))
	var groupes := []
	for i in departs * routes.size():
		groupes.append({"route": routes[i % routes.size()], "ennemis": {}})
	for i in ennemis.size():
		var tour := i % groupes.size()
		var route := tour % routes.size()
		var depart := (departs - 1 + tour / routes.size() + route) % departs
		var servis: Dictionary = groupes[depart * routes.size() + route]["ennemis"]
		servis[ennemis[i]] = int(servis.get(ennemis[i], 0)) + 1
	return groupes


# Un groupe à la porte toutes les [param intervalle] secondes. Ceux d'un même départ
# partent ensemble, chacun un peu plus loin que le précédent. « ensemble » : tous à la même
# distance, ils arrivent d'un coup, et rien ne vient avant le départ suivant.
static func _espacer(groupes: Array, intervalle: float) -> void:
	var fiche: Dictionary = reglages()["groupes"]
	var routes: int = fiche["routes"].size()
	var recul := 0.0 if fiche.get("ensemble", false) else intervalle * float(reglages()["marche"]["allure"])
	for i in groupes.size():
		groupes[i]["apres_s"] = i / routes * routes * intervalle
		groupes[i]["recul_m"] = i % routes * recul


# Le compte de « depart », et un de plus toutes les quelques vagues.
static func _combien(sorte: String, numero: int) -> int:
	var fiche: Dictionary = reglages()["sans_fin"][sorte]
	var depuis := maxi(numero - int(reglages()["sans_fin"]["des"]), 0)
	return mini(int(fiche["depart"]) + depuis / int(fiche["un_toutes_les"]), int(fiche["maximum"]))


static func _calculer(numero: int, graine: int) -> Array:
	var fiche: Dictionary = reglages()["sans_fin"]
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash([graine, numero])
	var total := _nombre_de(numero)
	var mages := _combien("mages", numero)
	var ennemis: Array[String] = []
	var sortes: Dictionary = reglages()["sortes"]
	_ajouter(ennemis, sortes["brute"], _combien("brutes", numero))
	_ajouter(ennemis, sortes["elephant"], int((numero - ecrites()) % int(fiche["elephant"]["une_vague_sur"]) == 0))
	_ajouter(ennemis, sortes["briseur"], _combien("briseurs", numero))
	_ajouter(ennemis, sortes["arbaletrier"], _combien("arbaletriers", numero))
	_ajouter(ennemis, sortes["mage_foudre"], mages - mages / 2)
	_ajouter(ennemis, sortes["mage_feu"], mages / 2)
	var haches := roundi(total * float(fiche["part_hache"]))
	var bretteurs := roundi(total * float(fiche["part_bretteur"]))
	var ordinaires: Array[String] = []
	_ajouter(ordinaires, sortes["hache"], haches)
	_ajouter(ordinaires, sortes["bretteur"], bretteurs)
	_ajouter(ordinaires, sortes["guerrier"], total - ennemis.size() - haches - bretteurs)
	_melanger(ordinaires, hasard)
	ennemis.append_array(ordinaires)
	var groupes := _en_groupes(ennemis)
	_espacer(groupes, float(fiche["entre_groupes_s"]))
	return groupes


# Des gardiens tous différents, chacun par sa route. Le premier vient avec la garde.
static func _descente_des_gardiens(boss: Dictionary, numero: int, graine: int) -> Array:
	var fiche: Dictionary = reglages()["gardiens"]
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash([graine, numero])
	var sortes: Array = fiche["sortes"].duplicate()
	var garde_de: Dictionary = reglages()["sortes"]
	var routes: Array = reglages()["groupes"]["routes"].duplicate()
	_melanger(sortes, hasard)
	_melanger(routes, hasard)
	var garde := int(boss["garde"])
	var groupes := [{"route": routes[0], "apres_s": 0.0, "recul_m": 0.0,
		"ennemis": {garde_de["bretteur"]: garde / 3, garde_de["guerrier"]: garde - garde / 3}}]
	for i in mini(int(boss["nombre"]), sortes.size()):
		groupes.append({"route": routes[i % routes.size()], "apres_s": i * float(fiche["decale_s"]),
			"recul_m": float(fiche["recul_m"]), "ennemis": {sortes[i]: 1}})
	return groupes


static func _nombre_de(numero: int) -> int:
	var fiche: Dictionary = reglages()["sans_fin"]["nombre"]
	return mini(floori(float(fiche["depart"]) + float(fiche["par_vague"]) * (numero - ecrites())), int(fiche["maximum"]))


# Array.shuffle() suit le hasard commun : la même graine ne donnerait pas la même foule.
static func _melanger(liste: Array, hasard: RandomNumberGenerator) -> void:
	for i in range(liste.size() - 1, 0, -1):
		var j := hasard.randi_range(0, i)
		var garde = liste[i]
		liste[i] = liste[j]
		liste[j] = garde


## Vrai si [param point] est dans la cour du château.
static func dans_la_cour(point: Vector3) -> bool:
	var cour: Array = reglages()["chateau"]["cour"]
	return Rect2(cour[0], cour[1], cour[2] - cour[0], cour[3] - cour[1]).has_point(Vector2(point.x, point.z))


## Combien de sauts de force jusqu'à cette vague : un aux vagues 6, 11, 16, 21, si
## « saut_toutes_les » vaut 5. 0 sans ce réglage.
static func paliers(numero: int) -> int:
	var pas := int(reglages()["sans_fin"].get("saut_toutes_les", 0))
	return maxi(numero - 1, 0) / pas if pas > 0 else 0


## Ceux que les vagues écrites à la main ne comptent pas déjà.
static func sauts_calcules(numero: int) -> int:
	return maxi(paliers(numero) - paliers(int(reglages()["sans_fin"]["des"])), 0)


## Par combien la vague multiplie la vie d'un ennemi, à part du niveau du héros.
static func vie_de(numero: int) -> float:
	var ecrite: Array = reglages()["renfort"]["vie"]
	if numero <= ecrite.size():
		return float(ecrite[maxi(numero, 1) - 1])
	var fiche: Dictionary = reglages()["sans_fin"]
	var valeur := float(ecrite[-1]) + (numero - ecrite.size()) * float(fiche["vie_par_vague"]) \
		+ sauts_calcules(numero) * float(fiche.get("vie_au_saut", 0.0))
	return minf(valeur * pow(float(fiche["vie_apres_40"]), maxi(numero - 40, 0)), float(fiche["vie_max"]))


## L'expérience et le butin d'un ennemi : plus il y en a, moins chacun rapporte.
static func part_de_recompense(numero: int) -> float:
	var parts: Array = reglages()["renfort"]["part_de_recompense"]
	var fois: Array = reglages()["recompense_x"]
	return float(parts[clampi(numero, 1, parts.size()) - 1]) * float(fois[clampi(numero, 1, fois.size()) - 1])


## Les chances de chaque couleur, total 100 : de « depart » à « arrivee ».
static func raretes_du_butin(vague: int) -> Dictionary:
	var fiche: Dictionary = reglages()["butin"]
	var chemin := clampf((vague - 1) / (float(fiche["a_la_vague"]) - 1.0), 0.0, 1.0)
	var parts := {}
	for rarete in fiche["depart"]:
		parts[rarete] = lerpf(float(fiche["depart"][rarete]), float(fiche["arrivee"][rarete]), chemin)
	return parts


# --- La partie -------------------------------------------------------------------

func graine_de_la_partie() -> int:
	if _graine <= 0:
		_graine = randi_range(1, 0x7fffffff)
	return _graine


## La vague est repoussée : le château regagne un peu de sa vie.
func reussir() -> void:
	reparations = maxi(reparations - 1, 0)
	if prochaine == derniere():
		gagnee = true
	else:
		prochaine += 1
		vie = minf(vie + float(reglages()["chateau"]["repare_par_vague"]), 1.0)
	change.emit()


func nouvelle_partie() -> void:
	charger_dictionnaire({})
	change.emit()


## Une partie commence : il choisira son équipement. Sans effet sans le système.
func attendre_le_reveil() -> void:
	if Catalogue.systeme_actif(REVEIL):
		reveil = A_FAIRE


## Vrai s'il doit encore choisir son équipement.
func reveil_a_faire() -> bool:
	return Catalogue.systeme_actif(REVEIL) and reveil == A_FAIRE


## La vague où l'on en est, pour les chances des cartes et du butin.
func vague_pour_la_chance() -> int:
	return prochaine if actif() else 1


## Pour le bilan : la vague en cours, sinon la dernière repoussée.
func vague_atteinte(en_cours: int) -> int:
	if en_cours > 0:
		return en_cours
	return prochaine if gagnee else prochaine - 1


## Le château perd de la vie. Vrai à l'instant où il tombe.
func abimer(secondes: float, dedans: int) -> bool:
	if dedans <= 0 or vie <= 0.0:
		return false
	var fiche: Dictionary = reglages()["chateau"]
	var perte := minf(float(fiche["perte_s"]) + dedans * float(fiche["perte_par_squelette_s"]), float(fiche["perte_max_s"]))
	vie = maxf(vie - perte * secondes / float(fiche["vie"]), 0.0)
	change.emit()
	return vie <= 0.0


## Rend une part de sa vie au château (reparation_du_chateau.gd).
func soigner(part: float) -> void:
	vie = clampf(vie + part, 0.0, 1.0)
	change.emit()


## Vrai si [param nouveau] bat [param ancien] : la vague, puis la victoire, puis le
## temps entre deux victoires ; sinon le nombre de tués, et le temps à égalité.
static func bat(nouveau: Dictionary, ancien: Dictionary) -> bool:
	var a := _rang(nouveau)
	var b := _rang(ancien)
	for i in a.size():
		if not is_equal_approx(a[i], b[i]):
			return a[i] > b[i]
	return false


static func _rang(bilan: Dictionary) -> Array[float]:
	var victoire: bool = bilan.get("victoire") is bool and bilan["victoire"]
	var temps := -_nombre(bilan, "temps_s", INF)
	var tues_alors := _nombre(bilan, "tues", 0.0)
	var suite: Array[float] = [_nombre(bilan, "vague", 0.0), 1.0 if victoire else 0.0]
	suite.append_array([temps, tues_alors] if victoire else [tues_alors, temps])
	return suite


# Un nombre positif, ou [param sinon] : une sauvegarde abîmée ne casse rien.
static func _nombre(donnees: Dictionary, cle: String, sinon: float) -> float:
	var lu = donnees.get(cle)
	return float(lu) if (lu is float or lu is int) and lu >= 0 and is_finite(float(lu)) else sinon


# --- Les phrases -----------------------------------------------------------------

## Une phrase de luthien.json, jamais deux fois de suite la même. [param cle] :
## « pendant », « avant.3 », « moqueries.foule ». [param valeurs] : nombre, route, vague.
static func phrase(cle: String, valeurs := {}) -> String:
	var liste := _liste_de(cle)
	if liste.is_empty():
		return ""
	var rang: int = randi() % liste.size()
	if rang == _derniere_dite.get(cle, -1):
		rang = (rang + 1) % liste.size()
	_derniere_dite[cle] = rang
	return _remplir(liste[rang], valeurs)


## La phrase de cette vague : la liste est battue une fois par partie, puis suivie dans
## l'ordre. On ne réentend une phrase qu'après toutes les autres, même en rouvrant le jeu.
static func phrase_de_vague(cle: String, numero: int, graine: int, valeurs := {}) -> String:
	var liste := _liste_de(cle).duplicate()
	if liste.is_empty():
		return ""
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash([graine, cle])
	_melanger(liste, hasard)
	return _remplir(liste[numero % liste.size()], valeurs)


static func _liste_de(cle: String) -> Array:
	var noeud = textes()
	for morceau in cle.split("."):
		noeud = noeud.get(morceau) if noeud is Dictionary else null
	return noeud if noeud is Array else []


## « par l'ouest, puis par le sud ». Trois routes : « de partout ».
static func d_ou(paquets: Array) -> String:
	var noms := []
	for paquet: Dictionary in paquets:
		var nom: String = reglages()["routes"][paquet["route"]]["nom"]
		if nom not in noms:
			noms.append(nom)
	return "de partout" if noms.size() > 2 else ", puis ".join(noms)


static func _remplir(texte: String, valeurs: Dictionary) -> String:
	var mots := valeurs.duplicate()
	if mots.has("vague"):
		mots["vague_2"] = int(mots["vague"]) - 2
	if mots.has("nombre"):
		mots["nombre"] = en_lettres(int(mots["nombre"]))
	var dit := texte.format(mots)
	return dit.left(1).to_upper() + dit.substr(1)


## 41 -> « quarante et un ». Au-delà de 99, en chiffres.
static func en_lettres(nombre: int) -> String:
	if nombre < 1 or nombre > 99:
		return str(nombre)
	if nombre < 20:
		return _UNITES[nombre]
	var dizaine := nombre / 10
	var unite := nombre % 10
	if dizaine == 7 or dizaine == 9:  # soixante-dix, quatre-vingt-dix : on compte jusqu'à 19
		unite += 10
	var debut: String = _DIZAINES[dizaine]
	if unite == 0:
		return "quatre-vingts" if dizaine == 8 else debut
	if (unite == 1 or unite == 11) and dizaine < 8:
		return "%s et %s" % [debut, _UNITES[unite]]
	return "%s-%s" % [debut, _UNITES[unite]]


# --- La sauvegarde ---------------------------------------------------------------

func vers_dictionnaire() -> Dictionary:
	return {"prochaine": prochaine, "vie": vie, "reparations": reparations, "atteinte": atteinte, "temps_s": temps_s, "tues": tues,
		"gagnee": gagnee, "essai": essai, "meilleure_foule": meilleure_foule, "cethiel_battu": cethiel_battu,
		"graine": _graine, "foule": foule.duplicate(true), "reveil": reveil, "epreuve": epreuve.duplicate(), "cadeaux_dus": cadeaux_dus,
		"offrandes": offrandes.duplicate(true)}


func charger_dictionnaire(donnees: Dictionary) -> void:
	var fin := derniere() if derniere() > 0 else VAGUE_MAX
	prochaine = clampi(int(_nombre(donnees, "prochaine", 1.0)), 1, fin)
	vie = clampf(_nombre(donnees, "vie", 1.0), 0.0, 1.0)
	reparations = mini(_entier(donnees, "reparations"), REPARATIONS_MAX)
	temps_s = _nombre(donnees, "temps_s", 0.0)
	tues = _entier(donnees, "tues")
	meilleure_foule = _entier(donnees, "meilleure_foule")
	cethiel_battu = _entier(donnees, "cethiel_battu")
	_graine = _entier(donnees, "graine")
	atteinte = donnees.get("atteinte") is bool and donnees["atteinte"]
	gagnee = donnees.get("gagnee") is bool and donnees["gagnee"]
	if gagnee and derniere() == 0:  # gagnée quand la dixième était la dernière : elle continue
		gagnee = false
		prochaine += 1
	essai = donnees.get("essai") is bool and donnees["essai"]
	foule = donnees["foule"].duplicate(true) if donnees.get("foule") is Dictionary else {}
	reveil = donnees["reveil"] if donnees.get("reveil") in [A_FAIRE, FAIT] else ""
	epreuve = _epreuve_lisible(donnees.get("epreuve"))
	var laissees = donnees.get("offrandes")
	offrandes = laissees.map(_offrande_lisible).filter(func(ligne: Dictionary) -> bool: return not ligne.is_empty()) \
		if laissees is Array else []
	cadeaux_dus = mini(_entier(donnees, "cadeaux_dus"), CADEAUX_MAX)


## L'épreuve écrite dans une partie, {} si quoi que ce soit cloche.
static func _epreuve_lisible(lue: Variant) -> Dictionary:
	if not lue is Dictionary or not lue.get("etat") in [AU_COIN, EN_ROUTE, VAINCU]:
		return {}
	if not _ces_nombres(lue, ["rang", "temps_s", "x", "z", "vie"]) or _coin(lue).is_empty():
		return {}
	if lue["temps_s"] < 0.0 or lue["vie"] < 0.0 or lue["vie"] > 1.0:
		return {}
	return {"rang": int(lue["rang"]), "temps_s": float(lue["temps_s"]), "etat": lue["etat"],
		"x": float(lue["x"]), "z": float(lue["z"]), "vie": float(lue["vie"])}


## Ce qu'un gardien a laissé, {} si quoi que ce soit cloche : une ligne de « offrandes ».
static func _offrande_lisible(lue: Variant) -> Dictionary:
	if not lue is Dictionary or not _ces_nombres(lue, ["rang", "x", "z"]) or _coin(lue).is_empty():
		return {}
	var cles = lue.get("cles")
	if not cles is Array or cles.size() != Styles.reglages()["noms"].size() \
			or not cles.all(func(cle: Variant) -> bool: return cle is String and not Catalogue.obtenir_objet(cle).is_empty()):
		return {}
	return {"rang": int(lue["rang"]), "cles": cles.duplicate(), "x": float(lue["x"]), "z": float(lue["z"])}


static func _ces_nombres(lue: Dictionary, noms: Array) -> bool:
	return noms.all(func(nom: String) -> bool: return (lue.get(nom) is float or lue.get(nom) is int) and is_finite(float(lue[nom])))


# À la lecture seulement : epreuves.gd charge déjà ce fichier.
static func _coin(lue: Dictionary) -> Dictionary:
	return (load(CHEMIN_EPREUVES) as GDScript).coin(int(lue["rang"]))


static func _entier(donnees: Dictionary, cle: String) -> int:
	return int(minf(_nombre(donnees, cle, 0.0), 0x7fffffff))
