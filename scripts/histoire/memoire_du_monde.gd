extends RefCounted
## =============================================================================
## memoire_du_monde.gd — Ce dont le monde se souvient, pour UN héros
## =============================================================================
## Système « histoire » (carte d'essai et grand siège). Tenue par joueur.gd
## (Joueur.histoire), écrite avec la partie : elle se perd avec le héros.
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


func appliquer(changements: Dictionary) -> void:
	for cle: String in changements:
		noter(cle, changements[cle])


func vers_dictionnaire() -> Dictionary:
	return {"faits": faits.duplicate(true), "compteurs": compteurs.duplicate(true)}


## Une valeur abîmée est oubliée, jamais un plantage.
func charger_dictionnaire(donnees: Variant) -> void:
	faits = {}
	compteurs = {}
	if not donnees is Dictionary:
		return
	var lus: Variant = donnees.get("faits")
	if lus is Dictionary:
		for cle in lus:
			if cle is String and ":" in cle:
				faits[cle] = lus[cle]
	lus = donnees.get("compteurs")
	if lus is Dictionary:
		for cle in lus:
			if cle is String and (lus[cle] is float or lus[cle] is int):
				compteurs[cle] = int(lus[cle])
	change.emit("", null)
