extends RefCounted
## =========================================================================
## vie_selon_niveau.gd — Des monstres qui durent le même temps à tout niveau
## =========================================================================
## La vie d'un monstre = ce qu'un joueur moyen lui retire en tant de secondes,
## avec son niveau, son arme et sa barre de sorts du moment :
##
##   const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
##   if Catalogue.systeme_actif("vie_selon_niveau"):
##       var pv := VieSelonNiveau.vie_pour(joueur, 10.0)
##
## « Moyen » : la part « part_reelle » de ce que donnerait la barre enchaînée
## sans faute, mesurée dans les journaux (bdd/data/vie_selon_niveau.json). Les
## explosions et la mana ne comptent pas.

const CHEMIN := "res://scripts/bdd/data/vie_selon_niveau.json"


static func reglage(nom: String) -> float:
	return float(JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))[nom])


## Points de vie qu'un joueur moyen retire en [param duree] secondes.
## [param joueur] : le corps du joueur (il porte CombatJoueur).
static func vie_pour(joueur: Node, duree: float) -> int:
	var combat := joueur.get_node("CombatJoueur")
	var personnage = joueur.get_node("/root/Joueur").personnage
	var fiches: Array = []
	for id in personnage.sorts.obtenir_barre():
		var fiche: Dictionary = Catalogue.obtenir_capacite(id)
		if not fiche.has("degats"):
			continue
		var copie := fiche.duplicate()
		# Le multiplicateur de niveau quand le personnage en a un ; l'arme ensuite.
		if personnage.has_method("degats_au_niveau"):
			copie["degats"] = personnage.degats_au_niveau(int(fiche["degats"]))
		copie["degats"] += combat.bonus_degats
		fiches.append(copie)
	return maxi(roundi(reglage("part_reelle") * enchainer(fiches, duree)), 1)


## Dégâts de [param fiches] enchaînées pendant [param duree] secondes : à chaque
## fois la capacité prête qui rend le plus par seconde de geste.
static func enchainer(fiches: Array, duree: float) -> float:
	var pret := {}
	var temps := 0.0
	var total := 0.0
	while temps < duree - 0.001:
		var choix := {}
		var meilleur := 0.0
		for fiche in fiches:
			var geste := maxf(float(fiche.get("duree_action", 0.0))
					+ float(fiche.get("incantation_s", 0.0)), 0.1)
			if pret.get(fiche["id"], 0.0) <= temps + 0.001 and fiche["degats"] / geste > meilleur:
				meilleur = fiche["degats"] / geste
				choix = fiche
		if choix.is_empty():
			temps += 0.05
			continue
		total += choix["degats"]
		pret[choix["id"]] = temps + float(choix.get("delai_recharge", 0.0))
		temps += maxf(float(choix.get("duree_action", 0.0))
				+ float(choix.get("incantation_s", 0.0)), 0.1)
	return total
