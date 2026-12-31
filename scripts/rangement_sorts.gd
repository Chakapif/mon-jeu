extends RefCounted
## =============================================================================
## rangement_sorts.gd — Ranger la barre de sorts d'une phrase : /barre
## =============================================================================
## Au chat (commandes_sorts.gd) ou par la porte (actions_essai.gd), carte d'essai :
##   /barre meilleurs            les meilleurs sorts déjà appris pour l'arme en main
##   /barre 6 pluie de fleches   un sort appris, dans une case
##   /barre annuler              défait le dernier rangement, points de talent compris
##   /talents meilleurs          met ses points libres, puis range la barre
##   /talents annuler            comme /barre annuler
## /barre ne dépense jamais de point. /talents meilleurs et mettre_un_point() le font : ceux du
## héros, par talents.mettre(), avec ses refus. Un sort qui quitte la barre reste appris. L'ordre des meilleurs :
## data/meilleurs_sorts.json. Au journal, la barre avant et après :
##   [sorts] meilleurs (arc) : coup_puissant, blocage, … -> coup_puissant, blocage, …

const Commandes := preload("res://scripts/commandes_terminal.gd")
const Mots := preload("res://scripts/mots_proches.gd")
const CHEMIN := "res://scripts/bdd/data/meilleurs_sorts.json"
const RETOURS_GARDES := 10
const USAGE := "Usage : /barre meilleurs, /barre 6 boule de feu, ou /barre annuler"
const USAGE_TALENTS := "Usage : /talents meilleurs (met tes points libres et range ta barre), /talents annuler, ou /talents ouvrir arc"


static func reglages() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))


## Ce que dit /barre [param mots].
static func commande(joueur: Node, mots: PackedStringArray) -> Dictionary:
	if mots.is_empty():
		return _dire(true, "Ta barre : %s.\n%s" % [_en_mots(joueur, _sorts(joueur).obtenir_barre()), USAGE])
	if mots[0].is_valid_int():
		return ranger(joueur, mots[0].to_int(), " ".join(mots.slice(1)))
	var voulu := Mots.simple(mots[0])
	if Mots.ressemblance("annuler", voulu) >= Mots.PRESQUE_PAREIL:
		return annuler(joueur)
	if maxf(Mots.ressemblance("meilleurs", voulu), Mots.ressemblance("meilleur", voulu)) >= Mots.PRESQUE_PAREIL:
		return meilleurs(joueur)
	return _dire(false, USAGE)


## Ce que dit /talents [param mots].
static func commande_talents(joueur: Node, mots: PackedStringArray) -> Dictionary:
	var voulu := Mots.simple(mots[0]) if not mots.is_empty() else ""
	if Mots.ressemblance("annuler", voulu) >= Mots.PRESQUE_PAREIL:
		return annuler(joueur)
	if maxf(Mots.ressemblance("meilleurs", voulu), Mots.ressemblance("meilleur", voulu)) >= Mots.PRESQUE_PAREIL:
		return meilleurs_talents(joueur)
	if Mots.ressemblance("ouvrir", voulu) >= Mots.PRESQUE_PAREIL:
		return _ouvrir_la_fenetre(joueur, " ".join(mots.slice(1)))
	var libres: int = joueur.talents.points_restants()
	return _dire(voulu == "", "Tu as %d point%s libre%s.\n%s" % [libres, _s(libres), _s(libres), USAGE_TALENTS])


# La fenêtre, à l'onglet de la branche [param nom] s'il est donné.
static func _ouvrir_la_fenetre(joueur: Node, nom: String) -> Dictionary:
	var scene := joueur.get_tree().current_scene
	var hud := scene.get_node_or_null("Hud") if scene != null else null
	if hud == null or not hud.has_method("ouvrir_talents"):
		return _dire(false, "Pas de fenêtre des talents ici.")
	var id := ""
	for branche: Dictionary in joueur.talents.branches():
		if nom != "" and Mots.ressemblance(Mots.simple(branche["nom"]), Mots.simple(nom)) >= Mots.PRESQUE_PAREIL:
			id = branche["id"]
	return _dire(true, "Voilà tes talents.") if hud.ouvrir_talents(id) else _dire(false, "Pas d'arbre de talents sur cette carte.")


## Met tous les points libres du héros, dans l'ordre de meilleurs_sorts.json pour l'arme en main,
## puis range la barre. Une option déjà choisie n'est jamais remplacée.
static func meilleurs_talents(joueur: Node) -> Dictionary:
	var refus := _refus(joueur)
	if refus != "":
		return _dire(false, refus)
	var talents: RefCounted = joueur.talents
	var liste := _liste_de(joueur)
	var ordre: Array = reglages()["talents"][liste]
	var libres: int = talents.points_restants()
	var avant := _sorts(joueur).obtenir_barre()
	var retour := _etat_de_la_barre(joueur)
	var mis := []
	var encore := true
	while encore:
		encore = false
		for voulu: String in ordre:
			if talents.pris_a_la_place(voulu) == "" and talents.mettre(voulu):  # un choix déjà fait reste
				mis.append(voulu)
				encore = true  # une rangée a pu s'ouvrir : on reprend du début
				break
	var barre := _la_meilleure_barre(joueur, liste)
	if mis.is_empty() and barre == avant:
		return _dire(true, "%s. Ta barre a déjà tes meilleurs sorts%s." % ["Tu n'as aucun point libre" if libres == 0
			else "Je n'ai mis aucun point. " + _ce_qui_reste(talents, ordre, liste), _avec_l_arme(liste)])
	_garder(joueur, retour, mis)
	_sorts(joueur).ranger(barre)
	var comptes := {}
	for id: String in mis:
		comptes[id] = comptes.get(id, 0) + 1
	_conclure(joueur, "talents (%s) : %s, points %d -> %d ; barre" % [liste, ", ".join(comptes.keys().map(
		func(id: String) -> String: return "%s +%d" % [id, comptes[id]])) if not mis.is_empty() else "aucun", libres, talents.points_restants()], avant)
	var pris := "Aucun point libre à mettre" if mis.is_empty() else "J'ai mis %d point%s%s : %s" % [mis.size(), _s(mis.size()), _avec_l_arme(liste),
		", ".join(comptes.keys().map(func(id: String) -> String: return talents.talent(id)["nom"] + (" +%d" % comptes[id] if comptes[id] > 1 else "")))]
	return _dire(true, "%s. %s.\nTa barre : %s.\n/talents annuler rend les points et l'ancienne barre." % [
		pris, _ce_qui_reste(talents, ordre, liste), _en_mots(joueur, barre)], {"mis": comptes, "points_restants": talents.points_restants(), "barre": barre})


# Combien de points restent, et pourquoi : un talent de la liste que le jeu refuse encore, ou
# plus rien d'utile à cette arme.
static func _ce_qui_reste(talents: RefCounted, ordre: Array, liste: String) -> String:
	var restants: int = talents.points_restants()
	if restants == 0:
		return "Il ne t'en reste aucun"
	var gardes := "%d point%s gardé%s : " % [restants, _s(restants), _s(restants)]
	for voulu: String in ordre:
		var fiche: Dictionary = talents.talent(voulu)
		if not fiche.is_empty() and talents.est_pret(fiche) and talents.rang(voulu) == 0 and talents.pris_a_la_place(voulu) == "":
			var refus: String = talents.refus(voulu)
			return gardes + "« %s » attend, %s%s" % [fiche["nom"], refus.left(1).to_lower(), refus.substr(1)]
	return gardes + "rien d'autre n'aide %s" % {"arc": "un archer", "baton": "un magicien"}.get(liste, "un guerrier")


## Pour choisir en connaissance de cause : les points libres, et chaque talent avec son rang,
## son effet et pourquoi il ne peut pas recevoir de point ("" : il peut).
static func lire_les_talents(joueur: Node) -> Dictionary:
	var talents: RefCounted = joueur.talents
	var tous: Array = talents.talents().map(func(t: Dictionary) -> Dictionary:
		var rang: int = talents.rang(t["id"])
		return {"id": t["id"], "nom": t["nom"], "branche": t["branche"], "rang": rang, "choix": t.get("choix", ""),
			"effet": t["effet"], "sort": t.get("debloque", ""), "refus": talents.refus(t["id"])})
	var libres: int = talents.points_restants()
	return _dire(true, "%d point%s libre%s, %d talents peuvent en recevoir" % [libres, _s(libres), _s(libres),
		tous.filter(func(t: Dictionary) -> bool: return t["refus"] == "").size()], {"points_libres": libres, "arme": _liste_de(joueur),
		"barre": _sorts(joueur).obtenir_barre(), "talents": tous})


## Les meilleurs sorts appris qui vont avec l'arme en main. Celui qui est déjà dans la barre
## garde sa case : les doigts la connaissent.
static func meilleurs(joueur: Node) -> Dictionary:
	var refus := _refus(joueur)
	if refus != "":
		return _dire(false, refus)
	var sorts := _sorts(joueur)
	var avant := sorts.barre_a_lui()
	var liste := _liste_de(joueur)
	var barre := _la_meilleure_barre(joueur, liste)
	var manque := _ce_qui_manque(joueur, liste, avant.size())
	if barre == avant:
		return _dire(true, "Ta barre a déjà tes meilleurs sorts%s.%s" % [_avec_l_arme(liste), manque])
	_garder(joueur, _etat_de_la_barre(joueur), [])
	sorts.ranger(barre)
	_conclure(joueur, "meilleurs (%s)" % liste, avant)
	return _dire(true, "Tes meilleurs sorts%s : %s.%s\n/barre annuler remet l'ancienne barre." % [
		_avec_l_arme(liste), _en_mots(joueur, barre), manque], {"barre": barre})


## Le sort appelé [param nom], déjà appris, dans la case [param case], à partir de 1.
static func ranger(joueur: Node, case: int, nom: String) -> Dictionary:
	var refus := _refus(joueur)
	if refus != "":
		return _dire(false, refus)
	var sorts := _sorts(joueur)
	var avant := sorts.barre_a_lui()
	if case < 1 or case > avant.size():
		return _dire(false, "Il n'y a pas de case %d : elles vont de 1 à %d." % [case, avant.size()])
	var connus: Array = sorts.obtenir_sorts_connus().map(func(sort: Sort) -> String: return sort.id)
	var id := _reconnaitre(joueur, nom, connus)
	if id == "":
		var ailleurs := _reconnaitre(joueur, nom, _a_apprendre(joueur))
		if ailleurs != "":
			return _dire(false, "Tu n'as pas encore appris « %s »%s." % [_nom(joueur, ailleurs), _pourquoi(joueur, ailleurs)])
		return _dire(false, "Aucun sort ne s'appelle « %s ». Tu connais : %s." % [nom, _en_mots(joueur, connus)])
	if avant[case - 1] == id:
		return _dire(true, "« %s » est déjà en case %d." % [_nom(joueur, id), case])
	_garder(joueur, _etat_de_la_barre(joueur), [])
	sorts.deplacer_dans_barre(case - 1, id)
	_conclure(joueur, "case %d, %s" % [case, id], avant)
	var ancien: String = avant[case - 1]
	var suite := ""
	if ancien != "":
		suite = " « %s » passe en case %d." % [_nom(joueur, ancien), avant.find(id) + 1] if id in avant \
			else " « %s » quitte la barre, il reste appris." % _nom(joueur, ancien)
	return _dire(true, "« %s » est en case %d.%s" % [_nom(joueur, id), case, suite], {"barre": sorts.barre_a_lui()})


## Met UN point du héros dans le talent appelé [param nom], par talents.mettre() : ses
## refus valent ici aussi.
static func mettre_un_point(joueur: Node, nom: String) -> Dictionary:
	var refus := _refus(joueur)
	if refus != "":
		return _dire(false, refus)
	var talents: RefCounted = joueur.talents
	var id := _talent_nomme(talents, nom)
	if id == "":
		return _dire(false, "Aucun talent ne s'appelle « %s »." % nom)
	var fiche: Dictionary = talents.talent(id)
	refus = talents.refus(id)
	if refus == "" and talents.pris_a_la_place(id) != "":  # annuler ne saurait pas le remettre
		refus = "tu as choisi « %s » à la place. Change dans la fenêtre des talents (N)" % talents.talent(talents.pris_a_la_place(id))["nom"]
	if refus != "":
		return _dire(false, "« %s » : %s." % [fiche["nom"], refus])
	var avant := _sorts(joueur).obtenir_barre()
	var restants: int = talents.points_restants()
	_garder(joueur, _etat_de_la_barre(joueur), [id])
	talents.mettre(id)
	_conclure(joueur, "point mis dans %s, points %d -> %d" % [id, restants, talents.points_restants()], avant)
	return _dire(true, "Un point dans « %s ». Il t'en reste %d. /barre annuler le reprend." % [
		fiche["nom"], talents.points_restants()],
		{"rang": talents.rang(id), "points_restants": talents.points_restants(), "barre": _sorts(joueur).obtenir_barre()})


## Défait le dernier rangement : la barre d'avant, et le point s'il en avait mis un.
static func annuler(joueur: Node) -> Dictionary:
	var refus := _refus(joueur)
	if refus != "":
		return _dire(false, refus)
	if joueur.rangements.is_empty():
		return _dire(false, "Rien à annuler.")
	var retour: Dictionary = joueur.rangements[-1]
	var avant := _sorts(joueur).obtenir_barre()
	refus = _reprendre(joueur.talents, retour["talents"])
	if refus != "":
		return _dire(false, "Ces points ne peuvent plus être repris : %s. Rien n'a changé." % refus)
	joueur.rangements.pop_back()
	_sorts(joueur).ranger(retour["barre"], retour["dehors"])
	var rendus: int = retour["talents"].size()
	_conclure(joueur, "annulé, %d point%s rendu%s : %s ; barre" % [rendus, _s(rendus), _s(rendus), ", ".join(retour["talents"])] if rendus > 0 else "annulé", avant)
	return _dire(true, "%sTa barre : %s." % ["%d point%s rendu%s. " % [rendus, _s(rendus), _s(rendus)] if rendus > 0 else "",
		_en_mots(joueur, _sorts(joueur).obtenir_barre())], {"barre": _sorts(joueur).obtenir_barre()})


## Les retours en arrière lus dans une partie. Un seul abîmé, et aucun n'est gardé.
static func lire(lus) -> Array:
	var bons := []
	for retour in lus if lus is Array else []:
		if not retour is Dictionary or not retour.get("barre") is Array or not retour.get("dehors") is Array \
				or not retour.get("talents") is Array or not (retour["barre"] + retour["dehors"] + retour["talents"]).all(func(id) -> bool: return id is String):
			return []
		bons.append({"barre": retour["barre"], "dehors": retour["dehors"], "talents": retour["talents"]})
	return bons.slice(-RETOURS_GARDES)


# --- Interne ------------------------------------------------------------------

static func _refus(joueur: Node) -> String:
	if not Catalogue.systeme_actif("arbre_talents"):
		return "Ta barre ne se range pas ainsi sur cette carte."
	if _sorts(joueur).est_pretee():  # la barre montrée n'est pas la sienne
		return "Ta barre est prêtée : reviens d'abord à ton héros."
	return "" if joueur.personnage.est_vivant() else "Attends que ton héros revienne."


static func _sorts(joueur: Node) -> CarnetSorts:
	return joueur.personnage.sorts


static func _etat_de_la_barre(joueur: Node) -> Dictionary:
	return {"barre": _sorts(joueur).barre_a_lui(), "dehors": _sorts(joueur).obtenir_hors_barre()}


# De quoi défaire : la barre d'avant (lue avant tout changement) et les points mis.
static func _garder(joueur: Node, avant: Dictionary, talents: Array) -> void:
	joueur.rangements.append(avant.merged({"talents": talents}))
	joueur.rangements = joueur.rangements.slice(-RETOURS_GARDES)


# Un sort déjà dans la barre garde sa case ; s'il y a plus de cases que de sorts dans la liste,
# le reste ne bouge pas.
static func _la_meilleure_barre(joueur: Node, liste: String) -> Array:
	var avant := _sorts(joueur).obtenir_barre()
	var choisis: Array = reglages()["listes"][liste].filter(_sorts(joueur).connait).slice(0, avant.size())
	var barre := avant.map(func(id: String) -> String: return id if id in choisis else "")
	for id: String in choisis:
		if id not in barre:
			barre[barre.find("")] = id
	for i in barre.size():
		if barre[i] == "" and avant[i] != "" and avant[i] not in barre:
			barre[i] = avant[i]
	return barre


static func _conclure(joueur: Node, quoi: String, avant: Array) -> void:
	var montrer := func(barre: Array) -> String:
		return ", ".join(barre.map(func(id: String) -> String: return id if id != "" else "vide"))
	joueur.get_node("/root/Debug").noter("sorts", "%s : %s -> %s" % [quoi, montrer.call(avant), montrer.call(_sorts(joueur).obtenir_barre())])
	joueur.get_node("/root/Sauvegarde").demander_sauvegarde()


# Les points qu'une commande a mis : tous, ou aucun. Renvoie pourquoi c'est refusé.
static func _reprendre(talents: RefCounted, ids: Array) -> String:
	var repris := []
	var places: Dictionary = talents._places.duplicate()
	var refus := ""
	for i in range(ids.size() - 1, -1, -1):
		refus = talents.refus_de_reprise(ids[i])
		if refus != "":
			repris.reverse()
			talents._places = places
			repris.all(talents.mettre)
			break
		talents.reprendre(ids[i])
		repris.append(ids[i])
	talents._places = places  # la barre d'avant est remise en entier : rien à retenir
	return refus


static func _s(nombre: int) -> String:
	return "s" if nombre > 1 else ""


static func _liste_de(joueur: Node) -> String:
	var tenue: String = joueur.personnage.arme_de_combat()
	return reglages()["armes"].get(tenue.get_slice(":", 0), reglages()["defaut"])


static func _avec_l_arme(liste: String) -> String:
	return {"arc": " à l'arc", "baton": " au bâton", "epee": " à l'épée"}.get(liste, "")


# Le talent qui apprend [param id], {} : un sort de départ, ou que le jeu n'a pas encore.
static func _talent_du_sort(joueur: Node, id: String) -> Dictionary:
	for talent: Dictionary in joueur.talents.talents():
		if talent.get("debloque", "") == id and joueur.talents.est_pret(talent):
			return talent
	return {}


static func _a_apprendre(joueur: Node) -> Array:
	return joueur.talents.talents().filter(func(t: Dictionary) -> bool:
		return t.has("debloque") and joueur.talents.est_pret(t)).map(func(t: Dictionary) -> String: return t["debloque"])


static func _pourquoi(joueur: Node, id: String) -> String:
	var talent := _talent_du_sort(joueur, id)
	if talent.is_empty():
		return ""
	var refus: String = joueur.talents.refus(talent["id"])
	return " : il lui faut un point de talent" if refus == "" else " : " + refus.left(1).to_lower() + refus.substr(1)


# Les sorts de la liste qui auraient eu une case, s'ils étaient appris.
static func _ce_qui_manque(joueur: Node, liste: String, cases: int) -> String:
	var possibles: Array = reglages()["listes"][liste].filter(func(id: String) -> bool:
		return _sorts(joueur).connait(id) or not _talent_du_sort(joueur, id).is_empty()).slice(0, cases)
	var manque := possibles.filter(func(id: String) -> bool: return not _sorts(joueur).connait(id))
	return "" if manque.is_empty() else "\nPas encore appris : %s." % ", ".join(manque.map(
		func(id: String) -> String: return _nom(joueur, id) + _pourquoi(joueur, id).replace(" : ", " (") + (")" if _pourquoi(joueur, id) != "" else "")))


# Son nom avec l'arme en main : le coup puissant devient un tir puissant à l'arc.
static func _nom(joueur: Node, id: String) -> String:
	return joueur.capacite(id).get("nom", Catalogue.obtenir_capacite(id).get("nom", id))


static func _en_mots(joueur: Node, ids: Array) -> String:
	return ", ".join(ids.map(func(id: String) -> String: return _nom(joueur, id) if id != "" else "vide"))


# Le sort de [param parmi] qui ressemble le plus à ce qui est écrit, "" : aucun.
static func _reconnaitre(joueur: Node, ecrit: String, parmi: Array) -> String:
	var noms := {}
	for id: String in parmi:
		noms[id] = [id, _nom(joueur, id), Catalogue.obtenir_capacite(id).get("nom", id)]
		for talent: Dictionary in joueur.talents.talents():
			if talent.get("debloque", "") == id:
				noms[id].append(talent["nom"])
	return _le_plus_proche(ecrit, noms)


static func _talent_nomme(talents: RefCounted, ecrit: String) -> String:
	var noms := {}
	for talent: Dictionary in talents.talents():
		noms[talent["id"]] = [talent["id"], talent["nom"]]
	return _le_plus_proche(ecrit, noms)


static func _le_plus_proche(ecrit: String, noms: Dictionary) -> String:
	var voulu := Mots.simple(ecrit)
	var trouve := ""
	var score := 0.7  # au-dessous, on ne devine pas
	for id: String in noms:
		for nom: String in noms[id]:
			var ressemble := Mots.ressemblance(Mots.simple(nom), voulu) if voulu != "" else 0.0
			if ressemble > score:
				trouve = id
				score = ressemble
	return trouve


static func _dire(ok: bool, texte: String, donnees := {}) -> Dictionary:
	return Commandes.reponse(ok, texte, donnees)
