extends RefCounted
## =============================================================================
## caracteristiques.gd — Force, Agilité, Intelligence, Endurance, Critique, Hâte
## =============================================================================
## Système « caracteristiques » (data/systemes.json, avec « regle_degats »),
## nombres dans data/caracteristiques.json. Chaque Personnage a le sien :
## personnage.caracteristiques.
##
##   Force, Agilité, Intelligence, Endurance = niveau + objets + ajouts
##   Critique, Hâte = objets + ajouts, en part (0.096 : 9,6 %)
##   dégâts d'une attaque = base × (sa caractéristique + arme) ÷ 1000 × compensation()
##
## Un autre système (talents, enchantements) y met sa part sans rien changer ici :
##
##   personnage.caracteristiques.ajouter("talents", {"force": 50}, {"force": 0.05, "critique": 0.03})
##
## 50 points de Force, puis 5 % de Force et 3 % de chance de critique en plus.
## Rappeler la même source remplace ce qu'elle avait mis ; {} l'enlève. Rien n'est
## sauvegardé : chaque système redonne sa part au chargement.

const RegleDegats := preload("res://scripts/regle_degats.gd")
const SYSTEME := "caracteristiques"
const FORCE := "force"
const INTELLIGENCE := "intelligence"
const ENDURANCE := "endurance"
const CRITIQUE := "critique"
const HATE := "hate"

## Une source a changé sa part.
signal change

var _ajouts := {}  # source -> {"points": {id: points}, "parts": {id: part}}


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME) and RegleDegats.active()


static func reglage(nom: String):
	return Catalogue.reglages_caracteristiques()[nom]


## La caractéristique qui compte pour les coups de l'arme [param cle_arme] ; c'est
## aussi sa tendance. Mains nues : la Force.
static func de_l_arme(cle_arme: String) -> String:
	return reglage("armes").get(Catalogue.obtenir_objet(cle_arme).get("id", "").get_slice(":", 0), FORCE)


## Celle qui compte pour [param attaque] (une entrée de capacites.json, {} pour le
## coup automatique). "" quand le système est éteint : voir Personnage.degats_de().
static func de_l_attaque(attaque: Dictionary, cle_arme: String) -> String:
	if not actif():
		return ""
	var propre: String = reglage("attaques").get(attaque.get("id", ""), "")
	if propre != "":
		return propre
	return INTELLIGENCE if attaque.get("type", "") == "magique" else de_l_arme(cle_arme)


## Des points de Critique ou de Hâte, en part, pour un héros de ce niveau : il en
## faut plus à chaque niveau, comme pour l'armure.
static func en_part(points: float, niveau: int) -> float:
	return points / 100.0 * float(reglage("pour_cent_points")) / Catalogue.facteur_de_niveau(niveau)


## "6900", ou "9,6 %" pour le Critique et la Hâte. [param fiche] : une ligne de « liste ».
static func en_texte(fiche: Dictionary, valeur: float) -> String:
	return pour_cent(valeur) if fiche.has("maximum") else str(roundi(valeur))


static func pour_cent(part: float) -> String:
	return ("%.1f %%" % (part * 100.0)).replace(".", ",")


func ajouter(source: String, points: Dictionary, parts := {}) -> void:
	if points.is_empty() and parts.is_empty():
		_ajouts.erase(source)
	else:
		_ajouts[source] = {"points": points, "parts": parts}
	change.emit()


## Les six valeurs de [param heros] s'il portait [param portes] (des clés d'objets).
func valeurs(heros: Personnage, portes: Array) -> Dictionary:
	var resultat := {}
	var origines := origines_de(heros, portes)
	for fiche: Dictionary in reglage("liste"):
		var id: String = fiche["id"]
		var total := 0.0
		for origine: String in origines[id]:
			total += origines[id][origine]
		resultat[id] = clampf(total, 0.0, fiche.get("maximum", INF))
	return resultat


## D'où vient chaque valeur : {id: {"niveau": …, "objets": …, source: …}}.
func origines_de(heros: Personnage, portes: Array) -> Dictionary:
	var objets := {}
	for cle: String in portes:
		var siennes: Dictionary = Catalogue.obtenir_objet(cle).get("caracteristiques", {})
		for id: String in siennes:
			objets[id] = objets.get(id, 0.0) + siennes[id]
	var resultat := {}
	for fiche: Dictionary in reglage("liste"):
		var id: String = fiche["id"]
		var en_parts := fiche.has("maximum")
		var points := func(nombre: float) -> float:
			return en_part(nombre, heros.obtenir_niveau()) if en_parts else nombre
		var origine := {"niveau": 0.0 if en_parts else du_niveau(heros, id), "objets": points.call(objets.get(id, 0.0))}
		for source: String in _ajouts:
			origine[source] = points.call(_ajouts[source]["points"].get(id, 0.0))
		# Une part s'applique à tout le reste ; en Critique et en Hâte, elle s'ajoute.
		var reste: float = 1.0 if en_parts else origine.values().reduce(func(a: float, b: float) -> float: return a + b)
		for source: String in _ajouts:
			origine[source] += reste * _ajouts[source]["parts"].get(id, 0.0)
		resultat[id] = origine
	return resultat


## Ce que le niveau seul donne de Force, d'Agilité, d'Intelligence ou d'Endurance.
static func du_niveau(heros: Personnage, id: String) -> float:
	if id == ENDURANCE:
		return heros.pv_max_sans_equipement()
	return float(reglage("base")) * heros.facteur_de_degats()


## Par combien multiplier les coups qui suivent [param id], pour que le passage aux
## caractéristiques ne fasse rien perdre (« compensation_des_degats ») : ce que faisait
## l'arme quand sa qualité comptait seule, sur ce que feraient ces mêmes objets s'ils
## avaient tous la tendance de l'arme. Avec eux, il frappe donc en moyenne comme avant, avec
## trois pièces ou seize ; avec d'autres, il perd d'un côté et gagne de l'autre. Les
## enchantements et les ajouts n'y entrent pas : ils restent en plus.
static func compensation(heros: Personnage, portes: Array, id: String) -> float:
	var arme := ""
	for cle: String in portes:
		if Catalogue.obtenir_objet(cle).get("emplacement", "") == "arme":
			arme = cle
	var sienne := de_l_arme(arme)
	var accordes := portes.map(func(cle: String) -> String:
		var m := cle.split(":")
		return ":".join([m[0], m[1], m[2], sienne]) if m.size() > 3 and m[3] != "" else cle)
	var valeurs_accordees: Dictionary = new().valeurs(heros, accordes)
	var nue := Catalogue.obtenir_objet(arme)
	var rarete := Catalogue.obtenir_rarete(nue.get("rarete", ""))
	var avant := heros.facteur_de_degats() \
		+ int(nue.get("degats", 0)) * float(rarete.get("multiplicateur", 1.0)) / RegleDegats.reglage("budget_par_seconde")
	var accorde := _rythme(valeurs_accordees) \
		* RegleDegats.facteur(valeurs_accordees[id] / float(reglage("base")), int(nue.get("degats", 0)))
	return lerpf(1.0, avant / accorde, float(reglage("compensation_des_degats")))


# Ce que les critiques et la hâte ajoutent en moyenne.
static func _rythme(siennes: Dictionary) -> float:
	return (1.0 + siennes[CRITIQUE] * (float(reglage("critique_multiplie")) - 1.0)) * (1.0 + siennes[HATE])


## Ce que vaut [param heros] s'il portait [param portes] : "arme" et "sorts", ses
## dégâts par seconde (1 : ceux du niveau 1 sans rien), critiques et hâte compris en
## moyenne ; "vie", "mana" et "armure", en points.
func bilan(heros: Personnage, portes: Array) -> Dictionary:
	var siennes := valeurs(heros, portes)
	var total := {"degats": 0, "armure": 0, "pv_max": 0, "mana_max": 0}
	var arme := ""
	for cle: String in portes:
		var objet := Catalogue.obtenir_objet(cle)
		for champ: String in total:
			total[champ] += int(objet.get(champ, 0))
		if objet.get("emplacement", "") == "arme":
			arme = cle
	var rythme := _rythme(siennes)
	var coups := func(id: String) -> float:
		return rythme * RegleDegats.facteur(siennes[id] / float(reglage("base")), total["degats"]) * compensation(heros, portes, id)
	return {
		"arme": coups.call(de_l_arme(arme)), "sorts": coups.call(INTELLIGENCE),
		"vie": siennes[ENDURANCE] + total["pv_max"],
		"mana": heros.mana_max_sans_equipement() + siennes[INTELLIGENCE] - du_niveau(heros, INTELLIGENCE) + total["mana_max"],
		"armure": float(total["armure"]),
	}


## Ce qui change de [param avant] à [param apres] (deux bilans) : une part (0.01 :
## 1 % de plus), ou des points pour l'armure. Rien de ce qui s'afficherait « 0 ».
static func ecarts(avant: Dictionary, apres: Dictionary) -> Dictionary:
	var resultat := {}
	for quoi: String in avant:
		if quoi == "armure":
			if apres[quoi] != avant[quoi]:
				resultat[quoi] = apres[quoi] - avant[quoi]
			continue
		var part: float = apres[quoi] / maxf(avant[quoi], 0.001) - 1.0
		if absf(part) >= 0.0005:
			resultat[quoi] = part
	return resultat


## "mieux" : rien ne baisse. "autre" : une chose monte, une autre baisse. "" sinon.
static func avis(changements: Dictionary) -> String:
	var gains := changements.values().any(func(v: float) -> bool: return v > 0.0)
	var pertes := changements.values().any(func(v: float) -> bool: return v < 0.0)
	return "" if not gains else ("autre" if pertes else "mieux")
