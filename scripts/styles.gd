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
## portee_pluie_fleches, recharge_teleportation, nombre_meteores,
## experience, temps_ultime, temps_recharge, critique (une chance, 0.08 : 8 %).

const Calques := preload("res://scripts/calques.gd")
const SYSTEME := "styles"
const CHEMIN := "res://scripts/bdd/data/styles.json"
const CASES := 6

static var _lus := {}
static var _avec_les_quatre_coups := {}  # voir table_des_sorts()
static var _vue := 1.0   # voir vue_des_ennemis()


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


## D'où vient chaque sort (« sorts »), avec le Rocher de feu à la place du Tourbillon quand les
## quatre coups sont allumés (« quatre_coups », « a_la_place »).
static func table_des_sorts() -> Dictionary:
	if not Catalogue.systeme_actif("quatre_coups"):
		return reglages()["sorts"]
	if _avec_les_quatre_coups.is_empty():
		_avec_les_quatre_coups = reglages()["sorts"].duplicate(true)
		var a_la_place: Dictionary = reglages()["quatre_coups"]["a_la_place"]
		for source: Dictionary in _avec_les_quatre_coups.values():
			for liste: Array in source.values():
				for i in liste.size():
					liste[i] = a_la_place.get(liste[i], liste[i])
	return _avec_les_quatre_coups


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


## Par combien la tenue de [param joueur] multiplie ses dégâts, avec toute arme, selon la
## famille de l'ennemi. À lire au départ du coup, à compter une seule fois.
static func contre(joueur: Node) -> Dictionary:
	return reglages()["contre"].get(style_de(joueur.personnage.equipement), {}) if actif() else {}


## Ce que son équipement fait de plus à [param ennemi]. « sans_contre » : rien contre celui-là
## (gardien_d_epreuve.gd).
static func facteur_contre(joueur: Node, ennemi: Node) -> float:
	if ennemi.get("sans_contre") == true:
		return 1.0
	return float(contre(joueur).get(ennemi.donnees.get("famille", ""), 1.0))


## Ce que le set encaisse d'une attaque mortelle de dragon : {"part_de_vie",
## "repit_s"}, ou {} s'il en meurt.
static func encaisse(joueur: Node) -> Dictionary:
	if not set_complet(joueur):
		return {}
	return reglages()["encaisse"].get(style_de(joueur.personnage.equipement), {})


## Part des coups que cette pièce arrête, selon sa couleur : 0.27 pour une cuirasse
## blanche. 0 pour ce qui ne protège pas.
static func armure_de(cle: String) -> float:
	var fiche: Dictionary = reglages()["armure"]
	var rarete := str(Catalogue.obtenir_objet(cle).get("rarete", "commun"))
	var part := float(fiche["part"].get(sans_rarete(cle), 0.0)) * float(fiche["pour_cent"].get(rarete, 0.0)) / 100.0
	return part * float(reglages()["quatre_coups"]["part_d_armure"]) if chance_de_rester_allumee(cle) > 0.0 else part


## Avec les quatre coups, un bouclier protège moins mais sert à attaquer : la chance, de 0 à
## 1, que l'autre touche reste allumée quand on en lance une. 0 pour tout autre objet.
static func chance_de_rester_allumee(cle: String) -> float:
	var regle: Dictionary = reglages()["quatre_coups"]
	if not sans_rarete(cle) in regle["boucliers"] or not Catalogue.systeme_actif("quatre_coups"):
		return 0.0
	return selon_la_couleur(regle["reste_allumee"], cle)


## Part des coups arrêtée par tout ce qui est porté : la somme des pièces.
static func armure(equipement: Equipement) -> float:
	var total := 0.0
	for cle: String in equipement.objets_actifs():
		total += armure_de(cle)
	return total


## Ce que les cartes laissent encore passer, équipement déjà compté. Équipement et
## cartes réunis n'arrêtent jamais plus que « totale_max ».
static func part_des_cartes_d_armure(joueur: Node) -> float:
	var passe: float = 1.0 - joueur.personnage.reduction_armure()
	var plancher := _passe_au_moins() / passe
	return clampf(plancher, valeur(joueur, "armure", 1.0), 1.0)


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


## Ce que vaut sa seule couleur : 1.0 en blanc, 3.0 en orange, la même pour toutes les armes.
static func force_de_la_couleur(cle_arme: String) -> float:
	var arme := Catalogue.obtenir_objet(cle_arme)
	if arme.is_empty():
		return float(reglages()["force_a_mains_nues"])
	return float(Catalogue.obtenir_rarete(arme["rarete"])["multiplicateur"])


## Attente entre deux coups : 0,6 pour la dague, 1,6 pour la hache.
static func rythme(cle_arme: String) -> float:
	return float(reglages()["rythme"].get(sans_rarete(cle_arme), 1.0))


## Ce que devient toute recharge avec ce qu'il porte : 0.85, 15 % de temps en moins.
static func part_de_recharge(joueur: Node) -> float:
	return valeur(joueur, "temps_recharge", 1.0)


## L'attente entre deux [param capacite], telle que ce héros la lance.
static func recharge(joueur: Node, capacite: Dictionary) -> float:
	return _recharge_du_sort(joueur, capacite) * part_de_recharge(joueur) \
		* part_du_sort(str(capacite.get("id", "")), joueur.personnage.equipement.objets_actifs())


## Ce que ces objets portés changent à la recharge de ce seul sort : 0.85, 15 % de temps
## en moins. La robe de magicien presse les sorts qu'elle donne, pas ceux de l'arme, et le
## bouclier rond la garde.
static func part_du_sort(id: String, portes: Array) -> float:
	var part := 1.0
	for cle: String in portes:
		if id in table_des_sorts()["tenue"].get(style_de_la_tenue(cle), []):
			part *= 1.0 - _attente_de_ses_sorts(cle) / 100.0
		if id in meme_recharge("blocage"):
			part *= _part_de_la_garde(cle)
	return part


# Pour cent d'attente en moins pour les sorts que donne cette tenue, selon sa couleur.
static func _attente_de_ses_sorts(cle: String) -> float:
	var table: Dictionary = reglages()["tenues_en_couleur"]["attente_de_ses_sorts"].get(sans_rarete(cle), {})
	return 0.0 if table.is_empty() else selon_la_couleur(table, cle)


static func _recharge_du_sort(joueur: Node, capacite: Dictionary) -> float:
	var duree := float(capacite.get("delai_recharge", 0.0))
	match capacite.get("effet", ""):
		"eventail", "hache_lancee":
			return duree * rythme(joueur.personnage.equipement.obtenir("arme")) * valeur(joueur, "recharge_melee", 1.0)
		"charge":
			return valeur(joueur, "recharge_charge", duree)
		"teleportation":
			return valeur(joueur, "recharge_teleportation", duree)
		"projectile", "eclair":
			# Cette carte presse les tirs, pas la flèche explosive.
			var tir := famille_de_capacite(capacite) == "arc" and not capacite.has("meche_s")
			return valeur(joueur, "cadence_arc", duree) if tir else duree
	return duree


# Ce que devient la recharge de la garde avec cet objet : 1 si elle n'y change pas.
static func _part_de_la_garde(cle: String) -> float:
	var garde := Catalogue.obtenir_capacite("blocage")
	var levee := float(garde["duree_blocage"])
	var recharge_ordinaire := float(garde["delai_recharge"])
	var entre_deux := float(reglages()["garde_toutes_les_s"].get(sans_rarete(cle), levee + recharge_ordinaire))
	return (entre_deux - levee) / recharge_ordinaire


## Vrai si une coiffe (« coiffes », styles.json) donne tout, avec la tenue de ce
## [param style]. La seule condition : une carte qui s'en passerait se lirait ici.
static func avec_sa_tenue(coiffe: Dictionary, style: String) -> bool:
	return style == coiffe["style"]


## Le bonus d'un objet, sa rareté comprise si elle compte pour lui. Le livre et
## l'anneau valent plus avec la tenue de leur [param style], le chapeau et la couronne
## y ajoutent des dégâts à ce qu'ils donnent toujours.
static func bonus_de(cle: String, style := "") -> Dictionary:
	var id := sans_rarete(cle)
	var rarete := str(Catalogue.obtenir_objet(cle).get("rarete", ""))
	var accessoires: Dictionary = reglages()["accessoires"]
	if accessoires["donne"].has(id):
		var fiche: Dictionary = accessoires["donne"][id]
		var part := float(accessoires["pour_cent"].get(rarete, 0.0))
		if style == fiche["style"]:
			part += float(accessoires["de_plus_avec_sa_tenue"])
		var donne := {}
		for nom: String in fiche["bonus"]:
			donne[nom] = [1.0 + float(fiche["sens"]) * part / 100.0, 0]
		return donne
	var coiffes: Dictionary = reglages()["coiffes"]
	if coiffes["donne"].has(id):
		var coiffe: Dictionary = coiffes["donne"][id]
		var part := _pour_cent_de_la_coiffe(cle) / 100.0
		var resultat := {}
		for quand in ["toujours", "avec_la_sienne"] if avec_sa_tenue(coiffe, style) else ["toujours"]:
			for nom: String in coiffe[quand]:
				var sens: Array = coiffe[quand][nom]
				resultat[nom] = [1.0 + float(sens[0]) * part, float(sens[1]) * part]
		return resultat
	var de_la_tenue: Dictionary = reglages()["bonus"].get(id, {}).duplicate()
	var tenues: Dictionary = reglages()["tenues_en_couleur"]
	for nom: String in tenues["donne"].get(id, {}):
		de_la_tenue[nom] = [1.0 + float(tenues["donne"][id][nom]) * selon_la_couleur(tenues["pour_cent"], cle) / 100.0, 0]
	return de_la_tenue


## Ce que dit cette [param table] (une valeur par couleur) pour cet objet.
static func selon_la_couleur(table: Dictionary, cle: String) -> float:
	return float(table[Catalogue.obtenir_objet(cle)["rarete"]])


## Avec cette cape, une flèche sur combien est dorée.
static func fleche_doree_toutes_les(cle_tenue: String) -> int:
	return int(selon_la_couleur(reglages()["fleche_doree"]["toutes_les"], cle_tenue))


## Avec la cape, une flèche ou une boule de feu sur combien est dorée. 0 : jamais.
static func un_tir_dore_sur(joueur: Node, capacite: Dictionary) -> int:
	var tenue: String = joueur.personnage.equipement.obtenir("torse")
	if style_de_la_tenue(tenue) != "elfe" or capacite.has("meche_s"):  # elle blesse par son explosion
		return 0
	var fleche := set_complet(joueur) and famille_de_capacite(capacite) == "arc"
	return fleche_doree_toutes_les(tenue) if fleche or capacite.get("id", "") in reglages()["fleche_doree"]["aussi"] else 0


## Avec cette robe, les secondes entre deux boules de feu instantanées.
static func boule_instantanee_s(cle_tenue: String) -> float:
	return selon_la_couleur(reglages()["boule_instantanee_s"], cle_tenue)


static func _pour_cent_de_la_coiffe(cle: String) -> float:
	return float(reglages()["coiffes"]["pour_cent"].get(Catalogue.obtenir_objet(cle).get("rarete", ""), 0.0))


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


## La part des coups que l'équipement et les cartes arrêtent ensemble. [param en_plus] :
## avec une carte de plus (-0.18 pour -18 %).
static func coups_arretes(joueur: Node, en_plus := 0.0) -> float:
	var passe: float = 1.0 - joueur.personnage.reduction_armure()
	var plus_bas := 1.0 + Ameliorations.limite_de(Catalogue.obtenir_amelioration("armure"))
	var cartes := maxf(valeur(joueur, "armure", 1.0) + en_plus, plus_bas) if en_plus != 0.0 else valeur(joueur, "armure", 1.0)
	return 1.0 - passe * maxf(cartes, minf(_passe_au_moins() / passe, 1.0))


## Vrai quand une carte d'armure de plus ne changerait rien.
static func armure_au_plus_haut(joueur: Node) -> bool:
	return actif() and (1.0 - joueur.personnage.reduction_armure()) * valeur(joueur, "armure", 1.0) <= _passe_au_moins() + 0.0001


static func _passe_au_moins() -> float:
	return 1.0 - float(reglages()["armure"]["totale_max"])


## Par combien les squelettes voient le héros de plus loin (carte « Grande gueule »).
## Gardé d'une image à l'autre : chacun d'eux le demande sans arrêt.
static func vue_des_ennemis() -> float:
	return _vue if actif() else 1.0


static func retenir_la_vue(joueur: Node) -> void:
	_vue = valeur(joueur, "gueule", 1.0)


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
	var vie := float(force["vie"]) * (1.0 + float(force["vie_par_niveau"]) * niveaux)
	var au_plus := float(force["vie_au_plus"]) * (1.0 + float(force["vie_au_plus_par_niveau"]) * niveaux)
	return Vector2(minf(vie, au_plus),
		float(force["degats"]) * (1.0 + float(force["degats_par_niveau"]) * niveaux))


## Les dégâts d'une capacité : niveau, arme, coiffe et cartes compris.
static func degats(joueur: Node, base: int, capacite: Dictionary) -> float:
	var arme: String = joueur.personnage.equipement.obtenir("arme")
	# Le piqué plante l'arme tenue, quelle qu'elle soit : ses bonus à elle, sa couleur seulement.
	var pique: bool = capacite.get("effet", "") == "pique"
	var resultat: float = joueur.personnage.degats_au_niveau(base) * (force_de_la_couleur(arme) if pique else force(arme))
	resultat = valeur(joueur, "degats_" + (famille(arme) if pique else famille_de_capacite(capacite)), resultat)
	if capacite.get("id", "") == "coup_brutal":
		resultat = valeur(joueur, "degats_brutal", resultat)
	return resultat


# --- Textes --------------------------------------------------------------------

## « 4 », « 2,5 » : un nombre écrit pour le joueur, au dixième.
static func nombre(quantite: float) -> String:
	return str(snappedf(quantite, 0.1)).trim_suffix(".0").replace(".", ",")


## La description d'un objet du catalogue. {n} : ce qu'il donne en ce moment, en pour
## cent, à qui porte la tenue de ce [param style] ; {sien} : avec la tenue qui lui va ;
## {fleche} et {boule} : la flèche dorée et la boule instantanée d'une cape, d'une robe.
static func description(objet: Dictionary, style := "") -> String:
	var texte := str(objet.get("description", ""))
	if not texte.contains("{"):
		return texte
	var cle: String = objet["id"]
	var coiffe: Dictionary = reglages()["coiffes"]["donne"].get(sans_rarete(cle), {})
	if not coiffe.is_empty():
		var fin: String = reglages()["coiffes"]["textes"]["avec" if avec_sa_tenue(coiffe, style) else "sans"]
		return texte.replace("{avec_sa_tenue}", fin.format(coiffe)).replace("{n}", nombre(_pour_cent_de_la_coiffe(cle)))
	var tenues: Dictionary = reglages()["tenues_en_couleur"]
	if tenues["donne"].has(sans_rarete(cle)):
		var en_moins := _attente_de_ses_sorts(cle)
		return texte.format({"n": nombre(selon_la_couleur(tenues["pour_cent"], cle)),
			"ses_sorts": (reglages()["quatre_coups"] if Catalogue.systeme_actif("quatre_coups") else tenues)["ses_sorts"].format({"n": nombre(en_moins)}) if en_moins > 0.0 else "",
			"fleche": fleche_doree_toutes_les(cle), "boule": nombre(boule_instantanee_s(cle))})
	var son_style := str(reglages()["accessoires"]["donne"].get(sans_rarete(cle), {}).get("style", ""))
	return texte.replace("{n}", _pour_cent(bonus_de(cle, style))).replace("{sien}", _pour_cent(bonus_de(cle, son_style)))


static func _pour_cent(bonus: Dictionary) -> String:
	return "" if bonus.is_empty() else nombre(absf(float(bonus.values()[0][0]) - 1.0) * 100.0)


## Une ligne de plus dans l'info-bulle d'un objet commun à toutes les cartes, "" sinon.
static func precision(objet: Dictionary) -> String:
	if not actif():
		return ""
	var id := str(objet.get("id", ""))
	var garde := Catalogue.obtenir_capacite("blocage")
	var texte := str(reglages()["precisions"].get(sans_rarete(id), ""))
	var chance := chance_de_rester_allumee(id)
	if chance > 0.0:
		texte += "\n" + reglages()["quatre_coups"]["precision_du_bouclier"]
	return texte.format({
		"reste": nombre(chance * 100.0),
		"contre": nombre(float(reglages()["contre"].get(style_de_la_tenue(id), {}).get("dragon", 1.0)) * 100.0 - 100.0),
		"sauf_aux_coins": reglages()["sauf_aux_coins"] if Catalogue.systeme_actif("epreuves") else "",
		"niveau": niveau_du_sort("blocage"),
		"touche_5": preload("res://scripts/noms_de_touches.gd").des_actions(["sort_5"]),  # celle du joueur
		"avec": nombre(garde["duree_blocage"]),
		"retour": nombre(garde["duree_blocage"] + garde["delai_recharge"] * _part_de_la_garde(id)),
		"ordinaire": nombre(garde["duree_blocage"] + garde["delai_recharge"]),
		"sans": nombre(Catalogue.obtenir_capacite(reglages()["sans_bouclier"]["blocage"])["duree_blocage"])})


## Vrai pour le premier sort d'une arme, celui qu'elle a dès le niveau 1.
static func est_un_coup_de_base(id: String) -> bool:
	var armes: Dictionary = table_des_sorts()["arme"]
	return armes.keys().any(func(cle: String) -> bool: return cle not in ["niveaux", "cases"] and armes[cle][0] == id)


## Ce que fait une capacité, en une phrase : {champ} est remplacé par sa valeur.
static func explication(capacite: Dictionary, style := "") -> String:
	var texte := str(capacite.get("explication", "")).replace("{suite}", reglages()["suites"].get(style, ""))
	for champ in capacite:
		if typeof(capacite[champ]) in [TYPE_INT, TYPE_FLOAT]:
			texte = texte.replace("{%s}" % champ, nombre(capacite[champ]))
	return texte


# --- La barre --------------------------------------------------------------------

## Ce que sait faire une arme, l'arbalète à part de l'arc : la clé de sa liste de sorts.
static func groupe(cle_arme: String) -> String:
	var id := sans_rarete(cle_arme)
	return id if table_des_sorts()["arme"].has(id) else famille(cle_arme)


## Le niveau où arrive chacun des trois sorts d'une [param source], « arme » ou « tenue » :
## l'ordre de leur liste. Une carte où l'on choisit sa tenue au réveil les donne plus tôt.
static func niveaux(source: String) -> Array:
	if Catalogue.systeme_actif("reveil_blanc"):
		return reglages()["niveaux_au_reveil"][source]
	return table_des_sorts()[source]["niveaux"]


## Le niveau où arrive chacun des trois sorts d'une [param source], « arme » ou « tenue » :
## l'ordre de leur liste. Une carte où l'on choisit sa tenue au réveil les donne plus tôt.
static func niveaux(source: String) -> Array:
	if Catalogue.systeme_actif("reveil_blanc"):
		return reglages()["niveaux_au_reveil"][source]
	return reglages()["sorts"][source]["niveaux"]


## Les six sorts de cette arme et de cette tenue à ce [param niveau], "" pour ceux qui
## ne sont pas encore appris. Sans regarder s'il a un bouclier à lever.
static func sorts_de(cle_arme: String, style: String, niveau: int) -> Array:
	var cases: Array = []
	cases.resize(CASES)
	cases.fill("")
	for source in [["arme", groupe(cle_arme)], ["tenue", style]]:
		var table: Dictionary = table_des_sorts()[source[0]]
		var sorts: Array = table.get(source[1], [])
		for i in sorts.size():
			if niveau >= int(niveaux(source[0])[i]):
				cases[int(table["cases"][i])] = sorts[i]
	return cases


## Le niveau où ce sort arrive, 0 s'il ne vient d'aucune arme ni tenue.
static func niveau_du_sort(id: String) -> int:
	id = meme_recharge(id)[0]
	var sorts: Dictionary = table_des_sorts()
	for source: String in sorts:
		for liste in _sources(sorts[source], id):
			return int(niveaux(source)[sorts[source][liste].find(id)])
	return 0


# Les listes de cette table où se trouve ce sort.
static func _sources(table: Dictionary, id: String) -> Array:
	return table.keys().filter(func(cle: String) -> bool: return not cle in ["niveaux", "cases"] and id in table[cle])


## Le coup ultime de ce qu'il porte, même pas encore appris, "" s'il n'en a pas.
static func ultime_de(equipement: Equipement) -> String:
	for id: String in sorts_de(equipement.obtenir("arme"), style_de(equipement), Catalogue.niveau_max()):
		if Catalogue.obtenir_capacite(id).get("ultime", false):
			return id
	return ""


## Le style qui dit comment sa jauge se remplit : celui de son arme, comme le coup
## ultime. L'épée se charge dans la foule et par ses coups, l'arc et le bâton par les
## dégâts, quelle que soit la tenue.
static func style_de_la_jauge(equipement: Equipement) -> String:
	var armes: Dictionary = reglages()["arme_du_style"]
	for style: String in armes:
		if famille(armes[style]) == famille(equipement.obtenir("arme")):
			return style
	return ""


## Vrai si l'arme ou la tenue portée apporte ce sort, à n'importe quel niveau.
static func donne(equipement: Equipement, id_sort: String) -> bool:
	var sorts: Dictionary = table_des_sorts()
	return id_sort in sorts["arme"].get(groupe(equipement.obtenir("arme")), []) \
		or id_sort in sorts["tenue"].get(style_de(equipement), [])


## Avec quoi viennent ces sorts : « Arc, arbalète », « Cuirasse ».
static func sources_de(sorts: Array) -> String:
	var noms: PackedStringArray = []
	for table: Dictionary in table_des_sorts().values():
		for id: String in sorts:
			for source in _sources(table, id):
				var nom: String = reglages()["sources"][source]
				if not nom in noms:
					noms.append(nom)
	var texte := ", ".join(noms)
	return texte.left(1).to_upper() + texte.substr(1)


## Les sorts qu'apporte une arme ou une tenue : « Niveau 1 : Tir puissant, Flèche
## explosive. Niveau 10 : ... », "" pour un autre objet.
static func ses_sorts(objet: Dictionary) -> String:
	var cle := str(objet.get("id", ""))
	var de_la_tenue := style_de_la_tenue(cle)
	if not actif() or de_la_tenue == "" and objet.get("emplacement", "") != "arme":
		return ""
	var source := "tenue" if de_la_tenue != "" else "arme"
	var sorts: Array = table_des_sorts()[source][de_la_tenue if de_la_tenue != "" else groupe(cle)]
	var par_niveau := {}
	for i in sorts.size():
		if sorts[i] != "":
			var nom: String = Catalogue.obtenir_capacite(sorts[i])["nom"]
			if reglages()["sans_bouclier"].has(sorts[i]):
				nom += " (%s sans bouclier)" % Catalogue.obtenir_capacite(reglages()["sans_bouclier"][sorts[i]])["nom"]
			par_niveau.get_or_add(int(niveaux(source)[i]), []).append(nom)
	return " ".join(par_niveau.keys().map(func(n: int) -> String: return "Niveau %d : %s." % [n, ", ".join(par_niveau[n])]))


# La main gauche porte aussi un livre ou un anneau : eux ne se lèvent pas.
static func _a_un_bouclier(equipement: Equipement) -> bool:
	return Catalogue.obtenir_objet(equipement.obtenir("bouclier")).get("type", "") == "armure"


## Les sorts qui n'ont qu'une recharge pour eux tous, [param id] compris : le lever de
## bouclier, puis la parade. [id] pour tous les autres.
static func meme_recharge(id: String) -> Array:
	var remplaces: Dictionary = reglages()["sans_bouclier"]
	for avec: String in remplaces:
		if id in [avec, remplaces[avec]]:
			return [avec, remplaces[avec]]
	return [id]


## La barre d'action : six cases, "" pour une case vide.
static func barre(joueur: Node) -> Array:
	var equipement: Equipement = joueur.personnage.equipement
	var cases := sorts_de(equipement.obtenir("arme"), style_de(equipement), joueur.personnage.obtenir_niveau())
	if not _a_un_bouclier(equipement):
		cases = cases.map(func(id: String) -> String: return reglages()["sans_bouclier"].get(id, id))
	return cases
