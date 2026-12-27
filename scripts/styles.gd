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
## portee_pluie_fleches, bouclier_magique, recharge_teleportation, nombre_meteores.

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


## [param base] modifiée par ce que [param joueur] porte, puis par ses cartes.
static func valeur(joueur: Node, nom: String, base: float) -> float:
	if not actif():
		return joueur.ameliorations.valeur(nom, base)
	var resultat := base
	var equipement: Equipement = joueur.personnage.equipement
	for emplacement in Equipement.EMPLACEMENTS:
		var bonus: Dictionary = reglages()["bonus"].get(sans_rarete(equipement.obtenir(emplacement)), {})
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


## La barre d'action : 1 et 2 viennent de l'arme, 3 et 4 de la tenue, 5 du
## bouclier, 6 est le coup ultime. "" : rien dans cette case.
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
			cases[5] = "geant"
		"elfe":
			cases[5] = "pluie_fleches"
		"mage":
			if joueur.personnage.obtenir_niveau() >= int(Catalogue.obtenir_capacite("teleportation").get("niveau_requis", 0)):
				cases[2] = "teleportation"
			if valeur(joueur, "bouclier_magique", 0.0) > 0.0:
				cases[3] = "bouclier_magique"
			cases[5] = "pluie_meteores"
	if equipement.obtenir("bouclier") != "":
		cases[4] = "blocage"
	return cases
