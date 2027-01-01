extends RefCounted
## =============================================================================
## memoire_du_monde.gd — Ce dont le monde se souvient, pour UN héros
## =============================================================================
## Système « histoire » (carte d'essai et grand siège). Tenue par joueur.gd
## (Joueur.histoire), écrite avec la partie. À la mort, ce que la quête en cours y a noté
## s'efface, ce que les quêtes d'avant ont noté reste (refaire_la_quete.gd).
## Ce qui survit d'un héros à l'autre (le mur des noms) est dans le compte : voir
## histoire_du_compte.gd.
##
## Des faits, sous forme « genre:sujet » -> valeur :
##   mort:roland      true   mort pour de bon : sa place reste vide
##   sauve:enfant     true   ramené vivant
##   paye:mercenaires 3      payé (une somme, un nombre…)
##   perdu:anneau     true   perdu en route
##   choix:nom_grave  "maelle"  ce qu'on a choisi
##   fait:phare_allume true  ce qui s'est passé
##   vu:registre      true   ce qu'on a vu ou lu
## Un mort ne revient jamais : noter("mort:x", false) est refusé, sauf ressusciter().
## Mode d'emploi : scripts/bdd/data/essai/histoire/LISEZMOI.md.

signal change(cle: String, valeur: Variant)

var faits := {}
## Compteurs des étapes en cours ("01_trois_tas_d_os/2" -> nombre).
var compteurs := {}
## Le monde au début de la quête en cours, pour la refaire après une mort (refaire_la_quete.gd).
var depart := {}
## La quête vient d'être remise au début par une mort : il reste à le dire et à la relancer
## (deroulement.gd, recommencer()).
var a_refaire := false
## Ce que la quête refaite avait pris et qui n'est pas encore rendu : {"pieces": 300, "pain": 1}.
var a_rendre := {}


func sait(cle: String) -> bool:
	if not faits.has(cle):
		return false
	var v: Variant = faits[cle]
	return typeof(v) != TYPE_NIL and not (v is bool and v == false)


func valeur(cle: String, sinon: Variant = null) -> Variant:
	return faits.get(cle, sinon)


func est_mort(qui: String) -> bool:
	return sait("mort:" + qui)


## Vrai si le fait est noté. Un mort ne se relève pas par ici.
func noter(cle: String, val: Variant = true) -> bool:
	if cle == "" or ":" not in cle:
		push_warning("memoire_du_monde.gd : un fait s'écrit « genre:sujet » : %s" % cle)
		return false
	if cle.begins_with("mort:") and est_mort(cle.trim_prefix("mort:")) and (typeof(val) == TYPE_NIL or val is bool and val == false):
		push_warning("memoire_du_monde.gd : %s est mort, il ne revient pas" % cle.trim_prefix("mort:"))
		return false
	if faits.has(cle) and egal(faits[cle], val):
		return true
	faits[cle] = val
	change.emit(cle, val)
	return true


## Seule façon de faire revenir un mort : l'histoire doit le dire ("revient" dans une étape).
func ressusciter(qui: String) -> void:
	if faits.erase("mort:" + qui):
		change.emit("mort:" + qui, false)


## Toutes les conditions de [param si] sont vraies. Une valeur true veut dire « le
## fait est su », false « il ne l'est pas » ; une autre valeur doit être égale.
## La clé « non:x » est une négation lisible : {"non:mort:roland": true}.
func verifie(si: Dictionary) -> bool:
	for cle: String in si:
		var voulu: Variant = si[cle]
		var nom := cle
		var inverse := false
		if nom.begins_with("non:"):
			nom = nom.trim_prefix("non:")
			inverse = true
		var ok: bool
		if voulu is bool:
			ok = sait(nom) == voulu
		else:
			ok = faits.has(nom) and egal(faits[nom], voulu)
		if ok == inverse:
			return false
	return true


## Égal, sans erreur entre deux sortes de valeurs (un nombre relu en JSON est flottant).
static func egal(a: Variant, b: Variant) -> bool:
	var nombres := [TYPE_INT, TYPE_FLOAT]
	if typeof(a) in nombres and typeof(b) in nombres:
		return is_equal_approx(float(a), float(b))
	return typeof(a) == typeof(b) and a == b


## La quête en cours prend au héros [param nombre] de [param cle] (« pieces » : la monnaie) : il
## les retrouve si une mort la lui fait refaire.
func prendre(cle: String, nombre: int) -> void:
	if not depart.is_empty() and nombre > 0:
		depart["pris"][cle] = int(depart["pris"].get(cle, 0)) + nombre


func est_vide() -> bool:
	return faits.is_empty() and compteurs.is_empty() and depart.is_empty() and a_rendre.is_empty()


func appliquer(changements: Dictionary) -> void:
	for cle: String in changements:
		noter(cle, changements[cle])


func vers_dictionnaire() -> Dictionary:
	var tout := {"faits": faits.duplicate(true), "compteurs": compteurs.duplicate(true)}
	if not depart.is_empty():
		tout["depart"] = depart.duplicate(true)
	if a_refaire:
		tout["a_refaire"] = true
	if not a_rendre.is_empty():
		tout["a_rendre"] = a_rendre.duplicate()
	return tout


## Une valeur abîmée est oubliée, jamais un plantage.
func charger_dictionnaire(donnees: Variant) -> void:
	faits = {}
	compteurs = {}
	depart = {}
	a_refaire = false
	a_rendre = {}
	if not donnees is Dictionary:
		return
	faits = _faits_lus(donnees.get("faits"))
	compteurs = _nombres_lus(donnees.get("compteurs"))
	depart = _depart_lu(donnees.get("depart"))
	a_refaire = donnees.get("a_refaire") is bool and donnees["a_refaire"]
	a_rendre = _nombres_lus(donnees.get("a_rendre"))
	change.emit("", null)


static func _faits_lus(lus: Variant) -> Dictionary:
	var bons := {}
	for cle in lus if lus is Dictionary else {}:
		if cle is String and ":" in cle:
			bons[cle] = lus[cle]
	return bons


static func _nombres_lus(lus: Variant) -> Dictionary:
	var bons := {}
	for cle in lus if lus is Dictionary else {}:
		if cle is String and (lus[cle] is float or lus[cle] is int):
			bons[cle] = int(lus[cle])
	return bons


# Un morceau abîmé : pas d'état de départ, il sera refait d'après la fiche.
static func _depart_lu(lu: Variant) -> Dictionary:
	if not lu is Dictionary or not lu.get("quete") is String or not lu.get("loup") is bool \
			or not ["faits", "lieux", "chateau", "dragon", "pris"].all(func(cle: String) -> bool: return lu.get(cle) is Dictionary):
		return {}
	return {"quete": lu["quete"], "faits": _faits_lus(lu["faits"]), "lieux": lu["lieux"].duplicate(true),
		"chateau": lu["chateau"].duplicate(true), "dragon": lu["dragon"].duplicate(true), "loup": lu["loup"],
		"pris": _nombres_lus(lu["pris"]), "fois": int(lu["fois"]) if lu.get("fois") is float or lu.get("fois") is int else 0}
