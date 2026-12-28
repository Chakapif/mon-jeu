class_name Styles
extends RefCounted
## =============================================================================
## styles.gd — Chevalier, elfe ou magicien : ce que donne ce qu'on porte (#239)
## =============================================================================
## Pas de classe à choisir : la tenue du torse fait le style, l'arme en main fait
## les coups, et on peut en changer. Système « styles », chiffres dans
## bdd/data/styles.json. Rien n'est gardé ici : tout se déduit du joueur (l'autoload
## Joueur), de son équipement et de ses améliorations (ameliorations.gd).
##
## Noms lus par valeur() : vie_max, mana_max, armure (part des dégâts qui passe),
## vitesse, nombre_sauts, hauteur_saut, degats_melee, degats_arc, degats_magie,
## recharge_melee, portee_melee, cadence_arc, incantation, rayon_magie,
## recharge_charge, degats_brutal, duree_geant, duree_pluie_fleches,
## portee_pluie_fleches, bouclier_magique, recharge_teleportation, nombre_meteores,
## experience, temps_ultime.

const Calques := preload("res://scripts/calques.gd")
const SYSTEME := "styles"
const CHEMIN := "res://scripts/bdd/data/styles.json"
const CASES := 6

static var _lus := {}


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func reglages() -> Dictionary:
	if _lus.is_empty():
		var lu = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
		if typeof(lu) == TYPE_DICTIONARY:
			_lus = lu
		else:
			push_error("styles.gd : %s illisible" % CHEMIN)
	return _lus


## L'identifiant d'un objet possédé, sans sa rareté ("epee:rare" -> "epee").
static func sans_rarete(cle: String) -> String:
	return cle.get_slice(":", 0)


## "guerrier", "elfe", "mage", ou "" sans tenue.
static func style_de(equipement: Equipement) -> String:
	return style_de_la_tenue(equipement.obtenir("torse"))


static func style_de_la_tenue(cle: String) -> String:
	return str(reglages()["tenues"].get(sans_rarete(cle), ""))


## Le bonus de set : vrai si l'arme et la tenue sont du même style. [param joueur] :
## l'autoload Joueur.
static func set_complet(joueur: Node) -> bool:
	if not actif():
		return false
	var equipement: Equipement = joueur.personnage.equipement
	var arme := equipement.obtenir("arme")
	var style := style_de(equipement)
	return style != "" and arme != "" and famille(arme) == famille(reglages()["arme_du_style"][style])


## Par combien le set de [param joueur] multiplie ses dégâts contre [param ennemi] :
## le chevalier est fort contre les dragons et les gardiens.
static func facteur_contre(joueur: Node, ennemi: Node) -> float:
	if not set_complet(joueur):
		return 1.0
	var bonus: Dictionary = reglages()["contre"].get(style_de(joueur.personnage.equipement), {})
	return float(bonus.get(ennemi.donnees.get("famille", ""), 1.0))


## Ce que le set encaisse d'une attaque mortelle de dragon : {"part_de_vie",
## "repit_s"}, ou {} s'il en meurt.
static func encaisse(joueur: Node) -> Dictionary:
	if not set_complet(joueur):
		return {}
	return reglages()["encaisse"].get(style_de(joueur.personnage.equipement), {})


## "melee", "arc" ou "magie" : ce que l'arme sait faire. À mains nues, "melee".
static func famille(cle_arme: String) -> String:
	if Catalogue.obtenir_objet(cle_arme).get("combat", "") == "distance":
		return "arc"
	return str(reglages()["familles"].get(sans_rarete(cle_arme), "melee"))


## Celle d'une capacité : elle dit quels bonus de dégâts s'appliquent.
static func famille_de_capacite(capacite: Dictionary) -> String:
	if capacite.get("type", "") == "magique":
		return "magie"
	return "arc" if capacite.get("effet", "") in ["projectile", "pluie_fleches"] else "melee"


## Seules les armes de la liste frappent sans appuyer (l'arc). Sans le système,
## toutes le font : c'est la règle de la carte d'essai.
static func frappe_seule(cle_arme: String) -> bool:
	return not actif() or sans_rarete(cle_arme) in reglages()["armes_automatiques"]


## Ce que vaut une arme, rareté comprise : 1.0 pour une épée commune.
static func force(cle_arme: String) -> float:
	var degats := int(Catalogue.obtenir_objet(cle_arme).get("degats", 0))
	if degats <= 0:
		return float(reglages()["force_a_mains_nues"])
	return degats / float(reglages()["force_de_reference"])


## Attente entre deux coups : 0,6 pour la dague, 1,5 pour la hache.
static func rythme(cle_arme: String) -> float:
	return float(reglages()["rythme"].get(sans_rarete(cle_arme), 1.0))


## L'attente entre deux [param capacite], telle que ce héros la lance.
static func recharge(joueur: Node, capacite: Dictionary) -> float:
	var duree := float(capacite.get("delai_recharge", 0.0))
	match capacite.get("effet", ""):
		"eventail", "hache_lancee":
			return duree * rythme(joueur.personnage.equipement.obtenir("arme")) * valeur(joueur, "recharge_melee", 1.0)
		"charge":
			return valeur(joueur, "recharge_charge", duree)
		"teleportation":
			return valeur(joueur, "recharge_teleportation", duree)
		"projectile", "eclair":
			return valeur(joueur, "cadence_arc", duree) if famille_de_capacite(capacite) == "arc" else duree
	return duree


## Le bonus d'un objet, sa rareté comprise si elle compte pour lui. Le livre et
## l'anneau valent plus avec la tenue de leur [param style].
static func bonus_de(cle: String, style := "") -> Dictionary:
	var id := sans_rarete(cle)
	var rarete := str(Catalogue.obtenir_objet(cle).get("rarete", ""))
	var accessoires: Dictionary = reglages()["accessoires"]
	if accessoires["donne"].has(id):
		var fiche: Dictionary = accessoires["donne"][id]
		var part := float(accessoires["pour_cent"].get(rarete, 0.0))
		if style == fiche["style"]:
			part += float(accessoires["de_plus_avec_sa_tenue"])
		return {fiche["bonus"]: [1.0 + float(fiche["sens"]) * part / 100.0, 0]}
	var bonus: Dictionary = reglages()["bonus"].get(id, {})
	if not id in reglages()["bonus_selon_rarete"]:
		return bonus
	var facteur := float(Catalogue.obtenir_rarete(rarete).get("multiplicateur", 1.0))
	var resultat := {}
	for nom in bonus:
		resultat[nom] = [1.0 + roundi((float(bonus[nom][0]) - 1.0) * 100.0 * facteur) / 100.0, bonus[nom][1]]
	return resultat


## [param base] modifiée par ce que [param joueur] porte, puis par ses cartes.
static func valeur(joueur: Node, nom: String, base: float) -> float:
	if not actif():
		return joueur.ameliorations.valeur(nom, base)
	var resultat := base
	var style := style_de(joueur.personnage.equipement)
	for porte in joueur.personnage.equipement.objets_actifs():
		var bonus := bonus_de(porte, style)
		if bonus.has(nom):
			resultat = resultat * float(bonus[nom][0]) + float(bonus[nom][1])
	return joueur.ameliorations.valeur(nom, resultat)


## Vrai si le héros est assez haut pour qu'une zone dessinée au sol ne le touche pas.
## Compté depuis le sol sous ses pieds, à cet instant.
static func saute_par_dessus(joueur: CharacterBody3D) -> bool:
	if not actif() or joueur.is_on_floor():
		return false
	var pieds := joueur.global_position
	var rayon := PhysicsRayQueryParameters3D.create(pieds + Vector3.UP * 0.3,
		pieds + Vector3.DOWN * float(reglages()["hauteur_des_zones_m"]), Calques.DECOR, [joueur.get_rid()])
	return joueur.get_world_3d().direct_space_state.intersect_ray(rayon).is_empty()


## Ce qui multiplie (points de vie, dégâts) d'un ennemi de cette [param famille]
## qui apparaît maintenant. Seul le niveau du héros compte : une meilleure arme doit
## rester un avantage.
static func force_des_ennemis(joueur: Node, famille: String) -> Vector2:
	var force: Dictionary = reglages()["ennemis"].get(famille, {}) if actif() else {}
	if force.is_empty():
		return Vector2.ONE
	var niveaux: int = joueur.personnage.obtenir_niveau() - 1
	return Vector2(float(force["vie"]) * (1.0 + float(force["vie_par_niveau"]) * niveaux),
		float(force["degats"]) * (1.0 + float(force["degats_par_niveau"]) * niveaux))


## Les dégâts d'une capacité : niveau, arme, coiffe et cartes compris.
static func degats(joueur: Node, base: int, capacite: Dictionary) -> float:
	var resultat: float = joueur.personnage.degats_au_niveau(base) * force(joueur.personnage.equipement.obtenir("arme"))
	resultat = valeur(joueur, "degats_" + famille_de_capacite(capacite), resultat)
	if capacite.get("id", "") == "coup_brutal":
		resultat = valeur(joueur, "degats_brutal", resultat)
	return resultat


# --- Textes --------------------------------------------------------------------

## « 4 », « 2,5 » : un nombre écrit pour le joueur, au dixième.
static func nombre(quantite: float) -> String:
	return str(snappedf(quantite, 0.1)).trim_suffix(".0").replace(".", ",")


## La description d'un objet du catalogue. {n} : ce qu'il donne en ce moment, en pour
## cent, à qui porte la tenue de ce [param style] ; {sien} : avec la tenue qui lui va.
static func description(objet: Dictionary, style := "") -> String:
	var texte := str(objet.get("description", ""))
	if not texte.contains("{"):
		return texte
	var cle: String = objet["id"]
	var son_style := str(reglages()["accessoires"]["donne"].get(sans_rarete(cle), {}).get("style", ""))
	return texte.replace("{n}", _pour_cent(bonus_de(cle, style))).replace("{sien}", _pour_cent(bonus_de(cle, son_style)))


static func _pour_cent(bonus: Dictionary) -> String:
	return "" if bonus.is_empty() else nombre(absf(float(bonus.values()[0][0]) - 1.0) * 100.0)


## Une ligne de plus dans l'info-bulle d'un objet commun à toutes les cartes, "" sinon.
static func precision(objet: Dictionary) -> String:
	if not actif():
		return ""
	return str(reglages()["precisions"].get(sans_rarete(str(objet.get("id", ""))), "")).format({
		"contre": _pour_cent({"dragon": [reglages()["contre"]["guerrier"]["dragon"]]}),
		"niveau": int(Catalogue.obtenir_capacite("blocage").get("niveau_requis", 1))})


## Ce que fait une capacité, en une phrase : {champ} est remplacé par sa valeur.
static func explication(capacite: Dictionary) -> String:
	var texte := str(capacite.get("explication", ""))
	for champ in capacite:
		if typeof(capacite[champ]) in [TYPE_INT, TYPE_FLOAT]:
			texte = texte.replace("{%s}" % champ, nombre(capacite[champ]))
	return texte


# --- La barre --------------------------------------------------------------------

static func _appris(joueur: Node, id: String) -> bool:
	return joueur.personnage.obtenir_niveau() >= int(Catalogue.obtenir_capacite(id).get("niveau_requis", 0))


# La main gauche porte aussi un livre ou un anneau : eux ne se lèvent pas.
static func _a_un_bouclier(equipement: Equipement) -> bool:
	return Catalogue.obtenir_objet(equipement.obtenir("bouclier")).get("type", "") == "armure"


## La barre d'action : 1 et 2 viennent de l'arme, 3 et 4 de la tenue, 5 est le
## bouclier du chevalier, 6 le coup ultime. "" : rien dans cette case.
static func barre(joueur: Node) -> Array:
	var equipement: Equipement = joueur.personnage.equipement
	var arme := equipement.obtenir("arme")
	var cases: Array = ["", "", "", "", "", ""]
	match famille(arme):
		"magie":
			cases[0] = "boule_de_feu"
			cases[1] = "foudre"
		"arc":
			# L'arc tire déjà seul : 1 est son tir puissant. L'arbalète a les deux.
			cases[0] = "tir_puissant" if frappe_seule(arme) else "tir_rapide"
			cases[1] = "" if frappe_seule(arme) else "tir_puissant"
		_:
			cases[0] = "coup_simple"
			cases[1] = "lancer_hache" if sans_rarete(arme) == "hache" else ""
	match style_de(equipement):
		"guerrier":
			cases[2] = "charge"
			cases[3] = "coup_brutal"
			if _a_un_bouclier(equipement) and _appris(joueur, "blocage"):
				cases[4] = "blocage"
			cases[5] = "geant"
		"elfe":
			cases[5] = "pluie_fleches"
		"mage":
			if _appris(joueur, "teleportation"):
				cases[2] = "teleportation"
			if valeur(joueur, "bouclier_magique", 0.0) > 0.0:
				cases[3] = "bouclier_magique"
			cases[5] = "pluie_meteores"
	return cases
