extends FournisseurDonneesPersonnage
## =========================================================================
## fournisseur_donnees_personnage_joueur.gd — Données réelles pour le HUD
## =========================================================================
## Remplace le bouchon (données factices) : les panneaux Profil, Sac et
## Journal, ainsi que la barre de sorts, lisent l'autoload "Joueur".

const ForceDesSorts := preload("res://scripts/force_des_sorts.gd")
const RegleUltimes := preload("res://scripts/regle_ultimes.gd")
const Butin := preload("res://scripts/butin.gd")
const LancerObjets := preload("res://scripts/lancer_objets.gd")
const EffetObjet := preload("res://scripts/effet_objet.gd")
const Outils := preload("res://scripts/outils.gd")
const LongueVue := preload("res://scripts/longue_vue.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const EffetsPotions := preload("res://scripts/effets_potions.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const Enchantements := preload("res://scripts/enchantements.gd")
const Titres := preload("res://scripts/titres/titres.gd")
const QuatreCoups := preload("res://scripts/quatre_coups.gd")

## L'autoload "Joueur", fourni par main.gd.
var _joueur: Node

func _init(joueur: Node) -> void:
	_joueur = joueur
	var p: Personnage = joueur.personnage
	var profil := _signaler_profil
	p.nom_change.connect(profil.unbind(1))
	p.niveau_change.connect(profil.unbind(1))
	p.niveau_change.connect(_signaler_barre.unbind(1))  # ce que rend une potion
	p.pv_change.connect(profil.unbind(2))
	p.mana_change.connect(profil.unbind(2))
	p.sorts.change.connect(_signaler_sorts)
	joueur.style_change.connect(_signaler_sorts)  # leur recharge suit l'équipement
	joueur.talents.change.connect(_signaler_sorts)
	joueur.talents.change.connect(_signaler_profil)
	joueur.barre_change.connect(_signaler_barre)
	joueur.inventaire.change.connect(_signaler_barre)

func _signaler_profil() -> void:
	profil_change.emit()

func _signaler_sorts() -> void:
	sorts_change.emit()

func _signaler_barre() -> void:
	barre_change.emit()

## Une entrée par case : {} si vide, sinon {cle, nom, icone, couleur, rarete,
## detail, quantite}. La quantité, 0 compris, est celle du sac.
func obtenir_barre_objets() -> Array[Dictionary]:
	var cases: Array[Dictionary] = []
	for cle in _joueur.barre_objets:
		var objet := Catalogue.obtenir_objet(cle)
		if objet.is_empty():
			cases.append({})
			continue
		var case := _apparence(cle)
		case.merge({"cle": cle, "quantite": _joueur.inventaire.compter(cle),
			"detail": "\n".join(_effets(objet))})
		cases.append(case)
	return cases

func poser_dans_barre(case: int, cle: String) -> void:
	_joueur.poser_dans_barre(case, cle)

func echanger_cases_barre(une: int, autre: int) -> void:
	_joueur.echanger_cases_barre(une, autre)

## « titre » : celui que porte le joueur (titres.gd), {nom, couleur} ; {} s'il n'en a pas.
func obtenir_identite() -> Dictionary:
	var titre := Titres.du_joueur(_joueur)
	return {
		"nom": _joueur.personnage.obtenir_nom(),
		"niveau": _joueur.personnage.obtenir_niveau(),
		"reputation": _joueur.quetes.texte_reputation(),
		"titre": {} if titre.is_empty() else {"nom": titre["nom"], "couleur": Titres.couleur(titre)},
	}

func obtenir_stats_vitales() -> Dictionary:
	var p: Personnage = _joueur.personnage
	return {
		"pv_courants": p.obtenir_pv(), "pv_max": p.obtenir_pv_max(),
		"mana_courante": p.obtenir_mana(), "mana_max": p.obtenir_mana_max(),
	}

## Ce que valent le niveau et l'équipement réunis, tel que le combat le calcule :
## un coup fait base × facteur_degats + bonus_degats. Avec la règle des dégâts,
## l'arme est déjà dans le facteur ; avec les styles aussi, et bonus_degats est absent.
func obtenir_totaux() -> Dictionary:
	var p: Personnage = _joueur.personnage
	if Styles.actif():  # l'arme multiplie les dégâts, et des cartes protègent aussi
		return {
			"facteur_degats": p.facteur_de_degats() * Styles.force(p.equipement.obtenir("arme")),
			"reduction": 1.0 - (1.0 - p.reduction_armure()) * Styles.part_des_cartes_d_armure(_joueur),
		}
	var regle := RegleDegats.active()
	var totaux := {
		"facteur_degats": RegleDegats.facteur(p.facteur_de_degats(), p.bonus_de_degats()) if regle else p.facteur_de_degats(),
		"bonus_degats": 0 if regle else p.bonus_de_degats(),
		"armure": p.armure_portee(), "reduction": p.reduction_armure(),
	}
	if Caracteristiques.actif():
		totaux["caracteristiques"] = _lignes_de_caracteristiques(p)
	return totaux

# Les six, puis l'armure. Info-bulle : « Force 9108 : 6900 du niveau, 2208 des objets. »
func _lignes_de_caracteristiques(p: Personnage) -> Array:
	var lignes: Array = []
	var origines := p.caracteristiques.origines_de(p, p.objets_de_combat())
	for fiche: Dictionary in Caracteristiques.reglage("liste"):
		var id: String = fiche["id"]
		var valeur := Caracteristiques.en_texte(fiche, p.caracteristique(id))
		var parts: Array = []
		for origine: String in origines[id]:
			if absf(origines[id][origine]) >= 0.0005:
				parts.append("%s %s" % [Caracteristiques.en_texte(fiche, origines[id][origine]),
					"du niveau" if origine == "niveau" else "des " + origine])
		var detail := "%s %s%s.\n%s" % [fiche["nom"], valeur, "" if parts.is_empty() else " : " + ", ".join(parts), fiche["effet"]]
		if fiche.has("maximum"):
			detail += " Au plus %s." % Caracteristiques.en_texte(fiche, fiche["maximum"])
		lignes.append({"nom": fiche["nom"], "valeur": valeur, "detail": detail})
	lignes.append({"nom": "Armure", "valeur": "−%d %%" % roundi(p.reduction_armure() * 100.0),
		"detail": "%d d'armure : %d %% de dégâts reçus en moins." % [p.armure_portee(), roundi(p.reduction_armure() * 100.0)]})
	return lignes

## Ce que l'objet changerait, en texte : « épée +1,0 %, sorts +0,7 %, armure +61 ».
## "" s'il n'y a rien à comparer.
func comparaison(cle: String) -> String:
	return _comparaison_en_texte(_joueur.comparer(cle))

func _comparaison_en_texte(compare: Dictionary) -> String:
	if compare.is_empty():
		return ""
	var morceaux: Array = []
	for quoi: String in compare["ecarts"]:
		var ecart: float = compare["ecarts"][quoi]
		var signe := "+" if ecart > 0.0 else "−"
		morceaux.append("%s %s%s" % [compare["arme"].to_lower() if quoi == "arme" else quoi, signe,
			str(roundi(absf(ecart))) if quoi == "armure" else Caracteristiques.pour_cent(absf(ecart))])
	return "Par rapport à ce que tu portes :\n%s" % ("rien ne change" if morceaux.is_empty() else ", ".join(morceaux))

func obtenir_inventaire() -> Array[Dictionary]:
	return montrer_cases(_joueur.inventaire)

## Le sac lui-même, pour le ranger à la souris (grille_sac.gd).
func obtenir_sac() -> Inventaire:
	return _joueur.inventaire

## Une entrée par case de [param inventaire] (sac ou coffre), {} pour un trou.
## [param consigne] : ce que fait le clic droit, si ce n'est équiper ou boire.
func montrer_cases(inventaire: Inventaire, consigne := "") -> Array[Dictionary]:
	var objets: Array[Dictionary] = []
	for pile in inventaire.cases():
		if pile.is_empty():
			objets.append({})
			continue
		var objet := Catalogue.obtenir_objet(pile["cle"])
		var case := _apparence(pile["cle"])
		var protege: bool = _joueur.inventaire.est_protege(pile["cle"])
		var lignes := _effets(objet) + [consigne]
		if consigne == "":
			lignes = [_detail(objet)] if _detail(objet) != "" else []
			if Catalogue.systeme_actif("tout_vendre"):
				lignes.append("Maj + clic droit : " + ("ne plus protéger" if protege else "protéger de la vente"))
		case.merge({"quantite": pile["quantite"], "cle": pile["cle"], "protege": protege, "detail": "\n".join(lignes)})
		if Caracteristiques.actif():
			var compare: Dictionary = _joueur.comparer(pile["cle"])
			if not compare.is_empty():
				case["avis"] = Caracteristiques.avis(compare["ecarts"])
				case["detail"] += "\n" + _comparaison_en_texte(compare)
		objets.append(case)
	return objets

## Nom, icône, couleur et rareté d'un objet, comme dans le sac.
func montrer_objet(cle: String) -> Dictionary:
	return _apparence(cle)

## Ce que l'objet apporte, une ligne par effet.
func effets_de(cle: String) -> Array:
	return _effets(Catalogue.obtenir_objet(cle))

## La même chose pour une ligne étroite : de ses caractéristiques, la principale
## seulement, la première de sa tendance.
func effets_courts(cle: String) -> Array:
	var objet := Catalogue.obtenir_objet(cle)
	var siennes: Dictionary = objet.get("caracteristiques", {})
	if siennes.size() < 2:
		return _effets(objet)
	var principale: String = siennes.keys()[0]
	return _effets(objet.merged({"caracteristiques": {principale: siennes[principale]}}, true))

func obtenir_equipement() -> Dictionary:
	var noms: Dictionary = _joueur.personnage.equipement.portes()
	for emplacement in noms:
		noms[emplacement] = _nom_objet(noms[emplacement])
	return noms

## Comme obtenir_equipement(), avec de quoi montrer chaque objet : emplacement
## -> {nom, icone, couleur, rarete, detail, cle}.
func obtenir_equipement_detaille() -> Dictionary:
	var objets: Dictionary = _joueur.personnage.equipement.portes()
	for emplacement in objets:
		var objet := _apparence(objets[emplacement])
		objet["cle"] = objets[emplacement]
		objet["detail"] = "\n".join(_effets(Catalogue.obtenir_objet(objets[emplacement])))
		objets[emplacement] = objet
	if _joueur.bouclier_verrouille() and not objets.has("bouclier"):
		var arme := _apparence(_joueur.personnage.arme_de_combat())
		objets["bouclier"] = {"verrou": true, "nom": "Pris par ton arme", "icone": arme["icone"],
			"detail": "%s : il faut les deux mains.\nPas de bouclier, tu pares avec ton arme." % arme["nom"]}
	return objets

# Nom, icône et rareté : la couleur et le nom viennent de raretes.json.
func _apparence(cle: String) -> Dictionary:
	var objet := Catalogue.obtenir_objet(cle)
	var rarete := Catalogue.obtenir_rarete(str(objet.get("rarete", "")))
	var apparence := {
		"nom": _nom_objet(cle), "icone": objet.get("icone", ""),
		"couleur": rarete.get("couleur", "#ffffff"), "rarete": rarete.get("nom", ""),
		"cadre": rarete.get("cadre", ""),
	}
	if _joueur.personnage.effet_de_potion(objet) != Vector2i.ZERO:
		apparence["recharge"] = _joueur.attente_de.bind(objet)
	elif EffetsPotions.duree(cle) > 0.0:
		apparence["recharge"] = _reste_de_l_effet.bind(cle)
	elif not LancerObjets.fiche(cle).is_empty():
		apparence["recharge"] = _attente_des_objets
	return apparence

# Une potion à effet se reboit quand il est fini.
func _reste_de_l_effet(cle: String) -> Vector2:
	return Vector2(_joueur.personnage.effets.restant(cle), EffetsPotions.duree(cle))

func _attente_des_objets() -> Vector2:
	return Vector2(_joueur.attente_objet, float(LancerObjets.reglages()["recharge_s"]))

func obtenir_sorts() -> Array[Dictionary]:
	var carnet: CarnetSorts = _joueur.personnage.sorts
	var emplacements: Array[Dictionary] = []
	var gardees: Dictionary = _joueur.talents.places_gardees() if not carnet.est_pretee() else {}
	var barre := carnet.obtenir_barre()
	for case in barre.size():
		var id_sort: String = barre[case]
		var sort := carnet.obtenir_sort(id_sort)
		if sort == null and gardees.has(case):
			emplacements.append(_a_reprendre(gardees[case]))
		elif sort == null:
			emplacements.append({})
		else:
			var arme: String = _joueur.personnage.equipement.obtenir("arme")
			var lancee: Dictionary = _joueur.personnage.presser(_joueur.capacite(id_sort))
			var change: bool = lancee.get("id") != id_sort  # une arme à distance
			emplacements.append({
				"id": id_sort,
				"nom": lancee["nom"], "cout_mana": lancee["cout_mana"], "prix": lancee.get("prix", ""),
				"temps_recharge": Styles.recharge(_joueur, lancee) if Styles.actif() else lancee["delai_recharge"],
				"temps_recharge_restant": 0.0,
				"icone": Catalogue.obtenir_objet(arme).get("icone", "") if change else lancee.get("icone", ""),
				"detail": _detail_du_sort.bind(id_sort),
			})
	return emplacements

# Une case qui garde la place d'un sort rendu : grisée, et l'info-bulle dit où le reprendre.
func _a_reprendre(id_sort: String) -> Dictionary:
	var capacite := Catalogue.obtenir_capacite(id_sort)
	var talent: Dictionary = _joueur.talents.talent_du_sort(id_sort)
	var ou := "« %s », dans l'arbre de talents" % talent["nom"] if not talent.is_empty() else "l'arbre de talents"
	return {"a_reprendre": id_sort, "nom": capacite.get("nom", id_sort), "icone": capacite.get("icone", ""),
		"detail": func() -> String: return "À reprendre : " + ou}

## Pose un sort connu dans une case : voir CarnetSorts.deplacer_dans_barre().
func deplacer_sort(case: int, id_sort: String) -> bool:
	return _joueur.personnage.sorts.deplacer_dans_barre(case, id_sort)

## L'arbre de talents du joueur, pour son bouton et sa fenêtre.
func obtenir_talents() -> RefCounted:
	return _joueur.talents


# Ce que fait le sort, lu au moment où l'info-bulle s'ouvre : dégâts et recharge
# suivent le niveau, l'arme, la tenue et les cartes. Sans les styles, les dégâts seuls.
func _detail_du_sort(id: String) -> String:
	var capacite: Dictionary = _joueur.capacite(id)
	var lignes: Array = []
	if Styles.actif():
		lignes.append(Styles.explication(capacite, Styles.style_de(_joueur.personnage.equipement)))
	elif _joueur.personnage.sorts.est_pretee() and capacite.has("explication"):
		lignes.append(str(capacite["explication"]))  # une barre prêtée : des sorts inconnus
	for champ in [["degats", "Dégâts"], ["degats_explosion", "Explosion"]]:
		if Styles.actif() and champ[0] == "degats" and capacite.has("meche_s"):
			continue  # plantée, elle ne blesse que par son explosion
		if capacite.has(champ[0]) and Styles.actif():
			var montants: Array = [champ[0], champ[0] + "_max"].filter(func(nom: String) -> bool: return capacite.has(nom)).map(func(nom: String) -> String:
				return str(roundi(Styles.degats(_joueur, int(capacite[nom]), capacite) * _joueur.personnage.effets.facteur("degats"))))
			lignes.append("%s : %s" % [champ[1], " à ".join(PackedStringArray(montants))])
		elif capacite.has(champ[0]):
			var degats: int = _joueur.degats_du_sort(
				int(capacite[champ[0]]), capacite, _joueur.personnage.bonus_de_degats())
			if RegleUltimes.concerne(capacite) and capacite.has("par_ennemi"):  # son total, puis la part d'un coup
				if champ[0] == "degats":
					lignes.append("Dégâts sur un ennemi : %s" % _en_tout(degats, RegleUltimes.coups(capacite)))
				continue
			lignes.append("%s : %s" % [champ[1], _en_part_de_l_attaque(degats, int(capacite.get("nombre", 1)))])
	if Styles.actif():
		lignes.append_array(_prix_du_sort(capacite))
		if QuatreCoups.explication(_joueur, capacite) != "":
			lignes.append(QuatreCoups.explication(_joueur, capacite))
	return "\n".join(lignes)


# « 300 % de ton attaque, soit 4350 » : un coup, et combien il y en a (un éventail, un
# tourbillon). Sans les sorts en pourcentage, les dégâts seuls.
func _en_part_de_l_attaque(degats: int, coups: int) -> String:
	var attaque: int = _joueur.attaque_automatique()
	if not ForceDesSorts.actif() or attaque <= 0:
		return str(degats)
	return "%d %% de ton attaque, soit %d%s" % [roundi(100.0 * degats / attaque), degats, " × %d" % coups if coups > 1 else ""]


# « 2340 % de ton attaque, soit 8820 (10 coups à 234 %) »
func _en_tout(degats: int, coups: int) -> String:
	var attaque: int = _joueur.attaque_automatique()
	if not ForceDesSorts.actif() or attaque <= 0:
		return "%d (%d coups de %d)" % [degats * coups, coups, degats]
	return "%s (%d coups à %d %%)" % [_en_part_de_l_attaque(degats * coups, 1), coups, roundi(100.0 * degats / attaque)]

func _prix_du_sort(capacite: Dictionary) -> Array:
	if capacite.get("ultime", false):
		return ["Prêt quand la jauge est pleine"]
	if int(capacite.get("charges_requises", 0)) > 0:
		return ["Prêt après %d coups simples qui touchent" % capacite["charges_requises"]]
	var cout: int = capacite["cout_mana"]
	# La recharge du bouclier part quand il se baisse.
	var attente := Styles.recharge(_joueur, capacite) + float(capacite.get("duree_blocage", 0.0))
	return ["Coût : %s" % ("%d mana" % cout if cout > 0 else "gratuit"), "Recharge : %s s" % Styles.nombre(attente)]


func _effets(objet: Dictionary) -> Array:
	var lignes: Array = []
	if Styles.actif() and objet.get("emplacement", "") == "arme":
		var rythme := Styles.rythme(objet["id"])
		lignes.append("Dégâts ×%s" % str(snappedf(Styles.force(objet["id"]), 0.1)).replace(".", ","))
		if rythme != 1.0:
			lignes.append("Coups rapides" if rythme < 1.0 else "Coups lents, dégâts lourds")
	elif int(objet.get("degats", 0)) > 0:
		lignes.append("Dégâts +%d" % objet["degats"])
	if objet.get("systeme", "") == Styles.SYSTEME and int(objet.get("degats", 0)) == 0:
		lignes.append(Styles.description(objet, Styles.style_de(_joueur.personnage.equipement)))
	if Styles.actif() and Styles.armure_de(objet["id"]) > 0.0:
		lignes.append("Arrête %s %% des coups" % Styles.nombre(Styles.armure_de(objet["id"]) * 100.0))
	elif int(objet.get("armure", 0)) > 0:
		lignes.append("Armure %d" % objet["armure"])
	if _joueur.est_une_longue_vue(objet.get("id", "")) and Equipement.a_part(_joueur.PLACE_LONGUE_VUE):
		lignes.append("%s : la prendre ou la ranger. Elle sert à regarder%s" % [LongueVue.touche(), " et à voler" if LongueVue.sorte(objet["id"])["vol"] else ""])
	if Styles.precision(objet) != "":
		lignes.append(Styles.precision(objet))
	if int(objet.get("pv_max", 0)) > 0:
		lignes.append("PV maximum +%d" % objet["pv_max"])
	if int(objet.get("mana_max", 0)) > 0:
		lignes.append("Mana maximum +%d" % objet["mana_max"])
	var siennes: Dictionary = objet.get("caracteristiques", {})
	for fiche: Dictionary in Caracteristiques.reglage("liste") if not siennes.is_empty() else []:
		if siennes.has(fiche["id"]):
			var points: float = siennes[fiche["id"]]
			lignes.append("%s +%s" % [fiche["nom"], Caracteristiques.en_texte(fiche, points if not fiche.has("maximum") \
				else Caracteristiques.en_part(points, _joueur.personnage.obtenir_niveau()))])
	var enchantement := Enchantements.nom_sur(str(objet.get("id", "")))
	if enchantement != "":
		lignes.append("Enchantement : " + enchantement)
	lignes.append_array(_rythme(objet))  # après : une ligne étroite garde d'abord la force
	var rendu: Vector2i = _joueur.personnage.effet_de_potion(objet)
	if rendu.x > 0:
		lignes.append("Rend %d PV%s" % [rendu.x, _part_du_maximum(objet, "rend_pv_part")])
	if objet.get("rend_les_sorts", false):
		lignes.append("Tous tes sorts reviennent d'un coup,\nsauf la touche %s et le coup ultime" % preload("res://scripts/noms_de_touches.gd").des_actions(["sort_5"]))
	if rendu.y > 0:
		lignes.append("Rend %d de mana%s" % [rendu.y, _part_du_maximum(objet, "rend_mana_part")])
	if objet.get("attente_s", 0.0) > 0.0:
		lignes.append("Une seule toutes les %s s" % Styles.nombre(objet["attente_s"]))
	if not LancerObjets.fiche(str(objet.get("id", ""))).is_empty():
		var degats := EffetObjet.degats(_joueur.personnage, objet["lancer"])
		if degats > 0:
			lignes.append("Dégâts %d à chaque ennemi" % degats)
		lignes.append(objet["description"])
		lignes.append("Appui bref : vers la cible. Touche gardée : viser à la souris")
	if Outils.effet(str(objet.get("id", ""))) != "":
		lignes.append(Outils.effet(objet["id"]))
	if not objet.get("effet", {}).is_empty():
		# Entre parenthèses, comme la part du maximum : la boutique, trop étroite, l'enlève.
		var duree := " (pendant %d s)" % roundi(EffetsPotions.duree(objet["id"]))
		lignes.append_array(EffetsPotions.lignes(objet["id"]).map(func(ligne: String) -> String: return ligne + duree))
	return lignes

# Ce qui distingue une dague, une épée et une hache.
func _rythme(objet: Dictionary) -> Array:
	if not Catalogue.systeme_actif("rythme_des_armes") or objet.get("emplacement", "") != "arme":
		return []
	var lignes: Array = []
	if objet["rythme"] != 1.0:
		lignes.append("Coups rapides, plus faibles" if objet["rythme"] < 1.0 else "Coups lents, plus forts")
	if objet["portee_coup"] > 0.0:
		lignes.append("Touche jusqu'à %s m" % String.num(objet["portee_coup"], 1).replace(".", ",").trim_suffix(",0"))
	if objet["balayage"] > 0.0:
		lignes.append({"devant": "Balayage : %d %% aux autres ennemis", "onde": "Onde de choc : %d %% autour de la cible",
			"ligne": "Traverse : %d %% aux ennemis derrière"}[objet["zone"]] % roundi(objet["balayage"] * 100.0))
	if objet["recul_coup"] > 0.0:
		lignes.append("Fait reculer à chaque coup")
	if Catalogue.a_deux_mains(objet["id"]):
		lignes.append("À deux mains : pas de bouclier, tu pares avec l'arme")
	return lignes


# " (30 % du maximum)", ou rien pour un nombre fixe.
func _part_du_maximum(objet: Dictionary, champ: String) -> String:
	var part := float(objet.get(champ, 0.0))
	return " (%d %% du maximum)" % roundi(part * 100.0) if part > 0.0 else ""

# La deuxième ligne de l'info-bulle : ce que fait l'objet et comment s'en servir.
func _detail(objet: Dictionary) -> String:
	var lignes := _effets(objet)
	if Styles.ses_sorts(objet) != "":
		lignes.append(Styles.ses_sorts(objet))
	if str(objet.get("emplacement", "")) != "":
		lignes.append("Clic droit : équiper")
	elif _joueur.personnage.effet_de_potion(objet) != Vector2i.ZERO:
		lignes.append("Clic droit : boire")
	elif not objet.get("effet", {}).is_empty():
		if EffetsPotions.regle() != "":
			lignes.append(EffetsPotions.regle())
		lignes.append("Clic droit : boire")
	return "\n".join(lignes)


## La bourse, en cuivre.
func obtenir_bourse() -> int:
	return _joueur.inventaire.pieces


## Le sac et l'équipement gardent des identifiants. Un identifiant absent du
## catalogue est affiché tel quel, pour ne pas faire disparaître l'objet.
func _nom_objet(id_objet: String) -> String:
	return Butin.nom(id_objet)

## Les quêtes acceptées. Chaque entrée : "titre", "etat" ("en cours",
## "à rendre" ou "terminée") et les lignes à afficher "description", "donneur",
## "objectif", "recompense", "consigne".
func obtenir_quetes() -> Array[Dictionary]:
	var quetes: Array[Dictionary] = []
	var histoire = _joueur.get_node_or_null("/root/Histoire") if _joueur.is_inside_tree() else null
	if histoire != null:  # l'histoire d'abord : l'étape en cours, puis le passé
		var ecran = histoire.get_node_or_null("EcranHistoire")  # ses étapes faites, l'endroit
		quetes.append_array(ecran.lignes_du_journal() if ecran != null else histoire.deroulement.lignes_du_journal())
	for definition in Catalogue.lister_quetes():
		var situation: String = _joueur.quetes.situation(definition["id"])
		var rendues: int = _joueur.quetes.nombre_rendues(definition["id"])
		# Les cycles rendus d'une quête répétable : une seule ligne, avec leur nombre.
		if definition["repetable"] and rendues > 0:
			quetes.append({"titre": "%s × %d" % [definition["titre"], rendues], "etat": "terminée"})
		if situation == "a_donner":
			continue
		var donneur: String = Catalogue.obtenir_pnj(definition["donneur"]).get("nom", definition["donneur"])
		var objectif: Dictionary = definition["objectif"]
		quetes.append({
			"titre": definition["titre"],
			"etat": {"en_cours": "en cours", "a_rendre": "à rendre", "terminee": "terminée"}[situation],
			"description": definition["description"],
			"donneur": "Donnée par : %s" % donneur,
			"objectif": "%s : %d / %d" % [
				objectif["libelle"], _joueur.quetes.progres(definition["id"]), objectif["quantite"]],
			"recompense": "Récompense : %s" % _texte_recompense(definition["recompense"]),
			"consigne": "Retourne voir %s." % donneur if situation == "a_rendre" else "",
		})
	return quetes

func _texte_recompense(recompense: Dictionary) -> String:
	var parties: PackedStringArray = []
	var niveaux: int = recompense["niveaux"]
	if niveaux > 0:
		parties.append("%d niveau%s" % [niveaux, "x" if niveaux > 1 else ""])
	if recompense["experience"] > 0:
		parties.append("%d points d'expérience" % recompense["experience"])
	if recompense.get("surprise", false):
		parties.append("une arme au hasard, et une surprise au choix")
	return ", ".join(parties)
