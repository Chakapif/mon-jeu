class_name FournisseurDonneesPersonnageBouchon
extends FournisseurDonneesPersonnage
## =========================================================================
## fournisseur_donnees_personnage_bouchon.gd — Implémentation BOUCHON
## =========================================================================
## Données factices, uniquement pour que le HUD ait quelque chose à montrer
## et soit vérifiable avant l'arrivée du vrai modèle de personnage.
##
## À REMPLACER le jour venu par l'implémentation réelle (voir le contrat
## documenté dans fournisseur_donnees_personnage.gd). Aucune autre partie du
## HUD ne doit changer pour ce remplacement.

func obtenir_identite() -> Dictionary:
	return {"nom": "Aldric", "niveau": 3}

func obtenir_stats_vitales() -> Dictionary:
	return {"pv_courants": 80, "pv_max": 100, "mana_courante": 30, "mana_max": 50}

func obtenir_inventaire() -> Array[Dictionary]:
	return [
		{"nom": "Potion de soin", "quantite": 3},
		{"nom": "Torche", "quantite": 1},
		{"nom": "Clé rouillée", "quantite": 2},
	]

func obtenir_equipement() -> Dictionary:
	return {
		"arme": "Épée courte",
		"bouclier": "Bouclier en bois",
		"casque": "",
		"torse": "Tunique de cuir",
	}

func obtenir_sorts() -> Array[Dictionary]:
	return [
		{"nom": "Boule de feu", "cout_mana": 15, "temps_recharge": 4.0, "temps_recharge_restant": 0.0},
		{"nom": "Soin", "cout_mana": 10, "temps_recharge": 6.0, "temps_recharge_restant": 0.0},
		{},
		{},
	]

func obtenir_quetes() -> Array[Dictionary]:
	return [
		{"titre": "Explorer la forêt", "etat": "en cours"},
		{"titre": "Parler au forgeron", "etat": "terminée"},
		{"titre": "Retrouver le sceau perdu", "etat": "non commencée"},
	]
