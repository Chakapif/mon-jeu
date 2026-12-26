extends FournisseurDonneesPersonnage
## =========================================================================
## fournisseur_donnees_personnage_joueur.gd — Données réelles pour le HUD
## =========================================================================
## Remplace le bouchon (données factices) : les panneaux Profil, Sac et
## Journal, ainsi que la barre de sorts, lisent l'autoload "Joueur".

const LIBELLES_STATUT := {
	EtatQuete.Statut.NON_COMMENCEE: "non commencée",
	EtatQuete.Statut.EN_COURS: "en cours",
	EtatQuete.Statut.TERMINEE: "terminée",
}

## L'autoload "Joueur", fourni par main.gd.
var _joueur: Node

func _init(joueur: Node) -> void:
	_joueur = joueur
	var p: Personnage = joueur.personnage
	var profil := _signaler_profil
	p.nom_change.connect(profil.unbind(1))
	p.niveau_change.connect(profil.unbind(1))
	p.pv_change.connect(profil.unbind(2))
	p.mana_change.connect(profil.unbind(2))
	p.equipement.contenu_change.connect(profil)
	p.sorts.contenu_change.connect(_signaler_sorts)
	joueur.inventaire.contenu_change.connect(_signaler_inventaire)
	joueur.quetes.contenu_change.connect(_signaler_quetes)

func _signaler_profil() -> void:
	profil_change.emit()

func _signaler_sorts() -> void:
	sorts_change.emit()

func _signaler_inventaire() -> void:
	inventaire_change.emit()

func _signaler_quetes() -> void:
	quetes_change.emit()

func obtenir_identite() -> Dictionary:
	return {
		"nom": _joueur.personnage.obtenir_nom(),
		"niveau": _joueur.personnage.obtenir_niveau(),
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

## Les quêtes n'ont pas encore de titre : on affiche leur identifiant.
func obtenir_quetes() -> Array[Dictionary]:
	var quetes: Array[Dictionary] = []
	var contenu: Dictionary = _joueur.quetes.vers_dictionnaire()
	for id_quete in contenu:
		quetes.append({"titre": id_quete, "etat": LIBELLES_STATUT[int(contenu[id_quete]["statut"])]})
	return quetes
