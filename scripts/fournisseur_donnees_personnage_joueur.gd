extends FournisseurDonneesPersonnage
## =========================================================================
## fournisseur_donnees_personnage_joueur.gd — Données réelles pour le HUD
## =========================================================================
## Remplace le bouchon (données factices) : les panneaux Profil, Sac et
## Journal, ainsi que la barre de sorts, lisent l'autoload "Joueur".

## L'autoload "Joueur", fourni par main.gd.
var _joueur: Node

func _init(joueur: Node) -> void:
	_joueur = joueur

func obtenir_identite() -> Dictionary:
	return {
		"nom": _joueur.personnage.obtenir_nom(),
		"niveau": _joueur.personnage.obtenir_niveau(),
		"reputation": _joueur.quetes.texte_reputation(),
	}

func obtenir_stats_vitales() -> Dictionary:
	var p: Personnage = _joueur.personnage
	return {
		"pv_courants": p.obtenir_pv(), "pv_max": p.obtenir_pv_max(),
		"mana_courante": p.obtenir_mana(), "mana_max": p.obtenir_mana_max(),
	}

func obtenir_inventaire() -> Array[Dictionary]:
	var objets: Array[Dictionary] = []
	var contenu: Dictionary = _joueur.inventaire.vers_dictionnaire()
	for id_objet in contenu:
		objets.append({
			"nom": _nom_objet(id_objet), "quantite": contenu[id_objet],
			"icone": Catalogue.obtenir_objet(id_objet).get("icone", ""),
		})
	return objets

func obtenir_equipement() -> Dictionary:
	var noms: Dictionary = _joueur.personnage.equipement.vers_dictionnaire()
	for emplacement in noms:
		noms[emplacement] = _nom_objet(noms[emplacement])
	return noms

func obtenir_sorts() -> Array[Dictionary]:
	var carnet: CarnetSorts = _joueur.personnage.sorts
	var emplacements: Array[Dictionary] = []
	for id_sort in carnet.obtenir_barre():
		var sort := carnet.obtenir_sort(id_sort)
		if sort == null:
			emplacements.append({})
		else:
			emplacements.append({
				"nom": sort.nom, "cout_mana": sort.cout_mana,
				"temps_recharge": sort.delai_recharge, "temps_recharge_restant": 0.0,
				"icone": Catalogue.obtenir_capacite(id_sort).get("icone", ""),
			})
	return emplacements

## Le sac et l'équipement gardent des identifiants. Un identifiant absent du
## catalogue est affiché tel quel, pour ne pas faire disparaître l'objet.
func _nom_objet(id_objet: String) -> String:
	return Catalogue.obtenir_objet(id_objet).get("nom", id_objet)

## Les quêtes acceptées. Chaque entrée : "titre", "etat" ("en cours",
## "à rendre" ou "terminée") et les lignes à afficher "description", "donneur",
## "objectif", "recompense", "consigne".
func obtenir_quetes() -> Array[Dictionary]:
	var quetes: Array[Dictionary] = []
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
	return ", ".join(parties)
